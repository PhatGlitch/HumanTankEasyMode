local _, ns = ...

local Compat = {}
ns.Compat = Compat

local compatFrame = nil

--------------------------------------------------------------------------------
-- Addon Registry: Known Friendly Addons & Overlapping Feature Detectors
--------------------------------------------------------------------------------
Compat.FRIENDLY_ADDONS = {
    { folder = "Questie",             label = "Questie",              note = "100% compatible — zero map/quest hooks in Human Tank." },
    { folder = "DungeonJournal",      label = "Dungeon Journal",      note = "100% compatible — zero Encounter/Dungeon Journal hooks." },
    { folder = "AtlasLootClassic",    label = "AtlasLoot",            note = "100% compatible — tooltip loot grader works inside loot tables!" },
    { folder = "PrettyTooltip",       label = "PrettyTooltip",        note = "100% compatible — uses safe PostCall tooltip hooks only." },
    { folder = "Baganator",           label = "Baganator",            note = "100% compatible — bag scanner uses standard C_Container API." },
    { folder = "Auctionator",         label = "Auctionator",          note = "100% compatible." },
    { folder = "Details",             label = "Details!",             note = "100% compatible." },
    { folder = "DBM-Core",            label = "Deadly Boss Mods",     note = "100% compatible." },
    { folder = "BigWigs",             label = "BigWigs",              note = "100% compatible." },
    { folder = "Plater",              label = "Plater Nameplates",    note = "100% compatible." },
    { folder = "Platynator",          label = "Platynator",           note = "100% compatible." },
    { folder = "ForeverLootSparkles", label = "Forever Loot Sparkles",note = "100% compatible." },
    { folder = "OpenMap",             label = "OpenMap",              note = "100% compatible." },
    { folder = "EllesmereUI",         label = "EllesmereUI",          note = "100% compatible — never modifies Blizzard action bars." },
    { folder = "GatherMate2",         label = "GatherMate2",          note = "100% compatible — pairs great with our Forever Mining & BS tab!" },
    { folder = "FarmHud",             label = "FarmHud",              note = "100% compatible — zero minimap/tracking conflicts." },
    { folder = "CraftSim",            label = "CraftSim",             note = "100% compatible — zero TradeSkill frame hooks." },
    { folder = "TradeSkillMaster",    label = "TradeSkillMaster",     note = "100% compatible." },
    { folder = "Skillet-Classic",     label = "Skillet-Classic",      note = "100% compatible." },
}

