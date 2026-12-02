local _, ns = ...

local OneButton = {}
ns.OneButton = OneButton

local pendingRebuild = false
local hudFrame = nil
local alertBanner = nil
local buttons = {}

-- Live Macro Rotation, Survival Triage & Cast Tracker State (Secret-Value Safe, Zero Combat Log)
local activeAllSeq = {}
local seqIndex = 1
local lastSeqAdvanceTime = 0
local lastCastName = nil
local lastCastTime = 0
local rotationTicker = nil

-- Health Velocity / Time-To-Live (TTL), UNIT_COMBAT Secret-Safe Tracker & Bag Survival Cache
local hpSamples = {}
local prevTrackedHpPct = nil
local lastExternalHealTime = 0
local lastExternalHealPct = 0
local lastSelfHealTime = 0
local lastDangerSoundTime = 0

-- WoW: Forever 16001 Combat-Safe UNIT_COMBAT Tracker (plain amounts even when UnitHealth is Secret!)
local estPlayerHP = nil
local estPlayerMaxHP = nil
local lastWoundTime = 0
local recentWounds = {}
local lastCombatHealTime = 0
local lastCombatHealAmount = 0
local combatHealTicks = 0
local alertPreviewStart = 0
local alertPreviewUntil = 0

local cachedBagPotion = nil
local cachedBagHealthstone = nil
local cachedBagBandage = nil
local totalHealingPotionCount = 0
local hadHealingItemsBefore = false
local lastMissingPotWarnTime = -999
local activeSavePotionName = nil
local activeSaveHealthstoneName = nil

local HEALING_POTION_ORDER = {
    "Major Healing Potion",
    "Combat Healing Potion",
    "Superior Healing Potion",
    "Greater Healing Potion",
    "Healing Potion",
    "Discolored Healing Potion",
    "Lesser Healing Potion",
    "Minor Healing Potion",
}

local HEALTHSTONE_ORDER = {
    "Major Healthstone",
    "Greater Healthstone",
    "Healthstone",
    "Lesser Healthstone",
    "Minor Healthstone",
}

local BANDAGE_ORDER = {
    "Heavy Runecloth Bandage",
    "Runecloth Bandage",
    "Heavy Mageweave Bandage",
    "Mageweave Bandage",
    "Heavy Silk Bandage",
    "Silk Bandage",
    "Heavy Wool Bandage",
    "Wool Bandage",
    "Heavy Linen Bandage",
    "Linen Bandage",
}

local function ExtractItemNameFromInfo(info)
    if not info or ns.IsSecret(info) then return nil end
    local link = info.hyperlink
    if type(link) == "string" and not ns.IsSecret(link) then
        local bracketName = string.match(link, "%[(.-)%]")
        if bracketName and bracketName ~= "" then
            return bracketName
        end
    end
    local itemID = info.itemID
    if itemID and not ns.IsSecret(itemID) and C_Item and type(C_Item.GetItemInfo) == "function" then
        local ok, name = pcall(C_Item.GetItemInfo, itemID)
        if ok and type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
            return name
        end
    end
    return nil
end

