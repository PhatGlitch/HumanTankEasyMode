local _, ns = ...

local LootCompare = {}
ns.LootCompare = LootCompare

--------------------------------------------------------------------------------
-- Equipment Slot Mapping
--------------------------------------------------------------------------------
local EQUIP_LOC_SLOTS = {
    INVTYPE_HEAD           = { 1 },
    INVTYPE_NECK           = { 2 },
    INVTYPE_SHOULDER       = { 3 },
    INVTYPE_CHEST          = { 5 },
    INVTYPE_ROBE           = { 5 },
    INVTYPE_WAIST          = { 6 },
    INVTYPE_LEGS           = { 7 },
    INVTYPE_FEET           = { 8 },
    INVTYPE_WRIST          = { 9 },
    INVTYPE_HAND           = { 10 },
    INVTYPE_FINGER         = { 11, 12 },
    INVTYPE_TRINKET        = { 13, 14 },
    INVTYPE_CLOAK          = { 15 },
    INVTYPE_WEAPON         = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_SHIELD         = { 17 },
    INVTYPE_RANGED         = { 18 },
    INVTYPE_RANGEDRIGHT    = { 18 },
    INVTYPE_THROWN         = { 18 },
}

local ARMOR_SUBTYPES_BAD_FOR_TANK = {
    ["Cloth"] = true,
    ["Leather"] = true,
}

--------------------------------------------------------------------------------
-- Active Weights Helper
--------------------------------------------------------------------------------
function LootCompare.GetActiveWeights()
    local presetKey = (ns.db and ns.db.loot and ns.db.loot.preset) or "BALANCED"
    if presetKey == "CUSTOM" and ns.db and ns.db.loot and ns.db.loot.customWeights then
        return ns.db.loot.customWeights, "Custom Weights"
    end
    local preset = ns.Data.LootPresets[presetKey] or ns.Data.LootPresets.BALANCED
    return preset.weights, preset.label
end