-- Each overlap rule maps external addon folder names to our specific overlapping module
Compat.OVERLAP_RULES = {
    {
        id = "LOOT_TOOLTIPS",
        featureName = "Tank Loot Compare Tooltips",
        addons = {
            { folder = "Pawn",              label = "Pawn" },
            { folder = "GearQuest",         label = "GearQuest" },
            { folder = "GearQuestForever",  label = "GearQuest Forever" },
            { folder = "RatingBuster",      label = "RatingBuster" },
            { folder = "KeepOrToss",        label = "Keep or Toss" },
            { folder = "KeepOrTossForever", label = "Keep or Toss: Forever" },
        },
        reason = "Both add item upgrade scores to tooltips (keeping both shows duplicate lines).",
        isOursEnabled = function() return ns.db and ns.db.loot and ns.db.loot.enabled end,
        disableOurs = function()
            if ns.db and ns.db.loot then ns.db.loot.enabled = false end
        end,
        enableOurs = function()
            if ns.db and ns.db.loot then ns.db.loot.enabled = true end
        end,
    },
    {
        id = "VENDOR_QOL",
        featureName = "Auto-Repair & Auto-Sell Greys",
        addons = {
            { folder = "Leatrix_Plus", label = "Leatrix Plus" },
            { folder = "Peddler",      label = "Peddler" },
            { folder = "Scrap",        label = "Scrap" },
            { folder = "Dejunk",       label = "Dejunk" },
            { folder = "SellJunk",     label = "SellJunk" },
            { folder = "ElvUI",        label = "ElvUI" },
        },
        reason = "Both auto-repair & sell grey trash at vendors (avoid duplicate chat spam/actions).",
        isOursEnabled = function()
            return ns.db and ns.db.qol and (ns.db.qol.autoRepair or ns.db.qol.autoSellGreys)
        end,
        disableOurs = function()
            if ns.db and ns.db.qol then
                ns.db.qol.autoRepair = false
                ns.db.qol.autoSellGreys = false
            end
        end,
        enableOurs = function()
            if ns.db and ns.db.qol then
                ns.db.qol.autoRepair = true
                ns.db.qol.autoSellGreys = true
            end
        end,
    },
    {
        id = "TRAINER_HELPER",
        featureName = "Warrior Trainer Side Panel",
        addons = {
            { folder = "WhatsTraining",        label = "What's Training?" },
            { folder = "WhatsTrainingForever", label = "What's Training? (Forever)" },
            { folder = "TrainingUp",           label = "Training Up" },
        },
        reason = "Both display trainer spell guides (our Lv 1-60 tab still works either way).",
        isOursEnabled = function() return ns.db and ns.db.trainer and ns.db.trainer.showSidePanel end,
        disableOurs = function()
            if ns.db and ns.db.trainer then ns.db.trainer.showSidePanel = false end
        end,
        enableOurs = function()
            if ns.db and ns.db.trainer then ns.db.trainer.showSidePanel = true end
        end,
    },
    {
        id = "GAMEPAD_UI",
        featureName = "GUI Gamepad Button Capture",
        addons = {
            { folder = "ConsolePort",       label = "ConsolePort" },
            { folder = "ControllerForever", label = "ControllerForever" },
        },
        reason = "Yielding our GUI's Gamepad button capture prevents controller input conflicts (our 6 Gamepad macros still work!).",
        isOursEnabled = function() return ns.db and ns.db.gamepad and ns.db.gamepad.enableGUINav end,
        disableOurs = function()
            if ns.db and ns.db.gamepad then ns.db.gamepad.enableGUINav = false end
            if ns.GUI and ns.GUI.UpdateGamepadCapture then ns.GUI.UpdateGamepadCapture() end
        end,
        enableOurs = function()
            if ns.db and ns.db.gamepad then ns.db.gamepad.enableGUINav = true end
            if ns.GUI and ns.GUI.UpdateGamepadCapture then ns.GUI.UpdateGamepadCapture() end
        end,
    },
    {
        id = "MACRO_SEQUENCER",
        featureName = "1-Button Tank HUD Bar",
        addons = {
            { folder = "GSE",        label = "GSE (Gnome Sequencer)" },
            { folder = "Bartender4", label = "Bartender4" },
            { folder = "ElvUI",      label = "ElvUI" },
        },
        reason = "You use a custom bar/sequencer addon — hiding our clickable HUD keeps your screen clean while keeping our /macro Tank macros synced.",
        isOursEnabled = function() return ns.db and ns.db.combat and ns.db.combat.showHUD end,
        disableOurs = function()
            if ns.db and ns.db.combat then ns.db.combat.showHUD = false end
            if ns.OneButton and ns.OneButton.ApplySettings then ns.OneButton.ApplySettings() end
        end,
        enableOurs = function()
            if ns.db and ns.db.combat then ns.db.combat.showHUD = true end
            if ns.OneButton and ns.OneButton.ApplySettings then ns.OneButton.ApplySettings() end
        end,
    },
    {
        id = "THREAT_METER",
        featureName = "Built-In Tank Threat Meter",
        addons = {
            { folder = "ForeverThreat",       label = "ForeverThreat" },
            { folder = "Forever-Threat",      label = "Forever Threat" },
            { folder = "ForeverThreatPlates", label = "Forever: Threat (Plates & Bar)" },
            { folder = "ThreatClassic2",      label = "ThreatClassic2" },
            { folder = "Omen",                label = "Omen Threat Meter" },
        },
        reason = "Another threat meter addon is loaded — yield ours or disable theirs to avoid two threat meters on screen.",
        isOursEnabled = function() return ns.db and ns.db.threat and ns.db.threat.enabled end,
        disableOurs = function()
            if ns.db and ns.db.threat then ns.db.threat.enabled = false end
            if ns.ThreatMeter and ns.ThreatMeter.ApplySettings then ns.ThreatMeter.ApplySettings() end
        end,
        enableOurs = function()
            if ns.db and ns.db.threat then ns.db.threat.enabled = true end
            if ns.ThreatMeter and ns.ThreatMeter.ApplySettings then ns.ThreatMeter.ApplySettings() end
        end,
    },
}

--------------------------------------------------------------------------------
-- WoW: Forever 16001 Safe Addon Detection Helpers
--------------------------------------------------------------------------------
function Compat.IsAddonActive(folderName)
    if C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, folderName)
        if ok and loaded then
            return true
        end
    end
    if type(IsAddOnLoaded) == "function" then
        local ok, loaded = pcall(IsAddOnLoaded, folderName)
        if ok and loaded then
            return true
        end
    end
    return false