function OneButton.RefreshBagPotions()
    local prevTotal = totalHealingPotionCount + (cachedBagHealthstone and cachedBagHealthstone.count or 0)
    cachedBagPotion = nil
    cachedBagHealthstone = nil
    cachedBagBandage = nil
    totalHealingPotionCount = 0
    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function" and type(C_Container.GetContainerItemInfo) == "function") then
        return nil, nil, nil
    end

    local foundByLower = {}
    for bag = 0, 4 do
        local okN, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        numSlots = (okN and not ns.IsSecret(numSlots) and type(numSlots) == "number") and numSlots or 0
        for slot = 1, numSlots do
            local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
            if okI and info and not ns.IsSecret(info) then
                local name = ExtractItemNameFromInfo(info)
                local itemID = (not ns.IsSecret(info.itemID)) and info.itemID or nil
                local count = (not ns.IsSecret(info.stackCount) and type(info.stackCount) == "number") and info.stackCount or 1
                local icon = (not ns.IsSecret(info.iconFileID)) and info.iconFileID or nil
                if name and count > 0 then
                    local key = string.lower(name)
                    if not foundByLower[key] then
                        foundByLower[key] = { name = name, itemID = itemID, count = count, icon = icon }
                    else
                        foundByLower[key].count = foundByLower[key].count + count
                    end
                end
            end
        end
    end

    -- Count all healing potions across tiers + pick strongest (or user's custom potion if owned)
    local potSeen = {}
    local custom = ns.db and ns.db.combat and ns.db.combat.potionName
    if type(custom) == "string" and custom ~= "" then
        local lc = string.lower(custom)
        if foundByLower[lc] then
            cachedBagPotion = foundByLower[lc]
            totalHealingPotionCount = totalHealingPotionCount + foundByLower[lc].count
            potSeen[lc] = true
        end
    end
    for i = 1, #HEALING_POTION_ORDER do
        local lk = string.lower(HEALING_POTION_ORDER[i])
        local hit = foundByLower[lk]
        if hit then
            if not cachedBagPotion then cachedBagPotion = hit end
            if not potSeen[lk] then
                totalHealingPotionCount = totalHealingPotionCount + hit.count
                potSeen[lk] = true
            end
        end
    end

    for i = 1, #HEALTHSTONE_ORDER do
        local hit = foundByLower[string.lower(HEALTHSTONE_ORDER[i])]
        if hit then
            cachedBagHealthstone = hit
            break
        end
    end

    for i = 1, #BANDAGE_ORDER do
        local hit = foundByLower[string.lower(BANDAGE_ORDER[i])]
        if hit then
            cachedBagBandage = hit
            break
        end
    end

    local nowTotal = totalHealingPotionCount + (cachedBagHealthstone and cachedBagHealthstone.count or 0)
    if prevTotal > 0 and nowTotal == 0 then
        hadHealingItemsBefore = true
    elseif nowTotal > 0 then
        hadHealingItemsBefore = false
    end

    return cachedBagPotion, cachedBagHealthstone, cachedBagBandage
end

function OneButton.GetCachedBagConsumables()
    return cachedBagPotion, cachedBagHealthstone, cachedBagBandage, totalHealingPotionCount
end

function OneButton.GetHealingItemsSummary()
    local potCount = totalHealingPotionCount or 0
    local hasPot = cachedBagPotion ~= nil and potCount > 0
    local hasStone = cachedBagHealthstone ~= nil and (cachedBagHealthstone.count or 0) > 0
    local hasBandage = cachedBagBandage ~= nil and (cachedBagBandage.count or 0) > 0
    local missingEmergency = (not hasPot) and (not hasStone)
    return {
        potion = cachedBagPotion,
        healthstone = cachedBagHealthstone,
        bandage = cachedBagBandage,
        totalPotions = potCount,
        hasEmergencyHeal = hasPot or hasStone,
        missingEmergency = missingEmergency,
        hasBandage = hasBandage,
    }
end

function OneButton.WarnIfMissingHealingItems(reason, force)
    if not (ns.db and ns.db.enabled and ns.db.combat and ns.db.combat.warnNoHealingItems) then
        return false
    end
    OneButton.RefreshBagPotions()
    local s = OneButton.GetHealingItemsSummary()
    if not s.missingEmergency then
        return false
    end
    local now = (type(GetTime) == "function" and GetTime()) or 0
    local minGap = (reason == "VENDOR" or reason == "DEPLETED") and 15 or 120
    if (not force) and (now - lastMissingPotWarnTime) < minGap then
        return false
    end
    lastMissingPotWarnTime = now

    local lv = ns.GetPlayerInfo().level
    local recPot = (lv >= 45 and "Major Healing Potion")
        or (lv >= 35 and "Superior Healing Potion")
        or (lv >= 21 and "Greater Healing Potion")
        or (lv >= 12 and "Healing Potion")
        or (lv >= 3 and "Lesser Healing Potion")
        or "Minor Healing Potion"

    if reason == "VENDOR" then
        ns.Print("|cffff5555No Healing Potions in bags!|r Buy a stack of |cff00ff96" .. recPot .. "|r (or ask an Alchemist / AH) so your |cff66ccffSAVE|r button can save your life!")
    elseif reason == "DEPLETED" then
        ns.Print("|cffffaa33You just used your LAST Healing Potion!|r Restock |cff00ff96" .. recPot .. "|r at the next town/vendor.")
    else
        local bandNote = s.hasBandage and (" (you only have " .. s.bandage.name .. " for out-of-combat)") or " (and no Bandages)"
        ns.Print("|cffffaa33Low-Supply Warning:|r You have |cffff55550 Healing Potions|r" .. bandNote .. "! Stock up on |cff00ff96" .. recPot .. "|r for emergencies.")
    end
    return true
end

--------------------------------------------------------------------------------
-- Smart Level-, Spellbook-, Combat-Style- & Gamepad-Adaptive Macro Generator
--------------------------------------------------------------------------------
local function HasSpell(name, minLevel)
    if ns.KnowsSpellByName(name) then
        return true
    end
    local level = ns.SafeNumber(UnitLevel("player"), 1)
    if minLevel and level >= minLevel then
        return true
    end
    return false
end

local function FitMacro255(requiredLines, optionalLines)
    local body = table.concat(requiredLines, "\n")
    for i = 1, #optionalLines do
        local candidate = body .. "\n" .. optionalLines[i]
        if #candidate <= 255 then
            body = candidate
        end
    end
    if #body > 255 then
        body = string.sub(body, 1, 255)
    end
    return body
end

function OneButton.IsBrainOffMode()
    return not (ns.db and ns.db.combat and ns.db.combat.combatStyle == "SPLIT")
end

function OneButton.GetActiveMacroOrder()
    local isPad = ns.IsGamepadActive()
    if OneButton.IsBrainOffMode() then
        if isPad then
            return { "ALL", "PROC", "TAUNT", "KICK", "SAVE", "HUMAN" }
        end
        return { "ALL", "PROC", "TAUNT", "SAVE" }
    else
        if isPad then
            return { "ST", "AOE", "TAUNT", "KICK", "SAVE", "HUMAN" }
        end
        return { "ST", "AOE", "TAUNT", "SAVE" }
    end
end

function OneButton.BuildMacroTexts()
    local c = ns.db.combat
    local p = ns.GetPlayerInfo()
    local lv = p.level
    local isPad = ns.IsGamepadActive()
    local pad = ns.GetPadLabels()

    local hasDefStance   = HasSpell("Defensive Stance", 10)
    local hasShieldBlock = HasSpell("Shield Block", 16)
    local hasRevenge     = HasSpell("Revenge", 14)
    local hasTClap       = HasSpell("Thunder Clap", 6)
    local hasSunder      = HasSpell("Sunder Armor", 10)
    local hasDemo        = HasSpell("Demoralizing Shout", 14)
    local hasBShout      = HasSpell("Battle Shout", 1)
    local hasBloodrage   = HasSpell("Bloodrage", 10)
    local hasCleave      = HasSpell("Cleave", 20)
    local hasTaunt       = HasSpell("Taunt", 10)
    local hasCharge      = HasSpell("Charge", 4)
    local hasChallShout  = HasSpell("Challenging Shout", 26)
    local hasShieldBash  = HasSpell("Shield Bash", 12)
    local hasShieldWall  = HasSpell("Shield Wall", 28)
    local hasVictoryRush = HasSpell("Victory Rush", 20)
    local hasRend        = HasSpell("Rend", 4)

    local hasShieldSlam  = ns.KnowsSpellByName("Shield Slam")
    local hasLastStand   = ns.KnowsSpellByName("Last Stand")
    local hasVanguard    = ns.KnowsSpellByName("Vanguard")
    local hasConcBlow    = ns.KnowsSpellByName("Concussion Blow")
    local hasReckless    = ns.KnowsSpellByName("Reckless Swings")
    local hasWillSurvive = p.isHuman or ns.KnowsSpellByName("Will to Survive")

    local startAtkLine = c.autoTargetNext and "/startattack [combat]" or "/startattack [harm,nodead]"

    ----------------------------------------------------------------------------
    -- 0A. TRUE 1-BUTTON "BRAIN-OFF" ALL-IN-ONE MACRO (TANK)
    --     Zero-Stall: Sunder Armor (15 Rage) FIRST so low-Rage boss fights never
    --     stall waiting on 20-Rage Thunder Clap, and Shield Block AFTER
    --     /castsequence so off-GCD Shield Block never starves your threat loop!
    ----------------------------------------------------------------------------
    local allIconSpell = (hasShieldSlam and "Shield Slam") or (hasSunder and "Sunder Armor") or (hasTClap and "Thunder Clap") or "Heroic Strike"
    local allReq = { "#showtooltip " .. allIconSpell, startAtkLine }
    local allOpt = {}

    local openerParts = {}
    if hasCharge and not c.skipChargeInMacro then
        if hasVanguard or not hasDefStance then
            table.insert(openerParts, "[nocombat,harm]Charge")
            if hasBShout then
                table.insert(openerParts, "[nocombat]Battle Shout")
            end
        else
            table.insert(openerParts, "[nocombat,harm,noform:1]Battle Stance")
            table.insert(openerParts, "[nocombat,harm]Charge")
            if hasBShout then
                table.insert(allOpt, "/use [nocombat,noharm]Battle Shout")
            end
        end
    elseif hasBShout then
        table.insert(openerParts, "[nocombat]Battle Shout")
    end

    if c.autoDefensiveStance and hasDefStance then
        table.insert(openerParts, "[combat,noform:2]Defensive Stance")
    end

    if #openerParts > 0 then
        table.insert(allReq, "/use " .. table.concat(openerParts, ";"))
    end

    -- Build core & bonus /castsequence (cheapest/highest-priority threat FIRST so Rage-starved bosses never stall!)
    local coreSeq = {}
    if hasSunder then table.insert(coreSeq, "Sunder Armor") end
    if hasShieldSlam then table.insert(coreSeq, "Shield Slam") end
    if c.includeRevengeInAll and hasRevenge then table.insert(coreSeq, "Revenge") end
    if (not hasShieldSlam) and hasDemo then table.insert(coreSeq, "Demoralizing Shout") end
    if hasTClap then table.insert(coreSeq, "Thunder Clap") end

    local bonusSeq = {}
    if hasShieldSlam and hasDemo then table.insert(bonusSeq, "Demoralizing Shout") end
    if c.includeRend and hasRend then table.insert(bonusSeq, "Rend") end

    local shieldBlockLine = (c.weaveShieldBlock and hasShieldBlock) and "/use [combat,form:2]Shield Block" or nil
    local reservedAfterSeq = shieldBlockLine and (#shieldBlockLine + 1) or 0

    if #coreSeq > 0 or #bonusSeq > 0 then
        local baseLen = #table.concat(allReq, "\n") + 1 + reservedAfterSeq
        local seqParts = {}
        for i = 1, #coreSeq do table.insert(seqParts, coreSeq[i]) end
        for i = 1, #bonusSeq do
            local candidateLine = "/castsequence [combat]reset=4 " .. table.concat(seqParts, ",") .. (#seqParts > 0 and "," or "") .. bonusSeq[i]
            if baseLen + #candidateLine <= 255 then
                table.insert(seqParts, bonusSeq[i])
            end
        end
        table.insert(allReq, "/castsequence [combat]reset=4 " .. table.concat(seqParts, ","))
        activeAllSeq = seqParts
        if seqIndex > #activeAllSeq then seqIndex = 1 end
    else
        table.insert(allReq, "/use [combat]Heroic Strike")
        activeAllSeq = { "Heroic Strike" }
        seqIndex = 1
    end

    -- Off-GCD Shield Block AFTER /castsequence so it fires on spare Rage / during GCD without starving Sunder/TClap!
    if shieldBlockLine then
        table.insert(allReq, shieldBlockLine)
    end

    -- Optional off-GCD & fallback extras appended only when full line fits <= 255 chars
    if c.queueCleaveInAll and hasCleave then
        table.insert(allOpt, "/use [combat]Cleave")
    elseif not hasSunder and (#coreSeq > 0 or #bonusSeq > 0) then
        table.insert(allOpt, "/use [combat]Heroic Strike")
    end
    if c.includeVictoryRush and hasVictoryRush then
        table.insert(allOpt, "/use [combat]Victory Rush")
    end
    if c.includeWillToSurvive and hasWillSurvive then
        table.insert(allOpt, "/use [combat]Will to Survive")
    end
    if c.includeBloodrageInCombat and hasBloodrage then
        table.insert(allOpt, "/use [combat]Bloodrage")
    end
    if hasReckless then
        table.insert(allOpt, "/use [combat]Reckless Swings")
    end

    local allMacro = FitMacro255(allReq, allOpt)

    ----------------------------------------------------------------------------
    -- 0B. BIG BONUS HIT / REVENGE + VICTORY RUSH (NUKE)
    --     Tap anytime Revenge or Victory Rush lights up!
    ----------------------------------------------------------------------------
    local procIconSpell = (hasRevenge and "Revenge") or (hasVictoryRush and "Victory Rush") or "Heroic Strike"
    local procReq = { "#showtooltip " .. procIconSpell, startAtkLine }
    local procOpt = {}
    if c.autoDefensiveStance and hasDefStance then
        table.insert(procReq, "/use [noform:2]Defensive Stance")
    end
    if hasRevenge then
        table.insert(procReq, hasDefStance and "/use [form:2]Revenge" or "/use Revenge")
        if c.includeVictoryRush and hasVictoryRush then
            table.insert(procOpt, "/use Victory Rush")
        end
    elseif hasVictoryRush then
        table.insert(procReq, "/use Victory Rush")
    else
        table.insert(procReq, "/use Heroic Strike")
    end
    if hasShieldBlock then
        table.insert(procReq, "/use [form:2]Shield Block")
    end
    local procMacro = FitMacro255(procReq, procOpt)

    ----------------------------------------------------------------------------
    -- 1. Single Target 1-Button Macro (1TGT — Split Mode)
    ----------------------------------------------------------------------------
    local stIconSpell = (hasShieldSlam and "Shield Slam") or (hasSunder and "Sunder Armor") or "Heroic Strike"
    local stReq = { "#showtooltip " .. stIconSpell, startAtkLine }
    local stOpt = {}

    if isPad then
        if hasCharge and not c.skipChargeInMacro and (hasVanguard or not hasDefStance) then
            table.insert(stReq, "/use [nocombat,harm]Charge")
        elseif hasCharge and not c.skipChargeInMacro and hasDefStance then
            table.insert(stReq, "/use [nocombat,harm,noform:1]Battle Stance;[nocombat,harm]Charge")
        end
        if c.autoDefensiveStance and hasDefStance then
            table.insert(stReq, "/use [combat,noform:2]Defensive Stance")
        end
        if c.includeBloodrageInCombat and hasBloodrage then
            table.insert(stOpt, "/use [combat]Bloodrage")
        end
    else
        local modParts = {}
        if c.includeBloodrageOnShift and hasBloodrage then
            table.insert(modParts, "[mod:shift]Bloodrage")
        end
        if hasBShout then table.insert(modParts, "[mod:ctrl]Battle Shout") end
        if hasDemo then table.insert(modParts, "[mod:alt]Demoralizing Shout") end
        if #modParts > 0 then
            table.insert(stOpt, "/use " .. table.concat(modParts, ";"))
        end
        if c.autoDefensiveStance and hasDefStance then
            table.insert(stReq, "/use [nomod,noform:2]Defensive Stance")
        end
        if c.includeBloodrageInCombat and hasBloodrage then
            table.insert(stOpt, "/use [nomod,combat]Bloodrage")
        end
    end

    local seq = {}
    if hasSunder then table.insert(seq, "Sunder Armor") end
    if hasShieldSlam then table.insert(seq, "Shield Slam") end
    if hasRevenge then table.insert(seq, "Revenge") end
    if hasTClap then table.insert(seq, "Thunder Clap") end
    if c.includeRend and hasRend then table.insert(seq, "Rend") end

    local seqCond = isPad and "" or "[nomod]"
    if #seq > 0 then
        table.insert(stReq, "/castsequence " .. seqCond .. "reset=4 " .. table.concat(seq, ","))
    else
        table.insert(stReq, "/use " .. seqCond .. "Heroic Strike")
    end
    if c.weaveShieldBlock and hasShieldBlock then
        table.insert(stReq, "/use " .. (isPad and "[combat,form:2]" or "[nomod,form:2]") .. "Shield Block")
    end
    if not isPad and c.includeVictoryRush and hasVictoryRush then
        table.insert(stOpt, "/use [btn:2]Victory Rush")
    end
    local stMacro = FitMacro255(stReq, stOpt)

    ----------------------------------------------------------------------------
    -- 2. AoE Pack 1-Button Macro (AOE — Split Mode)
    ----------------------------------------------------------------------------
    local aoeIconSpell = (hasTClap and "Thunder Clap") or (hasCleave and "Cleave") or "Heroic Strike"
    local aoeReq = { "#showtooltip " .. aoeIconSpell }
    local aoeOpt = {}
    if c.cycleAoETargets then
        table.insert(aoeReq, "/targetenemy [combat]")
    end
    table.insert(aoeReq, startAtkLine)

    if not isPad then
        local aoeMod = {}
        if c.includeBloodrageOnShift and hasBloodrage then
            table.insert(aoeMod, "[mod:shift]Bloodrage")
        end
        if hasBShout then table.insert(aoeMod, "[mod:ctrl]Battle Shout") end
        if #aoeMod > 0 then
            table.insert(aoeOpt, "/use " .. table.concat(aoeMod, ";"))
        end
    end

    if c.autoDefensiveStance and hasDefStance then
        table.insert(aoeReq, "/use " .. (isPad and "[noform:2]" or "[nomod,noform:2]") .. "Defensive Stance")
    end

    local aoeSeq = {}
    if hasDemo then table.insert(aoeSeq, "Demoralizing Shout") end
    if hasTClap then table.insert(aoeSeq, "Thunder Clap") end
    if hasRevenge then table.insert(aoeSeq, "Revenge") end
    if hasShieldSlam then table.insert(aoeSeq, "Shield Slam") end
    if hasSunder then table.insert(aoeSeq, "Sunder Armor") end

    if #aoeSeq > 0 then
        table.insert(aoeReq, "/castsequence " .. seqCond .. "reset=4 " .. table.concat(aoeSeq, ","))
    end
    if c.weaveShieldBlock and hasShieldBlock then
        table.insert(aoeReq, "/use " .. (isPad and "[combat,form:2]" or "[nomod,form:2]") .. "Shield Block")
    end
    if hasCleave then
        table.insert(aoeReq, "/use " .. seqCond .. "Cleave")
    elseif not hasSunder then
        table.insert(aoeReq, "/use " .. seqCond .. "Heroic Strike")
    end
    local aoeMacro = FitMacro255(aoeReq, aoeOpt)

    ----------------------------------------------------------------------------
    -- 3. Pull / Taunt Macro (TAUNT)
    ----------------------------------------------------------------------------
    local tauntIconSpell = (hasTaunt and "Taunt") or (hasCharge and "Charge") or "Battle Shout"
    local tauntReq = { "#showtooltip " .. tauntIconSpell, "/startattack [harm,nodead]" }
    local tauntOpt = {}
    if isPad then
        if hasCharge and hasTaunt then
            table.insert(tauntReq, "/use [nocombat]Charge;[form:2]Taunt;Defensive Stance")
        elseif hasTaunt then
            table.insert(tauntReq, "/use [noform:2]Defensive Stance")
            table.insert(tauntReq, "/use Taunt")
        elseif hasCharge then
            table.insert(tauntReq, "/use Charge")
        end
    else
        if hasCharge then table.insert(tauntOpt, "/use [mod:shift]Charge") end
        if hasChallShout then table.insert(tauntOpt, "/use [mod:ctrl]Challenging Shout") end
        if hasShieldBash then table.insert(tauntOpt, "/use [mod:alt]Shield Bash") end
        if hasTaunt then
            table.insert(tauntReq, "/use [nomod,@mouseover,harm,nodead][nomod]Taunt")
        elseif hasCharge then
            table.insert(tauntReq, "/use [nomod]Charge")
        end
    end
    local tauntMacro = FitMacro255(tauntReq, tauntOpt)

    ----------------------------------------------------------------------------
    -- 4. Gamepad Interrupt + Battle Shout (KICK)
    ----------------------------------------------------------------------------
    local kickIconSpell = (hasShieldBash and "Shield Bash") or (hasBShout and "Battle Shout") or "Heroic Strike"
    local kickReq = { "#showtooltip " .. kickIconSpell }
    local kickOpt = {}
    if hasShieldBash and hasBShout then
        table.insert(kickReq, "/use [combat,harm,nodead]Shield Bash;Battle Shout")
    elseif hasShieldBash then
        table.insert(kickReq, "/use Shield Bash")
    elseif hasBShout then
        table.insert(kickReq, "/use Battle Shout")
    end
    if hasConcBlow then
        table.insert(kickOpt, "/use [combat,harm,nodead]Concussion Blow")
    end
    if hasBloodrage then
        table.insert(kickOpt, "/use [nocombat]Bloodrage")
    end
    local kickMacro = FitMacro255(kickReq, kickOpt)

    ----------------------------------------------------------------------------
    -- 5. Panic Survival Stack (SAVE — Auto-Uses Real Bag Potion / Healthstone!)
    ----------------------------------------------------------------------------
    local bagPot, bagStone, bagBandage = OneButton.RefreshBagPotions()
    local effectivePotion = (bagPot and bagPot.name) or (c.potionName and c.potionName ~= "" and c.potionName) or nil
    local effectiveStone = (bagStone and bagStone.name) or nil
    local effectiveBandage = (bagBandage and bagBandage.name) or nil
    activeSavePotionName = effectivePotion
    activeSaveHealthstoneName = effectiveStone

    local saveIconSpell = (hasShieldWall and "Shield Wall") or (hasLastStand and "Last Stand") or (hasShieldBlock and "Shield Block") or (hasDefStance and "Defensive Stance") or "Battle Shout"
    local saveReq = { "#showtooltip " .. saveIconSpell }
    local saveOpt = {}
    if not isPad then
        local saveMod = {}
        if c.includeWillToSurvive and hasWillSurvive then
            table.insert(saveMod, "[mod:shift]Will to Survive")
        end
        if c.includeVictoryRush and hasVictoryRush then
            table.insert(saveMod, "[mod:ctrl]Victory Rush")
        end
        if hasBloodrage then table.insert(saveMod, "[mod:alt]Bloodrage") end
        if #saveMod > 0 then
            table.insert(saveOpt, "/use " .. table.concat(saveMod, ";"))
        end
    end
    local saveCond = isPad and "" or "[nomod]"
    if hasDefStance then
        table.insert(saveReq, "/use " .. (isPad and "[noform:2]" or "[nomod,noform:2]") .. "Defensive Stance")
    end
    if hasLastStand then table.insert(saveReq, "/use " .. saveCond .. "Last Stand") end
    if hasShieldWall then
        local swCond = isPad and "[form:2]" or "[nomod,form:2]"
        table.insert(saveReq, "/use " .. (hasDefStance and swCond or saveCond) .. "Shield Wall")
    end
    if hasShieldBlock then
        local sbCond = isPad and "[form:2]" or "[nomod,form:2]"
        table.insert(saveReq, "/use " .. (hasDefStance and sbCond or saveCond) .. "Shield Block")
    end
    if effectiveStone then
        table.insert(saveOpt, "/use " .. saveCond .. effectiveStone)
    end
    if effectivePotion then
        table.insert(saveOpt, "/use " .. saveCond .. effectivePotion)
    end
    local saveMacro = FitMacro255(saveReq, saveOpt)

    ----------------------------------------------------------------------------
    -- 6. Real Self-Healing Button (HEAL)
    --    In Combat: Healthstone + Healing Potion (from bags!) + Stun Break
    --    Out of Combat: Bandage yourself (@player) — or Potion if no bandages!
    ----------------------------------------------------------------------------
    local realCombatHeal = (bagStone and bagStone.name) or (bagPot and bagPot.name) or nil
    local healShowLine
    local healMacroIcon = "INV_MISC_QUESTIONMARK"
    if effectiveBandage and realCombatHeal then
        healShowLine = "#showtooltip [nocombat]" .. effectiveBandage .. ";" .. realCombatHeal
    elseif realCombatHeal then
        healShowLine = "#showtooltip " .. realCombatHeal
    elseif effectiveBandage then
        healShowLine = "#showtooltip " .. effectiveBandage
    elseif c.includeVictoryRush and hasVictoryRush then
        healShowLine = "#showtooltip Victory Rush"
    elseif c.includeWillToSurvive and hasWillSurvive then
        healShowLine = "#showtooltip Will to Survive"
    else
        healShowLine = "#showtooltip"
        healMacroIcon = "INV_Potion_54"
    end

    local humanReq = { healShowLine }
    local humanOpt = {}
    if effectiveBandage then
        table.insert(humanReq, "/use [nocombat,@player]" .. effectiveBandage)
    end
    if effectiveStone then
        table.insert(humanReq, effectiveBandage and ("/use [combat]" .. effectiveStone) or ("/use " .. effectiveStone))
    end
    if bagPot and bagPot.name then
        table.insert(humanReq, effectiveBandage and ("/use [combat]" .. bagPot.name) or ("/use " .. bagPot.name))
    elseif effectivePotion and (not effectiveBandage) then
        table.insert(humanOpt, "/use " .. effectivePotion)
    end
    if (not realCombatHeal) and c.includeVictoryRush and hasVictoryRush then
        table.insert(humanReq, "/use Victory Rush")
    end
    if c.includeWillToSurvive and hasWillSurvive then
        table.insert(humanOpt, "/use [combat]Will to Survive")
    end
    if #humanReq == 1 and #humanOpt == 0 then
        table.insert(humanReq, "/use Battle Shout")
    end
    local humanMacro = FitMacro255(humanReq, humanOpt)

    return {
        ALL = {
            name = "TANK",
            legacyNames = { "HTEM_ALL" },
            label = "1-BTN TANK",
            padSlot = pad.RT .. "+" .. pad.X,
            icon = hasShieldSlam and "Interface\\Icons\\INV_Shield_05" or "Interface\\Icons\\Spell_Nature_ThunderClap",
            macroIcon = "INV_MISC_QUESTIONMARK",
            macro = allMacro,
            tooltipTitle = "Main 1-Button Tank Attack",
            tooltipLines = {
                "Recommended Slot: |cff00ff96" .. pad.RT .. "+" .. pad.X .. "|r (Tap ~1x/sec in combat!)",
                "|cff00ff96Out of Combat:|r Charge / Battle Shout",
                "|cff00ff96In Combat:|r Def Stance + Threat Loop + Shield Block + Cleave + free Victory Rush!",
            },
        },
        PROC = {
            name = "NUKE",
            legacyNames = { "REV", "HTEM_PROC" },
            label = "BIG HIT!",
            padSlot = pad.RT .. "+" .. pad.Y,
            icon = "Interface\\Icons\\Ability_Warrior_Revenge",
            macroIcon = "INV_MISC_QUESTIONMARK",
            macro = procMacro,
            tooltipTitle = "Revenge Burst & Victory Rush Hit",
            tooltipLines = {
                "Recommended Slot: |cff00ff96" .. pad.RT .. "+" .. pad.Y .. "|r",
                "Tap whenever Revenge or Victory Rush lights up for a huge cheap hit + Shield Block!",
            },
        },
        ST = {
            name = "1TGT",
            legacyNames = { "HTEM_ST" },
            label = "1-BTN ST",
            padSlot = pad.RT .. "+" .. pad.X,
            icon = hasShieldSlam and "Interface\\Icons\\INV_Shield_05" or "Interface\\Icons\\Ability_Warrior_Sunder",
            macroIcon = "INV_MISC_QUESTIONMARK",
            macro = stMacro,
            tooltipTitle = "Single Target Tank",
            tooltipLines = {
                "Recommended Slot: |cff00ff96" .. pad.RT .. "+" .. pad.X .. "|r",
                "Focused single-target threat rotation (Shield Slam / Revenge / Sunder / T-Clap).",
            },
        },
        AOE = {
            name = "AOE",
            legacyNames = { "HTEM_AOE" },
            label = "1-BTN AOE",
            padSlot = pad.RT .. "+" .. pad.Y,
            icon = "Interface\\Icons\\Spell_Nature_ThunderClap",
            macroIcon = "INV_MISC_QUESTIONMARK",
            macro = aoeMacro,
            tooltipTitle = "AoE Pack Tank",
            tooltipLines = {
                "Recommended Slot: |cff00ff96" .. pad.RT .. "+" .. pad.Y .. "|r",
                "Multi-mob dungeon glue (Thunder Clap / Demo Shout / Revenge / Cleave).",
            },
        },
        TAUNT = {
            name = "PULL",
            legacyNames = { "TAUNT", "HTEM_TAUNT" },
            label = "PULL/TAUNT",
            padSlot = pad.LT .. "+" .. pad.X,
            icon = "Interface\\Icons\\Spell_Nature_Reincarnation",
            macroIcon = "INV_MISC_QUESTIONMARK",
            macro = tauntMacro,
            tooltipTitle = isPad and "Charge to Pull / Taunt Aggro" or "Pull, Mouseover Taunt & Interrupt",
            tooltipLines = isPad and {
                "Recommended Slot: |cff00ff96" .. pad.LT .. "+" .. pad.X .. "|r",
                "Out of combat: Charge to pull. In combat: Taunt loose mobs back to you!",
            } or {
                "|cff00ff96Normal:|r Taunt  |  |cffffcc00Shift:|r Charge  |  |cffffcc00Ctrl:|r AoE Taunt  |  |cffffcc00Alt:|r Shield Bash",
            },
        },
        KICK = {
            name = "KICK",
            legacyNames = { "HTEM_KICK" },
            label = "KICK/SHOUT",
            padSlot = pad.LT .. "+" .. pad.Y,
            icon = "Interface\\Icons\\Ability_Warrior_ShieldBash",
            macroIcon = "INV_MISC_QUESTIONMARK",
            macro = kickMacro,
            tooltipTitle = "Interrupt Casts & Battle Shout",
            tooltipLines = {
                "Recommended Slot: |cff00ff96" .. pad.LT .. "+" .. pad.Y .. "|r",
                "In combat: Shield Bash (stop enemy casts). Out of combat: Battle Shout + Bloodrage.",
            },
        },
        SAVE = {
            name = "SAVE",
            legacyNames = { "HTEM_SAVE" },
            label = "PANIC SAVE",
            padSlot = pad.LT .. "+" .. pad.B,
            icon = "Interface\\Icons\\Ability_Warrior_ShieldWall",
            macroIcon = "INV_MISC_QUESTIONMARK",
            macro = saveMacro,
            tooltipTitle = "Emergency Survival Cooldowns",
            tooltipLines = {
                "Recommended Slot: |cff00ff96" .. pad.LT .. "+" .. pad.B .. "|r",
                "Emergency panic button: Def Stance + Last Stand + Shield Wall + Shield Block + Potion!",
            },
        },
        HUMAN = {
            name = "HEAL",
            legacyNames = { "HTEM_HUMAN" },
            label = "HEAL SELF",
            padSlot = pad.RT .. "+" .. pad.A,
            icon = "Interface\\Icons\\INV_Potion_54",
            macroIcon = healMacroIcon,
            macro = humanMacro,
            tooltipTitle = "Self-Heal (Potion / Healthstone / Bandage)",
            tooltipLines = {
                "Recommended Slot: |cff00ff96" .. pad.RT .. "+" .. pad.A .. "|r",
                "|cff00ff96In Combat:|r Drinks your Healthstone / Healing Potion from bags!",
                "|cff00ff96Out of Combat:|r Bandages yourself (or drinks potion if no bandages)!",
            },
        },
    }
end

--------------------------------------------------------------------------------
-- Sync Macros & Optional 1-Click Grab (With Automatic In-Place Rename Migration!)
--------------------------------------------------------------------------------
local function FindExistingMacroIndex(def)
    if type(GetMacroIndexByName) ~= "function" then return 0, false end
    local idx = GetMacroIndexByName(def.name)
    if idx and idx > 0 then
        return idx, false
    end
    if type(def.legacyNames) == "table" then
        for i = 1, #def.legacyNames do
            local oldIdx = GetMacroIndexByName(def.legacyNames[i])
            if oldIdx and oldIdx > 0 then
                return oldIdx, true
            end
        end
    end
    return 0, false
end

function OneButton.MigrateLegacyMacros()
    if InCombatLockdown and InCombatLockdown() then return 0 end
    if type(GetMacroIndexByName) ~= "function" or type(EditMacro) ~= "function" then return 0 end
    local defs = OneButton.BuildMacroTexts()
    local migrated = 0
    for _, def in pairs(defs) do
        local newIdx = GetMacroIndexByName(def.name)
        if (not newIdx or newIdx == 0) and type(def.legacyNames) == "table" then
            for i = 1, #def.legacyNames do
                local oldIdx = GetMacroIndexByName(def.legacyNames[i])
                if oldIdx and oldIdx > 0 then
                    EditMacro(oldIdx, def.name, def.macroIcon or "INV_MISC_QUESTIONMARK", string.sub(def.macro, 1, 255))
                    migrated = migrated + 1
                    break
                end
            end
        elseif newIdx and newIdx > 0 and def.name == "HEAL" then
            -- Auto-upgrade existing HEAL macro in-place to use real bag potions/bandages!
            EditMacro(newIdx, def.name, def.macroIcon or "INV_MISC_QUESTIONMARK", string.sub(def.macro, 1, 255))
        end
    end
    if migrated > 0 then
        ns.Print(string.format("|cff00ff96Upgraded %d macro(s)|r in-place to clean 4-letter names (TANK, NUKE, PULL, KICK, SAVE, HEAL) — no re-dragging needed!", migrated))
    end
    return migrated
end

function OneButton.SyncBlizzardMacros(silent)
    if InCombatLockdown and InCombatLockdown() then
        pendingRebuild = true
        if not silent then
            ns.Print("|cffff5555Cannot sync macros during combat.|r Queued for when combat ends.")
        end
        return false
    end
    if type(CreateMacro) ~= "function" or type(GetMacroIndexByName) ~= "function" then
        if not silent then
            ns.Print("|cffff5555Blizzard Macro API unavailable right now.|r")
        end
        return false
    end

    local defs = OneButton.BuildMacroTexts()
    local order = OneButton.GetActiveMacroOrder()
    local created, updated = 0, 0
    local names = {}

    for i = 1, #order do
        local def = defs[order[i]]
        table.insert(names, def.name)
        local body = string.sub(def.macro, 1, 255)
        local mIcon = def.macroIcon or "INV_MISC_QUESTIONMARK"
        local idx = FindExistingMacroIndex(def)
        if idx and idx > 0 then
            EditMacro(idx, def.name, mIcon, body)
            updated = updated + 1
        else
            local numGlobal, numChar = GetNumMacros()
            if (numChar or 0) < 18 then
                CreateMacro(def.name, mIcon, body, true)
                created = created + 1
            elseif (numGlobal or 0) < 120 then
                CreateMacro(def.name, mIcon, body, false)
                created = created + 1
            else
                ns.Print("|cffffcc00Macro slots full:|r Delete an unused macro to create " .. def.name .. ".")
            end
        end
    end

    if not silent then
        local tag = OneButton.IsBrainOffMode() and "|cff00ff96[Brain-Off 1-Button Suite]|r" or "|cff66ccff[Split ST/AoE Suite]|r"
        ns.Print(string.format("Synced %s to /macro (%d created, %d updated): %s", tag, created, updated, table.concat(names, ", ")))
    end
    return true
end

function OneButton.GrabMacro(key)
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Leave combat before picking up macros.|r")
        return false
    end
    local defs = OneButton.BuildMacroTexts()
    local def = defs[key]
    if not def then return false end

    local mIcon = def.macroIcon or "INV_MISC_QUESTIONMARK"
    local idx = FindExistingMacroIndex(def)
    if idx == 0 then
        OneButton.SyncBlizzardMacros(true)
        idx = FindExistingMacroIndex(def)
        if idx == 0 and type(CreateMacro) == "function" then
            CreateMacro(def.name, mIcon, string.sub(def.macro, 1, 255), true)
        end
    elseif type(EditMacro) == "function" then
        EditMacro(idx, def.name, mIcon, string.sub(def.macro, 1, 255))
    end

    if type(PickupMacro) == "function" then
        PickupMacro(def.name)
        ns.Print("Macro |cff00ff96" .. def.name .. "|r attached to cursor — drop onto slot |cff66ccff" .. (def.padSlot or "1") .. "|r!")
        return true
    end
    return true
end

--------------------------------------------------------------------------------
-- Live Action-Bar & Gamepad Binding Auto-Detector (WoW: Forever 16001 Safe)
-- Scans placed macros across ALL action bars (incl. Warrior Stance bars &
-- native Gamepad UI slots) and maps them to your real controller/key binds!
--------------------------------------------------------------------------------
local detectedMacroBinds = {} -- [macroKey] = { rawKey, slot, command, isPad, source }
local unmappedMacroSlots = {} -- [macroKey] = slot (macro placed on bar, but no binding found yet)

local MACRO_NAME_TO_KEY = {
    ["TANK"]       = "ALL",   ["HTEM_ALL"]   = "ALL",
    ["NUKE"]       = "PROC",  ["REV"]        = "PROC",  ["HTEM_PROC"]  = "PROC",
    ["1TGT"]       = "ST",    ["HTEM_ST"]    = "ST",
    ["AOE"]        = "AOE",   ["HTEM_AOE"]   = "AOE",
    ["PULL"]       = "TAUNT", ["TAUNT"]      = "TAUNT", ["HTEM_TAUNT"] = "TAUNT",
    ["KICK"]       = "KICK",  ["HTEM_KICK"]  = "KICK",
    ["SAVE"]       = "SAVE",  ["HTEM_SAVE"]  = "SAVE",
    ["HEAL"]       = "HUMAN", ["HTEM_HUMAN"] = "HUMAN",
}

local STANDARD_BAR_RANGES = {
    { start = 1,   stop = 12,  cmdPrefix = "ACTIONBUTTON",          framePrefix = "ActionButton" },
    { start = 61,  stop = 72,  cmdPrefix = "MULTIACTIONBAR1BUTTON", framePrefix = "MultiBarBottomLeftButton" },
    { start = 49,  stop = 60,  cmdPrefix = "MULTIACTIONBAR2BUTTON", framePrefix = "MultiBarBottomRightButton" },
    { start = 25,  stop = 36,  cmdPrefix = "MULTIACTIONBAR3BUTTON", framePrefix = "MultiBarRightButton" },
    { start = 37,  stop = 48,  cmdPrefix = "MULTIACTIONBAR4BUTTON", framePrefix = "MultiBarLeftButton" },
    { start = 145, stop = 156, cmdPrefix = "MULTIACTIONBAR5BUTTON", framePrefix = "MultiBar5Button" },
    { start = 157, stop = 168, cmdPrefix = "MULTIACTIONBAR6BUTTON", framePrefix = "MultiBar6Button" },
    { start = 169, stop = 180, cmdPrefix = "MULTIACTIONBAR7BUTTON", framePrefix = "MultiBar7Button" },
}

local function PickBestKeyFromList(keys, preferPad)
    local bestPad, bestAny = nil, nil
    for i = 1, #keys do
        local k = keys[i]
        if type(k) == "string" and k ~= "" and not ns.IsSecret(k) then
            if not bestAny then bestAny = k end
            if ns.IsGamepadBindingString(k) and not bestPad then
                bestPad = k
            end
        end
    end
    if preferPad then
        return bestPad or bestAny, (bestPad ~= nil)
    end
    return bestAny, (bestAny ~= nil and ns.IsGamepadBindingString(bestAny))
end

local function QueryCommandBindingSafe(command, preferPad)
    if not command or command == "" or type(GetBindingKey) ~= "function" then
        return nil, false
    end
    local ok, k1, k2, k3, k4 = pcall(GetBindingKey, command)
    if not ok then return nil, false end
    return PickBestKeyFromList({ k1, k2, k3, k4 }, preferPad)
end

local function GetSlotCommandAndPriority(slot)
    local curForm = (type(GetShapeshiftForm) == "function") and ns.SafeNumber(GetShapeshiftForm(), 0) or 0
    local curPage = (type(GetActionBarPage) == "function") and ns.SafeNumber(GetActionBarPage(), 1) or 1
    local bonusOff = (type(GetBonusBarOffset) == "function") and ns.SafeNumber(GetBonusBarOffset(), 0) or 0

    -- Active Warrior Stance / Bonus Action Bar (73-84 Battle, 85-96 Defensive, 97-108 Berserker, 109-120)
    if slot >= 73 and slot <= 120 then
        local barIdx = math.floor((slot - 73) / 12) + 1 -- 1=Battle, 2=Def, 3=Zerk
        local btnIdx = ((slot - 73) % 12) + 1
        local cmd = "ACTIONBUTTON" .. btnIdx
        -- Prefer current active stance bar, then Defensive Stance (bar 2) since Prot tanks in Def Stance!
        local prio = 2
        if (bonusOff > 0 and barIdx == bonusOff) or (curForm > 0 and barIdx == curForm) then
            prio = 5
        elseif barIdx == 2 then
            prio = 4
        end
        return cmd, prio, "ActionButton" .. btnIdx
    end

    -- Standard & Multi-Action Bars
    for i = 1, #STANDARD_BAR_RANGES do
        local r = STANDARD_BAR_RANGES[i]
        if slot >= r.start and slot <= r.stop then
            local btnIdx = (slot - r.start) + 1
            local prio = (r.start == 1 and curPage == 1 and bonusOff == 0) and 5 or 3
            return r.cmdPrefix .. btnIdx, prio, r.framePrefix .. btnIdx
        end
    end

    -- Paged Main Action Bars (Pages 2-6: slots 13..24, etc.)
    if slot >= 13 and slot <= 24 then
        local btnIdx = slot - 12
        local prio = (curPage == 2) and 5 or 1
        return "ACTIONBUTTON" .. btnIdx, prio, "ActionButton" .. btnIdx
    end

    return nil, 1, nil
end

local function ReadFrameActionSlotSafe(frame)
    if type(frame) ~= "table" then return nil end
    local act = frame.action
    if type(act) == "number" and not ns.IsSecret(act) and act > 0 then
        return act
    end
    if type(frame.GetAttribute) == "function" then
        local okA, a = pcall(frame.GetAttribute, frame, "action")
        if okA and type(a) == "number" and not ns.IsSecret(a) and a > 0 then
            return a
        end
    end
    if type(frame.CalculateAction) == "function" then
        local okC, a = pcall(frame.CalculateAction, frame)
        if okC and type(a) == "number" and not ns.IsSecret(a) and a > 0 then
            return a
        end
    end
    return nil
end

local function BuildCustomSlotBindingMap(preferPad)
    local slotMap = {} -- [slot] = { rawKey, command, isPad, prio }
    local function Record(slot, rawKey, command, isPad, prio)
        if not slot or not rawKey or rawKey == "" then return end
        local prev = slotMap[slot]
        if (not prev) or (isPad and not prev.isPad) or (isPad == prev.isPad and prio > prev.prio) then
            slotMap[slot] = { rawKey = rawKey, command = command, isPad = isPad, prio = prio }
        end
    end

    -- Layer B: Scan GetNumBindings() for CLICK <Frame> bindings or Gamepad-specific action commands
    if type(GetNumBindings) == "function" and type(GetBinding) == "function" then
        local okN, num = pcall(GetNumBindings)
        num = (okN and type(num) == "number" and not ns.IsSecret(num)) and num or 0
        for i = 1, num do
            local okB, cmd, a2, a3, a4, a5 = pcall(GetBinding, i)
            if okB and type(cmd) == "string" and not ns.IsSecret(cmd) then
                -- Modern GetBinding returns (command, header, key1, key2); Classic returns (command, key1, key2)
                local keys = {}
                local vals = { a2, a3, a4, a5 }
                for j = 1, #vals do
                    local v = vals[j]
                    if type(v) == "string" and v ~= "" and not ns.IsSecret(v) and not string.find(v, "BINDING_HEADER_", 1, true) then
                        table.insert(keys, v)
                    end
                end
                if #keys > 0 then
                    local rawKey, isPad = PickBestKeyFromList(keys, preferPad)
                    if rawKey then
                        -- CLICK FrameName:LeftButton (used by native Gamepad bars, ConsolePort, PadForge, Bartender, ElvUI!)
                        local frameName = string.match(cmd, "^CLICK%s+([^:]+)")
                        if frameName and _G[frameName] then
                            local slot = ReadFrameActionSlotSafe(_G[frameName])
                            if slot then
                                Record(slot, rawKey, cmd, isPad, 6)
                            end
                        end
                    end
                end
            end
        end
    end

    -- Layer C: Read-only check of Blizzard's standard & native Gamepad ActionButton frames
    local function InspectButtonFrame(frame)
        local slot = ReadFrameActionSlotSafe(frame)
        if not slot then return end
        local cmd = (type(frame.commandName) == "string" and not ns.IsSecret(frame.commandName)) and frame.commandName
            or (type(frame.bindingAction) == "string" and not ns.IsSecret(frame.bindingAction)) and frame.bindingAction
            or nil
        if cmd then
            local rawKey, isPad = QueryCommandBindingSafe(cmd, preferPad)
            if rawKey then
                Record(slot, rawKey, cmd, isPad, 6)
                return
            end
        end
        -- Fallback to visible HotKey text if it holds a plain binding label (never touches secrets)
        if not slotMap[slot] and frame.HotKey and type(frame.HotKey.GetText) == "function" then
            local okT, txt = pcall(frame.HotKey.GetText, frame.HotKey)
            if okT and type(txt) == "string" and not ns.IsSecret(txt) and txt ~= "" and txt ~= RANGE_INDICATOR and txt ~= "•" then
                if not string.find(txt, "|A:", 1, true) and not string.find(txt, "|T", 1, true) then
                    Record(slot, txt, "HotKey", ns.IsGamepadBindingString(txt), 1)
                end
            end
        end
    end

    for i = 1, #STANDARD_BAR_RANGES do
        local pfx = STANDARD_BAR_RANGES[i].framePrefix
        for b = 1, 12 do
            local fr = _G[pfx .. b]
            if fr then InspectButtonFrame(fr) end
        end
    end

    -- Also check any native WoW: Forever Gamepad Action Bar button frames (read-only)
    if type(_G) == "table" then
        for gName, gVal in pairs(_G) do
            if type(gName) == "string" and type(gVal) == "table"
               and (string.find(gName, "GamePad", 1, true) or string.find(gName, "Gamepad", 1, true) or string.find(gName, "CrossHotbar", 1, true))
               and string.find(gName, "Button", 1, true) then
                InspectButtonFrame(gVal)
            end
        end
    end

    return slotMap
end

local function GetMacroNameInSlotSafe(slot)
    if type(GetActionInfo) ~= "function" then return nil end
    local ok, actionType, id = pcall(GetActionInfo, slot)
    if not ok or ns.IsSecret(actionType) or actionType ~= "macro" then
        return nil
    end
    local name = nil
    if type(GetActionText) == "function" then
        local okT, txt = pcall(GetActionText, slot)
        if okT and type(txt) == "string" and not ns.IsSecret(txt) and txt ~= "" then
            name = txt
        end
    end
    if (not name or name == "") and id and not ns.IsSecret(id) and type(GetMacroInfo) == "function" then
        local okM, mName = pcall(GetMacroInfo, id)
        if okM and type(mName) == "string" and not ns.IsSecret(mName) and mName ~= "" then
            name = mName
        end
    end
    return name
end

function OneButton.RefreshMacroBindings()
    local newMap = {}
    local newUnmapped = {}
    if type(GetActionInfo) ~= "function" then
        detectedMacroBinds = newMap
        unmappedMacroSlots = newUnmapped
        return newMap
    end

    local preferPad = ns.IsGamepadActive()
    local customSlotMap = BuildCustomSlotBindingMap(preferPad)

    for slot = 1, 216 do
        local mName = GetMacroNameInSlotSafe(slot)
        if mName then
            local key = MACRO_NAME_TO_KEY[string.upper(mName)]
            if key then
                local rawKey, isPad, cmd, prio, source = nil, false, nil, 0, nil

                -- Check custom CLICK / frame-resolved bindings first (highest accuracy for Gamepad UI & bar addons)
                local custom = customSlotMap[slot]
                if custom and custom.rawKey then
                    rawKey = custom.rawKey
                    isPad = custom.isPad
                    cmd = custom.command
                    prio = custom.prio
                    source = "frame"
                end

                -- Check standard Blizzard Action Bar / Stance Bar binding command
                local stdCmd, stdPrio = GetSlotCommandAndPriority(slot)
                if stdCmd then
                    local stdKey, stdIsPad = QueryCommandBindingSafe(stdCmd, preferPad)
                    if stdKey then
                        if (not rawKey) or (preferPad and stdIsPad and not isPad) or (stdIsPad == isPad and stdPrio > prio) then
                            rawKey = stdKey
                            isPad = stdIsPad
                            cmd = stdCmd
                            prio = stdPrio
                            source = "bar"
                        end
                    end
                end

                if rawKey then
                    local prev = newMap[key]
                    local better = (not prev)
                        or (preferPad and isPad and not prev.isPad)
                        or ((not preferPad or isPad == prev.isPad) and prio > prev.prio)
                    if better then
                        newMap[key] = {
                            rawKey = rawKey,
                            slot = slot,
                            command = cmd,
                            isPad = isPad,
                            prio = prio,
                            source = source,
                            macroName = mName,
                        }
                    end
                elseif not newUnmapped[key] then
                    newUnmapped[key] = slot
                end
            end
        end
    end

    detectedMacroBinds = newMap
    unmappedMacroSlots = newUnmapped
    return newMap
end

-- Returns (displayString, isAutoDetected, bindInfo) for a macro key ("ALL", "PROC", "TAUNT", "KICK", "SAVE", "HUMAN", "ST", "AOE")
function OneButton.GetDisplayBindForMacro(macroKey, fallbackText, iconSize, styleOverride, plainText)
    local info = detectedMacroBinds[macroKey]
    if info and info.rawKey then
        local formatted = ns.FormatBindingString(info.rawKey, iconSize or 14, styleOverride, plainText)
        if formatted and formatted ~= "" then
            return formatted, true, info
        end
    end
    return fallbackText, false, nil
end

function OneButton.GetDetectedMacroBindings()
    return detectedMacroBinds
end

function OneButton.PrintDetectedBindings()
    OneButton.RefreshMacroBindings()
    local order = {
        { key = "ALL",   name = "TANK" },
        { key = "PROC",  name = "NUKE" },
        { key = "TAUNT", name = "PULL" },
        { key = "KICK",  name = "KICK" },
        { key = "SAVE",  name = "SAVE" },
        { key = "HUMAN", name = "HEAL" },
        { key = "ST",    name = "1TGT" },
        { key = "AOE",   name = "AOE"  },
    }
    local emu = ns.GetGamepadEmulatedMods()
    local emuParts = {}
    if emu.SHIFT then table.insert(emuParts, "Shift=" .. emu.SHIFT) end
    if emu.CTRL  then table.insert(emuParts, "Ctrl=" .. emu.CTRL) end
    if emu.ALT   then table.insert(emuParts, "Alt=" .. emu.ALT) end
    local emuStr = (#emuParts > 0) and (" (" .. table.concat(emuParts, ", ") .. ")") or ""

    ns.Print("|cff00ff96Auto-Detected Macro Bindings|r" .. emuStr .. ":")
    local foundAny = false
    for i = 1, #order do
        local o = order[i]
        local info = detectedMacroBinds[o.key]
        if info then
            foundAny = true
            local disp = ns.FormatBindingString(info.rawKey, 14) or info.rawKey
            ns.Print(string.format("  |cffffd100%s|r -> |cff66ccff%s|r  |cff888888(Slot %d • %s • Raw: %s)|r",
                o.name, disp, info.slot, tostring(info.command or "?"), tostring(info.rawKey)))
        elseif unmappedMacroSlots[o.key] then
            foundAny = true
            ns.Print(string.format("  |cffffd100%s|r -> |cffffaa33Found in Slot %d (no keybind mapped yet)|r",
                o.name, unmappedMacroSlots[o.key]))
        end
    end
    if not foundAny then
        ns.Print("  |cffffcc00No Human Tank macros detected on bound action slots yet.|r Drag macros from |cff00ff96/tank|r (Tab 2: 1-Button) onto your controller bar, and the HUD will auto-update!")
    end
end

--------------------------------------------------------------------------------
-- Live Priority Tank Action Coach & Rotation Tracker (Forever 16001 Secret-Safe!)
-- Priority: 1) SAVE (HP<=30%) -> 2) TAUNT (Lost Aggro) -> 3) KICK (Interrupt)
--        -> 4) REV (Revenge Proc) -> 5) HEAL (Victory Rush) -> 6) BUFF -> 7) TANK!
--------------------------------------------------------------------------------
local function IsSpellUsableSafe(spellName)
    if not spellName then return false end
    if C_Spell and type(C_Spell.IsSpellUsable) == "function" then
        local ok, usable = pcall(C_Spell.IsSpellUsable, spellName)
        if ok and usable ~= nil and not ns.IsSecret(usable) then
            return usable == true
        end
    elseif type(IsUsableSpell) == "function" then
        local ok, usable = pcall(IsUsableSpell, spellName)
        if ok and usable ~= nil and not ns.IsSecret(usable) then
            return usable == true
        end
    end
    return false
