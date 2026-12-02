local _, ns = ...

local Professions = {}
ns.Professions = Professions

local lastStoneWarn = 0
local lastMineralWarn = 0
local tooltipHooked = false

--------------------------------------------------------------------------------
-- 1. Live Mining & Blacksmithing Skill Detection (WoW: Forever 16001 Safe)
--------------------------------------------------------------------------------
function Professions.GetSkillInfo()
    local result = {
        mining = { known = false, cur = 0, max = 0, name = "Mining" },
        blacksmithing = { known = false, cur = 0, max = 0, name = "Blacksmithing" },
    }

    -- Modern API (WoW: Forever 16001 / 12.x engine)
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local ok, p1, p2, p3, p4, p5 = pcall(GetProfessions)
        if ok then
            local indices = { p1, p2, p3, p4, p5 }
            for i = 1, #indices do
                local idx = indices[i]
                if idx and not ns.IsSecret(idx) then
                    local ok2, name, _, skillLevel, maxSkillLevel = pcall(GetProfessionInfo, idx)
                    if ok2 and name and not ns.IsSecret(name) then
                        local lower = string.lower(name)
                        if lower == "mining" then
                            result.mining.known = true
                            result.mining.cur = ns.SafeNumber(skillLevel, 0)
                            result.mining.max = ns.SafeNumber(maxSkillLevel, 75)
                        elseif lower == "blacksmithing" then
                            result.blacksmithing.known = true
                            result.blacksmithing.cur = ns.SafeNumber(skillLevel, 0)
                            result.blacksmithing.max = ns.SafeNumber(maxSkillLevel, 75)
                        end
                    end
                end
            end
        end
    end

    -- Fallback for Classic-style skill lines if GetProfessions wasn't populated
    if (not result.mining.known or not result.blacksmithing.known)
        and type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local num = ns.SafeNumber(GetNumSkillLines(), 0)
        for i = 1, num do
            local ok, skillName, isHeader, _, skillRank, _, _, skillMaxRank = pcall(GetSkillLineInfo, i)
            if ok and skillName and not ns.IsSecret(skillName) and not isHeader then
                local lower = string.lower(skillName)
                if lower == "mining" and not result.mining.known then
                    result.mining.known = true
                    result.mining.cur = ns.SafeNumber(skillRank, 0)
                    result.mining.max = ns.SafeNumber(skillMaxRank, 75)
                elseif lower == "blacksmithing" and not result.blacksmithing.known then
                    result.blacksmithing.known = true
                    result.blacksmithing.cur = ns.SafeNumber(skillRank, 0)
                    result.blacksmithing.max = ns.SafeNumber(skillMaxRank, 75)
                end
            end
        end
    end

    -- Spellbook fallback (detects known Mining/BS even if skill API returns empty)
    if not result.mining.known and (ns.KnowsSpellByName("Smelting") or ns.KnowsSpellByName("Find Minerals")) then
        result.mining.known = true
    end
    if not result.blacksmithing.known and ns.KnowsSpellByName("Blacksmithing") then
        result.blacksmithing.known = true
    end

    return result
end