--------------------------------------------------------------------------------
-- WoW: Forever 16001 Tooltip-Based Stat Scanner (GetItemStats is nil on Forever)
--------------------------------------------------------------------------------
local function ParseLineIntoStats(text, stats)
    if type(text) ~= "string" or ns.IsSecret(text) or text == "" then
        return
    end
    -- Strip color codes if present
    local clean = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    clean = string.gsub(clean, "|r", "")

    local n

    -- Primary stats: "+12 Stamina", "+8 Strength", "+10 Agility"
    n = tonumber(string.match(clean, "^%+(%d+)%s+Stamina"))
    if n then stats.STAMINA = (stats.STAMINA or 0) + n; return end

    n = tonumber(string.match(clean, "^%+(%d+)%s+Strength"))
    if n then stats.STRENGTH = (stats.STRENGTH or 0) + n; return end

    n = tonumber(string.match(clean, "^%+(%d+)%s+Agility"))
    if n then stats.AGILITY = (stats.AGILITY or 0) + n; return end

    -- Base Armor: "245 Armor"
    n = tonumber(string.match(clean, "^(%d+)%s+Armor$"))
    if n then stats.ARMOR = (stats.ARMOR or 0) + n; return end
    n = tonumber(string.match(clean, "^%+(%d+)%s+Armor"))
    if n then stats.ARMOR = (stats.ARMOR or 0) + n; return end

    -- Shield Base Block Value: "18 Block"
    n = tonumber(string.match(clean, "^(%d+)%s+Block$"))
    if n then stats.BLOCK_VALUE = (stats.BLOCK_VALUE or 0) + n; return end

    -- Weapon DPS: "(28.5 damage per second)"
    n = tonumber(string.match(clean, "%(([%d%.]+)%s+damage per second%)"))
    if n then stats.WEAPON_DPS = (stats.WEAPON_DPS or 0) + n; return end

    -- Defense (Classic & Forever wording)
    n = tonumber(string.match(clean, "Defense%s*%+(%d+)")) or tonumber(string.match(clean, "^%+(%d+)%s+Defense"))
    if n then stats.DEFENSE = (stats.DEFENSE or 0) + n; return end
    n = tonumber(string.match(clean, "defense rating by (%d+)"))
    if n then stats.DEFENSE = (stats.DEFENSE or 0) + (n * 0.65); return end

    -- Block Value equip line
    n = tonumber(string.match(clean, "block value of your shield by (%d+)")) or tonumber(string.match(clean, "^%+(%d+)%s+Block Value"))
    if n then stats.BLOCK_VALUE = (stats.BLOCK_VALUE or 0) + n; return end

    -- Block Chance
    n = tonumber(string.match(clean, "chance to block.-by ([%d%.]+)%%")) or tonumber(string.match(clean, "^%+([%d%.]+)%%%s+Block"))
    if n then stats.BLOCK_CHANCE = (stats.BLOCK_CHANCE or 0) + n; return end

    -- Dodge
    n = tonumber(string.match(clean, "chance to dodge.-by ([%d%.]+)%%")) or tonumber(string.match(clean, "^%+([%d%.]+)%%%s+Dodge"))
    if n then stats.DODGE = (stats.DODGE or 0) + n; return end

    -- Parry
    n = tonumber(string.match(clean, "chance to parry.-by ([%d%.]+)%%")) or tonumber(string.match(clean, "^%+([%d%.]+)%%%s+Parry"))
    if n then stats.PARRY = (stats.PARRY or 0) + n; return end

    -- Hit Chance
    n = tonumber(string.match(clean, "chance to hit.-by ([%d%.]+)%%")) or tonumber(string.match(clean, "^%+([%d%.]+)%%%s+Hit"))
    if n then stats.HIT = (stats.HIT or 0) + n; return end

    -- Expertise (WoW: Forever 1.60.1 native wording: "Reduces the chance for your attacks to be dodged or parried by X%")
    n = tonumber(string.match(clean, "dodged or parried.-by ([%d%.]+)%%?"))
        or tonumber(string.match(clean, "([%d%.]+)%%%s+reduced chance to be dodged or parried"))
        or tonumber(string.match(clean, "expertise by ([%d%.]+)"))
        or tonumber(string.match(clean, "Expertise%s*%+([%d%.]+)"))
        or tonumber(string.match(clean, "^%+([%d%.]+)%%?%s+Expertise"))
    if n then stats.EXPERTISE = (stats.EXPERTISE or 0) + n; return end

    -- Critical Strike
    n = tonumber(string.match(clean, "critical strike.-by ([%d%.]+)%%")) or tonumber(string.match(clean, "^%+([%d%.]+)%%%s+Critical Strike"))
    if n then stats.CRIT = (stats.CRIT or 0) + n; return end

    -- Attack Power
    n = tonumber(string.match(clean, "%+(%d+)%s+Attack Power")) or tonumber(string.match(clean, "attack power by (%d+)"))
    if n then stats.ATTACK_POWER = (stats.ATTACK_POWER or 0) + n; return end

    -- Haste
    n = tonumber(string.match(clean, "attack speed by ([%d%.]+)%%")) or tonumber(string.match(clean, "haste.-by ([%d%.]+)%%"))
    if n then stats.HASTE = (stats.HASTE or 0) + n; return end
end