end

local function IsSpellReadySafe(spellName)
    if not spellName then return false end
    if C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local ok, cd = pcall(C_Spell.GetSpellCooldown, spellName)
        if ok and type(cd) == "table" then
            if ns.IsSecret(cd.duration) or ns.IsSecret(cd.startTime) then
                return false
            end
            local dur = tonumber(cd.duration) or 0
            return dur <= 1.5
        end
    end
    return true -- if cooldown API unavailable in offline mock, assume ready
end

local function SyncExactPlayerHealth(hp, maxHP)
    if type(maxHP) == "number" and not ns.IsSecret(maxHP) and maxHP > 0 then
        estPlayerMaxHP = maxHP
    end
    if type(hp) == "number" and not ns.IsSecret(hp) and estPlayerMaxHP and estPlayerMaxHP > 0 then
        estPlayerHP = math.max(0, math.min(estPlayerMaxHP, hp))
    end
end

local function GetRecentWoundPctSafe(now)
    local maxHP = (type(UnitHealthMax) == "function") and ns.SafeNumber(UnitHealthMax("player"), 0) or (estPlayerMaxHP or 0)
    if maxHP <= 0 then return 0, 0 end
    local i = 1
    local total = 0
    while i <= #recentWounds do
        if (now - recentWounds[i].t) > 3.0 or recentWounds[i].t > now then
            table.remove(recentWounds, i)
        else
            total = total + recentWounds[i].amt
            i = i + 1
        end
    end
    return total, (total / maxHP) * 100