end

function Compat.DisableExternalAddon(folderName, label)
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Leave combat before disabling addons.|r")
        return false
    end
    local ok = false
    if C_AddOns and type(C_AddOns.DisableAddOn) == "function" then
        ok = pcall(C_AddOns.DisableAddOn, folderName)
    elseif type(DisableAddOn) == "function" then
        ok = pcall(DisableAddOn, folderName)
    end
    if ok then
        ns.Print(string.format("Disabled external addon |cffffcc00%s|r. Type |cff00ff96/reload|r for the change to take effect!", label or folderName))
        return true
    end
    ns.Print("|cffff5555Could not disable " .. tostring(label or folderName) .. " automatically.|r Uncheck it in Esc -> AddOns.")
    return false
end

--------------------------------------------------------------------------------
-- Scan Installed Addons & Auto-Yield Overlapping Modules
--------------------------------------------------------------------------------
function Compat.Scan()
    local friendly = {}
    local overlaps = {}

    for i = 1, #Compat.FRIENDLY_ADDONS do
        local a = Compat.FRIENDLY_ADDONS[i]
        if Compat.IsAddonActive(a.folder) then
            table.insert(friendly, a)
        end
    end

    for i = 1, #Compat.OVERLAP_RULES do
        local rule = Compat.OVERLAP_RULES[i]
        local matched = {}
        for j = 1, #rule.addons do
            local ext = rule.addons[j]
            if Compat.IsAddonActive(ext.folder) then
                table.insert(matched, ext)
            end
        end
        if #matched > 0 then
            table.insert(overlaps, {
                rule = rule,
                matched = matched,
            })
        end
    end

    return {
        friendly = friendly,
        overlaps = overlaps,
    }
end

function Compat.AutoResolve(silent)
    if not (ns.db and ns.db.compat) then return {} end
    local report = Compat.Scan()
    local disabledList = {}

    if ns.db.compat.autoResolveOverlaps then
        ns.db.compat.overrides = ns.db.compat.overrides or {}
        for i = 1, #report.overlaps do
            local item = report.overlaps[i]
            local rule = item.rule
            local userChoice = ns.db.compat.overrides[rule.id]
            -- Only auto-yield if user hasn't explicitly chosen "KEEP_BOTH" or "USE_OURS"
            if userChoice ~= "KEEP_BOTH" and userChoice ~= "USE_OURS" then
                if rule.isOursEnabled() then
                    rule.disableOurs()
                    local names = {}
                    for j = 1, #item.matched do table.insert(names, item.matched[j].label) end
                    table.insert(disabledList, rule.featureName .. " (yielded to " .. table.concat(names, ", ") .. ")")
                end
            end
        end
    end

    if not silent and #disabledList > 0 then
        ns.Print("|cff66ccffAddon Compatibility:|r Auto-disabled overlapping module(s) to play nice: " .. table.concat(disabledList, "; ") .. ". Type |cff00ff96/tank compat|r to customize or disable the other addon instead.")
    end

    Compat.lastReport = report
    return report, disabledList
end

function Compat.GetSummaryLine()
    local report = Compat.Scan()
    local fCount = #report.friendly
    local oCount = #report.overlaps
    if fCount == 0 and oCount == 0 then
        return "No overlapping addons detected — all modules active!"
    end
    return string.format("Detected: |cff00ff96%d Friendly|r, |cffffcc00%d Overlap(s)|r", fCount, oCount)
end

--------------------------------------------------------------------------------
-- Addon Compatibility & Overlap Manager Window (/tank compat)
--------------------------------------------------------------------------------
local function ClearPool(frame)
    if frame._pool then
        for i = 1, #frame._pool do frame._pool[i]:Hide() end
    end
    frame._pool = {}
end

local function Track(frame, w)
    frame._pool = frame._pool or {}
    table.insert(frame._pool, w)
    return w
end