function LootCompare.ScanItemStats(itemLink)
    local stats = {}
    if not itemLink or ns.IsSecret(itemLink) then
        return stats
    end

    -- Primary WoW: Forever 16001 path: C_TooltipInfo.GetHyperlink
    if C_TooltipInfo and type(C_TooltipInfo.GetHyperlink) == "function" then
        local data = C_TooltipInfo.GetHyperlink(itemLink)
        if data and data.lines then
            for i = 1, #data.lines do
                local line = data.lines[i]
                if line then
                    if line.leftText then
                        ParseLineIntoStats(line.leftText, stats)
                    end
                    if line.rightText then
                        ParseLineIntoStats(line.rightText, stats)
                    end
                end
            end
        end
    elseif C_Item and type(C_Item.GetItemStats) == "function" then
        -- Fallback if a client build provides C_Item.GetItemStats
        local raw = C_Item.GetItemStats(itemLink)
        if type(raw) == "table" then
            stats.STAMINA      = raw["ITEM_MOD_STAMINA_SHORT"] or 0
            stats.STRENGTH     = raw["ITEM_MOD_STRENGTH_SHORT"] or 0
            stats.AGILITY      = raw["ITEM_MOD_AGILITY_SHORT"] or 0
            stats.ARMOR        = raw["RESISTANCE0_NAME"] or 0
            stats.DEFENSE      = raw["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"] or 0
            stats.BLOCK_VALUE  = raw["ITEM_MOD_BLOCK_VALUE_SHORT"] or 0
            stats.DODGE        = raw["ITEM_MOD_DODGE_RATING_SHORT"] or 0
            stats.PARRY        = raw["ITEM_MOD_PARRY_RATING_SHORT"] or 0
            stats.HIT          = raw["ITEM_MOD_HIT_RATING_SHORT"] or 0
            stats.EXPERTISE    = raw["ITEM_MOD_EXPERTISE_RATING_SHORT"] or 0
            stats.CRIT         = raw["ITEM_MOD_CRIT_RATING_SHORT"] or 0
            stats.ATTACK_POWER = raw["ITEM_MOD_ATTACK_POWER_SHORT"] or 0
            stats.HASTE        = raw["ITEM_MOD_HASTE_RATING_SHORT"] or 0
        end
    end

    return stats
end