end

local function OnPlayerUnitCombat(action, descriptor, amount)
    if type(action) ~= "string" or ns.IsSecret(action) then return end
    local now = (type(GetTime) == "function" and GetTime()) or 0
    local amt = (type(amount) == "number" and not ns.IsSecret(amount) and amount > 0) and amount or nil
    local maxHP = (type(UnitHealthMax) == "function") and ns.SafeNumber(UnitHealthMax("player"), 0) or (estPlayerMaxHP or 0)
    if maxHP > 0 then
        estPlayerMaxHP = maxHP
        if estPlayerHP == nil then
            estPlayerHP = maxHP
        end
    end

    if action == "WOUND" then
        lastWoundTime = now
        if amt then
            if estPlayerHP ~= nil then
                estPlayerHP = math.max(1, estPlayerHP - amt)
            end
            table.insert(recentWounds, { t = now, amt = amt })
            if #recentWounds > 24 then
                table.remove(recentWounds, 1)
            end
        end
    elseif action == "HEAL" then
        if amt and estPlayerHP ~= nil and maxHP > 0 then
            estPlayerHP = math.min(maxHP, estPlayerHP + amt)
        end
        -- Ignore our own Victory Rush / Healing Potion / Healthstone / Bandage self-heals
        if (now - lastSelfHealTime) > 1.5 then
            if lastCombatHealTime > 0 and (now - lastCombatHealTime) <= 4.5 then
                combatHealTicks = combatHealTicks + 1
            else
                combatHealTicks = 1
            end
            lastCombatHealTime = now
            lastCombatHealAmount = amt or 0
        end
    end
end
OneButton._OnPlayerUnitCombat = OnPlayerUnitCombat

local function GetPlayerHealthPctSafe(inCombat, now)
    if type(UnitHealth) ~= "function" or type(UnitHealthMax) ~= "function" then return nil end
    local hp = UnitHealth("player")
    local maxHP = UnitHealthMax("player")
    if type(maxHP) == "number" and not ns.IsSecret(maxHP) and maxHP > 0 then
        estPlayerMaxHP = maxHP
    end
    if not ns.IsSecret(hp) and not ns.IsSecret(maxHP) and type(hp) == "number" and type(maxHP) == "number" and maxHP > 0 then
        estPlayerHP = math.max(0, math.min(maxHP, hp))
        return (hp / maxHP) * 100, false
    end
    -- WoW: Forever 16001 fallback: UnitHealth("player") is Secret in combat, while UnitHealthMax & UNIT_COMBAT are plain!
    -- Only use estimated HP while actively taking hits in combat (prevents OOC/idle drift!)
    if inCombat and estPlayerHP ~= nil and estPlayerMaxHP and estPlayerMaxHP > 0 then
        local t = now or ((type(GetTime) == "function" and GetTime()) or 0)
        if lastWoundTime > 0 and (t - lastWoundTime) <= 8.0 then
            return (estPlayerHP / estPlayerMaxHP) * 100, true
        end
    end
    return nil, false
end

local function GetTargetInterruptibleCastSafe()
    if type(UnitCastingInfo) == "function" then
        local ok, name, _, _, _, _, _, _, notInterruptible = pcall(UnitCastingInfo, "target")
        if ok and name and not ns.IsSecret(name) and name ~= "" and not ns.IsSecret(notInterruptible) and not notInterruptible then
            return name
        end
    end
    if type(UnitChannelInfo) == "function" then
        local ok, name, _, _, _, _, _, notInterruptible = pcall(UnitChannelInfo, "target")
        if ok and name and not ns.IsSecret(name) and name ~= "" and not ns.IsSecret(notInterruptible) and not notInterruptible then
            return name
        end
    end
    return nil
end

local function IsAggroLostOnTargetSafe()
    local inGroup = (type(IsInGroup) == "function" and ns.SafeBool(IsInGroup(), false))
        or (type(IsInRaid) == "function" and ns.SafeBool(IsInRaid(), false))
    if not inGroup then return false end
    if type(UnitDetailedThreatSituation) ~= "function" then return false end
    local ok, isTanking, status = pcall(UnitDetailedThreatSituation, "player", "target")
    if not ok then return false end
    if not ns.IsSecret(isTanking) and isTanking == false then
        return true
    end
    if not ns.IsSecret(status) and type(status) == "number" and status < 2 then
        return true
    end
    return false
end

local function HasBattleShoutSafe()
    if C_UnitAuras and type(C_UnitAuras.GetAuraDataBySpellName) == "function" then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", "Battle Shout")
        if ok then
            if aura ~= nil and ns.IsSecret(aura) then return nil end
            return aura ~= nil
        end
    end
    return nil -- unknown
end

local function CheckSeqResetTimeout(now)
    if lastSeqAdvanceTime > 0 and (now - lastSeqAdvanceTime) >= 4.0 then
        seqIndex = 1
        lastSeqAdvanceTime = 0
    end
end

local FALLBACK_RAGE_COSTS = {
    ["Thunder Clap"]       = 20,
    ["Shield Slam"]        = 20,
    ["Sunder Armor"]       = 15,
    ["Demoralizing Shout"] = 10,
    ["Revenge"]            = 5,
    ["Shield Block"]       = 10,
    ["Cleave"]             = 20,
    ["Heroic Strike"]      = 15,
    ["Rend"]               = 10,
}

local function GetPlayerRageSafe()
    if type(UnitPower) ~= "function" then return nil end
    local ok, val = pcall(UnitPower, "player", 1)
    if not ok or val == nil or ns.IsSecret(val) or type(val) ~= "number" then
        return nil
    end
    return val
end

local function GetSpellRageCostSafe(spellName)
    if not spellName then return nil end
    if C_Spell and type(C_Spell.GetSpellPowerCost) == "function" then
        local ok, costs = pcall(C_Spell.GetSpellPowerCost, spellName)
        if ok and type(costs) == "table" and not ns.IsSecret(costs) then
            for i = 1, #costs do
                local c = costs[i]
                if type(c) == "table" and not ns.IsSecret(c.cost) and type(c.cost) == "number" and c.cost > 0 then
                    return c.cost
                end
            end
        end
    end
    return FALLBACK_RAGE_COSTS[spellName]
end

local function GetSpellUsableStateSafe(spellName)
    if not spellName or not (C_Spell and type(C_Spell.IsSpellUsable) == "function") then
        return nil, false
    end
    local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, spellName)
    if not ok then return nil, false end
    local u = (usable ~= nil and not ns.IsSecret(usable)) and (usable and true or false) or nil
    local np = (noPower ~= nil and not ns.IsSecret(noPower)) and (noPower and true or false) or false
    return u, np
end

local function IsItemCooldownReadySafe(itemID)
    if not itemID or ns.IsSecret(itemID) then return true end
    local start, dur
    if C_Container and type(C_Container.GetItemCooldown) == "function" then
        local ok, s, d = pcall(C_Container.GetItemCooldown, itemID)
        if ok then start, dur = s, d end
    elseif C_Item and type(C_Item.GetItemCooldown) == "function" then
        local ok, s, d = pcall(C_Item.GetItemCooldown, itemID)
        if ok then start, dur = s, d end
    elseif type(GetItemCooldown) == "function" then
        local ok, s, d = pcall(GetItemCooldown, itemID)
        if ok then start, dur = s, d end
    end
    if start == nil or dur == nil or ns.IsSecret(start) or ns.IsSecret(dur) then
        return true
    end
    if type(start) ~= "number" or type(dur) ~= "number" or dur <= 1.5 or start == 0 then
        return true
    end
    local now = (type(GetTime) == "function" and GetTime()) or 0
    return (start + dur - now) <= 0.5
end

local function HasLivingGroupHealerSafe()
    local inRaid = (type(IsInRaid) == "function" and ns.SafeBool(IsInRaid(), false))
    local inGroup = inRaid or (type(IsInGroup) == "function" and ns.SafeBool(IsInGroup(), false))
    if not inGroup then return false, false end

    local count = (type(GetNumGroupMembers) == "function" and ns.SafeNumber(GetNumGroupMembers(), 0)) or 0
    if count <= 1 then return true, false end
    local prefix = inRaid and "raid" or "party"
    local limit = inRaid and count or (count - 1)
    for i = 1, limit do
        local unit = prefix .. i
        if type(UnitExists) == "function" and ns.SafeBool(UnitExists(unit), false)
           and not (type(UnitIsDeadOrGhost) == "function" and ns.SafeBool(UnitIsDeadOrGhost(unit), false)) then
            local pType = (type(UnitPowerType) == "function") and ns.SafeNumber(UnitPowerType(unit), -1) or -1
            if pType == 0 then
                return true, true
            end
        end
    end
    return true, false
end