function Compat.RefreshWindow()
    if not compatFrame or not compatFrame:IsShown() then return end
    local report = Compat.Scan()
    compatFrame.cbAuto:SetChecked(ns.db.compat.autoResolveOverlaps and true or false)

    local content = compatFrame.content
    ClearPool(content)
    local y = 0

    -- Overlapping Addons Section
    local oHdr = Track(content, content:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
    oHdr:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -y)
    oHdr:SetText("|cffffcc00Overlapping Addons Detected (" .. #report.overlaps .. "):|r")
    y = y + 20

    if #report.overlaps == 0 then
        local none = Track(content, content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
        none:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -y)
        none:SetText("|cff00ff66None!|r No conflicting or overlapping addons are loaded right now.")
        y = y + 24
    else
        for i = 1, #report.overlaps do
            local item = report.overlaps[i]
            local rule = item.rule
            local extNames = {}
            for j = 1, #item.matched do table.insert(extNames, item.matched[j].label) end
            local extLabel = table.concat(extNames, ", ")
            local primaryExt = item.matched[1]

            local card = Track(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
            card:SetSize(486, 66)
            card:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
            card:SetBackdrop({
                bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 12, edgeSize = 10,
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            card:SetBackdropColor(0.14, 0.12, 0.10, 0.95)
            card:SetBackdropBorderColor(0.78, 0.61, 0.43, 0.85)

            local function ClampCompatBtn(btn)
                local fs = btn.GetFontString and btn:GetFontString()
                if fs then
                    fs:ClearAllPoints()
                    fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
                    fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
                    fs:SetJustifyH("CENTER")
                    if fs.SetWordWrap then fs:SetWordWrap(false) end
                end
            end

            local stateStr = rule.isOursEnabled() and "|cff00ff66[Ours: ON]|r" or "|cff888888[Yielded: OFF]|r"
            local t1 = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            t1:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -6)
            t1:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -6)
            t1:SetJustifyH("LEFT")
            if t1.SetWordWrap then t1:SetWordWrap(false) end
            t1:SetText(string.format("|cffffd100%s|r  vs  |cff66ccff%s|r  %s", rule.featureName, extLabel, stateStr))

            local t2 = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            t2:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -22)
            t2:SetWidth(470)
            t2:SetJustifyH("LEFT")
            t2:SetText("|cffbbbbbb" .. rule.reason .. "|r")

            local bYield = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
            bYield:SetSize(134, 20)
            bYield:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 8, 6)
            bYield:SetText("Yield to " .. primaryExt.label)
            ClampCompatBtn(bYield)
            bYield:SetScript("OnClick", function()
                ns.PlayClickSound(true)
                ns.db.compat.overrides[rule.id] = "YIELD"
                rule.disableOurs()
                if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
                Compat.RefreshWindow()
            end)

            local bBoth = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
            bBoth:SetSize(116, 20)
            bBoth:SetPoint("LEFT", bYield, "RIGHT", 6, 0)
            bBoth:SetText("Keep Both ON")
            ClampCompatBtn(bBoth)
            bBoth:SetScript("OnClick", function()
                ns.PlayClickSound(true)
                ns.db.compat.overrides[rule.id] = "KEEP_BOTH"
                rule.enableOurs()
                if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
                Compat.RefreshWindow()
            end)

            local bDisOther = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
            bDisOther:SetSize(212, 20)
            bDisOther:SetPoint("LEFT", bBoth, "RIGHT", 6, 0)
            bDisOther:SetText("Disable " .. primaryExt.label .. " (Use Ours)")
            ClampCompatBtn(bDisOther)
            bDisOther:SetScript("OnClick", function()
                ns.PlayClickSound(true)
                ns.db.compat.overrides[rule.id] = "USE_OURS"
                rule.enableOurs()
                for j = 1, #item.matched do
                    Compat.DisableExternalAddon(item.matched[j].folder, item.matched[j].label)
                end
                if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
                Compat.RefreshWindow()
            end)

            y = y + 72
        end
    end

    y = y + 6
    -- Friendly Addons Section
    local fHdr = Track(content, content:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
    fHdr:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -y)
    fHdr:SetText("|cff00ff96Friendly Addons Detected (" .. #report.friendly .. " — Zero Conflicts!):|r")
    y = y + 20

    if #report.friendly == 0 then
        local fn = Track(content, content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
        fn:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -y)
        fn:SetText("|cffaaaaaaNone of the tracked companion addons (Questie, Dungeon Journal, etc.) are loaded.|r")
        y = y + 20
    else
        for i = 1, #report.friendly do
            local a = report.friendly[i]
            local line = Track(content, content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
            line:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -y)
            line:SetText(string.format("|cff00ff66✓|r |cffffffff%s|r — |cffaaaaaa%s|r", a.label, a.note))
            y = y + 18
        end
    end

    content:SetHeight(math.max(240, y + 12))
end

local BACKDROP_COMPAT = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local BACKDROP_COMPAT_SCROLL = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 12, edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

function Compat.ShowWindow()
    if not compatFrame then
        local f = CreateFrame("Frame", "HumanTankCompatFrame", UIParent, "BackdropTemplate")
        f:SetSize(550, 380)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
        ns.ApplyBackdropStyle(f, BACKDROP_COMPAT, 0.06, 0.07, 0.10, 0.97, 0.78, 0.61, 0.43, 1.0)
        f:SetFrameStrata("DIALOG")
        ns.MakeFrameDraggable(f, {
            addTitleHandle = { height = 34, rightInset = 36 },
        })
        f:Hide()

        if UISpecialFrames then
            table.insert(UISpecialFrames, "HumanTankCompatFrame")
        end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
        title:SetText(ns.displayName .. " — Addon Compatibility")

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
        ns.WireCloseButton(closeBtn, f)

        local cbAuto = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        cbAuto:SetSize(22, 22)
        cbAuto:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -40)
        local cbLbl = cbAuto:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cbLbl:SetPoint("LEFT", cbAuto, "RIGHT", 4, 0)
        cbLbl:SetText("Auto-yield our overlapping features at login when another addon handles them")
        cbAuto:SetScript("OnClick", function(self)
            local v = self:GetChecked() and true or false
            ns.PlayClickSound(v)
            ns.db.compat.autoResolveOverlaps = v
            if v then Compat.AutoResolve(true) end
            Compat.RefreshWindow()
            if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
        end)
        f.cbAuto = cbAuto

        local scrollOuter = CreateFrame("Frame", nil, f, "BackdropTemplate")
        scrollOuter:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -68)
        scrollOuter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 42)
        ns.ApplyBackdropStyle(scrollOuter, BACKDROP_COMPAT_SCROLL, 0.08, 0.09, 0.12, 0.95, 0.38, 0.32, 0.25, 0.85)
        f.scrollOuter = scrollOuter

        local sf = CreateFrame("ScrollFrame", nil, scrollOuter, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", scrollOuter, "TOPLEFT", 8, -8)
        sf:SetPoint("BOTTOMRIGHT", scrollOuter, "BOTTOMRIGHT", -26, 8)
        local content = CreateFrame("Frame", nil, sf)
        content:SetSize(492, 240)
        sf:SetScrollChild(content)
        f.content = content

        local rescanBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        rescanBtn:SetSize(160, 24)
        rescanBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 10)
        rescanBtn:SetText("Re-Scan & Auto-Resolve")
        rescanBtn:SetScript("OnClick", function()
            ns.PlayClickSound(true)
            ns.db.compat.overrides = {}
            Compat.AutoResolve(false)
            Compat.RefreshWindow()
            if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
        end)

        local reloadBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        reloadBtn:SetSize(140, 24)
        reloadBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)
        reloadBtn:SetText("Reload UI (/reload)")
        reloadBtn:SetScript("OnClick", function()
            if type(ReloadUI) == "function" then
                ReloadUI()
            else
                ns.Print("Type /reload in chat to apply external addon changes.")
            end
        end)

        compatFrame = f
    end

    Compat.ApplyAlpha()
    Compat.ApplyStyle()
    compatFrame:Show()
    Compat.RefreshWindow()
end

function Compat.ApplyAlpha()
    if not compatFrame then return end
    local a = (ns.db and ns.db.gui and ns.db.gui.alpha) or 1.0
    if ns.ClampAlpha then
        a = ns.ClampAlpha(a, 0.3)
    end
    compatFrame:SetAlpha(a)
end

function Compat.ApplyStyle()
    if not compatFrame then return end
    ns.ApplyBackdropStyle(compatFrame, BACKDROP_COMPAT, 0.06, 0.07, 0.10, 0.97, 0.78, 0.61, 0.43, 1.0)
    if compatFrame.scrollOuter then
        ns.ApplyBackdropStyle(compatFrame.scrollOuter, BACKDROP_COMPAT_SCROLL, 0.08, 0.09, 0.12, 0.95, 0.38, 0.32, 0.25, 0.85)
    end
end

--------------------------------------------------------------------------------
-- Auto-Run Compatibility Check on PLAYER_LOGIN (After All Addons Have Loaded)
--------------------------------------------------------------------------------
ns.RegisterCallback("PLAYER_LOGIN", function()
    Compat.AutoResolve(false)
end)