function LootCompare.ScoreItem(itemLink)
    if not itemLink or ns.IsSecret(itemLink) then
        return nil
    end
    if not (C_Item and type(C_Item.GetItemInfo) == "function") then
        return nil
    end

    local itemName, _, itemQuality, itemLevel, itemMinLevel, itemType, itemSubType, _, equipLoc = C_Item.GetItemInfo(itemLink)
    if not itemName or ns.IsSecret(itemName) then
        return nil
    end
    if not equipLoc or equipLoc == "" then
        return nil
    end

    -- Handle 2H weapons cleanly with tank advice
    if equipLoc == "INVTYPE_2HWEAPON" then
        return {
            isTwoHand = true,
            itemName = itemName,
            equipLoc = equipLoc,
            score = 0,
            advice = "2H Weapon — Great for solo quests, but equip 1H + Shield to tank!",
        }
    end

    local slots = EQUIP_LOC_SLOTS[equipLoc]
    if not slots then
        return nil
    end

    -- Skip non-wearable armor types for tanking (still warn clearly)
    local armorWarning = nil
    if itemType == "Armor" and ARMOR_SUBTYPES_BAD_FOR_TANK[itemSubType] then
        armorWarning = "Warning: " .. tostring(itemSubType) .. " armor (low Armor for Tanking!)"
    elseif itemType == "Armor" and itemSubType == "Mail" and ns.SafeNumber(UnitLevel("player"), 1) >= 40 then
        armorWarning = "Tip: You can wear Plate at Lv 40+ for much higher Armor."
    end

    local stats = LootCompare.ScanItemStats(itemLink)
    local weights, presetLabel = LootCompare.GetActiveWeights()

    local score = 0
    for statKey, val in pairs(stats) do
        local w = weights[statKey] or 0
        score = score + (val * w)
    end

    -- Penalize Cloth/Leather heavily so it doesn't show false upgrades over Mail/Plate
    if itemType == "Armor" and ARMOR_SUBTYPES_BAD_FOR_TANK[itemSubType] then
        score = score * 0.45
    end

    -- Contextual Human Warrior Tank advice
    local advice = armorWarning
    if not advice then
        if equipLoc == "INVTYPE_SHIELD" and (stats.BLOCK_VALUE or 0) > 0 then
            advice = "Shield Block Value directly boosts Shield Slam threat!"
        elseif (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND") then
            advice = "Human Ruthless (+1% Crit) works with ALL 1H weapon types in Forever!"
        elseif equipLoc == "INVTYPE_WAIST" then
            advice = "Forever Tip: Blacksmiths can upgrade belts with Silver/Iron/Mithril/Arcanite Belt Buckles!"
        elseif (stats.EXPERTISE or 0) > 0 or (stats.HIT or 0) > 0 then
            advice = "Hit (8% cap) & Expertise (6.5% cap) = rock-solid snap aggro!"
        end
    end

    return {
        score = score,
        stats = stats,
        slots = slots,
        equipLoc = equipLoc,
        itemName = itemName,
        itemQuality = itemQuality,
        itemLevel = itemLevel,
        itemMinLevel = itemMinLevel,
        itemSubType = itemSubType,
        presetLabel = presetLabel,
        advice = advice,
    }
end

--------------------------------------------------------------------------------
-- Compare Candidate Item Against Currently Equipped Slot(s)
--------------------------------------------------------------------------------
function LootCompare.CompareToEquipped(itemLink)
    local cand = LootCompare.ScoreItem(itemLink)
    if not cand then
        return nil
    end
    if cand.isTwoHand then
        return cand
    end

    -- Compare against the weakest currently equipped item in matching slot(s)
    local bestRefScore = nil
    local refLink = nil
    local isSameItem = false

    for i = 1, #cand.slots do
        local slotId = cand.slots[i]
        local eqLink = GetInventoryItemLink("player", slotId)
        if not eqLink or ns.IsSecret(eqLink) then
            -- Empty slot! Instant huge upgrade
            bestRefScore = 0
            refLink = nil
            break
        else
            if eqLink == itemLink then
                isSameItem = true
            end
            local eqRes = LootCompare.ScoreItem(eqLink)
            local eqScore = (eqRes and eqRes.score) or 0
            if bestRefScore == nil or eqScore < bestRefScore then
                bestRefScore = eqScore
                refLink = eqLink
            end
        end
    end

    bestRefScore = bestRefScore or 0
    local diff = cand.score - bestRefScore
    local pct = 0
    if bestRefScore > 0 then
        pct = (diff / bestRefScore) * 100
    elseif cand.score > 0 then
        pct = 100
    end

    cand.equippedScore = bestRefScore
    cand.equippedLink = refLink
    cand.diff = diff
    cand.pct = pct
    cand.isEquipped = isSameItem
    return cand
end

--------------------------------------------------------------------------------
-- Safe Post-Call Tooltip Hook (Modern Forever 16001 TooltipDataProcessor)
--------------------------------------------------------------------------------
local function OnTooltipItem(tooltip, data)
    if not ns.db or not ns.db.enabled or not ns.db.loot or not ns.db.loot.enabled then
        return
    end
    if not tooltip or type(tooltip.AddLine) ~= "function" then
        return
    end

    -- Obtain item link safely
    local itemLink = nil
    if data and data.hyperlink and not ns.IsSecret(data.hyperlink) then
        itemLink = data.hyperlink
    elseif type(tooltip.GetItem) == "function" then
        local _, link = tooltip:GetItem()
        if link and not ns.IsSecret(link) then
            itemLink = link
        end
    end
    if not itemLink then
        return
    end

    -- Guard against duplicate lines when tooltip reskinners (PrettyTooltip, Pawn, etc.) refresh tooltips
    if type(tooltip.GetName) == "function" and type(tooltip.NumLines) == "function" then
        local tName = tooltip:GetName()
        if tName and not ns.IsSecret(tName) then
            local nLines = ns.SafeNumber(tooltip:NumLines(), 0)
            for i = 1, nLines do
                local fs = _G[tName .. "TextLeft" .. i]
                if fs and type(fs.GetText) == "function" then
                    local txt = fs:GetText()
                    if type(txt) == "string" and not ns.IsSecret(txt) and string.find(txt, "%[Human Tank%]") then
                        return
                    end
                end
            end
        end
    end

    local res = LootCompare.CompareToEquipped(itemLink)
    if not res then
        return
    end

    tooltip:AddLine(" ")
    if res.isTwoHand then
        tooltip:AddLine("|cffc79c6e[Human Tank]|r |cffffcc00" .. res.advice .. "|r", 1, 1, 1, true)
        return
    end

    local header = "|cffc79c6e[Human Tank]|r"
    if ns.db.loot.showScore then
        header = header .. string.format(" Score: |cffffffff%.1f|r", res.score)
    end

    if res.isEquipped then
        tooltip:AddLine(header .. "  |cff88ccff(Currently Equipped)|r")
    else
        local verdict
        if res.diff > 0.5 then
            if ns.db.loot.showPercent then
                verdict = string.format("|cff00ff66UPGRADE (+%.1f / +%.1f%%)|r", res.diff, res.pct)
            else
                verdict = string.format("|cff00ff66UPGRADE (+%.1f)|r", res.diff)
            end
        elseif res.diff < -0.5 then
            if ns.db.loot.showPercent then
                verdict = string.format("|cffff5555DOWNGRADE (%.1f / %.1f%%)|r", res.diff, res.pct)
            else
                verdict = string.format("|cffff5555DOWNGRADE (%.1f)|r", res.diff)
            end
        else
            verdict = "|cffffcc00SIDEGRADE (~0)|r"
        end
        tooltip:AddLine(header .. "  " .. verdict)
    end

    if ns.db.loot.showAdvice and res.advice then
        tooltip:AddLine("  |cffbbbbbb" .. res.advice .. "|r", 0.75, 0.75, 0.75, true)
    end
end

local tooltipHooked = false
local function HookTooltips()
    if tooltipHooked then return end
    if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipItem)
        tooltipHooked = true
    end