local function RecordHealthSample(now, hpPct, inCombat)
    if hpPct == nil then
        return 0, nil
    end

    -- Layer 3: External Heal Jump Detector (works even for open-world stranger healers & secret casts!)
    if prevTrackedHpPct ~= nil then
        local jump = hpPct - prevTrackedHpPct
        local threshold = inCombat and 4.0 or 6.0
        if jump >= threshold and (now - lastSelfHealTime) > 1.5 then
            lastExternalHealTime = now
            lastExternalHealPct = jump
        end
    end
    prevTrackedHpPct = hpPct

    if not inCombat then
        hpSamples = {}
        return 0, nil
    end

    -- Prune samples older than 3.0s
    local i = 1
    while i <= #hpSamples do
        if (now - hpSamples[i].t) > 3.0 or hpSamples[i].t > now then
            table.remove(hpSamples, i)
        else
            i = i + 1
        end
    end
    -- Append if first sample or >= 0.2s elapsed or HP dropped noticeably
    local last = hpSamples[#hpSamples]
    if not last or (now - last.t) >= 0.2 or math.abs(hpPct - last.hp) >= 3 then
        table.insert(hpSamples, { t = now, hp = hpPct })
        if #hpSamples > 16 then
            table.remove(hpSamples, 1)
        end
    end

    -- Find highest recent HP% at least 0.5s ago to measure real incoming damage velocity
    local peakHP, peakTime = nil, nil
    for j = 1, #hpSamples do
        local s = hpSamples[j]
        if (now - s.t) >= 0.5 then
            if not peakHP or s.hp > peakHP then
                peakHP = s.hp
                peakTime = s.t
            end
        end
    end
    if not peakHP or peakHP <= hpPct then
        return 0, nil
    end
    local dt = now - peakTime
    if dt < 0.5 then return 0, nil end
    local dropPerSec = (peakHP - hpPct) / dt
    local ttlSec = (dropPerSec >= 6.0) and (hpPct / dropPerSec) or nil
    return dropPerSec, ttlSec
end

function OneButton._ResetHealthTracker()
    hpSamples = {}
    prevTrackedHpPct = nil
    lastExternalHealTime = 0
    lastExternalHealPct = 0
    lastSelfHealTime = 0
    lastDangerSoundTime = 0
    estPlayerHP = nil
    estPlayerMaxHP = nil
    lastWoundTime = 0
    recentWounds = {}
    lastCombatHealTime = 0
    lastCombatHealAmount = 0
    combatHealTicks = 0
    alertPreviewStart = 0
    alertPreviewUntil = 0
end

local HEAL_SPELLS = {
    ["heal"] = true, ["lesser heal"] = true, ["greater heal"] = true, ["flash heal"] = true,
    ["binding heal"] = true, ["penance"] = true, ["prayer of healing"] = true,
    ["circle of healing"] = true, ["divine hymn"] = true,
    ["holy light"] = true, ["flash of light"] = true, ["holy radiance"] = true,
    ["healing touch"] = true, ["regrowth"] = true, ["nourish"] = true,
    ["tranquility"] = true, ["wild growth"] = true, ["swiftmend"] = true,
    ["healing wave"] = true, ["lesser healing wave"] = true, ["chain heal"] = true,
    ["healing surge"] = true, ["greater healing wave"] = true, ["healing rain"] = true,
    ["vivify"] = true, ["enveloping mist"] = true, ["soothing mist"] = true,
}

local AOE_HEAL_SPELLS = {
    ["prayer of healing"] = true, ["circle of healing"] = true, ["divine hymn"] = true,
    ["tranquility"] = true, ["wild growth"] = true, ["chain heal"] = true, ["healing rain"] = true,
}

-- Active Healer HoT / Shield buffs on player (Druid Rejuvenation/Regrowth, Priest Renew/PW:S, Shaman, Paladin!)
local HEALER_HOT_BUFFS = {
    "Rejuvenation",
    "Regrowth",
    "Lifebloom",
    "Wild Growth",
    "Tranquility",
    "Renew",
    "Power Word: Shield",
    "Prayer of Mending",
    "Earth Shield",
    "Riptide",
    "Beacon of Light",
    "Sacred Shield",
    "Renewing Mist",
    "Enveloping Mist",
}

local HEALER_HOT_LOOKUP = {}
for i = 1, #HEALER_HOT_BUFFS do
    HEALER_HOT_LOOKUP[string.lower(HEALER_HOT_BUFFS[i])] = HEALER_HOT_BUFFS[i]
end

local function ExtractHotFromAura(aura, now)
    if not aura or ns.IsSecret(aura) or type(aura) ~= "table" then return nil end
    local name = (type(aura.name) == "string" and not ns.IsSecret(aura.name)) and aura.name or nil
    if not name or not HEALER_HOT_LOOKUP[string.lower(name)] then return nil end
    local icon = (not ns.IsSecret(aura.icon)) and aura.icon or nil
    local rem = nil
    if type(aura.expirationTime) == "number" and not ns.IsSecret(aura.expirationTime) and aura.expirationTime > 0 then
        rem = math.max(0.1, aura.expirationTime - now)
    end
    return {
        kind = "HOT",
        spell = name,
        icon = icon or ns.GetSpellIconByName(name, "Interface\\Icons\\Spell_Nature_Rejuvenation"),
        timeLeft = rem,
    }
end

local function GetActiveHealerHoTSafe(now)
    -- Method A: Direct C_UnitAuras.GetAuraDataBySpellName (fast & works on WoW: Forever 16001!)
    if C_UnitAuras and type(C_UnitAuras.GetAuraDataBySpellName) == "function" then
        for i = 1, #HEALER_HOT_BUFFS do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", HEALER_HOT_BUFFS[i])
            if ok and aura and not ns.IsSecret(aura) then
                local hit = ExtractHotFromAura(aura, now)
                if hit then return hit end
            end
        end
    end
    -- Method B: Index scan fallback (catches any ranked/variant aura if BySpellName wasn't available)
    if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not aura then break end
            local hit = ExtractHotFromAura(aura, now)
            if hit then return hit end
        end
    end
    return nil
end

local function InspectHealerUnitCast(unit, now, incHP, hpPct, isPartyMember)
    if not unit then return nil end
    if type(UnitExists) ~= "function" or not ns.SafeBool(UnitExists(unit), false) then return nil end
    if type(UnitIsDeadOrGhost) == "function" and ns.SafeBool(UnitIsDeadOrGhost(unit), false) then return nil end
    if type(UnitIsUnit) == "function" then
        local okSelf, isMe = pcall(UnitIsUnit, unit, "player")
        if okSelf and not ns.IsSecret(isMe) and isMe then return nil end
    end
    if not isPartyMember and type(UnitIsFriend) == "function" then
        local okF, isFriend = pcall(UnitIsFriend, "player", unit)
        if not okF or ns.IsSecret(isFriend) or not isFriend then return nil end
    end

    local sName, sIcon, endMS = nil, nil, nil
    if type(UnitCastingInfo) == "function" then
        local okC, name, _, tex, _, endTime = pcall(UnitCastingInfo, unit)
        if okC and type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
            sName = name
            sIcon = (not ns.IsSecret(tex)) and tex or nil
            endMS = (type(endTime) == "number" and not ns.IsSecret(endTime)) and endTime or nil
        end
    end
    if not sName and type(UnitChannelInfo) == "function" then
        local okCh, name, _, tex, _, endTime = pcall(UnitChannelInfo, unit)
        if okCh and type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
            sName = name
            sIcon = (not ns.IsSecret(tex)) and tex or nil
            endMS = (type(endTime) == "number" and not ns.IsSecret(endTime)) and endTime or nil
        end
    end
    if not sName then return nil end

    local low = string.lower(sName)
    if not HEAL_SPELLS[low] then return nil end

    local onMe = AOE_HEAL_SPELLS[low] or false
    local targetingOtherFriend = false
    if (not onMe) and type(UnitIsUnit) == "function" then
        local okT, same = pcall(UnitIsUnit, unit .. "target", "player")
        if okT and not ns.IsSecret(same) and same then
            onMe = true
        elseif type(UnitExists) == "function" and ns.SafeBool(UnitExists(unit .. "target"), false)
               and type(UnitIsFriend) == "function" and ns.SafeBool(UnitIsFriend("player", unit .. "target"), false) then
            targetingOtherFriend = true
        end
    end
    -- Confirm via UnitGetIncomingHeals if available
    if (not onMe) and incHP and incHP > 0 then
        onMe = true
    end
    -- Mouseover / click-cast healers often target the boss or nobody while healing the Tank!
    if (not onMe) and isPartyMember and (not targetingOtherFriend) and (hpPct == nil or hpPct < 96) then
        onMe = true
    end
    if not onMe then return nil end

    local rem = endMS and math.max(0.1, (endMS / 1000) - now) or nil
    local caster = (type(UnitName) == "function") and ns.SafeString(UnitName(unit), "Healer") or "Healer"
    return {
        spell = sName,
        icon = sIcon,
        timeLeft = rem,
        caster = caster,
    }
end

local function GetIncomingHealInfoSafe(now, hpPct)
    -- Layer 1A: Native UnitGetIncomingHeals("player")
    local incHP, incPct = nil, nil
    if type(UnitGetIncomingHeals) == "function" then
        local ok, val = pcall(UnitGetIncomingHeals, "player")
        if ok and type(val) == "number" and not ns.IsSecret(val) and val > 0 then
            incHP = val
            if type(UnitHealthMax) == "function" then
                local okM, maxHP = pcall(UnitHealthMax, "player")
                if okM and type(maxHP) == "number" and not ns.IsSecret(maxHP) and maxHP > 0 then
                    incPct = (incHP / maxHP) * 100
                end
            end
        end
    end

    -- Layer 1B: Party / Raid Healer Casts + Open-World Friendly Healers (mouseover / focus / targettarget)
    local best = nil
    local function Consider(hit)
        if not hit then return end
        if not best or (hit.timeLeft and (not best.timeLeft or hit.timeLeft < best.timeLeft)) then
            best = hit
        end
    end

    local inRaid = (type(IsInRaid) == "function" and ns.SafeBool(IsInRaid(), false))
    local inGroup = inRaid or (type(IsInGroup) == "function" and ns.SafeBool(IsInGroup(), false))
    if inGroup then
        local count = (type(GetNumGroupMembers) == "function" and ns.SafeNumber(GetNumGroupMembers(), 0)) or 0
        if count > 1 then
            local prefix = inRaid and "raid" or "party"
            local limit = inRaid and count or (count - 1)
            for i = 1, limit do
                Consider(InspectHealerUnitCast(prefix .. i, now, incHP, hpPct, true))
            end
        end
    end
    -- Also check open-world friendly healers (even when NOT grouped!)
    Consider(InspectHealerUnitCast("focus", now, incHP, hpPct, false))
    Consider(InspectHealerUnitCast("mouseover", now, incHP, hpPct, false))
    Consider(InspectHealerUnitCast("targettarget", now, incHP, hpPct, false))

    if (incHP and incHP > 0) or best then
        local sName = (best and best.spell) or "Flash Heal"
        return {
            kind = "CAST",
            amount = incHP,
            pct = incPct,
            caster = best and best.caster or nil,
            spell = sName,
            icon = (best and best.icon) or ns.GetSpellIconByName(sName, "Interface\\Icons\\Spell_Holy_FlashHeal"),
            timeLeft = best and best.timeLeft or nil,
        }
    end

    -- Layer 2: Active Healer HoT / Shield buff on player (Druid Rejuvenation/Regrowth, Priest Renew, etc.!)
    local hot = GetActiveHealerHoTSafe(now)
    if hot then
        return hot
    end

    -- Layer 2B: Live UNIT_COMBAT "HEAL" Event (Works 100% in combat on WoW: Forever 16001 even when Health/Auras are Secret!)
    if lastCombatHealTime > 0 and (now - lastCombatHealTime) <= 4.5 then
        local maxHP = (type(UnitHealthMax) == "function") and ns.SafeNumber(UnitHealthMax("player"), 0) or (estPlayerMaxHP or 0)
        local healPct = (lastCombatHealAmount > 0 and maxHP > 0) and ((lastCombatHealAmount / maxHP) * 100) or nil
        return {
            kind = "COMBAT_HEAL",
            spell = (combatHealTicks >= 2) and "Healer HoT" or "Healer",
            amount = (lastCombatHealAmount > 0) and lastCombatHealAmount or nil,
            pct = healPct,
            ticks = combatHealTicks,
            icon = (combatHealTicks >= 2) and "Interface\\Icons\\Spell_Nature_Rejuvenation" or "Interface\\Icons\\Spell_Nature_HealingTouch",
            timeLeft = math.max(0.1, 4.5 - (now - lastCombatHealTime)),
        }
    end

    -- Layer 3: Recently received an external heal jump (works for open-world strangers & secret casts!)
    if lastExternalHealTime > 0 and (now - lastExternalHealTime) <= 4.0 then
        return {
            kind = "RECENT",
            spell = "Healing",
            pct = lastExternalHealPct,
            icon = "Interface\\Icons\\Spell_Nature_HealingTouch",
            timeLeft = math.max(0.1, 4.0 - (now - lastExternalHealTime)),
        }
    end

    return nil
end

OneButton.GetIncomingHealInfo = function()
    local now = (type(GetTime) == "function" and GetTime()) or 0
    local inC = (type(UnitAffectingCombat) == "function" and ns.SafeBool(UnitAffectingCombat("player"), false))
        or (InCombatLockdown and InCombatLockdown())
    local hpPct = GetPlayerHealthPctSafe(inC, now)
    return GetIncomingHealInfoSafe(now, hpPct)
end

function OneButton.PrintHealDebug()
    local now = (type(GetTime) == "function" and GetTime()) or 0
    local inC = (type(UnitAffectingCombat) == "function" and ns.SafeBool(UnitAffectingCombat("player"), false))
        or (InCombatLockdown and InCombatLockdown())
    local inGrp = (type(IsInGroup) == "function" and ns.SafeBool(IsInGroup(), false))
    local rawHP = (type(UnitHealth) == "function") and select(2, pcall(UnitHealth, "player")) or "n/a"
    local hpStr = ns.IsSecret(rawHP) and "<SECRET>" or tostring(rawHP)
    local rawMax = (type(UnitHealthMax) == "function") and select(2, pcall(UnitHealthMax, "player")) or "n/a"
    local maxStr = ns.IsSecret(rawMax) and "<SECRET>" or tostring(rawMax)
    local estStr = (estPlayerHP and estPlayerMaxHP and estPlayerMaxHP > 0)
        and string.format("%.0f%%", (estPlayerHP / estPlayerMaxHP) * 100) or "n/a"
    local woundDmg, woundPct = GetRecentWoundPctSafe(now)
    local cHealStr = (lastCombatHealTime > 0 and (now - lastCombatHealTime) <= 10.0)
        and string.format("+%d (%.1fs ago, x%d)", lastCombatHealAmount or 0, now - lastCombatHealTime, combatHealTicks or 1)
        or "none"
    local rawInc = (type(UnitGetIncomingHeals) == "function") and select(2, pcall(UnitGetIncomingHeals, "player")) or "n/a"
    local incStr = ns.IsSecret(rawInc) and "<SECRET>" or tostring(rawInc)
    local hot = GetActiveHealerHoTSafe(now)
    local hotStr = hot and (hot.spell .. (hot.timeLeft and string.format(" (%.0fs)", hot.timeLeft) or "")) or "none"
    local hpPct = GetPlayerHealthPctSafe(inC, now)
    local info = GetIncomingHealInfoSafe(now, hpPct)
    local infoStr = info and (info.kind .. ":" .. tostring(info.spell)) or "none"
    ns.Print(string.format("HealDebug — HP:%s/%s (Est:%s) | Dmg3s:%d(%.0f%%) | CombatHeal:%s | InGrp:%s | Inc:%s | HoT:%s | Detected:%s",
        hpStr, maxStr, estStr, woundDmg, woundPct, cHealStr, tostring(inGrp), incStr, hotStr, infoStr))
end

local function FormatIncomingHealSubtext(inc, shortMode)
    if not inc then return "" end
    if inc.kind == "HOT" then
        if inc.timeLeft then
            return string.format("%s (%.0fs)", inc.spell, inc.timeLeft)
        end
        return inc.spell
    elseif inc.kind == "COMBAT_HEAL" then
        local amtStr = (inc.amount and inc.amount > 0) and string.format("+%.0f HP", inc.amount) or "Heals landing"
        local pctStr = (inc.pct and inc.pct >= 1) and string.format(" (+%.0f%%)", inc.pct) or ""
        if inc.ticks and inc.ticks >= 2 then
            return amtStr .. pctStr .. (shortMode and " • HoT" or " • Healer HoT Active!")
        end
        return shortMode and ("Healed " .. amtStr) or (amtStr .. pctStr .. " — Don't run!")
    elseif inc.kind == "RECENT" then
        return string.format("Being Healed! (+%.0f%% HP)", inc.pct or 0)
    end
    local parts = {}
    if inc.caster and not shortMode then
        table.insert(parts, string.sub(inc.caster, 1, 10) .. ": " .. inc.spell)
    elseif inc.spell then
        table.insert(parts, inc.spell)
    end
    if inc.timeLeft then
        table.insert(parts, string.format("%.1fs", inc.timeLeft))
    end
    if inc.pct and inc.pct >= 1 then
        table.insert(parts, string.format("+%.0f%%", inc.pct))
    elseif inc.amount and inc.amount > 0 then
        table.insert(parts, string.format("+%.0f HP", inc.amount))
    end
    return table.concat(parts, " ")
end

local function FormatSurvivalDetail(hpPct, ttlSec, hpIsEst, woundPct3s)
    local pfx = hpIsEst and "~" or ""
    if hpPct then
        if ttlSec and ttlSec <= 5.0 then
            return string.format("HP %s%.0f%% • ~%.1fs left!", pfx, hpPct, math.max(0.5, ttlSec))
        end
        return string.format("HP %s%.0f%%!", pfx, hpPct)
    elseif woundPct3s and woundPct3s > 0 then
        return string.format("-%d%% HP in 3s!", math.floor(woundPct3s + 0.5))
    end
    return "Heavy Damage!"
end

local function EvaluateSurvivalTriage(ctx)
    local hpPct = ctx.hpPct
    local woundPct3s = ctx.woundPct3s or 0
    local heavySpike = (woundPct3s >= 28.0)

    if not hpPct and not heavySpike then return nil end

    local isCritical = (hpPct ~= nil) and ((hpPct <= 35) or (hpPct <= 45 and ctx.ttlSec and ctx.ttlSec <= 3.0))
    local isDyingFast = (not isCritical) and (
        ((hpPct ~= nil) and hpPct <= 55 and ctx.dropPerSec >= 10.0 and ctx.ttlSec and ctx.ttlSec <= 4.5)
        or (heavySpike and (hpPct == nil or hpPct <= 65))
    )
    if not isCritical and not isDyingFast then
        return nil
    end

    -- Tier 0: HEALER IS ALREADY HEALING YOU! Tell tank to STAY PUT (don't run out of range or waste potion!),
    -- UNLESS you are at extreme death risk (<=12% HP) and the incoming heal won't land before you die!
    local inc = ctx.incHeal
    if inc and inc.kind == "CAST" then
        local healTooSlow = hpPct and (hpPct <= 12) and inc.timeLeft and ctx.ttlSec and (inc.timeLeft > ctx.ttlSec)
        if not healTooSlow then
            local sub = FormatIncomingHealSubtext(inc, false)
            if sub == "" then sub = "Don't run or waste pot!" end
            return {
                actionKey = "INCOMING_HEAL",
                spellName = inc.spell or "Flash Heal",
                customIcon = inc.icon or "Interface\\Icons\\Spell_Holy_FlashHeal",
                labelText = "|cff44ffddHEAL INCOMING! STAY PUT!|r",
                rightText = "|cffccffee" .. sub .. " — Hold!|r",
            }
        end
    elseif inc and (inc.kind == "HOT" or inc.kind == "COMBAT_HEAL" or inc.kind == "RECENT")
           and (hpPct == nil or hpPct >= 26) and (not ctx.ttlSec or ctx.ttlSec > 3.5) then
        local hpTag = hpPct and (" • HP " .. (ctx.hpIsEst and "~" or "") .. string.format("%.0f%%", hpPct)) or ""
        return {
            actionKey = "INCOMING_HEAL",
            spellName = inc.spell or "Rejuvenation",
            customIcon = inc.icon or "Interface\\Icons\\Spell_Nature_Rejuvenation",
            labelText = "|cff44ffddHEALER ACTIVE! STAY PUT!|r",
            rightText = "|cffccffee" .. FormatIncomingHealSubtext(inc, false) .. hpTag .. "|r",
        }
    end

    -- Rate-limited near-death audio ping (at most once every 8 seconds)
    if ctx.c and ctx.c.lowHealthAlertSound and type(PlaySound) == "function" and SOUNDKIT and SOUNDKIT.RAID_WARNING then
        if (ctx.now - lastDangerSoundTime) >= 8.0 then
            PlaySound(SOUNDKIT.RAID_WARNING)
            lastDangerSoundTime = ctx.now
        end
    end

    local detail = FormatSurvivalDetail(hpPct, ctx.ttlSec, ctx.hpIsEst, woundPct3s)
    local prefix = isDyingFast and "|cffff6622DYING FAST!|r " or "|cffff3333"
    local endCol = isDyingFast and "" or "|r"

    -- Tier 1: Free Instant Victory Rush Heal (zero Rage, zero CD — in NUKE & TANK!)
    if ctx.vrReady then
        return {
            actionKey = "SAVE",
            spellName = "Victory Rush",
            labelText = "|cff00ff88HEAL NOW! " .. ctx.btnRev .. "|r",
            rightText = "|cffbbffddVictory Rush (+10%) • " .. detail .. "|r",
        }
    end

    -- Tier 2: Major Defensive Cooldowns in SAVE (Last Stand -> Shield Wall)
    if ns.KnowsSpellByName("Last Stand") and IsSpellReadySafe("Last Stand") then
        return {
            actionKey = "SAVE",
            spellName = "Last Stand",
            labelText = prefix .. "PRESS " .. ctx.btnSave .. " (LAST STAND!)" .. endCol,
            rightText = "|cffffbbbb+30% Max HP! • " .. detail .. "|r",
        }
    end

    local hasShield = ns.IsShieldEquipped()
    if HasSpell("Shield Wall", 28) and hasShield and IsSpellReadySafe("Shield Wall") then
        return {
            actionKey = "SAVE",
            spellName = "Shield Wall",
            labelText = prefix .. "PRESS " .. ctx.btnSave .. " (SHIELD WALL!)" .. endCol,
            rightText = "|cffffbbbb-60% Dmg Taken! • " .. detail .. "|r",
        }
    end

    -- Tier 3: Real Bag Healthstone or Healing Potion off Cooldown (in HEAL & SAVE!)
    local bagPot, bagStone = cachedBagPotion, cachedBagHealthstone
    local healBtnPrompt = ctx.btnHeal or ctx.btnSave
    if bagStone and IsItemCooldownReadySafe(bagStone.itemID) then
        return {
            actionKey = "SAVE",
            spellName = bagStone.name,
            customIcon = bagStone.icon or "Interface\\Icons\\INV_Stone_04",
            labelText = prefix .. "PRESS " .. healBtnPrompt .. " (HEALTHSTONE!)" .. endCol,
            rightText = "|cffbbffdd" .. bagStone.name .. " • " .. detail .. "|r",
        }
    end
    if bagPot and IsItemCooldownReadySafe(bagPot.itemID) then
        local shortPot = string.gsub(bagPot.name, " Healing Potion", " Pot")
        return {
            actionKey = "SAVE",
            spellName = bagPot.name,
            customIcon = bagPot.icon or "Interface\\Icons\\INV_Potion_54",
            labelText = prefix .. "PRESS " .. healBtnPrompt .. " (HEAL POT!)" .. endCol,
            rightText = "|cffffccaa" .. shortPot .. " • " .. detail .. "|r",
        }
    end

    -- Tier 4: Wrong Stance -> Immediate -10% Damage Taken via Defensive Stance
    if ctx.hasDefStance and ctx.form ~= 2 then
        return {
            actionKey = "SAVE",
            spellName = "Defensive Stance",
            labelText = prefix .. "PRESS " .. ctx.btnTank .. " (DEF STANCE!)" .. endCol,
            rightText = "|cffffcc88-10% Dmg Taken! • " .. detail .. "|r",
        }
    end

    -- Tier 5: Emergency Block or Stun (Shield Block / Concussion Blow)
    local hasEnoughForBlock = (ctx.rage == nil) or (ctx.rage >= 10)
    if HasSpell("Shield Block", 16) and hasShield and ctx.form == 2 and IsSpellReadySafe("Shield Block") and hasEnoughForBlock then
        return {
            actionKey = "SAVE",
            spellName = "Shield Block",
            labelText = prefix .. "PRESS " .. ctx.btnTank .. " (SHIELD BLOCK!)" .. endCol,
            rightText = "|cffffcc88Block next hit! • " .. detail .. "|r",
        }
    end

    local hasEnoughForStun = (ctx.rage == nil) or (ctx.rage >= 15)
    if ctx.hasHostile and ns.KnowsSpellByName("Concussion Blow") and IsSpellReadySafe("Concussion Blow") and hasEnoughForStun then
        return {
            actionKey = "SAVE",
            spellName = "Concussion Blow",
            labelText = prefix .. "STUN! Concussion Blow" .. endCol,
            rightText = "|cffffdd995s Stun to survive • " .. detail .. "|r",
        }
    end

    -- Tier 6: ALL Heals & Defensive CDs Spent — Context-Aware Escape / Hold Plan!
    local inGroup, healerAlive = HasLivingGroupHealerSafe()
    local hasFear = HasSpell("Intimidating Shout", 22) and IsSpellReadySafe("Intimidating Shout") and ((ctx.rage == nil) or (ctx.rage >= 25))
    local hasHamstring = ctx.hasHostile and HasSpell("Hamstring", 8) and ((ctx.rage == nil) or (ctx.rage >= 10))
    local potNote = (not bagPot) and " (No Pots)" or ""

    if not inGroup then
        -- SOLO: Fear & Run -> Slow & Run -> Disengage!
        if hasFear then
            return {
                actionKey = "FLEE",
                spellName = "Intimidating Shout",
                labelText = "|cffff4444FEAR & RUN! Intimidating Shout|r",
                rightText = "|cffffbbbbNo CDs" .. potNote .. " • " .. detail .. "|r",
            }
        elseif hasHamstring then
            return {
                actionKey = "FLEE",
                spellName = "Hamstring",
                labelText = "|cffff4444SLOW & RUN! Hamstring -> Flee|r",
                rightText = "|cffffbbbbNo CDs" .. potNote .. " • " .. detail .. "|r",
            }
        else
            return {
                actionKey = "FLEE",
                spellName = "Defensive Stance",
                customIcon = "Interface\\Icons\\Ability_Rogue_Sprint",
                labelText = "|cffff3333RUN AWAY NOW!" .. (hpPct and (" (" .. (ctx.hpIsEst and "~" or "") .. string.format("%.0f%% HP", hpPct) .. ")") or "") .. "|r",
                rightText = "|cffffbbbbNo CDs/Pots left — Disengage!|r",
            }
        end
    else
        -- GROUP / DUNGEON: Never Fear into extra packs if healer is alive!
        if healerAlive then
            return {
                actionKey = "SAVE",
                spellName = "Defensive Stance",
                labelText = "|cffff6633HOLD STEADY! Wait for Healer|r",
                rightText = "|cffffccaaCDs spent" .. potNote .. " • " .. detail .. "|r",
            }
        elseif hasFear then
            return {
                actionKey = "FLEE",
                spellName = "Intimidating Shout",
                labelText = "|cffff3333WIPE! Fear & Run Out!|r",
                rightText = "|cffffbbbbHealer down • " .. detail .. "|r",
            }
        else
            return {
                actionKey = "FLEE",
                spellName = "Defensive Stance",
                customIcon = "Interface\\Icons\\Ability_Rogue_Sprint",
                labelText = "|cffff3333WIPE! RUN OUT NOW!|r",
                rightText = "|cffffbbbbHealer down • " .. detail .. "|r",
            }
        end
    end
end

local COACH_STYLES = {
    SAVE          = { bg = { 0.42, 0.05, 0.05, 0.96 }, border = { 1.00, 0.22, 0.22, 1.00 } },
    FLEE          = { bg = { 0.48, 0.04, 0.14, 0.97 }, border = { 1.00, 0.15, 0.35, 1.00 } },
    INCOMING_HEAL = { bg = { 0.04, 0.28, 0.26, 0.95 }, border = { 0.25, 1.00, 0.85, 1.00 } },
    TAUNT         = { bg = { 0.36, 0.08, 0.04, 0.95 }, border = { 1.00, 0.42, 0.18, 1.00 } },
    KICK          = { bg = { 0.05, 0.20, 0.32, 0.95 }, border = { 0.20, 0.85, 1.00, 1.00 } },
    REV           = { bg = { 0.28, 0.21, 0.04, 0.95 }, border = { 1.00, 0.82, 0.15, 1.00 } },
    HEAL          = { bg = { 0.05, 0.28, 0.14, 0.95 }, border = { 0.10, 1.00, 0.50, 1.00 } },
    BUFF          = { bg = { 0.09, 0.14, 0.24, 0.92 }, border = { 0.45, 0.72, 1.00, 0.95 } },
    RAGE          = { bg = { 0.20, 0.13, 0.04, 0.92 }, border = { 0.95, 0.65, 0.18, 0.95 } },
    TANK          = { bg = { 0.06, 0.07, 0.10, 0.90 }, border = { 0.38, 0.32, 0.24, 0.85 } },
}

local function FormatCombatHealLine2(incHeal)
    if not incHeal then return nil end
    if incHeal.kind == "CAST" then
        return "|cff44ffdd+Heal Incoming!|r |cffccffee(" .. FormatIncomingHealSubtext(incHeal, true) .. ")|r"
    elseif incHeal.kind == "HOT" then
        return "|cff44ffdd+Healer HoT:|r |cffccffee" .. FormatIncomingHealSubtext(incHeal, true) .. "|r"
    elseif incHeal.kind == "COMBAT_HEAL" then
        return "|cff44ffdd+Healer Active!|r |cffccffee(" .. FormatIncomingHealSubtext(incHeal, true) .. ")|r"
    else
        return "|cff44ffdd" .. FormatIncomingHealSubtext(incHeal, true) .. "|r"
    end
end

function OneButton.GetNextCastPrediction()
    local c = ns.db.combat
    local isPad = ns.IsGamepadActive()
    local pad = ns.GetPadIcons(14)
    local now = (type(GetTime) == "function" and GetTime()) or 0

    if #activeAllSeq == 0 then
        OneButton.BuildMacroTexts()
    end
    CheckSeqResetTimeout(now)

    local inCombat = (type(UnitAffectingCombat) == "function" and ns.SafeBool(UnitAffectingCombat("player"), false))
        or (InCombatLockdown and InCombatLockdown())
    local hasHostile = (type(UnitExists) == "function" and ns.SafeBool(UnitExists("target"), false))
        and (type(UnitCanAttack) == "function" and ns.SafeBool(UnitCanAttack("player", "target"), false))
        and not (type(UnitIsDeadOrGhost) == "function" and ns.SafeBool(UnitIsDeadOrGhost("target"), false))

    local form = (type(GetShapeshiftForm) == "function") and ns.SafeNumber(GetShapeshiftForm(), 0) or 0
    local hasDefStance = HasSpell("Defensive Stance", 10)
    local hasCharge = HasSpell("Charge", 4)
    local hasVanguard = ns.KnowsSpellByName("Vanguard")
    local hasTaunt = HasSpell("Taunt", 10)
    local hasShieldBash = HasSpell("Shield Bash", 12)
    local hasRevenge = HasSpell("Revenge", 14)
    local hasVictoryRush = HasSpell("Victory Rush", 20)
    local hasBShout = HasSpell("Battle Shout", 1)
    local hasBloodrage = HasSpell("Bloodrage", 10)

    local hpPct, hpIsEst = GetPlayerHealthPctSafe(inCombat, now)
    local _, woundPct3s = GetRecentWoundPctSafe(now)
    local dropPerSec, ttlSec = RecordHealthSample(now, hpPct, inCombat)

    local incHeal = GetIncomingHealInfoSafe(now, hpPct)
    local rage = GetPlayerRageSafe()
    local revReady = hasRevenge and IsSpellUsableSafe("Revenge") and IsSpellReadySafe("Revenge")
    local vrReady = hasVictoryRush and IsSpellUsableSafe("Victory Rush")
    local castToKick = (inCombat and hasHostile and hasShieldBash and IsSpellReadySafe("Shield Bash"))
        and GetTargetInterruptibleCastSafe() or nil
    local aggroLost = (inCombat and hasHostile and hasTaunt and IsSpellReadySafe("Taunt"))
        and IsAggroLostOnTargetSafe() or false

    local tankKey  = OneButton.IsBrainOffMode() and "ALL" or "ST"
    local revKey   = OneButton.IsBrainOffMode() and "PROC" or "AOE"
    local btnTank  = OneButton.GetDisplayBindForMacro(tankKey, isPad and (pad.RT .. "+" .. pad.X) or "TANK", 14)
    local btnRev   = OneButton.GetDisplayBindForMacro(revKey,  isPad and (pad.RT .. "+" .. pad.Y) or "NUKE", 14)
    local btnHeal  = OneButton.GetDisplayBindForMacro("HUMAN", isPad and (pad.RT .. "+" .. pad.A) or "HEAL", 14)
    local btnTaunt = OneButton.GetDisplayBindForMacro("TAUNT", isPad and (pad.LT .. "+" .. pad.X) or "PULL", 14)
    local btnKick  = OneButton.GetDisplayBindForMacro("KICK",  isPad and (pad.LT .. "+" .. pad.Y) or "KICK", 14)
    local btnSave  = OneButton.GetDisplayBindForMacro("SAVE",  isPad and (pad.LT .. "+" .. pad.B) or "SAVE", 14)

    local actionKey = "TANK"
    local spellName, labelText, rightText, customIcon
    local highlightProc = false

    if inCombat then
        -- Priority 1: Smart Survival & Near-Death Triage (About to Die OR Dying Fast, Incoming-Heal Aware!)
        local triage = EvaluateSurvivalTriage({
            c = c, now = now, hpPct = hpPct, hpIsEst = hpIsEst, woundPct3s = woundPct3s,
            dropPerSec = dropPerSec, ttlSec = ttlSec,
            incHeal = incHeal, rage = rage, form = form, hasDefStance = hasDefStance,
            hasHostile = hasHostile, vrReady = vrReady,
            btnTank = btnTank, btnRev = btnRev, btnHeal = btnHeal, btnSave = btnSave,
        })
        if triage then
            actionKey = triage.actionKey
            highlightProc = true
            spellName = triage.spellName
            customIcon = triage.customIcon
            labelText = triage.labelText
            rightText = triage.rightText

        -- Priority 2: Lost Aggro in Group -> PULL/TAUNT!
        elseif aggroLost then
            actionKey = "TAUNT"
            highlightProc = true
            spellName = "Taunt"
            labelText = "|cffff6633PRESS " .. btnTaunt .. " (TAUNT!)|r"
            rightText = "|cffffcc88Lost Aggro!|r"

        -- Priority 3: Enemy Casting Interruptible Spell -> KICK!
        elseif castToKick then
            actionKey = "KICK"
            highlightProc = true
            spellName = "Shield Bash"
            labelText = "|cff33ddffPRESS " .. btnKick .. " (KICK!)|r"
            rightText = "|cffcceeff" .. string.sub(castToKick, 1, 14) .. "|r"

        -- Priority 4: Revenge Proc Lit Up -> NUKE!
        elseif revReady then
            actionKey = "REV"
            highlightProc = true
            spellName = "Revenge"
            labelText = "|cffffd100PRESS " .. btnRev .. " (NUKE!)|r"
            local nextSeq = activeAllSeq[seqIndex] or "Sunder"
            rightText = FormatCombatHealLine2(incHeal) or ("|cffddddddRevenge • Then " .. nextSeq .. "|r")

        -- Priority 5: Victory Rush Free Heal when injured (in NUKE & TANK — never wastes a potion!)
        elseif vrReady and (not incHeal or incHeal.kind ~= "CAST") and (not hpPct or hpPct < 85) then
            actionKey = "HEAL"
            highlightProc = true
            spellName = "Victory Rush"
            labelText = "|cff00ff88PRESS " .. btnRev .. " (FREE HEAL!)|r"
            rightText = "|cffbbffddVictory Rush (+10% HP)|r"

        -- Priority 6: Core 1-Button Tank Loop -> TAP TANK! (Rage-Aware & Incoming-Heal Aware!)
        else
            actionKey = "TANK"
            if c.autoDefensiveStance and hasDefStance and form ~= 2 then
                spellName = "Defensive Stance"
                labelText = "|cffffcc00TAP " .. btnTank .. "|r |cffffffffDef Stance|r"
                rightText = FormatCombatHealLine2(incHeal) or "|cff888888Entering Def Stance|r"
            else
                spellName = activeAllSeq[seqIndex] or activeAllSeq[1] or "Heroic Strike"
                local _, noPower = GetSpellUsableStateSafe(spellName)
                local cost = GetSpellRageCostSafe(spellName)
                local waitingRage = noPower or (rage ~= nil and cost ~= nil and rage < cost)

                if waitingRage then
                    actionKey = "RAGE"
                    if rage ~= nil and cost ~= nil then
                        labelText = string.format("|cffffaa33RAGE %d/%d|r |cffffffff%s|r", math.floor(rage), cost, spellName)
                    else
                        labelText = "|cffffaa33NEED RAGE|r |cffffffff" .. spellName .. "|r"
                    end
                    local healLine = FormatCombatHealLine2(incHeal)
                    if healLine then
                        rightText = healLine
                    elseif hasBloodrage and IsSpellReadySafe("Bloodrage") then
                        rightText = "|cffffdd88Auto-Atk • Bloodrage Ready!|r"
                    elseif seqIndex > 1 then
                        rightText = "|cffccccccAuto-Atk • Pause 4s -> Sunder|r"
                    else
                        rightText = "|cffccccccBuilding Rage (auto-attack)...|r"
                    end
                else
                    labelText = "|cff00ff96TAP " .. btnTank .. "|r |cffffffff" .. spellName .. "|r"
                    local healLine = FormatCombatHealLine2(incHeal)
                    if healLine then
                        rightText = healLine
                    elseif lastCastName and (now - lastCastTime) < 5 then
                        rightText = "|cff888888Cast: " .. lastCastName .. "|r"
                    else
                        rightText = "|cff888888Tap ~1x/sec|r"
                    end
                end
            end
        end
    else
        -- Out of Combat: Active incoming heal CAST or HoT/Recent heal when injured/idle!
        if incHeal and incHeal.kind == "CAST" then
            actionKey = "INCOMING_HEAL"
            highlightProc = true
            spellName = incHeal.spell or "Flash Heal"
            customIcon = incHeal.icon or "Interface\\Icons\\Spell_Holy_FlashHeal"
            labelText = "|cff44ffddHEAL INCOMING! STAY PUT!|r"
            rightText = "|cffccffee" .. FormatIncomingHealSubtext(incHeal, false) .. "|r"

        -- Out of Combat Priority 1: Free Post-Kill Victory Rush Heal (on NUKE)!
        elseif vrReady then
            actionKey = "HEAL"
            highlightProc = true
            spellName = "Victory Rush"
            labelText = "|cff00ff88PRESS " .. btnRev .. " (FREE HEAL!)|r"
            rightText = FormatCombatHealLine2(incHeal) or "|cffbbffddVictory Rush (+10% HP)|r"

        -- Out of Combat Priority 1B: Low HP OOC -> Bandage / Heal via HEAL button!
        elseif hpPct and hpPct < 65 and (not incHeal) and cachedBagBandage then
            actionKey = "HEAL"
            highlightProc = true
            spellName = cachedBagBandage.name
            customIcon = cachedBagBandage.icon or "Interface\\Icons\\INV_Misc_Bandage_08"
            labelText = "|cff00ff88PRESS " .. btnHeal .. " (BANDAGE!)|r"
            rightText = string.format("|cffbbffddHP %.0f%% • %s|r", hpPct, cachedBagBandage.name)

        -- Out of Combat Priority 2: Facing Hostile Enemy -> Charge in!
        elseif hasHostile and hasCharge and not c.skipChargeInMacro then
            actionKey = "TANK"
            spellName = "Charge"
            labelText = "|cff00ff96TAP " .. btnTank .. "|r |cffffffffCharge!|r"
            rightText = FormatCombatHealLine2(incHeal)
                or ((not hasVanguard and hasDefStance and form ~= 1) and "|cffaaaaaa(Stance+Charge)|r" or "|cff888888Pull Mob|r")

        -- Out of Combat Priority 3: Active Healer HoT / Recent External Heal when idle!
        elseif incHeal then
            actionKey = "INCOMING_HEAL"
            highlightProc = true
            spellName = incHeal.spell or "Rejuvenation"
            customIcon = incHeal.icon or "Interface\\Icons\\Spell_Nature_Rejuvenation"
            labelText = (incHeal.kind == "HOT") and "|cff44ffddHEALER HoT ACTIVE!|r" or "|cff44ffddBEING HEALED!|r"
            rightText = "|cffccffee" .. FormatIncomingHealSubtext(incHeal, false) .. "|r"

        -- Out of Combat Priority 4: Missing Battle Shout Buff -> Refresh!
        elseif hasBShout and HasBattleShoutSafe() == false then
            actionKey = "BUFF"
            spellName = "Battle Shout"
            labelText = "|cff66ccffPRESS " .. btnKick .. " (BUFF)|r"
            rightText = "|cffcceeffBattle Shout|r"

        -- Idle Ready State
        else
            actionKey = "TANK"
            spellName = "Battle Shout"
            labelText = "|cff00ff96Ready:|r |cffffffffFace mob -> " .. btnTank .. "|r"
            rightText = (lastCastName and (now - lastCastTime) < 5)
                and ("|cff888888Cast: " .. lastCastName .. "|r")
                or "|cff888888Charge|r"
        end
    end

    local style = COACH_STYLES[actionKey] or COACH_STYLES.TANK
    return {
        actionKey = actionKey,
        spell = spellName,
        icon = customIcon or ns.GetSpellIconByName(spellName, "Interface\\Icons\\Ability_Warrior_DefensiveStance"),
        label = labelText,
        rightText = rightText or "",
        highlightProc = highlightProc,
        bgColor = style.bg,
        borderColor = style.border,
        seqIndex = seqIndex,
        lastCast = lastCastName,
        dropPerSec = dropPerSec,
        ttlSec = ttlSec,
        incHeal = incHeal,
    }
end

local function OnPlayerSpellCastSucceeded(spellID)
    if not spellID or ns.IsSecret(spellID) then return end
    local name = nil
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
        local info = C_Spell.GetSpellInfo(spellID)
        if info and info.name and not ns.IsSecret(info.name) then
            name = info.name
        end
    end
    if not name or name == "" then return end

    local now = (type(GetTime) == "function" and GetTime()) or 0
    lastCastName = name
    lastCastTime = now

    local low = string.lower(name)
    if low == "victory rush" or low == "bloodthirst" or string.find(low, "healing", 1, true) or string.find(low, "healthstone", 1, true) or string.find(low, "bandage", 1, true) then
        lastSelfHealTime = now
    end

    if #activeAllSeq > 0 then
        CheckSeqResetTimeout(now)
        local expected = activeAllSeq[seqIndex]
        if expected and low == string.lower(expected) then
            seqIndex = (seqIndex % #activeAllSeq) + 1
            lastSeqAdvanceTime = now
        end
    end
end

-- Exposed for testing & external inspection
OneButton._OnPlayerSpellCastSucceeded = OnPlayerSpellCastSucceeded

--------------------------------------------------------------------------------
-- Combat-Safe Secure HUD Bar (Auto-Compacts to Status Strip in Gamepad Mode!)
--------------------------------------------------------------------------------
local function UpdateStatusIndicators()
    if not hudFrame then return end
    local c = ns.db.combat

    if hudFrame.hpBar then
        if c.showHealthBar then
            hudFrame.hpBar:Show()
            local curHP = UnitHealth("player")
            local maxHP = UnitHealthMax("player")
            SyncExactPlayerHealth(curHP, maxHP)
            hudFrame.hpBar:SetMinMaxValues(0, maxHP)
            hudFrame.hpBar:SetValue(curHP)
            if hudFrame.incHealBar then
                local incHP = (type(UnitGetIncomingHeals) == "function") and select(2, pcall(UnitGetIncomingHeals, "player")) or nil
                if type(curHP) == "number" and not ns.IsSecret(curHP)
                   and type(maxHP) == "number" and not ns.IsSecret(maxHP) and maxHP > 0
                   and type(incHP) == "number" and not ns.IsSecret(incHP) and incHP > 0 then
                    hudFrame.incHealBar:SetMinMaxValues(0, maxHP)
                    hudFrame.incHealBar:SetValue(math.min(maxHP, curHP + incHP))
                    hudFrame.incHealBar:Show()
                else
                    hudFrame.incHealBar:Hide()
                end
            end
            hudFrame.rageBar:Show()
            hudFrame.rageBar:SetMinMaxValues(0, UnitPowerMax("player", 1))
            hudFrame.rageBar:SetValue(UnitPower("player", 1))
        else
            hudFrame.hpBar:Hide()
            if hudFrame.incHealBar then hudFrame.incHealBar:Hide() end
            hudFrame.rageBar:Hide()
        end
    end

    -- Live Priority Tank Coach Pill Row
    local pred = nil
    if hudFrame.nextRow then
        pred = OneButton.GetNextCastPrediction()
        if hudFrame.nextIcon then
            hudFrame.nextIcon:SetTexture(pred.icon)
        end
        if hudFrame.nextText then
            hudFrame.nextText:SetText(pred.label)
        end
        if hudFrame.lastText then
            hudFrame.lastText:SetText(pred.rightText)
        end
        if pred.bgColor then
            hudFrame.nextRow:SetBackdropColor(pred.bgColor[1], pred.bgColor[2], pred.bgColor[3], pred.bgColor[4])
        end
        if ns.IsBorderlessUI and ns.IsBorderlessUI() then
            hudFrame.nextRow:SetBackdropBorderColor(0, 0, 0, 0)
        elseif pred.borderColor then
            hudFrame.nextRow:SetBackdropBorderColor(pred.borderColor[1], pred.borderColor[2], pred.borderColor[3], pred.borderColor[4])
        end
    end

    local stance = ns.GetCurrentStanceName()
    local hasShield = ns.IsShieldEquipped()
    local healSummary = OneButton.GetHealingItemsSummary()
    local inc = pred and pred.incHeal or nil
    if hudFrame.statusText then
        if c.showShieldWarning and not hasShield then
            hudFrame.statusText:SetText("|cffff4444NO SHIELD EQUIPPED!|r  (" .. stance .. ")")
        elseif inc then
            local potTag = healSummary.hasEmergencyHeal
                and string.format("  •  |cff88ffbbPots: %d|r", healSummary.totalPotions + (healSummary.healthstone and healSummary.healthstone.count or 0))
                or (c.warnNoHealingItems and "  •  |cffff55550 Pots!|r" or "")
            if inc.kind == "CAST" then
                hudFrame.statusText:SetText("|cff44ffdd+HEAL INCOMING!|r" .. potTag)
            elseif inc.kind == "HOT" then
                local remStr = inc.timeLeft and string.format(" (%.0fs)", inc.timeLeft) or ""
                hudFrame.statusText:SetText("|cff44ffdd+" .. tostring(inc.spell) .. remStr .. "|r" .. potTag)
            elseif inc.kind == "COMBAT_HEAL" then
                local amtStr = (inc.amount and inc.amount > 0) and string.format(" (+%.0f)", inc.amount) or ""
                hudFrame.statusText:SetText("|cff44ffdd+Healer Active" .. amtStr .. "!|r" .. potTag)
            else
                hudFrame.statusText:SetText("|cff44ffddBeing Healed!|r" .. potTag)
            end
        elseif c.warnNoHealingItems and healSummary.missingEmergency then
            local bandHint = healSummary.hasBandage and "Bandage only" or "Restock!"
            hudFrame.statusText:SetText("|cffff5555NO HEAL POTS!|r  |cffffaa33(" .. bandHint .. ")|r")
        elseif stance == "Defensive Stance" then
            local potTag = healSummary.hasEmergencyHeal
                and string.format("|cff88ffbbPots: %d|r", healSummary.totalPotions + (healSummary.healthstone and healSummary.healthstone.count or 0))
                or (OneButton.IsBrainOffMode() and "|cff00ff961-Btn All|r" or "|cff66ccffSplit|r")
            hudFrame.statusText:SetText("|cff00ff96Defensive Stance|r  •  " .. potTag)
        else
            hudFrame.statusText:SetText("|cffffcc00" .. stance .. "|r  |cffaaaaaa• Tap TANK for Def Stance|r")
        end
    end

    -- Dedicated High-Visibility Floating Alert Banner Directly Above HUD (Health Warnings + Healer Alerts!)
    if alertBanner then
        local now = (type(GetTime) == "function" and GetTime()) or 0
        local showPreview = (alertPreviewUntil > now)
        if not (ns.db.enabled and c.showHUD) then
            alertBanner:Hide()
        elseif showPreview then
            local elapsed = now - alertPreviewStart
            if elapsed < 4.0 then
                alertBanner.iconTex:SetTexture("Interface\\Icons\\INV_Potion_54")
                alertBanner.titleText:SetText("|cffff3333LOW HEALTH! DRINK POTION / SAVE!|r")
                alertBanner.subText:SetText("|cffffcccc[Preview] Red survival alerts appear right here above your HUD|r")
                alertBanner:SetBackdropColor(0.58, 0.05, 0.05, 0.96)
                if ns.IsBorderlessUI and ns.IsBorderlessUI() then
                    alertBanner:SetBackdropBorderColor(0, 0, 0, 0)
                else
                    alertBanner:SetBackdropBorderColor(1.0, 0.25, 0.25, 1.0)
                end
            else
                alertBanner.iconTex:SetTexture("Interface\\Icons\\Spell_Nature_Rejuvenation")
                alertBanner.titleText:SetText("|cff44ffddHEALER HEALING YOU! STAY PUT!|r")
                alertBanner.subText:SetText("|cffccffee[Preview] Cyan healer & Druid HoT alerts appear right here!|r")
                alertBanner:SetBackdropColor(0.04, 0.34, 0.32, 0.96)
                if ns.IsBorderlessUI and ns.IsBorderlessUI() then
                    alertBanner:SetBackdropBorderColor(0, 0, 0, 0)
                else
                    alertBanner:SetBackdropBorderColor(0.25, 1.0, 0.85, 1.0)
                end
            end
            alertBanner:Show()
        elseif pred and (pred.actionKey == "SAVE" or pred.actionKey == "FLEE") then
            alertBanner.iconTex:SetTexture(pred.icon)
            alertBanner.titleText:SetText(pred.label)
            alertBanner.subText:SetText(pred.rightText)
            if pred.actionKey == "FLEE" then
                alertBanner:SetBackdropColor(0.60, 0.04, 0.16, 0.96)
            else
                alertBanner:SetBackdropColor(0.56, 0.05, 0.05, 0.96)
            end
            if ns.IsBorderlessUI and ns.IsBorderlessUI() then
                alertBanner:SetBackdropBorderColor(0, 0, 0, 0)
            else
                alertBanner:SetBackdropBorderColor(1.0, 0.22, 0.22, 1.0)
            end
            alertBanner:Show()
        elseif inc then
            alertBanner.iconTex:SetTexture(inc.icon or "Interface\\Icons\\Spell_Nature_Rejuvenation")
            if inc.kind == "CAST" then
                alertBanner.titleText:SetText("|cff44ffddHEAL INCOMING! STAY PUT!|r")
            elseif inc.kind == "COMBAT_HEAL" then
                alertBanner.titleText:SetText("|cff44ffddHEALER HEALING YOU! STAY PUT!|r")
            elseif inc.kind == "HOT" then
                alertBanner.titleText:SetText("|cff44ffddHEALER HoT ACTIVE!|r")
            else
                alertBanner.titleText:SetText("|cff44ffddBEING HEALED! STAY PUT!|r")
            end
            alertBanner.subText:SetText("|cffccffee" .. FormatIncomingHealSubtext(inc, false) .. "|r")
            alertBanner:SetBackdropColor(0.04, 0.34, 0.32, 0.96)
            if ns.IsBorderlessUI and ns.IsBorderlessUI() then
                alertBanner:SetBackdropBorderColor(0, 0, 0, 0)
            else
                alertBanner:SetBackdropBorderColor(0.25, 1.0, 0.85, 1.0)
            end
            alertBanner:Show()
        else
            alertBanner:Hide()
        end
    end
end

function OneButton.TriggerAlertPreview()
    local now = (type(GetTime) == "function" and GetTime()) or 0
    alertPreviewStart = now
    alertPreviewUntil = now + 8.0
    ns.Print("Showing 8-second live Alert Banner preview right above your HUD (4s |cffff4444Health Warning|r -> 4s |cff44ffddHealer Alert|r)!")
    UpdateStatusIndicators()
end

local BACKDROP_HUD = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local BACKDROP_HUD_BTN = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 8, edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}
local BACKDROP_COACH = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 10, edgeSize = 8,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

function OneButton.ApplyStyle()
    if not hudFrame then return end
    ns.ApplyBackdropStyle(hudFrame, BACKDROP_HUD, 0.08, 0.09, 0.12, 0.92, 0.78, 0.61, 0.43, 0.95)
    for i = 1, 4 do
        if buttons[i] then
            ns.ApplyBackdropStyle(buttons[i], BACKDROP_HUD_BTN, 0.14, 0.14, 0.18, 1, 0.78, 0.61, 0.43, 0.9)
        end
    end
    if alertBanner then
        ns.ApplyBackdropStyle(alertBanner, BACKDROP_COACH, 0.04, 0.34, 0.32, 0.96, 0.25, 1.0, 0.85, 1.0)
    end
    if hudFrame.nextRow then
        ns.ApplyBackdropStyle(hudFrame.nextRow, BACKDROP_COACH, 0.06, 0.07, 0.10, 0.90, 0.38, 0.32, 0.24, 0.80)
        UpdateStatusIndicators()
    end
end

function OneButton.RefreshSecureButtons()
    if not hudFrame then return end
    if InCombatLockdown and InCombatLockdown() then
        pendingRebuild = true
        return
    end
    pendingRebuild = false

    local defs = OneButton.BuildMacroTexts()
    local slotKeys = OneButton.IsBrainOffMode()
        and { "ALL", "PROC", "TAUNT", "SAVE" }
        or  { "ST",  "AOE",  "TAUNT", "SAVE" }

    for i = 1, 4 do
        local def = defs[slotKeys[i]]
        local btn = buttons[i]
        if btn and def then
            btn:SetAttribute("type", "macro")
            btn:SetAttribute("macrotext", def.macro)
            btn.iconTex:SetTexture(def.icon)
            btn.labelText:SetText(def.label)
            btn.tooltipTitle = def.tooltipTitle
            btn.tooltipLines = def.tooltipLines
        end
    end
end

function OneButton.ApplyAlpha()
    if not hudFrame then return end
    local a = (ns.db and ns.db.combat and ns.db.combat.hudAlpha) or 1.0
    if ns.ClampAlpha then
        a = ns.ClampAlpha(a, 0.2)
    end
    hudFrame:SetAlpha(a)
    if alertBanner then
        alertBanner:SetAlpha(math.max(0.85, a))
    end
end

function OneButton.ForceRefreshCoach()
    UpdateStatusIndicators()
end

function OneButton.ApplySettings()
    if not hudFrame then return end
    OneButton.ApplyAlpha()
    OneButton.ApplyStyle()
    if InCombatLockdown and InCombatLockdown() then
        pendingRebuild = true
        UpdateStatusIndicators()
        return
    end

    local c = ns.db.combat
    if ns.db.enabled and c.showHUD then
        hudFrame:Show()
    else
        hudFrame:Hide()
        if alertBanner then alertBanner:Hide() end
    end

    local compactPad = ns.IsGamepadActive() and ns.db.gamepad and ns.db.gamepad.compactStatusHUD
    for i = 1, 4 do
        if buttons[i] then
            if compactPad then buttons[i]:Hide() else buttons[i]:Show() end
        end
    end

    if compactPad then
        hudFrame:SetSize(284, 80)
        hudFrame.hpBar:ClearAllPoints()
        hudFrame.hpBar:SetPoint("TOPLEFT", hudFrame, "TOPLEFT", 8, -8)
    else
        hudFrame:SetSize(284, 130)
        hudFrame.hpBar:ClearAllPoints()
        hudFrame.hpBar:SetPoint("TOPLEFT", hudFrame, "TOPLEFT", 8, -58)
    end

    hudFrame:SetScale(c.hudScale or 1.0)
    if alertBanner then
        alertBanner:SetScale(c.hudScale or 1.0)
    end
    hudFrame:SetMovable(not c.lockHUD)
    OneButton.RefreshSecureButtons()
    UpdateStatusIndicators()
end

function OneButton.ResetPosition()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Leave combat before resetting HUD position.|r")
        return
    end
    ns.db.combat.hudPoint = "CENTER"
    ns.db.combat.hudRelPoint = "CENTER"
    ns.db.combat.hudX = 0
    ns.db.combat.hudY = -180
    if hudFrame then
        hudFrame:ClearAllPoints()
        hudFrame:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
    end
end

local function CreateHUD()
    if hudFrame then return end

    local f = CreateFrame("Frame", "HumanTankEasyModeHUD", UIParent, "BackdropTemplate")
    f:SetSize(284, 130)
    f:SetPoint(ns.db.combat.hudPoint or "CENTER", UIParent, ns.db.combat.hudRelPoint or ns.db.combat.hudPoint or "CENTER", ns.db.combat.hudX or 0, ns.db.combat.hudY or -180)
    ns.ApplyBackdropStyle(f, BACKDROP_HUD, 0.08, 0.09, 0.12, 0.92, 0.78, 0.61, 0.43, 0.95)

    for i = 1, 4 do
        local btn = CreateFrame("Button", "HTEM_Btn" .. i, f, "SecureActionButtonTemplate,BackdropTemplate")
        btn:SetSize(62, 46)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", 8 + (i - 1) * 68, -8)
        btn:RegisterForClicks("AnyUp", "AnyDown")
        ns.ApplyBackdropStyle(btn, BACKDROP_HUD_BTN, 0.14, 0.14, 0.18, 1, 0.78, 0.61, 0.43, 0.9)

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(26, 26)
        icon:SetPoint("TOP", btn, "TOP", 0, -4)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        btn.iconTex = icon

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(btn)
        hl:SetColorTexture(1, 0.85, 0.5, 0.18)

        local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("BOTTOM", btn, "BOTTOM", 0, 3)
        btn.labelText = lbl

        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.tooltipTitle or "Tank Button", 0.78, 0.61, 0.43)
            if self.tooltipLines then
                for j = 1, #self.tooltipLines do
                    GameTooltip:AddLine(self.tooltipLines[j], 1, 1, 1, true)
                end
            end
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        buttons[i] = btn
    end

    ns.MakeFrameDraggable(f, {
        canDragFn = function()
            if InCombatLockdown and InCombatLockdown() then return false end
            local unlocked = not (ns.db and ns.db.combat and ns.db.combat.lockHUD)
            local shiftHeld = (type(IsShiftKeyDown) == "function") and IsShiftKeyDown()
            return unlocked or shiftHeld
        end,
        onSavePos = function(pt, relPt, x, y)
            ns.db.combat.hudPoint = pt
            ns.db.combat.hudRelPoint = relPt
            ns.db.combat.hudX = x
            ns.db.combat.hudY = y
        end,
        onRightClick = function()
            if ns.GUI and ns.GUI.Toggle then
                ns.GUI.Toggle()
            end
        end,
        extraDragTargets = buttons,
    })

    local hpBar = CreateFrame("StatusBar", nil, f)
    hpBar:SetSize(268, 9)
    hpBar:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -72)
    hpBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    hpBar:SetStatusBarColor(0.18, 0.78, 0.28, 1)
    hpBar:SetFrameLevel((f.GetFrameLevel and f:GetFrameLevel() or 1) + 2)
    local hpBg = f:CreateTexture(nil, "BACKGROUND")
    hpBg:SetAllPoints(hpBar)
    hpBg:SetColorTexture(0.05, 0.12, 0.05, 0.9)
    f.hpBar = hpBar

    -- Translucent Cyan Incoming-Heal Preview Bar between hpBg and hpBar fill
    local incHealBar = CreateFrame("StatusBar", nil, f)
    incHealBar:SetAllPoints(hpBar)
    incHealBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    incHealBar:SetStatusBarColor(0.25, 0.95, 0.85, 0.75)
    incHealBar:SetFrameLevel((f.GetFrameLevel and f:GetFrameLevel() or 1) + 1)
    incHealBar:Hide()
    f.incHealBar = incHealBar

    local rageBar = CreateFrame("StatusBar", nil, f)
    rageBar:SetSize(268, 7)
    rageBar:SetPoint("TOPLEFT", hpBar, "BOTTOMLEFT", 0, -2)
    rageBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    rageBar:SetStatusBarColor(0.85, 0.18, 0.18, 1)
    local rageBg = rageBar:CreateTexture(nil, "BACKGROUND")
    rageBg:SetAllPoints(rageBar)
    rageBg:SetColorTexture(0.16, 0.04, 0.04, 0.9)
    f.rageBar = rageBar

    -- Live Priority Tank Coach 2-Line Box (Zero Horizontal Overlap at Any UI Scale!)
    local nextRow = CreateFrame("Frame", nil, f, "BackdropTemplate")
    nextRow:SetSize(268, 34)
    nextRow:SetPoint("TOPLEFT", rageBar, "BOTTOMLEFT", 0, -3)
    ns.ApplyBackdropStyle(nextRow, BACKDROP_COACH, 0.06, 0.07, 0.10, 0.90, 0.38, 0.32, 0.24, 0.80)
    f.nextRow = nextRow

    local nextIcon = nextRow:CreateTexture(nil, "ARTWORK")
    nextIcon:SetSize(24, 24)
    nextIcon:SetPoint("LEFT", nextRow, "LEFT", 5, 0)
    nextIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.nextIcon = nextIcon

    local nextText = nextRow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nextText:SetPoint("TOPLEFT", nextIcon, "TOPRIGHT", 6, 0)
    nextText:SetPoint("TOPRIGHT", nextRow, "TOPRIGHT", -6, -4)
    nextText:SetJustifyH("LEFT")
    if nextText.SetWordWrap then nextText:SetWordWrap(false) end
    f.nextText = nextText

    local lastText = nextRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lastText:SetPoint("BOTTOMLEFT", nextIcon, "BOTTOMRIGHT", 6, 0)
    lastText:SetPoint("BOTTOMRIGHT", nextRow, "BOTTOMRIGHT", -6, 4)
    lastText:SetJustifyH("LEFT")
    if lastText.SetWordWrap then lastText:SetWordWrap(false) end
    f.lastText = lastText

    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOM", f, "BOTTOM", 0, 5)
    f.statusText = statusText

    -- Dedicated High-Visibility Floating Alert Banner Directly Above HUD (Health Warnings + Healer Alerts!)
    local banner = CreateFrame("Frame", "HumanTankAlertBanner", UIParent, "BackdropTemplate")
    banner:SetSize(304, 40)
    banner:SetPoint("BOTTOM", f, "TOP", 0, 6)
    banner:SetFrameStrata("HIGH")
    ns.ApplyBackdropStyle(banner, BACKDROP_COACH, 0.04, 0.34, 0.32, 0.96, 0.25, 1.0, 0.85, 1.0)
    banner:Hide()

    local bIcon = banner:CreateTexture(nil, "ARTWORK")
    bIcon:SetSize(28, 28)
    bIcon:SetPoint("LEFT", banner, "LEFT", 6, 0)
    bIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    banner.iconTex = bIcon

    local bTitle = banner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bTitle:SetPoint("TOPLEFT", bIcon, "TOPRIGHT", 7, -1)
    bTitle:SetPoint("TOPRIGHT", banner, "TOPRIGHT", -6, -5)
    bTitle:SetJustifyH("LEFT")
    if bTitle.SetWordWrap then bTitle:SetWordWrap(false) end
    banner.titleText = bTitle

    local bSub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bSub:SetPoint("BOTTOMLEFT", bIcon, "BOTTOMRIGHT", 7, 1)
    bSub:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT", -6, 5)
    bSub:SetJustifyH("LEFT")
    if bSub.SetWordWrap then bSub:SetWordWrap(false) end
    banner.subText = bSub

    alertBanner = banner
    OneButton.alertBanner = banner

    hudFrame = f
    OneButton.hudFrame = f
    OneButton.ApplySettings()

    if not rotationTicker and C_Timer and type(C_Timer.NewTicker) == "function" then
        rotationTicker = C_Timer.NewTicker(0.25, function()
            if hudFrame and hudFrame:IsShown() then
                UpdateStatusIndicators()
            end
        end)
    end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
local unitEventFrame = CreateFrame("Frame")
unitEventFrame:RegisterUnitEvent("UNIT_HEALTH", "player")
unitEventFrame:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
unitEventFrame:RegisterUnitEvent("UNIT_HEAL_PREDICTION", "player")
unitEventFrame:RegisterUnitEvent("UNIT_AURA", "player")
unitEventFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
unitEventFrame:RegisterUnitEvent("UNIT_MAXPOWER", "player")
unitEventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(unitEventFrame.RegisterUnitEvent, unitEventFrame, "UNIT_COMBAT", "player")
unitEventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        OnPlayerSpellCastSucceeded(arg3)
    elseif event == "UNIT_COMBAT" then
        OnPlayerUnitCombat(arg2, arg3, arg4)
    end
    UpdateStatusIndicators()
end)