function Professions.GetCurrentMiningBracket(skill)
    skill = ns.SafeNumber(skill, 0)
    local list = ns.Data.MiningBrackets or {}
    for i = 1, #list do
        if skill >= list[i].minSkill and skill <= list[i].maxSkill then
            return list[i]
        end
    end
    return list[#list]
end

function Professions.GetCurrentBSStage(skill)
    skill = ns.SafeNumber(skill, 0)
    local list = ns.Data.BlacksmithingRoadmap or {}
    for i = 1, #list do
        if skill >= list[i].minSkill and skill <= list[i].maxSkill then
            return list[i]
        end
    end
    return list[#list]
end

function Professions.GetNextTrainerTip(kind, info)
    local trainers = ns.Data.AllianceProfTrainers and ns.Data.AllianceProfTrainers[kind]
    if not trainers then return nil end

    if not info.known then
        return "Learn " .. info.name .. " from " .. trainers[1].who .. " (" .. trainers[1].where .. ")"
    end

    if info.max < 150 and info.cur >= 50 then
        return "TRAIN JOURNEYMAN NOW! Visit " .. trainers[2].who .. " (" .. trainers[2].where .. ")"
    elseif info.max < 225 and info.cur >= 125 then
        return "TRAIN EXPERT NOW! Visit " .. trainers[3].who .. " (" .. trainers[3].where .. ")"
    elseif info.max < 300 and info.cur >= 200 then
        return "TRAIN ARTISAN NOW! Visit " .. trainers[4].who .. " (" .. trainers[4].where .. ")"
    elseif kind == "blacksmithing" and info.cur >= 200 and trainers[5] then
        return "Armorsmith Spec (Lv 40+): " .. trainers[5].who .. " (" .. trainers[5].where .. ")"
    end
    return nil
end

--------------------------------------------------------------------------------
-- 2. Main-Hand Weapon Type & Sharpening / Weightstone Detection
--------------------------------------------------------------------------------
function Professions.IsMainHandBlunt()
    local link = GetInventoryItemLink and GetInventoryItemLink("player", 16)
    if not link or ns.IsSecret(link) then
        return false
    end
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        local _, _, _, _, _, _, itemSubType = C_Item.GetItemInfo(link)
        if itemSubType and not ns.IsSecret(itemSubType) then
            local lower = string.lower(itemSubType)
            if string.find(lower, "mace", 1, true) or string.find(lower, "staff", 1, true) then
                return true
            end
        end
    end
    return false
end

function Professions.GetWeaponEnchantStatus()
    if type(GetWeaponEnchantInfo) ~= "function" then
        return { active = false, minutesLeft = 0 }
    end
    local ok, hasMH, mhExp = pcall(GetWeaponEnchantInfo)
    if not ok then
        return { active = false, minutesLeft = 0 }
    end
    local active = ns.SafeBool(hasMH, false)
    local ms = ns.SafeNumber(mhExp, 0)
    return {
        active = active,
        minutesLeft = active and math.max(1, math.ceil(ms / 60000)) or 0,
    }
end

function Professions.IsFindMineralsActive()
    if C_Minimap and type(C_Minimap.GetNumTrackingTypes) == "function" and type(C_Minimap.GetTrackingInfo) == "function" then
        local ok, count = pcall(C_Minimap.GetNumTrackingTypes)
        if ok and count and not ns.IsSecret(count) then
            for i = 1, count do
                local ok2, info = pcall(C_Minimap.GetTrackingInfo, i)
                if ok2 then
                    -- Handle both table return (12.x) and multi-return (Classic)
                    local tName, tActive
                    if type(info) == "table" then
                        tName = info.name
                        tActive = info.active
                    else
                        local _, name, _, active = pcall(C_Minimap.GetTrackingInfo, i)
                        tName = name
                        tActive = active
                    end
                    if tName and not ns.IsSecret(tName) and string.find(string.lower(tName), "minerals", 1, true) then
                        return ns.SafeBool(tActive, false)
                    end
                end
            end
        end
    end
    if type(GetTrackingTexture) == "function" then
        local ok, tex = pcall(GetTrackingTexture)
        if ok and tex and not ns.IsSecret(tex) then
            if type(tex) == "string" and string.find(string.lower(tex), "earthquake", 1, true) then
                return true
            end
        end
    end
    return nil -- unknown / API unavailable
end

--------------------------------------------------------------------------------
-- 3. Bag Scanner: Tools, Ores, Bars, Stones, Shield Spikes & Weapon Stones
--------------------------------------------------------------------------------
local function GetItemNameFromSlot(bag, slot)
    if not (C_Container and type(C_Container.GetContainerItemInfo) == "function") then
        return nil, 0
    end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or not info.hyperlink or ns.IsSecret(info.hyperlink) then
        return nil, 0
    end
    local count = ns.SafeNumber(info.stackCount, 1)
    local name = nil
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        name = C_Item.GetItemInfo(info.hyperlink)
    end
    if not name or ns.IsSecret(name) then
        name = string.match(info.hyperlink, "%[(.-)%]")
    end
    return name, count
end

function Professions.ScanBags()
    local scan = {
        hasMiningPick = false,
        hasBlacksmithHammer = false,
        bestStone = nil,
        bestAnyStone = nil,
        totalStones = 0,
        ores = 0,
        scarce = 0,
        bars = 0,
        rawStones = 0,
        shieldSpikes = 0,
        dynamite = 0,
        countsByName = {},
    }

    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function") then
        return scan
    end

    local isBlunt = Professions.IsMainHandBlunt()
    local stoneLookup = {}
    for i = 1, #(ns.Data.WeaponStones or {}) do
        local st = ns.Data.WeaponStones[i]
        stoneLookup[st.name] = st
    end

    for bag = 0, 4 do
        local slots = ns.SafeNumber(C_Container.GetContainerNumSlots(bag), 0)
        for slot = 1, slots do
            local name, count = GetItemNameFromSlot(bag, slot)
            if name and count > 0 then
                scan.countsByName[name] = (scan.countsByName[name] or 0) + count

                if name == "Mining Pick" or string.find(name, "Mining Pick", 1, true) then
                    scan.hasMiningPick = true
                elseif name == "Blacksmith Hammer" or string.find(name, "Blacksmith Hammer", 1, true) then
                    scan.hasBlacksmithHammer = true
                end

                local stoneDef = stoneLookup[name]
                if stoneDef then
                    scan.totalStones = scan.totalStones + count
                    if not scan.bestAnyStone or stoneDef.rank > scan.bestAnyStone.rank then
                        scan.bestAnyStone = stoneDef
                    end
                    if stoneDef.isBlunt == isBlunt then
                        if not scan.bestStone or stoneDef.rank > scan.bestStone.rank then
                            scan.bestStone = stoneDef
                        end
                    end
                end

                local mat = ns.Data.ProfessionMaterials and ns.Data.ProfessionMaterials[name]
                if mat then
                    if mat.cat == "ORE" then
                        scan.ores = scan.ores + count
                    elseif mat.cat == "SCARCE" then
                        scan.scarce = scan.scarce + count
                    elseif mat.cat == "BAR" then
                        scan.bars = scan.bars + count
                    elseif mat.cat == "STONE" then
                        scan.rawStones = scan.rawStones + count
                    elseif mat.cat == "TANK" then
                        if string.find(name, "Shield Spike", 1, true) then
                            scan.shieldSpikes = scan.shieldSpikes + count
                        elseif string.find(name, "Dynamite", 1, true) then
                            scan.dynamite = scan.dynamite + count
                        end
                    end
                end
            end
        end
    end

    if not scan.bestStone then
        scan.bestStone = scan.bestAnyStone
    end
    return scan
end

--------------------------------------------------------------------------------
-- 4. One-Click Gamepad-Safe Utility Macros (HTEM_STONE & HTEM_MINE)
--------------------------------------------------------------------------------
function Professions.BuildUtilityMacros()
    local scan = Professions.ScanBags()
    local isBlunt = Professions.IsMainHandBlunt()
    local hasStone = (scan.bestStone ~= nil)
    local stoneName = (scan.bestStone and scan.bestStone.name)
        or (isBlunt and "Rough Weightstone" or "Rough Sharpening Stone")

    -- Never show an ugly red '?' when you have 0 weapon stones in bags!
    local stoneIcon = hasStone and "INV_MISC_QUESTIONMARK" or "INV_Stone_SharpeningStone_01"
    local stoneShow = hasStone and ("#showtooltip " .. stoneName) or "#showtooltip"

    local stoneMacro = table.concat({
        stoneShow,
        "/use " .. stoneName,
        "/use 16",
    }, "\n")

    local mineMacro = table.concat({
        "#showtooltip Find Minerals",
        "/use Find Minerals",
        "/use [nocombat]Smelting",
    }, "\n")

    return {
        STONE = {
            macroName = "BUFF",
            legacyNames = { "STONE", "HTEM_STONE" },
            icon = stoneIcon,
            body = stoneMacro,
            stoneName = stoneName,
            hasStone = hasStone,
        },
        MINE = {
            macroName = "MINE",
            legacyNames = { "HTEM_MINE" },
            icon = "INV_MISC_QUESTIONMARK",
            body = mineMacro,
        },
    }
end

local function FindProfMacroIndex(macroName, legacyNames)
    if type(GetMacroIndexByName) ~= "function" then return 0 end
    local idx = GetMacroIndexByName(macroName)
    if idx and idx > 0 then return idx end
    if type(legacyNames) == "table" then
        for i = 1, #legacyNames do
            local oldIdx = GetMacroIndexByName(legacyNames[i])
            if oldIdx and oldIdx > 0 then return oldIdx end
        end
    end
    return 0
end

local function EnsureMacro(macroName, legacyNames, icon, body)
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Leave combat before syncing profession macros.|r")
        return false
    end
    if type(GetMacroIndexByName) ~= "function" or type(CreateMacro) ~= "function" then
        ns.Print("|cffff5555Blizzard Macro API unavailable right now.|r")
        return false
    end
    local idx = FindProfMacroIndex(macroName, legacyNames)
    if idx and idx > 0 then
        EditMacro(idx, macroName, icon, body)
        return true
    else
        local ok = pcall(CreateMacro, macroName, icon, body, true)
        if not ok then
            ok = pcall(CreateMacro, macroName, icon, body, false)
        end
        return ok
    end
end

function Professions.MigrateLegacyMacros()
    if InCombatLockdown and InCombatLockdown() then return end
    if type(GetMacroIndexByName) ~= "function" or type(EditMacro) ~= "function" then return end
    local defs = Professions.BuildUtilityMacros()
    local sIdx = FindProfMacroIndex(defs.STONE.macroName, defs.STONE.legacyNames)
    if sIdx and sIdx > 0 then
        EditMacro(sIdx, defs.STONE.macroName, defs.STONE.icon, defs.STONE.body)
    end
    local mIdx = FindProfMacroIndex(defs.MINE.macroName, defs.MINE.legacyNames)
    if mIdx and mIdx > 0 then
        EditMacro(mIdx, defs.MINE.macroName, defs.MINE.icon, defs.MINE.body)
    end
end

function Professions.SyncUtilityMacros()
    local defs = Professions.BuildUtilityMacros()
    local ok1 = EnsureMacro(defs.STONE.macroName, defs.STONE.legacyNames, defs.STONE.icon, defs.STONE.body)
    local ok2 = EnsureMacro(defs.MINE.macroName, defs.MINE.legacyNames, defs.MINE.icon, defs.MINE.body)
    if ok1 or ok2 then
        ns.Print("|cff00ff66Synced Mining & BS Macros:|r |cffffffffBUFF|r (" .. defs.STONE.stoneName .. " -> Main Hand) & |cffffffffMINE|r (Find Minerals + Smelting).")
    end
    return ok1 or ok2
end

function Professions.GrabStoneMacro()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Leave combat before grabbing BUFF.|r")
        return false
    end
    local defs = Professions.BuildUtilityMacros()
    if EnsureMacro(defs.STONE.macroName, defs.STONE.legacyNames, defs.STONE.icon, defs.STONE.body) and type(PickupMacro) == "function" then
        PickupMacro(defs.STONE.macroName)
        ns.Print("|cff00ff96Grabbed BUFF|r (" .. defs.STONE.stoneName .. ") — drop it onto any action bar or controller slot for 1-tap weapon buffing!")
        return true
    end
    return false
end

function Professions.GrabMineMacro()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Leave combat before grabbing MINE.|r")
        return false
    end
    local defs = Professions.BuildUtilityMacros()
    if EnsureMacro(defs.MINE.macroName, defs.MINE.legacyNames, defs.MINE.icon, defs.MINE.body) and type(PickupMacro) == "function" then
        PickupMacro(defs.MINE.macroName)
        ns.Print("|cff00ff96Grabbed MINE|r (Find Minerals + Smelting) — drop it onto any action bar or controller slot!")
        return true
    end
    return false
end

--------------------------------------------------------------------------------
-- 5. Smart Tooltip Tagging for Ores, Bars, Stones & Tank Crafts (Forever Safe)
--------------------------------------------------------------------------------
local function TooltipAlreadyTagged(tooltip)
    if not tooltip or not tooltip.GetName then return false end
    local name = tooltip:GetName()
    if not name then return false end
    local numLines = (tooltip.NumLines and tooltip:NumLines()) or 0
    for i = 1, numLines do
        local fs = _G[name .. "TextLeft" .. i]
        if fs and fs.GetText then
            local txt = fs:GetText()
            if txt and not ns.IsSecret(txt) and string.find(txt, "HTEM Mining/BS:", 1, true) then
                return true
            end
        end
    end
    return false
end

local function OnTooltipItem(tooltip, data)
    if not (ns.db and ns.db.enabled and ns.db.professions and ns.db.professions.enabled and ns.db.professions.showMaterialTooltips) then
        return
    end
    if not tooltip or not data then return end

    local itemName = nil
    if data.hyperlink and not ns.IsSecret(data.hyperlink) then
        itemName = string.match(data.hyperlink, "%[(.-)%]")
    end
    if not itemName and data.id and not ns.IsSecret(data.id) and C_Item and type(C_Item.GetItemNameByID) == "function" then
        local ok, n = pcall(C_Item.GetItemNameByID, data.id)
        if ok and n and not ns.IsSecret(n) then
            itemName = n
        end
    end
    if not itemName or not ns.Data.ProfessionMaterials then return end

    local mat = ns.Data.ProfessionMaterials[itemName]
    if not mat then return end
    if TooltipAlreadyTagged(tooltip) then return end

    local catColors = {
        SCARCE = "|cffff66ff",
        CAMP   = "|cff00ff96",
        BUCKLE = "|cffffd100",
    }
    local tipColor = catColors[mat.cat] or "|cffd8f0ff"
    tooltip:AddLine(" ")
    tooltip:AddLine("|cffc79c6eHTEM Mining/BS:|r " .. tipColor .. mat.tip .. "|r", 1, 1, 1, true)
end

local function HookTooltips()
    if tooltipHooked then return end
    if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function" and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipItem)
        tooltipHooked = true
    end
end

--------------------------------------------------------------------------------
-- 6. Gentle Out-of-Combat Reminders (Weapon Stone & Find Minerals)
--------------------------------------------------------------------------------
local function CheckReminders()
    if not (ns.db and ns.db.enabled and ns.db.professions and ns.db.professions.enabled) then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end

    local now = (type(GetTime) == "function" and GetTime()) or 0

    if ns.db.professions.weaponStoneReminder and (now - lastStoneWarn) > 180 then
        local ench = Professions.GetWeaponEnchantStatus()
        if not ench.active then
            local scan = Professions.ScanBags()
            if scan.bestStone then
                lastStoneWarn = now
                ns.Print("|cffffcc00Blacksmithing Reminder:|r Your 1H weapon has no stone active — tap |cff00ff96BUFF|r (or use |cffffffff" .. scan.bestStone.name .. "|r)!")
            end
        end
    end

    if ns.db.professions.findMineralsReminder and (now - lastMineralWarn) > 300 then
        local skills = Professions.GetSkillInfo()
        if skills.mining.known then
            local active = Professions.IsFindMineralsActive()
            if active == false then
                lastMineralWarn = now
                ns.Print("|cffffcc00Mining Reminder:|r |cffffffffFind Minerals|r tracking is OFF — turn it on (or tap |cff00ff96MINE|r) so you don't miss ore veins!")
            end
        end
    end
end

--------------------------------------------------------------------------------
-- 7. Summary Helper for Dashboard & Events
--------------------------------------------------------------------------------
function Professions.GetDashboardLine()
    local skills = Professions.GetSkillInfo()
    local mStr = skills.mining.known and (skills.mining.cur .. "/" .. skills.mining.max) or "Not Learned"
    local bStr = skills.blacksmithing.known and (skills.blacksmithing.cur .. "/" .. skills.blacksmithing.max) or "Not Learned"
    local ench = Professions.GetWeaponEnchantStatus()
    local stoneStr = ench.active and ("|cff00ff66" .. ench.minutesLeft .. "m|r") or "|cffffcc00None|r"
    return string.format("Mining: |cffffffff%s|r  |  BS: |cffffffff%s|r  |  1H Stone: %s", mStr, bStr, stoneStr)
end

ns.RegisterCallback("PLAYER_LOGIN", function()
    HookTooltips()
    Professions.MigrateLegacyMacros()
end)

ns.RegisterCallback("BAG_UPDATE_DELAYED", function()
    if not (InCombatLockdown and InCombatLockdown()) then
        Professions.MigrateLegacyMacros()
    end
end)

ns.RegisterCallback("PLAYER_REGEN_ENABLED", function()
    CheckReminders()
end)

ns.RegisterCallback("SKILL_LINES_CHANGED", function()
    if ns.GUI and ns.GUI.RefreshAll then
        ns.GUI.RefreshAll()
    end
end)