end

--------------------------------------------------------------------------------
-- Bag Upgrade Scanner (Finds Unequipped Tank Upgrades Sitting in Bags!)
--------------------------------------------------------------------------------
function LootCompare.ScanBags()
    local upgrades = {}
    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function") then
        return upgrades
    end

    local playerLv = ns.SafeNumber(UnitLevel("player"), 1)
    for bag = 0, 4 do
        local numSlots = ns.SafeNumber(C_Container.GetContainerNumSlots(bag), 0)
        for slot = 1, numSlots do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if link and not ns.IsSecret(link) then
                local res = LootCompare.CompareToEquipped(link)
                if res and not res.isTwoHand and not res.isEquipped and (res.diff or 0) > 1.0 then
                    local minLv = res.itemMinLevel or 0
                    if minLv <= playerLv then
                        table.insert(upgrades, {
                            bag = bag,
                            slot = slot,
                            link = link,
                            name = res.itemName,
                            equipLoc = res.equipLoc,
                            diff = res.diff,
                            pct = res.pct,
                            score = res.score,
                        })
                    end
                end
            end
        end
    end

    table.sort(upgrades, function(a, b)
        return a.diff > b.diff
    end)
    return upgrades
end

function LootCompare.ScanBagsToChat()
    local upgrades = LootCompare.ScanBags()
    if #upgrades == 0 then
        ns.Print("Bag Scan: Your equipped gear is already the best Tank gear in your bags!")
        return
    end
    ns.Print(string.format("Bag Scan found |cff00ff66%d Tank Upgrade(s)|r in your bags:", #upgrades))
    for i = 1, math.min(#upgrades, 8) do
        local u = upgrades[i]
        ns.Print(string.format("  %d. %s  |cff00ff66+%.1f (+%.1f%%)|r  (Bag %d, Slot %d)", i, u.link or u.name, u.diff, u.pct, u.bag, u.slot))
    end
end

function LootCompare.EquipBagUpgrades()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Cannot auto-equip gear during combat.|r Try again out of combat.")
        return 0
    end
    if not (C_Container and type(C_Container.UseContainerItem) == "function") then
        return 0
    end

    local upgrades = LootCompare.ScanBags()
    if #upgrades == 0 then
        ns.Print("Equip Upgrades: You are already wearing the best Tank gear in your bags!")
        return 0
    end

    local equippedSlots = {}
    local equippedCount = 0
    for i = 1, #upgrades do
        local u = upgrades[i]
        local key = u.equipLoc or tostring(i)
        if not equippedSlots[key] then
            equippedSlots[key] = true
            C_Container.UseContainerItem(u.bag, u.slot)
            equippedCount = equippedCount + 1
            ns.Print(string.format("Auto-equipped Tank upgrade: %s (|cff00ff66+%.1f / +%.1f%%|r)", u.link or u.name, u.diff, u.pct))
        end
    end
    return equippedCount
end

ns.RegisterCallback("PLAYER_LOGIN", function()
    HookTooltips()
end)