local targetCastFrame = CreateFrame("Frame")
targetCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_START", "target")
targetCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "target")
targetCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "target")
targetCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "target")
targetCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "target")
targetCastFrame:SetScript("OnEvent", UpdateStatusIndicators)

-- Instant 0ms party healer cast listeners (party1..4)
local partyCastFrame1 = CreateFrame("Frame")
partyCastFrame1:RegisterUnitEvent("UNIT_SPELLCAST_START", "party1", "party2")
partyCastFrame1:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "party1", "party2")
partyCastFrame1:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "party1", "party2")
partyCastFrame1:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "party1", "party2")
partyCastFrame1:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "party1", "party2")
partyCastFrame1:SetScript("OnEvent", UpdateStatusIndicators)

local partyCastFrame2 = CreateFrame("Frame")
partyCastFrame2:RegisterUnitEvent("UNIT_SPELLCAST_START", "party3", "party4")
partyCastFrame2:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "party3", "party4")
partyCastFrame2:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "party3", "party4")
partyCastFrame2:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "party3", "party4")
partyCastFrame2:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "party3", "party4")
partyCastFrame2:SetScript("OnEvent", UpdateStatusIndicators)

ns.RegisterCallback("PLAYER_LOGIN", function()
    OneButton.RefreshBagPotions()
    OneButton.RefreshMacroBindings()
    CreateHUD()
    OneButton.MigrateLegacyMacros()
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(1.0, function()
            OneButton.RefreshMacroBindings()
            UpdateStatusIndicators()
        end)
        C_Timer.After(3.5, function()
            OneButton.WarnIfMissingHealingItems("LOGIN")
        end)
    end
end)

local function OnBindingsOrBarsChanged()
    OneButton.RefreshMacroBindings()
    if hudFrame and hudFrame:IsShown() then
        UpdateStatusIndicators()
    end
    if ns.GUI and ns.GUI.RefreshAll then
        ns.GUI.RefreshAll()
    end
end

ns.RegisterCallback("ACTIONBAR_SLOT_CHANGED", OnBindingsOrBarsChanged)
ns.RegisterCallback("UPDATE_BINDINGS", OnBindingsOrBarsChanged)
ns.RegisterCallback("UPDATE_BONUS_ACTIONBAR", OnBindingsOrBarsChanged)
ns.RegisterCallback("ACTIONBAR_PAGE_CHANGED", OnBindingsOrBarsChanged)
ns.RegisterCallback("CVAR_UPDATE", function(_, cvarName)
    if type(cvarName) == "string" and string.sub(cvarName, 1, 14) == "GamePadEmulate" then
        OnBindingsOrBarsChanged()
    end
end)
ns.RegisterCallback("BAG_UPDATE_DELAYED", function()
    local prevPot = cachedBagPotion and cachedBagPotion.name
    local prevStone = cachedBagHealthstone and cachedBagHealthstone.name
    local prevBand = cachedBagBandage and cachedBagBandage.name
    OneButton.RefreshBagPotions()
    local newPot = cachedBagPotion and cachedBagPotion.name
    local newStone = cachedBagHealthstone and cachedBagHealthstone.name
    local newBand = cachedBagBandage and cachedBagBandage.name
    -- Auto-update HEAL & SAVE macros in /macro when your best bag potion/healthstone/bandage changes!
    if (prevPot ~= newPot or prevStone ~= newStone or prevBand ~= newBand) and not (InCombatLockdown and InCombatLockdown()) then
        if type(GetMacroIndexByName) == "function" and type(EditMacro) == "function" then
            local defs = OneButton.BuildMacroTexts()
            local healIdx = FindExistingMacroIndex(defs.HUMAN)
            if healIdx and healIdx > 0 then
                EditMacro(healIdx, defs.HUMAN.name, defs.HUMAN.macroIcon or "INV_MISC_QUESTIONMARK", string.sub(defs.HUMAN.macro, 1, 255))
            end
            local saveIdx = FindExistingMacroIndex(defs.SAVE)
            if saveIdx and saveIdx > 0 then
                EditMacro(saveIdx, defs.SAVE.name, defs.SAVE.macroIcon or "INV_MISC_QUESTIONMARK", string.sub(defs.SAVE.macro, 1, 255))
            end
        end
    end
    if hudFrame and hudFrame:IsShown() then
        UpdateStatusIndicators()
    end
    if ns.GUI and ns.GUI.RefreshAll then
        ns.GUI.RefreshAll()
    end
end)
ns.RegisterCallback("MERCHANT_SHOW", function()
    local now = (type(GetTime) == "function" and GetTime()) or 0
    if ns.QoL and ns.QoL._lastAutoBoughtTime and (now - ns.QoL._lastAutoBoughtTime) < 2 then
        return
    end
    OneButton.WarnIfMissingHealingItems("VENDOR")
end)
ns.RegisterCallback("ZONE_CHANGED_NEW_AREA", function()
    if not (InCombatLockdown and InCombatLockdown()) then
        OneButton.WarnIfMissingHealingItems("ZONE")
    end
end)
ns.RegisterCallback("GROUP_ROSTER_UPDATE", function()
    if not (InCombatLockdown and InCombatLockdown()) then
        OneButton.WarnIfMissingHealingItems("GROUP")
    end
end)
ns.RegisterCallback("PLAYER_REGEN_DISABLED", function()
    hpSamples = {}
    recentWounds = {}
    lastWoundTime = 0
    if type(UnitHealth) == "function" and type(UnitHealthMax) == "function" then
        SyncExactPlayerHealth(UnitHealth("player"), UnitHealthMax("player"))
    end
    UpdateStatusIndicators()
end)
ns.RegisterCallback("PLAYER_REGEN_ENABLED", function()
    seqIndex = 1
    lastSeqAdvanceTime = 0
    hpSamples = {}
    recentWounds = {}
    lastWoundTime = 0
    if type(UnitHealth) == "function" and type(UnitHealthMax) == "function" then
        SyncExactPlayerHealth(UnitHealth("player"), UnitHealthMax("player"))
    end
    if hadHealingItemsBefore then
        hadHealingItemsBefore = false
        OneButton.WarnIfMissingHealingItems("DEPLETED")
    end
    if pendingRebuild then OneButton.ApplySettings() end
    UpdateStatusIndicators()
end)
ns.RegisterCallback("PLAYER_TARGET_CHANGED", UpdateStatusIndicators)
ns.RegisterCallback("UNIT_THREAT_SITUATION_UPDATE", UpdateStatusIndicators)
ns.RegisterCallback("UNIT_THREAT_LIST_UPDATE", UpdateStatusIndicators)
ns.RegisterCallback("UPDATE_SHAPESHIFT_FORM", function()
    OneButton.RefreshMacroBindings()
    UpdateStatusIndicators()
end)
ns.RegisterCallback("PLAYER_EQUIPMENT_CHANGED", UpdateStatusIndicators)
ns.RegisterCallback("SPELLS_CHANGED", function() OneButton.RefreshSecureButtons() end)
ns.RegisterCallback("PLAYER_LEVEL_UP", function()
    if C_Timer and C_Timer.After then
        C_Timer.After(1.0, function() OneButton.RefreshSecureButtons() end)
    else
        OneButton.RefreshSecureButtons()
    end
end)
