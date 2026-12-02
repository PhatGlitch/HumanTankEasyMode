local _, ns = ...

local GUI = {}
ns.GUI = GUI

local mainFrame = nil
local launcherBtn = nil
local tabButtons = {}
local tabPanels = {}
local tabFocusables = {}
local tabScrollFrames = {}
local focusRing = nil
local focusIndex = 0
local activeTab = 1
local padLegendText = nil

--------------------------------------------------------------------------------
-- Shared UI Widget Builders (Zero External Libraries, Forever 16001 Safe)
--------------------------------------------------------------------------------
local BACKDROP_DARK = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local BACKDROP_CARD = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 12, edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function RegisterFocusable(tabIdx, widget)
    tabFocusables[tabIdx] = tabFocusables[tabIdx] or {}
    table.insert(tabFocusables[tabIdx], widget)
    return widget
end

local function ResetDynamicFocusables(tabIdx, staticCount)
    local list = tabFocusables[tabIdx]
    if not list then return end
    while #list > staticCount do
        table.remove(list)
    end
end

local styledFrames = {}

local function TrackStyledFrame(frame, borderedDef, bgR, bgG, bgB, bgA, brR, brG, brB, brA)
    local entry = { frame = frame, def = borderedDef, bg = { bgR, bgG, bgB, bgA }, br = { brR, brG, brB, brA } }
    table.insert(styledFrames, entry)
    ns.ApplyBackdropStyle(frame, borderedDef, bgR, bgG, bgB, bgA, brR, brG, brB, brA)
    return frame
end

local function ClampButtonText(btn, pad)
    if not btn then return btn end
    local fs = (type(btn.GetFontString) == "function" and btn:GetFontString()) or btn.Text
    if fs then
        local p = pad or 6
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", p, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -p, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
    end
    return btn
end

local function CreateButton(parent, tabIdx, width, height, text)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(width, height)
    btn:SetText(text or "")
    ClampButtonText(btn, 6)
    if tabIdx then
        RegisterFocusable(tabIdx, btn)
    end
    return btn
end

local function CreateCard(parent, width, height, titleText, titleRightInset)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetSize(width, height)
    TrackStyledFrame(card, BACKDROP_CARD, 0.11, 0.12, 0.16, 0.92, 0.45, 0.37, 0.28, 0.85)
    if titleText then
        local hdr = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -8)
        hdr:SetPoint("TOPRIGHT", card, "TOPRIGHT", -(titleRightInset or 10), -8)
        hdr:SetJustifyH("LEFT")
        if hdr.SetWordWrap then hdr:SetWordWrap(false) end
        hdr:SetText("|cffc79c6e" .. titleText .. "|r")
        card.title = hdr
    end
    return card
end

local function CreateCheckbox(parent, tabIdx, label, getFn, setFn)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)
    cb.label = text
    cb.getFn = getFn
    cb.setFn = setFn
    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        ns.PlayClickSound(checked)
        if self.setFn then
            self.setFn(checked)
        end
    end)
    cb.Refresh = function(self)
        if self.getFn then
            self:SetChecked(self.getFn() and true or false)
        end
    end
    if tabIdx then
        RegisterFocusable(tabIdx, cb)
    end
    return cb
end

local function CreateScrollArea(parent, width, height, tabIdx)
    local outer = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    outer:SetSize(width, height)
    TrackStyledFrame(outer, BACKDROP_CARD, 0.07, 0.08, 0.11, 0.95, 0.38, 0.32, 0.25, 0.85)

    local scrollFrame = CreateFrame("ScrollFrame", nil, outer, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", outer, "TOPLEFT", 8, -8)
    scrollFrame:SetPoint("BOTTOMRIGHT", outer, "BOTTOMRIGHT", -28, 8)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(width - 42, 10)
    scrollFrame:SetScrollChild(content)

    outer.scrollFrame = scrollFrame
    outer.content = content
    if tabIdx then
        tabScrollFrames[tabIdx] = scrollFrame
    end
    return outer, content
end

local function ClearChildren(frame)
    if not frame then return end
    if frame._poolItems then
        for i = 1, #frame._poolItems do
            frame._poolItems[i]:Hide()
        end
        frame._poolItems = {}
    end
end

local function TrackChild(parent, widget)
    parent._poolItems = parent._poolItems or {}
    table.insert(parent._poolItems, widget)
    return widget
end

--------------------------------------------------------------------------------
-- Gamepad Visual Focus Ring & Safe Controller Navigation
--------------------------------------------------------------------------------
local function UpdateFocusRing()
    if not focusRing then return end
    local list = tabFocusables[activeTab]
    if not list or #list == 0 or focusIndex < 1 or focusIndex > #list then
        focusRing:Hide()
        return
    end
    local target = list[focusIndex]
    if not target or not target:IsShown() then
        focusRing:Hide()
        return
    end
    focusRing:SetParent(target)
    focusRing:ClearAllPoints()
    focusRing:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
    focusRing:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
    focusRing:SetFrameLevel((target.GetFrameLevel and target:GetFrameLevel() or 10) + 5)
    focusRing:Show()
end

local function MoveFocus(delta)
    local list = tabFocusables[activeTab]
    if not list or #list == 0 then return end
    local tries = 0
    local nextIdx = focusIndex
    repeat
        nextIdx = nextIdx + delta
        if nextIdx < 1 then nextIdx = #list end
        if nextIdx > #list then nextIdx = 1 end
        tries = tries + 1
        local w = list[nextIdx]
        local enabled = (not w.IsEnabled) or w:IsEnabled()
        if w and w:IsShown() and enabled then
            focusIndex = nextIdx
            UpdateFocusRing()
            return
        end
    until tries >= #list
end

local function ActivateFocusedWidget()
    local list = tabFocusables[activeTab]
    if not list or focusIndex < 1 or focusIndex > #list then return end
    local w = list[focusIndex]
    if not w or not w:IsShown() then return end
    if w.IsEnabled and not w:IsEnabled() then return end

    if w.GetChecked and w.SetChecked then
        w:SetChecked(not w:GetChecked())
    end
    local onClick = w.GetScript and w:GetScript("OnClick")
    if onClick then
        onClick(w, "LeftButton")
    end
    UpdateFocusRing()
end

local function ScrollActiveTab(deltaPx)
    local sf = tabScrollFrames[activeTab]
    if not sf or type(sf.GetVerticalScroll) ~= "function" or type(sf.SetVerticalScroll) ~= "function" then
        return
    end
    local cur = sf:GetVerticalScroll() or 0
    local maxScroll = (type(sf.GetVerticalScrollRange) == "function" and sf:GetVerticalScrollRange()) or 400
    local nxt = math.max(0, math.min(maxScroll, cur + deltaPx))
    sf:SetVerticalScroll(nxt)
end

local function HandleGamePadButton(self, button)
    if not self:IsShown() then return end
    if not (ns.db and ns.db.gamepad and ns.db.gamepad.enableGUINav) then
        if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, true) end
        return
    end

    local handled = true
    if button == "PADLSHOULDER" then
        local nxt = activeTab - 1
        if nxt < 1 then nxt = #tabPanels end
        ns.PlayClickSound(true)
        GUI.SelectTab(nxt)
    elseif button == "PADRSHOULDER" then
        local nxt = activeTab + 1
        if nxt > #tabPanels then nxt = 1 end
        ns.PlayClickSound(true)
        GUI.SelectTab(nxt)
    elseif button == "PADDUP" or button == "PADDLEFT" then
        MoveFocus(-1)
    elseif button == "PADDDOWN" or button == "PADDRIGHT" then
        MoveFocus(1)
    elseif button == "PAD1" then
        if self.closeBtn and self.closeBtn:IsMouseOver() then
            GUI.Toggle()
        else
            ActivateFocusedWidget()
        end
    elseif button == "PAD2" then
        GUI.Toggle()
    elseif button == "PAD3" then
        ScrollActiveTab(-75)
    elseif button == "PAD4" then
        ScrollActiveTab(75)
    else
        handled = false
    end

    if self.SetPropagateKeyboardInput then
        pcall(self.SetPropagateKeyboardInput, self, not handled)
    end
end

--------------------------------------------------------------------------------
-- Tab 1: Dashboard, QoL & Gamepad Mode
--------------------------------------------------------------------------------
local function BuildDashboardTab(panel)
    local statusCard = CreateCard(panel, 316, 136, "Character & Tank Readiness")
    statusCard:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -8)
    local statusText = statusCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", statusCard, "TOPLEFT", 10, -25)
    statusText:SetPoint("BOTTOMRIGHT", statusCard, "BOTTOMRIGHT", -10, 6)
    statusText:SetJustifyH("LEFT")
    statusText:SetJustifyV("TOP")
    statusText:SetSpacing(2)

    local padCard = CreateCard(panel, 316, 136, "Gamepad / Controller & Human Racials")
    padCard:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -8)

    local padModeBtn = CreateButton(padCard, 1, 144, 22)
    padModeBtn:SetPoint("TOPLEFT", padCard, "TOPLEFT", 10, -26)
    padModeBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        local nxt = { AUTO = "ON", ON = "OFF", OFF = "AUTO" }
        ns.db.gamepad.mode = nxt[ns.db.gamepad.mode or "AUTO"] or "AUTO"
        ns.OneButton.ApplySettings()
        GUI.RefreshAll()
    end)

    local padStyleBtn = CreateButton(padCard, 1, 144, 22)
    padStyleBtn:SetPoint("TOPRIGHT", padCard, "TOPRIGHT", -10, -26)
    padStyleBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.SetGamepadIconStyle(nil, true)
    end)

    local cbPadNav = CreateCheckbox(padCard, 1, "Gamepad GUI Nav (Bumpers + D-Pad)", function() return ns.db.gamepad.enableGUINav end, function(v) ns.db.gamepad.enableGUINav = v; GUI.UpdateGamepadCapture() end)
    cbPadNav:SetPoint("TOPLEFT", padCard, "TOPLEFT", 10, -50)

    local cbPadCompact = CreateCheckbox(padCard, 1, "Compact Status HUD in Gamepad Mode", function() return ns.db.gamepad.compactStatusHUD end, function(v) ns.db.gamepad.compactStatusHUD = v; ns.OneButton.ApplySettings() end)
    cbPadCompact:SetPoint("TOPLEFT", padCard, "TOPLEFT", 10, -72)

    local racialText = padCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    racialText:SetPoint("TOPLEFT", padCard, "TOPLEFT", 10, -95)
    racialText:SetPoint("BOTTOMRIGHT", padCard, "BOTTOMRIGHT", -10, 6)
    racialText:SetJustifyH("LEFT")
    racialText:SetJustifyV("TOP")
    racialText:SetText("|cff00ff96Human Racials (Forever):|r Ruthless (+1% Crit on ALL weapons!) & Will to Survive (3m Stun Break).")

    local quickCard = CreateCard(panel, 316, 206, "Master Switches & Tank QoL")
    quickCard:SetPoint("TOPLEFT", statusCard, "BOTTOMLEFT", 0, -6)

    local checkboxes = { cbPadNav, cbPadCompact }
    local cbAutoBuy = nil
    local cbDefs = {
        { "Enable Human Tank: Easy Mode",        function() return ns.db.enabled end,               function(v) ns.db.enabled = v; ns.OneButton.ApplySettings(); ns.ThreatMeter.ApplySettings(); ns.QoL.ApplySettings() end },
        { "Hide 'Not Ready / No Rage' Spam",     function() return ns.db.qol.hideCombatErrorSpam end,function(v) ns.db.qol.hideCombatErrorSpam = v; ns.QoL.ApplySettings() end },
        { "Show Tank Threat Meter (Forever Safe)",function() return ns.db.threat.enabled end,        function(v) ns.db.threat.enabled = v; ns.ThreatMeter.ApplySettings() end },
        { "Lock Threat Meter (Hide Out of Combat)",function() return ns.db.threat.lock end,          function(v) ns.db.threat.lock = v; ns.ThreatMeter.ApplySettings() end },
        { "Threat & Near-Death Audio Alerts",    function() return ns.db.threat.aggroAlertSound or ns.db.combat.lowHealthAlertSound end, function(v) ns.db.threat.aggroAlertSound = v; ns.db.combat.lowHealthAlertSound = v end },
        { "Show Tank Status / 1-Button HUD",     function() return ns.db.combat.showHUD end,        function(v) ns.db.combat.showHUD = v; ns.OneButton.ApplySettings() end },
        { "Enable Tank Loot Compare Tooltips",   function() return ns.db.loot.enabled end,          function(v) ns.db.loot.enabled = v end },
        { "Healer Mana Brake (<35% Out of Combat)", function() return ns.db.qol.enableManaBrake end,function(v) ns.db.qol.enableManaBrake = v; ns.QoL.ApplySettings() end },
        { "Auto-Repair & Sell Greys at Vendors", function() return ns.db.qol.autoRepair end,        function(v) ns.db.qol.autoRepair = v; ns.db.qol.autoSellGreys = v end },
        { "Auto-Buy Healing Potions at Vendors", function() return ns.db.qol.autoBuyHealingItems end, function(v) ns.db.qol.autoBuyHealingItems = v; GUI.RefreshAll() end, isAutoBuy = true },
    }
    for i = 1, #cbDefs do
        local d = cbDefs[i]
        local cb = CreateCheckbox(quickCard, 1, d[1], d[2], d[3])
        cb:SetPoint("TOPLEFT", quickCard, "TOPLEFT", 10, -23 - (i - 1) * 17.8)
        table.insert(checkboxes, cb)
        if d.isAutoBuy then cbAutoBuy = cb end
    end

    local actionCard = CreateCard(panel, 316, 206, "One-Click Easy Mode Actions")
    actionCard:SetPoint("TOPLEFT", padCard, "BOTTOMLEFT", 0, -6)

    local wizardBtn = CreateButton(actionCard, 1, 288, 22, "Re-Run First-Run Setup Wizard")
    wizardBtn:SetPoint("TOP", actionCard, "TOP", 0, -26)
    wizardBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        if ns.Wizard and ns.Wizard.Open then
            ns.Wizard.Open(1)
        end
    end)

    local syncBtn = CreateButton(actionCard, 1, 288, 22, "Sync Easy Mode Macros to /macro")
    syncBtn:SetPoint("TOP", wizardBtn, "BOTTOM", 0, -5)
    syncBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.OneButton.SyncBlizzardMacros()
    end)

    local equipBtn = CreateButton(actionCard, 1, 288, 22, "1-Click Equip Tank Upgrades in Bags")
    equipBtn:SetPoint("TOP", syncBtn, "BOTTOM", 0, -5)
    equipBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.LootCompare.EquipBagUpgrades()
    end)

    local cvarBtn = CreateButton(actionCard, 1, 288, 22, "Apply Easy Controller CVars")
    cvarBtn:SetPoint("TOP", equipBtn, "BOTTOM", 0, -5)
    cvarBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.QoL.ApplyEasyControllerCVars()
    end)

    local compatBtn = CreateButton(actionCard, 1, 288, 22, "Addon Compatibility & Overlaps")
    compatBtn:SetPoint("TOP", cvarBtn, "BOTTOM", 0, -5)
    compatBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        if ns.Compat and ns.Compat.ShowWindow then
            ns.Compat.ShowWindow()
        end
    end)

    local resetAllBtn = CreateButton(actionCard, 1, 288, 22, "Reset All Settings & HUD Positions")
    resetAllBtn:SetPoint("TOP", compatBtn, "BOTTOM", 0, -5)
    resetAllBtn:SetScript("OnClick", function()
        ns.PlayClickSound(false)
        ns.ResetDefaults()
        ns.OneButton.ResetPosition()
        ns.ThreatMeter.ResetPosition()
    end)

    -- UI Transparency & Borderless Style Card (HUD Bar, Threat Meter, Menus & Side Panels)
    local alphaCard = CreateCard(panel, 646, 62, "UI Transparency & Style  (100% = Solid, Lower = See-Through)", 132)
    alphaCard:SetPoint("TOPLEFT", quickCard, "BOTTOMLEFT", 0, -6)

    local cbBorderless = CreateCheckbox(alphaCard, 1, "Borderless UI",
        function() return ns.IsBorderlessUI() end,
        function(v)
            ns.db.gui.borderless = v
            ns.ApplyAllStyles()
        end)
    cbBorderless:SetPoint("TOPLEFT", alphaCard, "TOPLEFT", 522, -4)
    table.insert(checkboxes, cbBorderless)

    local function CreateAlphaStepper(xOffset, labelWidth, minAlpha, getter, setter)
        local lbl = alphaCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("TOPLEFT", alphaCard, "TOPLEFT", xOffset, -34)
        lbl:SetWidth(labelWidth)
        lbl:SetJustifyH("LEFT")
        if lbl.SetWordWrap then lbl:SetWordWrap(false) end

        local downBtn = RegisterFocusable(1, CreateFrame("Button", nil, alphaCard, "UIPanelButtonTemplate"))
        downBtn:SetSize(24, 20)
        downBtn:SetPoint("LEFT", lbl, "RIGHT", 4, 0)
        downBtn:SetText("-")
        downBtn:SetScript("OnClick", function()
            ns.PlayClickSound(false)
            setter(ns.ClampAlpha((getter() or 1.0) - 0.1, minAlpha))
            ns.ApplyAllAlphas()
            GUI.RefreshAll()
        end)

        local upBtn = RegisterFocusable(1, CreateFrame("Button", nil, alphaCard, "UIPanelButtonTemplate"))
        upBtn:SetSize(24, 20)
        upBtn:SetPoint("LEFT", downBtn, "RIGHT", 4, 0)
        upBtn:SetText("+")
        upBtn:SetScript("OnClick", function()
            ns.PlayClickSound(true)
            setter(ns.ClampAlpha((getter() or 1.0) + 0.1, minAlpha))
            ns.ApplyAllAlphas()
            GUI.RefreshAll()
        end)

        return lbl
    end

    local hudAlphaLbl = CreateAlphaStepper(14, 114, 0.2,
        function() return ns.db.combat.hudAlpha end,
        function(v) ns.db.combat.hudAlpha = v end)
    local threatAlphaLbl = CreateAlphaStepper(212, 132, 0.2,
        function() return ns.db.threat.alpha end,
        function(v) ns.db.threat.alpha = v end)
    local menuAlphaLbl = CreateAlphaStepper(428, 136, 0.3,
        function() return ns.db.gui.alpha end,
        function(v) ns.db.gui.alpha = v end)

    panel.Refresh = function()
        local p = ns.GetPlayerInfo()
        local shieldStr = ns.IsShieldEquipped() and "|cff00ff66Equipped|r" or "|cffff5555MISSING! Equip a Shield|r"
        local stanceStr = ns.GetCurrentStanceName()
        local tRec = ns.TalentHelper.GetRecommendationForLevel(p.level)
        local nextLeg = ns.TalentHelper.GetNextLegacyStep()
        local legStr = nextLeg and (nextLeg.tree .. " -> " .. nextLeg.perk .. " (" .. nextLeg.ranks .. ")") or "All 16 Legacy Points Checked!"
        local padActiveStr = ns.IsGamepadActive() and "|cff66ccffACTIVE (6 Pad Macros)|r" or "|cffaaaaaaKBM (4 Mod Macros)|r"
        local compatStr = (ns.Compat and ns.Compat.GetSummaryLine) and ns.Compat.GetSummaryLine() or ""
        local profStr = (ns.Professions and ns.Professions.GetDashboardLine) and ns.Professions.GetDashboardLine() or ""

        local healSum = (ns.OneButton and ns.OneButton.GetHealingItemsSummary) and ns.OneButton.GetHealingItemsSummary() or nil
        local potStr = "|cffaaaaaaUnknown|r"
        if healSum then
            if healSum.hasEmergencyHeal then
                local mainName = (healSum.potion and healSum.potion.name) or (healSum.healthstone and healSum.healthstone.name) or "Potion"
                local cnt = healSum.totalPotions + (healSum.healthstone and healSum.healthstone.count or 0)
                potStr = string.format("|cff00ff66%s (x%d)|r", mainName, cnt)
            elseif healSum.hasBandage then
                potStr = "|cffffaa330 Pots!|r (Only " .. healSum.bandage.name .. ")"
            else
                potStr = "|cffff55550 HEALING POTIONS! Stock up!|r"
            end
        end

        local nextTalentText = (tRec and tRec.text) or ""
        nextTalentText = string.gsub(nextTalentText, "^Next:%s*", "")
        statusText:SetText(table.concat({
            string.format("|cffffffff%s|r  (Lv |cff00ff96%d|r %s %s)", p.name, p.level, p.raceToken, p.classToken),
            "Shield: " .. shieldStr .. "  |  Stance: |cffffcc00" .. stanceStr .. "|r",
            "Heal Pots: " .. potStr,
            "Mode: " .. padActiveStr .. "  |  " .. compatStr,
            profStr,
            "|cffffcc00Next Talent:|r " .. nextTalentText,
        }, "\n"))

        padModeBtn:SetText("Gamepad: " .. (ns.db.gamepad.mode or "AUTO"))
        local style = (ns.db.gamepad and ns.db.gamepad.iconStyle) or "PLAYSTATION"
        local pad = ns.GetPadIcons(12, style)
        if style == "PLAYSTATION" then
            padStyleBtn:SetText("Icons: PS " .. pad.X .. pad.Y)
        else
            padStyleBtn:SetText("Icons: Xbox " .. pad.X .. pad.Y)
        end

        hudAlphaLbl:SetText(string.format("HUD Bar: |cffffffff%.0f%%|r", (ns.db.combat.hudAlpha or 1.0) * 100))
        threatAlphaLbl:SetText(string.format("Threat Meter: |cffffffff%.0f%%|r", (ns.db.threat.alpha or 1.0) * 100))
        menuAlphaLbl:SetText(string.format("Menus/Panels: |cffffffff%.0f%%|r", (ns.db.gui.alpha or 1.0) * 100))
        if cbAutoBuy and cbAutoBuy.label then
            local targetCnt = (ns.db.qol and ns.db.qol.healingPotionTargetCount) or 5
            cbAutoBuy.label:SetText(string.format("Auto-Buy Healing Potions (Up to %d)", targetCnt))
        end

        for i = 1, #checkboxes do
            checkboxes[i]:Refresh()
        end
    end
end

--------------------------------------------------------------------------------
-- Tab 2: One-Button Combat, Grab Macros & Gamepad Layout
--------------------------------------------------------------------------------
local function BuildCombatTab(panel)
    local leftCard = CreateCard(panel, 310, 406, "1-Button Tank & Controller Options")
    leftCard:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -8)

    local styleBtn = CreateButton(leftCard, 2, 288, 24)
    styleBtn:SetPoint("TOP", leftCard, "TOP", 0, -26)
    styleBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.db.combat.combatStyle = (ns.db.combat.combatStyle == "SPLIT") and "BRAINOFF" or "SPLIT"
        ns.OneButton.ApplySettings()
        panel.Refresh()
    end)

    local checkboxes = {}
    local opts = {
        { "Show HUD / Status Strip",             function() return ns.db.combat.showHUD end,                 function(v) ns.db.combat.showHUD = v; ns.OneButton.ApplySettings() end },
        { "Lock HUD Position",                   function() return ns.db.combat.lockHUD end,                 function(v) ns.db.combat.lockHUD = v; ns.OneButton.ApplySettings() end },
        { "Auto-Target Next Enemy on Kill",      function() return ns.db.combat.autoTargetNext end,          function(v) ns.db.combat.autoTargetNext = v; ns.OneButton.RefreshSecureButtons(); panel.Refresh() end },
        { "Queue Off-GCD Cleave in 1-Btn All",   function() return ns.db.combat.queueCleaveInAll end,        function(v) ns.db.combat.queueCleaveInAll = v; ns.OneButton.RefreshSecureButtons(); panel.Refresh() end },
        { "Skip Charge in Macro (Vanguard Fix)", function() return ns.db.combat.skipChargeInMacro end,       function(v) ns.db.combat.skipChargeInMacro = v; ns.OneButton.RefreshSecureButtons(); panel.Refresh() end },
        { "Auto-Tab Targets in Split AoE",       function() return ns.db.combat.cycleAoETargets end,         function(v) ns.db.combat.cycleAoETargets = v; ns.OneButton.RefreshSecureButtons(); panel.Refresh() end },
        { "Auto-Enter Defensive Stance",         function() return ns.db.combat.autoDefensiveStance end,     function(v) ns.db.combat.autoDefensiveStance = v; ns.OneButton.RefreshSecureButtons(); panel.Refresh() end },
        { "Weave Off-GCD Shield Block",          function() return ns.db.combat.weaveShieldBlock end,        function(v) ns.db.combat.weaveShieldBlock = v; ns.OneButton.RefreshSecureButtons(); panel.Refresh() end },
        { "Auto-Bloodrage in Combat",            function() return ns.db.combat.includeBloodrageInCombat end,function(v) ns.db.combat.includeBloodrageInCombat = v; ns.OneButton.RefreshSecureButtons(); panel.Refresh() end },
        { "Human 'Will to Survive' Auto-Break",  function() return ns.db.combat.includeWillToSurvive end,    function(v) ns.db.combat.includeWillToSurvive = v; ns.OneButton.RefreshSecureButtons(); panel.Refresh() end },
    }
    for i = 1, #opts do
        local o = opts[i]
        local cb = CreateCheckbox(leftCard, 2, o[1], o[2], o[3])
        cb:SetPoint("TOPLEFT", leftCard, "TOPLEFT", 10, -52 - (i - 1) * 18.8)
        table.insert(checkboxes, cb)
    end

    -- HUD Scale
    local scaleLbl = leftCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scaleLbl:SetPoint("TOPLEFT", leftCard, "TOPLEFT", 14, -244)
    scaleLbl:SetWidth(134)
    scaleLbl:SetJustifyH("LEFT")

    local scaleDown = RegisterFocusable(2, CreateFrame("Button", nil, leftCard, "UIPanelButtonTemplate"))
    scaleDown:SetSize(26, 20)
    scaleDown:SetPoint("LEFT", scaleLbl, "RIGHT", 6, 0)
    scaleDown:SetText("-")
    scaleDown:SetScript("OnClick", function()
        ns.PlayClickSound(false)
        ns.db.combat.hudScale = math.max(0.7, math.floor((ns.db.combat.hudScale - 0.1) * 10 + 0.5) / 10)
        ns.OneButton.ApplySettings()
        panel.Refresh()
    end)

    local scaleUp = RegisterFocusable(2, CreateFrame("Button", nil, leftCard, "UIPanelButtonTemplate"))
    scaleUp:SetSize(26, 20)
    scaleUp:SetPoint("LEFT", scaleDown, "RIGHT", 4, 0)
    scaleUp:SetText("+")
    scaleUp:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.db.combat.hudScale = math.min(1.5, math.floor((ns.db.combat.hudScale + 0.1) * 10 + 0.5) / 10)
        ns.OneButton.ApplySettings()
        panel.Refresh()
    end)

    -- HUD Transparency / Opacity
    local hudAlphaLbl = leftCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hudAlphaLbl:SetPoint("TOPLEFT", leftCard, "TOPLEFT", 14, -268)
    hudAlphaLbl:SetWidth(134)
    hudAlphaLbl:SetJustifyH("LEFT")

    local hudAlphaDown = RegisterFocusable(2, CreateFrame("Button", nil, leftCard, "UIPanelButtonTemplate"))
    hudAlphaDown:SetSize(26, 20)
    hudAlphaDown:SetPoint("LEFT", hudAlphaLbl, "RIGHT", 6, 0)
    hudAlphaDown:SetText("-")
    hudAlphaDown:SetScript("OnClick", function()
        ns.PlayClickSound(false)
        ns.db.combat.hudAlpha = ns.ClampAlpha((ns.db.combat.hudAlpha or 1.0) - 0.1, 0.2)
        ns.ApplyAllAlphas()
        GUI.RefreshAll()
    end)

    local hudAlphaUp = RegisterFocusable(2, CreateFrame("Button", nil, leftCard, "UIPanelButtonTemplate"))
    hudAlphaUp:SetSize(26, 20)
    hudAlphaUp:SetPoint("LEFT", hudAlphaDown, "RIGHT", 4, 0)
    hudAlphaUp:SetText("+")
    hudAlphaUp:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.db.combat.hudAlpha = ns.ClampAlpha((ns.db.combat.hudAlpha or 1.0) + 0.1, 0.2)
        ns.ApplyAllAlphas()
        GUI.RefreshAll()
    end)

    -- Quick Controller Icon Switcher (PlayStation <-> Xbox)
    local iconToggleBtn = CreateButton(leftCard, 2, 286, 22)
    iconToggleBtn:SetPoint("TOP", leftCard, "TOP", 0, -293)
    iconToggleBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.SetGamepadIconStyle(nil, true)
    end)

    -- Healing Potion Input
    local potLbl = leftCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    potLbl:SetPoint("TOPLEFT", leftCard, "TOPLEFT", 14, -322)
    potLbl:SetPoint("TOPRIGHT", leftCard, "TOPRIGHT", -12, -322)
    potLbl:SetJustifyH("LEFT")
    if potLbl.SetWordWrap then potLbl:SetWordWrap(false) end
    potLbl:SetText("Panic Healing Potion:")

    local potBox = CreateFrame("EditBox", nil, leftCard, "InputBoxTemplate")
    potBox:SetSize(180, 20)
    potBox:SetPoint("TOPLEFT", potLbl, "BOTTOMLEFT", 4, -4)
    potBox:SetAutoFocus(false)
    potBox:SetScript("OnEnterPressed", function(self)
        ns.db.combat.potionName = self:GetText() or ""
        self:ClearFocus()
        ns.OneButton.RefreshSecureButtons()
        panel.Refresh()
    end)

    local savePotBtn = CreateButton(leftCard, 2, 56, 22, "Apply")
    savePotBtn:SetPoint("LEFT", potBox, "RIGHT", 6, 0)
    savePotBtn:SetScript("OnClick", function()
        ns.db.combat.potionName = potBox:GetText() or ""
        potBox:ClearFocus()
        ns.OneButton.RefreshSecureButtons()
        panel.Refresh()
    end)

    local syncBtn = CreateButton(leftCard, 2, 286, 26, "Sync All Macros to Blizzard /macro")
    syncBtn:SetPoint("BOTTOM", leftCard, "BOTTOM", 0, 10)
    syncBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        ns.OneButton.SyncBlizzardMacros()
    end)

    -- Right Side: 1-Click Assign Macro onto Bar + Live Preview
    local grabCard = CreateCard(panel, 326, 136, "Click Macro -> Drop on Controller Bar")
    grabCard:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -8)

    local grabButtons = {}
    for i = 1, 6 do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local gb = CreateButton(grabCard, 2, 150, 28)
        gb:SetPoint("TOPLEFT", grabCard, "TOPLEFT", 10 + col * 156, -28 - row * 34)
        gb:SetScript("OnClick", function(self)
            ns.PlayClickSound(true)
            if self._macroKey then
                ns.OneButton.GrabMacro(self._macroKey)
            end
        end)
        grabButtons[i] = gb
    end

    local previewMode = "TIPS" -- "TIPS" (Cheat Sheet) or "CODE" (Live Macro Preview)
    local previewCard = CreateCard(panel, 326, 262, "Combat Cheat Sheet & Live Macros")
    previewCard:SetPoint("TOP", grabCard, "BOTTOM", 0, -8)

    local tipsModeBtn = CreateButton(previewCard, 2, 150, 20, "How to Play (Tips)")
    tipsModeBtn:SetPoint("TOPLEFT", previewCard, "TOPLEFT", 10, -25)

    local codeModeBtn = CreateButton(previewCard, 2, 150, 20, "Live Macro Code")
    codeModeBtn:SetPoint("LEFT", tipsModeBtn, "RIGHT", 6, 0)

    local scrollOuter, scrollContent = CreateScrollArea(previewCard, 306, 202, 2)
    scrollOuter:SetPoint("TOP", previewCard, "TOP", 0, -49)

    local previewText = scrollContent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewText:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 2, -2)
    previewText:SetWidth(262)
    previewText:SetJustifyH("LEFT")
    previewText:SetJustifyV("TOP")
    previewText:SetSpacing(2)

    tipsModeBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        previewMode = "TIPS"
        panel.Refresh()
    end)
    codeModeBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        previewMode = "CODE"
        panel.Refresh()
    end)

    panel.Refresh = function()
        local isBrainOff = ns.OneButton.IsBrainOffMode()
        styleBtn:SetText(isBrainOff and "Mode: 1-Button 'Brain-Off' (Switch)" or "Mode: Split ST + AoE (Switch)")
        for i = 1, #checkboxes do
            checkboxes[i]:Refresh()
        end
        scaleLbl:SetText(string.format("HUD Bar Scale: |cffffffff%.0f%%|r", (ns.db.combat.hudScale or 1.0) * 100))
        hudAlphaLbl:SetText(string.format("HUD Opacity: |cffffffff%.0f%%|r", (ns.db.combat.hudAlpha or 1.0) * 100))
        local healSum = (ns.OneButton and ns.OneButton.GetHealingItemsSummary) and ns.OneButton.GetHealingItemsSummary() or nil
        if healSum and healSum.hasEmergencyHeal then
            local pName = (healSum.potion and healSum.potion.name) or (healSum.healthstone and healSum.healthstone.name) or "Potion"
            potLbl:SetText("Panic Potion (|cff00ff66" .. pName .. " x" .. tostring(healSum.totalPotions + (healSum.healthstone and healSum.healthstone.count or 0)) .. "|r):")
        else
            potLbl:SetText("Panic Potion (|cffff55550 in Bags — Restock!|r):")
        end
        potBox:SetText(ns.db.combat.potionName or "")

        local isPad = ns.IsGamepadActive()
        local style = (ns.db.gamepad and ns.db.gamepad.iconStyle) or "PLAYSTATION"
        local pad = ns.GetPadIcons(13, style)
        if style == "PLAYSTATION" then
            iconToggleBtn:SetText("Icons: PlayStation " .. pad.X .. pad.Y .. pad.B .. pad.A .. " (Switch)")
        else
            iconToggleBtn:SetText("Icons: Xbox " .. pad.X .. pad.Y .. pad.B .. pad.A .. " (Switch)")
        end

        if ns.OneButton and ns.OneButton.RefreshMacroBindings then
            ns.OneButton.RefreshMacroBindings()
        end
        local defs = ns.OneButton.BuildMacroTexts()
        local activeOrder = ns.OneButton.GetActiveMacroOrder()
        local displayKeys = isBrainOff
            and { "ALL", "PROC", "TAUNT", "KICK", "SAVE", "HUMAN" }
            or  { "ST",  "AOE",  "TAUNT", "KICK", "SAVE", "HUMAN" }

        local recSlotIconsByKey = {
            ALL   = pad.RT .. "+" .. pad.X,
            PROC  = pad.RT .. "+" .. pad.Y,
            ST    = pad.RT .. "+" .. pad.X,
            AOE   = pad.RT .. "+" .. pad.Y,
            TAUNT = pad.LT .. "+" .. pad.X,
            KICK  = pad.LT .. "+" .. pad.Y,
            SAVE  = pad.LT .. "+" .. pad.B,
            HUMAN = pad.RT .. "+" .. pad.A,
        }

        local function ResolveSlotLabel(key)
            local rec = recSlotIconsByKey[key] or (defs[key] and defs[key].padSlot) or ""
            if ns.OneButton and ns.OneButton.GetDisplayBindForMacro then
                local disp, auto = ns.OneButton.GetDisplayBindForMacro(key, rec, 13, style)
                return disp, auto
            end
            return rec, false
        end

        local activeMap = {}
        for i = 1, #activeOrder do activeMap[activeOrder[i]] = true end

        for i = 1, 6 do
            local key = displayKeys[i]
            local d = defs[key]
            local gb = grabButtons[i]
            gb._macroKey = key
            local dispSlot, isAuto = ResolveSlotLabel(key)
            if isPad then
                local col = isAuto and "|cff00ff96" or ""
                local endCol = isAuto and "|r" or ""
                gb:SetText(string.format("%s [%s%s%s]", d.name, col, dispSlot, endCol))
                gb:Enable()
            else
                gb:SetText(isAuto and string.format("%s [%s]", d.name, dispSlot) or d.name)
                if activeMap[key] then gb:Enable() else gb:Disable() end
            end
        end

        if previewMode == "TIPS" then
            tipsModeBtn:Disable()
            codeModeBtn:Enable()
            local mainKey  = isBrainOff and "ALL"  or "ST"
            local subKey   = isBrainOff and "PROC" or "AOE"
            local mainName = isBrainOff and "TANK" or "1TGT / AOE"
            local subName  = isBrainOff and "NUKE" or "AOE"
            local rtMain   = ResolveSlotLabel(mainKey)
            local rtSub    = ResolveSlotLabel(subKey)
            local rtHeal   = ResolveSlotLabel("HUMAN")
            local ltTaunt  = ResolveSlotLabel("TAUNT")
            local ltKick   = ResolveSlotLabel("KICK")
            local ltSave   = ResolveSlotLabel("SAVE")

            local tipsLines = {
                "|cff00ff96MAIN COMBAT (HUD auto-tracks your bar bindings!):|r",
                string.format("|cffffd100• %s [%s]:|r Main button — Charge in, enter Def Stance, and |cfffffffftap ~1x/sec|r all fight (Sunder, Demo, T-Clap, Shield Block, Cleave + auto Victory Rush!).", mainName, rtMain),
                string.format("|cffffd100• %s [%s]:|r Big bonus hit — tap when Revenge or Victory Rush lights up (+ Shield Block), then go right back to %s!", subName, rtSub, mainName),
                string.format("|cffffd100• HEAL [%s]:|r Real self-heal — drinks your bag Healing Potion / Healthstone in combat, or Bandages yourself out of combat!", rtHeal),
                "",
                "|cff66ccffUTILITY & PANIC:|r",
                string.format("|cffffd100• PULL [%s]:|r Out of combat: Charge to pull. In combat: Taunt a loose mob back onto you!", ltTaunt),
                string.format("|cffffd100• KICK [%s]:|r In combat: interrupt casters (Shield Bash). Out of combat: Battle Shout + Bloodrage.", ltKick),
                string.format("|cffffd100• SAVE [%s]:|r Panic cooldowns (~30%% HP) — pops Last Stand + Shield Wall + Shield Block + Potion!", ltSave),
                "",
                "|cffc79c6eEASY FIGHT FLOW:|r",
                string.format("1) Face mob -> tap %s to Charge in.", rtMain),
                string.format("2) Tap %s ~1x/sec -> tap %s when Revenge/Victory Rush glows.", rtMain, rtSub),
                string.format("3) Low HP? Tap %s to heal (or %s for panic CDs)!  |cff888888(/tank binds)|r", rtHeal, ltSave),
            }
            previewText:SetText(table.concat(tipsLines, "\n"))
        else
            tipsModeBtn:Enable()
            codeModeBtn:Disable()
            local out = {}
            for i = 1, #activeOrder do
                local key = activeOrder[i]
                local d = defs[key]
                local dispSlot = ResolveSlotLabel(key)
                local slotHint = (isPad or dispSlot ~= "") and ("  |cff66ccff[" .. dispSlot .. "]|r") or ""
                table.insert(out, string.format("|cff00ff96%s|r%s (%d/255):\n|cffdddddd%s|r", d.name, slotHint, #d.macro, d.macro))
            end
            previewText:SetText(table.concat(out, "\n\n"))
        end
        scrollContent:SetHeight(math.max(196, previewText:GetStringHeight() + 24))
    end
end

--------------------------------------------------------------------------------
-- Tab 3: Tank Loot Compare & Bag Scanner
--------------------------------------------------------------------------------
local function BuildLootTab(panel)
    local topCard = CreateCard(panel, 646, 110, "Tank Loot Compare Presets & Tooltip Options")
    topCard:SetPoint("TOP", panel, "TOP", 0, -8)

    local presetButtons = {}
    local presetOrder = { "BALANCED", "LEVELING", "SURVIVAL", "THREAT", "CUSTOM" }
    local presetShort = {
        BALANCED = "Balanced",
        LEVELING = "Leveling 1-59",
        SURVIVAL = "Max Survival",
        THREAT   = "Max Threat",
        CUSTOM   = "Custom",
    }

    for i = 1, #presetOrder do
        local pKey = presetOrder[i]
        local b = RegisterFocusable(3, CreateFrame("Button", nil, topCard, "UIPanelButtonTemplate"))
        b:SetSize(118, 24)
        b:SetPoint("TOPLEFT", topCard, "TOPLEFT", 12 + (i - 1) * 125, -28)
        b:SetText(presetShort[pKey])
        b:SetScript("OnClick", function()
            ns.PlayClickSound(true)
            ns.db.loot.preset = pKey
            panel.Refresh()
        end)
        presetButtons[pKey] = b
    end

    local presetDesc = topCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    presetDesc:SetPoint("TOPLEFT", topCard, "TOPLEFT", 14, -56)
    presetDesc:SetPoint("TOPRIGHT", topCard, "TOPRIGHT", -14, -56)
    presetDesc:SetJustifyH("LEFT")

    local cbEnabled = CreateCheckbox(topCard, 3, "Enable Tooltips", function() return ns.db.loot.enabled end, function(v) ns.db.loot.enabled = v end)
    cbEnabled:SetPoint("BOTTOMLEFT", topCard, "BOTTOMLEFT", 10, 6)
    local cbScore = CreateCheckbox(topCard, 3, "Show Score", function() return ns.db.loot.showScore end, function(v) ns.db.loot.showScore = v end)
    cbScore:SetPoint("LEFT", cbEnabled, "RIGHT", 120, 0)
    local cbPct = CreateCheckbox(topCard, 3, "Show % Diff", function() return ns.db.loot.showPercent end, function(v) ns.db.loot.showPercent = v end)
    cbPct:SetPoint("LEFT", cbScore, "RIGHT", 105, 0)
    local cbAdv = CreateCheckbox(topCard, 3, "Show Tank Advice", function() return ns.db.loot.showAdvice end, function(v) ns.db.loot.showAdvice = v end)
    cbAdv:SetPoint("LEFT", cbPct, "RIGHT", 105, 0)

    local weightsCard = CreateCard(panel, 316, 246, "Active Stat Weights (-/+ to Edit)")
    weightsCard:SetPoint("TOPLEFT", topCard, "BOTTOMLEFT", 0, -10)
    local wScrollOuter, wContent = CreateScrollArea(weightsCard, 296, 208, 3)
    wScrollOuter:SetPoint("TOP", weightsCard, "TOP", 0, -28)

    local statRows = {}
    for i = 1, #ns.Data.StatOrder do
        local statKey = ns.Data.StatOrder[i]
        local row = CreateFrame("Frame", nil, wContent)
        row:SetSize(252, 22)
        row:SetPoint("TOPLEFT", wContent, "TOPLEFT", 2, -(i - 1) * 23)

        local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameTxt:SetPoint("LEFT", row, "LEFT", 2, 0)
        nameTxt:SetText(ns.Data.StatLabels[statKey] or statKey)

        local plusBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        plusBtn:SetSize(20, 18)
        plusBtn:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        plusBtn:SetText("+")

        local valTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        valTxt:SetPoint("RIGHT", plusBtn, "LEFT", -6, 0)
        valTxt:SetWidth(36)
        valTxt:SetJustifyH("RIGHT")

        local minusBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        minusBtn:SetSize(20, 18)
        minusBtn:SetPoint("RIGHT", valTxt, "LEFT", -6, 0)
        minusBtn:SetText("-")

        local function Adjust(delta)
            if ns.db.loot.preset ~= "CUSTOM" then
                local active = ns.LootCompare.GetActiveWeights()
                for k, v in pairs(active) do
                    ns.db.loot.customWeights[k] = v
                end
                ns.db.loot.preset = "CUSTOM"
            end
            local step = (statKey == "ARMOR") and 0.02 or 0.2
            local cur = ns.db.loot.customWeights[statKey] or 0
            ns.db.loot.customWeights[statKey] = math.max(0, math.floor((cur + delta * step) * 100 + 0.5) / 100)
            panel.Refresh()
        end
        plusBtn:SetScript("OnClick", function() Adjust(1) end)
        minusBtn:SetScript("OnClick", function() Adjust(-1) end)

        statRows[statKey] = valTxt
    end
    wContent:SetHeight(#ns.Data.StatOrder * 23 + 8)

    local bagCard = CreateCard(panel, 320, 246, "Bag Upgrade Scanner & Stat Caps")
    bagCard:SetPoint("TOPRIGHT", topCard, "BOTTOMRIGHT", 0, -10)

    local scanBtn = CreateButton(bagCard, 3, 144, 24, "Scan Bags")
    scanBtn:SetPoint("TOPLEFT", bagCard, "TOPLEFT", 12, -28)

    local equipBtn = CreateButton(bagCard, 3, 144, 24, "1-Click Equip Best")
    equipBtn:SetPoint("TOPRIGHT", bagCard, "TOPRIGHT", -12, -28)

    local bagText = bagCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bagText:SetPoint("TOPLEFT", bagCard, "TOPLEFT", 12, -58)
    bagText:SetPoint("TOPRIGHT", bagCard, "TOPRIGHT", -12, -58)
    bagText:SetHeight(92)
    bagText:SetJustifyH("LEFT")
    bagText:SetJustifyV("TOP")
    bagText:SetSpacing(2)
    bagText:SetText("|cffaaaaaaClick 'Scan Bags' to preview, or '1-Click Equip Best' to equip all Tank upgrades out of combat!|r")

    scanBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        local upgrades = ns.LootCompare.ScanBags()
        if #upgrades == 0 then
            bagText:SetText("|cff00ff66All set!|r No better Tank gear found in your bags right now.")
        else
            local lines = { string.format("|cff00ff66Found %d Tank Upgrade(s) in bags:|r", #upgrades) }
            for i = 1, math.min(#upgrades, 5) do
                local u = upgrades[i]
                table.insert(lines, string.format("%d. %s |cff00ff66+%.1f (+%.1f%%)|r (Bag %d)", i, u.name, u.diff, u.pct, u.bag))
            end
            bagText:SetText(table.concat(lines, "\n"))
        end
    end)

    equipBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        local n = ns.LootCompare.EquipBagUpgrades()
        if n > 0 then
            bagText:SetText(string.format("|cff00ff66Equipped %d Tank upgrade(s)!|r (2H weapons skipped to protect your shield.)", n))
        else
            bagText:SetText("|cff00ff66Already wearing the best Tank gear in your bags!|r")
        end
    end)

    local capsText = bagCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    capsText:SetPoint("BOTTOMLEFT", bagCard, "BOTTOMLEFT", 12, 10)
    capsText:SetPoint("BOTTOMRIGHT", bagCard, "BOTTOMRIGHT", -12, 10)
    capsText:SetJustifyH("LEFT")
    capsText:SetSpacing(2)
    capsText:SetText(
        "|cffc79c6eLv 60 Forever Tank Caps:|r\n"
        .. "• " .. ns.Data.TankCaps.hitCap .. "\n"
        .. "• " .. ns.Data.TankCaps.expertiseDodge .. "\n"
        .. "• " .. ns.Data.TankCaps.defenseCap
    )

    panel.Refresh = function()
        cbEnabled:Refresh(); cbScore:Refresh(); cbPct:Refresh(); cbAdv:Refresh()
        local curKey = ns.db.loot.preset or "BALANCED"
        local pData = ns.Data.LootPresets[curKey] or ns.Data.LootPresets.BALANCED
        presetDesc:SetText("|cff88ccffActive:|r " .. pData.label .. " — |cffcccccc" .. pData.desc .. "|r")

        for k, btn in pairs(presetButtons) do
            if k == curKey then btn:Disable() else btn:Enable() end
        end

        local weights = ns.LootCompare.GetActiveWeights()
        for statKey, valTxt in pairs(statRows) do
            valTxt:SetText(string.format("%.2f", weights[statKey] or 0))
        end
    end
end

--------------------------------------------------------------------------------
-- Tab 4: Protection Warrior Talents (1-60)
--------------------------------------------------------------------------------
local function BuildTalentsTab(panel)
    local topCard = CreateCard(panel, 646, 136, "Protection Warrior Talents & Live Build Auditor (WoW: Forever 1.60.1)")
    topCard:SetPoint("TOP", panel, "TOP", 0, -8)

    local presetButtons = {}
    local pKeys = { "LEVELING", "DUNGEON", "RAID" }
    local pLabels = {
        LEVELING = "Leveling (0/17/34)",
        DUNGEON  = "Dungeon (2/17/32)",
        RAID     = "Raid Tank (5/15/31)",
    }
    for i = 1, #pKeys do
        local key = pKeys[i]
        local b = CreateButton(topCard, 4, 204, 22, pLabels[key])
        b:SetPoint("TOPLEFT", topCard, "TOPLEFT", 12 + (i - 1) * 210, -26)
        b:SetScript("OnClick", function()
            ns.PlayClickSound(true)
            ns.db.talents.preset = key
            if ns.TalentHelper and ns.TalentHelper.RefreshTalentOverlay then
                ns.TalentHelper.RefreshTalentOverlay()
            end
            panel.Refresh()
        end)
        presetButtons[key] = b
    end

    local cbOverlay = CreateCheckbox(topCard, 4, "Talent Tree Side Panel (N)",
        function() return ns.db.talents.showOverlay end,
        function(v) ns.db.talents.showOverlay = v; ns.TalentHelper.RefreshTalentOverlay() end)
    cbOverlay:SetPoint("TOPLEFT", topCard, "TOPLEFT", 12, -52)

    local cbGlow = CreateCheckbox(topCard, 4, "Glow 'NEXT' Talent",
        function() return ns.db.talents.highlightNextNode end,
        function(v) ns.db.talents.highlightNextNode = v; ns.TalentHelper.RefreshTalentOverlay() end)
    cbGlow:SetPoint("TOPLEFT", topCard, "TOPLEFT", 214, -52)

    local cbWarn = CreateCheckbox(topCard, 4, "Warn if Misspent (Reset)",
        function() return ns.db.talents.warnMisspent end,
        function(v) ns.db.talents.warnMisspent = v end)
    cbWarn:SetPoint("TOPLEFT", topCard, "TOPLEFT", 386, -52)

    local nextBanner = topCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nextBanner:SetPoint("TOPLEFT", topCard, "TOPLEFT", 14, -78)
    nextBanner:SetPoint("BOTTOMRIGHT", topCard, "BOTTOMRIGHT", -14, 6)
    nextBanner:SetJustifyH("LEFT")
    nextBanner:SetJustifyV("TOP")
    nextBanner:SetSpacing(2)

    local scrollOuter, content = CreateScrollArea(panel, 646, 224, 4)
    scrollOuter:SetPoint("TOP", topCard, "BOTTOM", 0, -8)

    panel.Refresh = function()
        cbOverlay:Refresh()
        cbGlow:Refresh()
        cbWarn:Refresh()

        local preset, curKey = ns.TalentHelper.GetActiveTalentPreset()
        local lv = ns.SafeNumber(UnitLevel("player"), 1)
        local audit = ns.TalentHelper.AuditCurrentBuild()
        local rec = ns.TalentHelper.GetRecommendationForLevel(lv)

        if audit and audit.status == "RESET_RECOMMENDED" then
            nextBanner:SetText(
                "|cffff4444WARNING — " .. audit.statusTitle .. "|r\n"
                .. "|cffffcc00Suggestion:|r " .. (audit.resetAdvice or "")
            )
        elseif audit and audit.status == "MINOR_ORDER" then
            nextBanner:SetText(
                "|cffffcc00" .. audit.statusTitle .. "|r  |  " .. (rec and rec.text or "") .. "\n"
                .. "|cffbbbbbb" .. (audit.resetAdvice or "") .. "|r"
            )
        else
            local statusPrefix = (audit and audit.apiAvailable)
                and ("|cff00ff66" .. audit.statusTitle .. "|r\n")
                or ""
            nextBanner:SetText(statusPrefix .. "|cff00ff96NOW ->|r " .. (rec and rec.text or preset.summary))
        end

        for k, b in pairs(presetButtons) do
            if k == curKey then b:Disable() else b:Enable() end
        end

        ClearChildren(content)
        local y = 0

        -- If misspent points exist, display a clear red reset warning block at the top!
        if audit and audit.wrongPoints > 0 then
            local wrongBox = TrackChild(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
            local rowH = 34 + #audit.wrongTalents * 15
            wrongBox:SetSize(598, rowH)
            wrongBox:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
            wrongBox:SetBackdrop(BACKDROP_CARD)
            wrongBox:SetBackdropColor(0.30, 0.08, 0.08, 0.96)
            wrongBox:SetBackdropBorderColor(1.0, 0.30, 0.30, 1.0)

            local wt = wrongBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            wt:SetPoint("TOPLEFT", wrongBox, "TOPLEFT", 8, -5)
            wt:SetText(string.format("|cffff4444MISSPENT TALENTS (%d pt%s) — WARRIOR TRAINER RESET RECOMMENDED:|r", audit.wrongPoints, audit.wrongPoints == 1 and "" or "s"))

            local lines = {}
            for w = 1, #audit.wrongTalents do
                local item = audit.wrongTalents[w]
                table.insert(lines, string.format("• |cffffffff%s|r (%d pt%s) — |cffffaaaa%s|r", item.name, item.excess, item.excess == 1 and "" or "s", item.reason))
            end
            local wb = wrongBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            wb:SetPoint("TOPLEFT", wt, "BOTTOMLEFT", 0, -3)
            wb:SetPoint("BOTTOMRIGHT", wrongBox, "BOTTOMRIGHT", -8, 4)
            wb:SetJustifyH("LEFT")
            wb:SetJustifyV("TOP")
            wb:SetSpacing(2)
            wb:SetText(table.concat(lines, "\n"))

            y = y + rowH + 6
        end

        for i = 1, #preset.steps do
            local s = preset.steps[i]
            local row = TrackChild(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
            row:SetSize(598, 36)
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
            row:SetBackdrop(BACKDROP_CARD)

            local isCurrent, isDone, rankNote
            if audit and audit.apiAvailable then
                local norm = string.lower(s.talent)
                local live = audit.byName[norm]
                local curR = live and live.ranks or 0
                local targetR = tonumber(string.match(s.ranks, "^(%d+)")) or 1
                isCurrent = audit.nextStep and (audit.nextStep.index == i)
                isDone = (curR >= targetR)
                rankNote = string.format(" [You: %d/%s]", curR, string.match(s.ranks, "/(%d+)") or "1")
            else
                isCurrent = (lv >= s.lvStart and lv <= s.lvEnd)
                isDone = (lv > s.lvEnd)
                rankNote = ""
            end

            if isCurrent then
                row:SetBackdropColor(0.08, 0.28, 0.14, 0.95)
                row:SetBackdropBorderColor(0.0, 0.9, 0.45, 0.9)
            elseif isDone then
                row:SetBackdropColor(0.10, 0.11, 0.14, 0.75)
                row:SetBackdropBorderColor(0.28, 0.28, 0.32, 0.6)
            else
                row:SetBackdropColor(0.12, 0.13, 0.17, 0.9)
                row:SetBackdropBorderColor(0.35, 0.30, 0.24, 0.7)
            end

            local lvRange = (s.lvStart == s.lvEnd) and ("Lv " .. s.lvStart) or ("Lv " .. s.lvStart .. "-" .. s.lvEnd)
            local tag = isCurrent and " |cff00ff66<-- PICK NEXT|r" or (isDone and " |cff888888[Done]|r" or "")
            local treeColor = (s.tree == "Protection") and "|cff66bbff" or (s.tree == "Fury" and "|cffff6666" or "|cffffcc66")

            local line1 = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            line1:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
            line1:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
            line1:SetJustifyH("LEFT")
            if line1.SetWordWrap then line1:SetWordWrap(false) end
            line1:SetText(string.format("|cffffffff%s|r  %s[%s]|r  |cffffd100%s|r (%s)%s%s", lvRange, treeColor, s.tree, s.talent, s.ranks, rankNote, tag))

            local line2 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            line2:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 4)
            line2:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 4)
            line2:SetJustifyH("LEFT")
            if line2.SetWordWrap then line2:SetWordWrap(false) end
            line2:SetText("|cffbbbbbb" .. s.note .. "|r")

            y = y + 40
        end
        content:SetHeight(math.max(216, y + 6))
    end
end

--------------------------------------------------------------------------------
-- Tab 5: WoW: Forever Legacy Skill Tree Assistant (16-Point Cap)
--------------------------------------------------------------------------------
local function BuildLegacyTab(panel)
    local topCard = CreateCard(panel, 646, 92, "WoW: Forever Legacy Skill Tree Assistant (16-Point Launch Cap)")
    topCard:SetPoint("TOP", panel, "TOP", 0, -8)

    local presetButtons = {}
    local pKeys = { "TANK_LEVELING", "TANK_RAID", "TANK_PROFESSIONS" }
    local pLabels = {
        TANK_LEVELING    = "Tank Leveling (1-59)",
        TANK_RAID        = "Lv 60 Raid & Dungeon",
        TANK_PROFESSIONS = "Tank + Professions",
    }
    for i = 1, #pKeys do
        local key = pKeys[i]
        local b = CreateButton(topCard, 5, 204, 24, pLabels[key])
        b:SetPoint("TOPLEFT", topCard, "TOPLEFT", 12 + (i - 1) * 210, -28)
        b:SetScript("OnClick", function()
            ns.PlayClickSound(true)
            ns.db.legacy.preset = key
            panel.Refresh()
        end)
        presetButtons[key] = b
    end
    local staticCount = #(tabFocusables[5] or {})

    local summaryText = topCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("TOPLEFT", topCard, "TOPLEFT", 14, -56)
    summaryText:SetPoint("BOTTOMRIGHT", topCard, "BOTTOMRIGHT", -14, 6)
    summaryText:SetJustifyH("LEFT")
    summaryText:SetJustifyV("TOP")

    local scrollOuter, content = CreateScrollArea(panel, 646, 174, 5)
    scrollOuter:SetPoint("TOP", topCard, "BOTTOM", 0, -8)

    local earnCard = CreateCard(panel, 646, 86, "Fastest Ways to Earn Your First 16 Legacy Points")
    earnCard:SetPoint("TOP", scrollOuter, "BOTTOM", 0, -8)
    local earnText = earnCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    earnText:SetPoint("TOPLEFT", earnCard, "TOPLEFT", 10, -24)
    earnText:SetPoint("BOTTOMRIGHT", earnCard, "BOTTOMRIGHT", -10, 6)
    earnText:SetJustifyH("LEFT")
    earnText:SetJustifyV("TOP")
    earnText:SetSpacing(1)
    earnText:SetText("• " .. table.concat(ns.Data.LegacyEarningTips, "\n• "))

    panel.Refresh = function()
        local preset, curKey = ns.TalentHelper.GetActiveLegacyPreset()
        summaryText:SetText("|cff88ccffPlan:|r " .. preset.summary)

        for k, b in pairs(presetButtons) do
            if k == curKey then b:Disable() else b:Enable() end
        end

        ClearChildren(content)
        ResetDynamicFocusables(5, staticCount)
        local y = 0
        for i = 1, #preset.steps do
            local s = preset.steps[i]
            local checked = ns.TalentHelper.IsLegacyStepChecked(curKey, i)
            local row = TrackChild(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
            row:SetSize(598, 36)
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
            row:SetBackdrop(BACKDROP_CARD)
            if checked then
                row:SetBackdropColor(0.08, 0.22, 0.12, 0.9)
                row:SetBackdropBorderColor(0.1, 0.75, 0.35, 0.8)
            else
                row:SetBackdropColor(0.12, 0.13, 0.17, 0.92)
                row:SetBackdropBorderColor(0.45, 0.37, 0.28, 0.8)
            end

            local cb = RegisterFocusable(5, CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate"))
            cb:SetSize(22, 22)
            cb:SetPoint("LEFT", row, "LEFT", 6, 0)
            cb:SetChecked(checked)
            cb:SetScript("OnClick", function()
                ns.PlayClickSound(true)
                ns.TalentHelper.ToggleLegacyStep(curKey, i)
                panel.Refresh()
            end)

            local treeCol = (s.tree == "Adventure") and "|cff00ff96" or (s.tree == "Resourcefulness" and "|cff66bbff" or "|cffffcc66")
            local l1 = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            l1:SetPoint("TOPLEFT", row, "TOPLEFT", 32, -4)
            l1:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
            l1:SetJustifyH("LEFT")
            if l1.SetWordWrap then l1:SetWordWrap(false) end
            l1:SetText(string.format("Pts %s  %s[%s Tree]|r  |cffffd100%s|r (%s)", s.pts, treeCol, s.tree, s.perk, s.ranks))

            local l2 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            l2:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 32, 4)
            l2:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 4)
            l2:SetJustifyH("LEFT")
            if l2.SetWordWrap then l2:SetWordWrap(false) end
            l2:SetText("|cffbbbbbb" .. s.note .. "|r")

            y = y + 40
        end
        content:SetHeight(math.max(160, y + 6))
    end
end

--------------------------------------------------------------------------------
-- Tab 6: Warrior Trainer Assistant & Human Quests
--------------------------------------------------------------------------------
local function BuildTrainerTab(panel)
    local topCard = CreateCard(panel, 646, 66, "Warrior Trainer Assistant (Saves Gold)", 272)
    topCard:SetPoint("TOP", panel, "TOP", 0, -8)

    local filterButtons = {}
    local filters = {
        { key = "AVAILABLE", label = "Current Level" },
        { key = "UPCOMING",  label = "Next 10 Levels" },
        { key = "ALL",       label = "All 1-60 Spells" },
    }
    for i = 1, #filters do
        local f = filters[i]
        local b = CreateButton(topCard, 6, 115, 22, f.label)
        b:SetPoint("TOPLEFT", topCard, "TOPLEFT", 12 + (i - 1) * 120, -28)
        b:SetScript("OnClick", function()
            ns.PlayClickSound(true)
            ns.db.trainer.filterMode = f.key
            panel.Refresh()
        end)
        filterButtons[f.key] = b
    end

    local cbAuto = CreateCheckbox(topCard, 6, "Auto-Train Must-Buy", function() return ns.db.trainer.autoTrainMustBuy end, function(v) ns.db.trainer.autoTrainMustBuy = v end)
    cbAuto:SetPoint("TOPLEFT", topCard, "TOPLEFT", 384, -10)
    local cbSkip = CreateCheckbox(topCard, 6, "Hide [SKIP]", function() return ns.db.trainer.hideSkipSpells end, function(v) ns.db.trainer.hideSkipSpells = v; panel.Refresh() end)
    cbSkip:SetPoint("TOPLEFT", topCard, "TOPLEFT", 538, -10)
    local cbSide = CreateCheckbox(topCard, 6, "Show Trainer Side Panel", function() return ns.db.trainer.showSidePanel end, function(v) ns.db.trainer.showSidePanel = v end)
    cbSide:SetPoint("TOPLEFT", topCard, "TOPLEFT", 384, -34)

    local scrollOuter, content = CreateScrollArea(panel, 646, 180, 6)
    scrollOuter:SetPoint("TOP", topCard, "BOTTOM", 0, -8)

    local questCard = CreateCard(panel, 646, 112, "Human Warrior Must-Do Milestones & Stormwind Trainers")
    questCard:SetPoint("TOP", scrollOuter, "BOTTOM", 0, -8)
    local qScroll, qContent = CreateScrollArea(questCard, 626, 78)
    qScroll:SetPoint("TOP", questCard, "TOP", 0, -26)
    local qLines = {}
    for i = 1, #ns.Data.HumanQuests do
        local q = ns.Data.HumanQuests[i]
        table.insert(qLines, string.format("|cffffcc00Lv %d — %s|r  |cff88ccff(%s)|r\n  |cffcccccc%s|r", q.level, q.title, q.where, q.why))
    end
    local qText = qContent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    qText:SetPoint("TOPLEFT", qContent, "TOPLEFT", 2, -2)
    qText:SetWidth(582)
    qText:SetJustifyH("LEFT")
    qText:SetJustifyV("TOP")
    qText:SetSpacing(2)
    qText:SetText(table.concat(qLines, "\n"))
    qContent:SetHeight(math.max(74, qText:GetStringHeight() + 12))

    panel.Refresh = function()
        cbAuto:Refresh(); cbSide:Refresh(); cbSkip:Refresh()
        local curMode = ns.db.trainer.filterMode or "AVAILABLE"
        for k, b in pairs(filterButtons) do
            if k == curMode then b:Disable() else b:Enable() end
        end

        ClearChildren(content)
        local list = ns.TrainerHelper.GetFilteredSpells(curMode)
        local y = 0
        if #list == 0 then
            local empty = TrackChild(content, content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
            empty:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -8)
            empty:SetText("No spells match this filter. Try 'Next 10 Levels' or 'All 1-60 Spells'.")
            content:SetHeight(160)
            return
        end

        for i = 1, #list do
            local s = list[i]
            local row = TrackChild(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
            row:SetSize(598, 34)
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
            row:SetBackdrop(BACKDROP_CARD)
            if s.priority == "MUST" then
                row:SetBackdropColor(0.08, 0.19, 0.12, 0.9)
                row:SetBackdropBorderColor(0.1, 0.65, 0.3, 0.75)
            elseif s.priority == "OPT" then
                row:SetBackdropColor(0.16, 0.14, 0.08, 0.85)
                row:SetBackdropBorderColor(0.65, 0.52, 0.15, 0.7)
            else
                row:SetBackdropColor(0.10, 0.10, 0.12, 0.75)
                row:SetBackdropBorderColor(0.3, 0.3, 0.33, 0.6)
            end

            local rankStr = (s.rank and s.rank > 1) and (" (Rank " .. s.rank .. ")") or ""
            local l1 = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            l1:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
            l1:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
            l1:SetJustifyH("LEFT")
            if l1.SetWordWrap then l1:SetWordWrap(false) end
            l1:SetText(string.format("|cffffffffLv %2d|r  %s  |cffffd100%s%s|r", s.level, ns.TrainerHelper.FormatPriority(s.priority), s.name, rankStr))

            local l2 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            l2:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 4)
            l2:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 4)
            l2:SetJustifyH("LEFT")
            if l2.SetWordWrap then l2:SetWordWrap(false) end
            l2:SetText("|cffbbbbbb" .. s.note .. "|r")

            y = y + 37
        end
        content:SetHeight(math.max(165, y + 6))
    end
end

--------------------------------------------------------------------------------
-- Tab 7: Mining & Blacksmithing Easy Mode (WoW: Forever 1.60.1)
--------------------------------------------------------------------------------
local function BuildProfessionsTab(panel)
    local viewMode = "NOW" -- "NOW", "ROADMAP", "TRAINERS"

    local statusCard = CreateCard(panel, 320, 152, "Mining & Blacksmithing Readiness")
    statusCard:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -8)

    local statusText = statusCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", statusCard, "TOPLEFT", 10, -24)
    statusText:SetPoint("BOTTOMRIGHT", statusCard, "BOTTOMRIGHT", -10, 6)
    statusText:SetJustifyH("LEFT")
    statusText:SetJustifyV("TOP")
    statusText:SetSpacing(2)

    local actionCard = CreateCard(panel, 316, 152, "1-Click Profession Macros & Options")
    actionCard:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -8)

    local checkboxes = {}
    local opts = {
        { "Tag Ores, Bars & Tank Mats in Tooltips", function() return ns.db.professions.showMaterialTooltips end, function(v) ns.db.professions.showMaterialTooltips = v end },
        { "Weapon Stone Expiry Reminder (OOC)",     function() return ns.db.professions.weaponStoneReminder end,  function(v) ns.db.professions.weaponStoneReminder = v end },
        { "Find Minerals Tracking Reminder (OOC)",  function() return ns.db.professions.findMineralsReminder end, function(v) ns.db.professions.findMineralsReminder = v end },
    }
    for i = 1, #opts do
        local o = opts[i]
        local cb = CreateCheckbox(actionCard, 7, o[1], o[2], o[3])
        cb:SetPoint("TOPLEFT", actionCard, "TOPLEFT", 10, -24 - (i - 1) * 20)
        table.insert(checkboxes, cb)
    end

    local stoneBtn = CreateButton(actionCard, 7, 294, 22, "Grab Weapon Buff Macro (BUFF)")
    stoneBtn:SetPoint("TOP", actionCard, "TOP", 0, -86)
    stoneBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        if ns.Professions and ns.Professions.GrabStoneMacro then
            ns.Professions.GrabStoneMacro()
        end
    end)

    local mineBtn = CreateButton(actionCard, 7, 144, 22, "Grab MINE Macro")
    mineBtn:SetPoint("TOPLEFT", stoneBtn, "BOTTOMLEFT", 0, -5)
    mineBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        if ns.Professions and ns.Professions.GrabMineMacro then
            ns.Professions.GrabMineMacro()
        end
    end)

    local syncProfBtn = CreateButton(actionCard, 7, 144, 22, "Sync Both /macro")
    syncProfBtn:SetPoint("LEFT", mineBtn, "RIGHT", 6, 0)
    syncProfBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        if ns.Professions and ns.Professions.SyncUtilityMacros then
            ns.Professions.SyncUtilityMacros()
        end
    end)

    local listCard = CreateCard(panel, 646, 210, "Forever 1-300 Mining, Smelting & Tank Blacksmithing Guide")
    listCard:SetPoint("TOP", statusCard, "BOTTOM", 163, -8)

    local modeDefs = {
        { key = "NOW",      label = "Now & Tank Checklist" },
        { key = "ROADMAP",  label = "1-300 Mining & BS Path" },
        { key = "TRAINERS", label = "Trainers & Potions" },
    }
    local modeBtns = {}
    for i = 1, #modeDefs do
        local md = modeDefs[i]
        local b = CreateButton(listCard, 7, 202, 22, md.label)
        b:SetPoint("TOPLEFT", listCard, "TOPLEFT", 10 + (i - 1) * 212, -26)
        b:SetScript("OnClick", function()
            ns.PlayClickSound(true)
            viewMode = md.key
            panel.Refresh()
        end)
        modeBtns[md.key] = b
    end

    local staticFocusCount = #(tabFocusables[7] or {})

    local scrollOuter, content = CreateScrollArea(listCard, 626, 152, 7)
    scrollOuter:SetPoint("TOP", listCard, "TOP", 0, -52)

    panel.Refresh = function()
        for i = 1, #checkboxes do
            checkboxes[i]:Refresh()
        end
        for k, b in pairs(modeBtns) do
            if k == viewMode then b:Disable() else b:Enable() end
        end

        local skills = ns.Professions.GetSkillInfo()
        local scan = ns.Professions.ScanBags()
        local ench = ns.Professions.GetWeaponEnchantStatus()
        local findMin = ns.Professions.IsFindMineralsActive()
        local mTip = ns.Professions.GetNextTrainerTip("mining", skills.mining)
        local bTip = ns.Professions.GetNextTrainerTip("blacksmithing", skills.blacksmithing)

        local mStr = skills.mining.known and string.format("|cff00ff96%d / %d|r", skills.mining.cur, skills.mining.max) or "|cffffcc00Not Learned|r"
        local bStr = skills.blacksmithing.known and string.format("|cff00ff96%d / %d|r", skills.blacksmithing.cur, skills.blacksmithing.max) or "|cffffcc00Not Learned|r"
        local pickStr = scan.hasMiningPick and "|cff00ff66Pick OK|r" or "|cffff5555No Pick!|r"
        local hamStr = scan.hasBlacksmithHammer and "|cff00ff66Hammer OK|r" or "|cffff5555No Hammer!|r"
        local stoneStr = ench.active
            and ("|cff00ff66Active (" .. ench.minutesLeft .. "m)|r")
            or (scan.bestStone and ("|cffffcc00Missing -> Use " .. scan.bestStone.name .. "|r") or "|cffaaaaaaNone in bags|r")
        local minTrackStr = (findMin == true and "|cff00ff66ON|r") or (findMin == false and "|cffff5555OFF|r") or "|cffaaaaaaAuto|r"
        local nextAlert = mTip or bTip or "Forever 1.60.1: Smelt 1-185 (Azerothium 275+) • First Aid crafts Healing Potions!"

        statusText:SetText(table.concat({
            "Mining: " .. mStr .. "   |   Blacksmithing: " .. bStr,
            "Tools: " .. pickStr .. "  •  " .. hamStr .. "  •  Find Minerals: " .. minTrackStr,
            "1H Stone: " .. stoneStr,
            string.format("Bags: |cffffffff%d|r Ores  •  |cffff66ff%d|r Scarce  •  |cffffffff%d|r Bars  •  |cffffffff%d|r Stones  •  |cffffffff%d|r Spikes", scan.ores, scan.scarce or 0, scan.bars, scan.rawStones, scan.shieldSpikes),
            "|cffffd100Next:|r " .. nextAlert,
        }, "\n"))

        ClearChildren(content)
        ResetDynamicFocusables(7, staticFocusCount)
        local y = 2

        if viewMode == "NOW" then
            local mBr = ns.Professions.GetCurrentMiningBracket(skills.mining.cur)
            local bSt = ns.Professions.GetCurrentBSStage(skills.blacksmithing.cur)

            local nowBox = TrackChild(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
            nowBox:SetSize(584, 52)
            nowBox:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
            nowBox:SetBackdrop(BACKDROP_CARD)
            nowBox:SetBackdropColor(0.11, 0.22, 0.16, 0.95)
            nowBox:SetBackdropBorderColor(0.0, 0.85, 0.45, 0.9)

            local n1 = nowBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            n1:SetPoint("TOPLEFT", nowBox, "TOPLEFT", 8, -5)
            n1:SetPoint("TOPRIGHT", nowBox, "TOPRIGHT", -8, -5)
            n1:SetJustifyH("LEFT")
            if n1.SetWordWrap then n1:SetWordWrap(false) end
            n1:SetText("|cff00ff96MINE / SMELT NOW:|r " .. (mBr and (mBr.vein .. " -> " .. mBr.smelt .. " (" .. mBr.zones .. ")") or ""))

            local n2 = nowBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            n2:SetPoint("TOPLEFT", nowBox, "TOPLEFT", 8, -21)
            n2:SetWidth(568)
            n2:SetJustifyH("LEFT")
            n2:SetText("|cffffcc00CRAFT NOW (BS):|r " .. (bSt and bSt.craft or ""))
            y = y + 56

            ns.db.professions.checkedMilestones = ns.db.professions.checkedMilestones or {}
            local list = ns.Data.BlacksmithingTankChecklist or {}
            for i = 1, #list do
                local item = list[i]
                local row = TrackChild(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
                row:SetSize(584, 34)
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
                row:SetBackdrop(BACKDROP_CARD)
                local done = ns.db.professions.checkedMilestones[item.id] and true or false
                if done then
                    row:SetBackdropColor(0.08, 0.17, 0.12, 0.88)
                    row:SetBackdropBorderColor(0.0, 0.7, 0.35, 0.8)
                else
                    row:SetBackdropColor(0.10, 0.11, 0.15, 0.88)
                    row:SetBackdropBorderColor(0.32, 0.28, 0.22, 0.7)
                end

                local cb = CreateCheckbox(row, 7, "", function()
                    return ns.db.professions.checkedMilestones[item.id]
                end, function(val)
                    ns.db.professions.checkedMilestones[item.id] = val
                    panel.Refresh()
                end)
                cb:SetPoint("LEFT", row, "LEFT", 6, 0)
                cb:Refresh()

                local l1 = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                l1:SetPoint("TOPLEFT", row, "TOPLEFT", 32, -4)
                l1:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
                l1:SetJustifyH("LEFT")
                if l1.SetWordWrap then l1:SetWordWrap(false) end
                l1:SetText((done and "|cff00ff66[DONE]|r " or "|cffffd100[TODO]|r ") .. item.label)

                local l2 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                l2:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 32, 4)
                l2:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 4)
                l2:SetJustifyH("LEFT")
                if l2.SetWordWrap then l2:SetWordWrap(false) end
                l2:SetText("|cffbbbbbb" .. item.note .. "|r")

                y = y + 36
            end
        elseif viewMode == "ROADMAP" then
            local mList = ns.Data.MiningBrackets or {}
            local bList = ns.Data.BlacksmithingRoadmap or {}
            local count = math.max(#mList, #bList)
            for i = 1, count do
                local mb = mList[i]
                local bs = bList[i]
                local row = TrackChild(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
                row:SetSize(584, 52)
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
                row:SetBackdrop(BACKDROP_CARD)
                row:SetBackdropColor(0.10, 0.11, 0.15, 0.90)
                row:SetBackdropBorderColor(0.35, 0.30, 0.24, 0.75)

                local l1 = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                l1:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
                l1:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
                l1:SetJustifyH("LEFT")
                if l1.SetWordWrap then l1:SetWordWrap(false) end
                l1:SetText(mb and string.format("|cff66ccffMining %d-%d:|r %s  |  |cff00ff96%s|r (%s)", mb.minSkill, mb.maxSkill, mb.vein, mb.smelt, mb.zones) or "")

                local l2 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                l2:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -19)
                l2:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 4)
                l2:SetJustifyH("LEFT")
                l2:SetJustifyV("TOP")
                l2:SetText(bs and string.format("|cffffcc00BS %d-%d:|r %s — |cffbbbbbb%s|r", bs.minSkill, bs.maxSkill, bs.craft, bs.why) or "")

                y = y + 55
            end
        else
            local function AddTrainerSection(header, entries)
                local hdr = TrackChild(content, content:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
                hdr:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -y)
                hdr:SetText("|cffc79c6e" .. header .. "|r")
                y = y + 18
                for i = 1, #entries do
                    local tr = entries[i]
                    local row = TrackChild(content, CreateFrame("Frame", nil, content, "BackdropTemplate"))
                    row:SetSize(584, 34)
                    row:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
                    row:SetBackdrop(BACKDROP_CARD)
                    row:SetBackdropColor(0.10, 0.11, 0.15, 0.90)
                    row:SetBackdropBorderColor(0.35, 0.30, 0.24, 0.75)

                    local l1 = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    l1:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
                    l1:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
                    l1:SetJustifyH("LEFT")
                    if l1.SetWordWrap then l1:SetWordWrap(false) end
                    l1:SetText("|cff00ff96" .. tr.tier .. "|r  —  |cffffffff" .. tr.who .. "|r")

                    local l2 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    l2:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 4)
                    l2:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 4)
                    l2:SetJustifyH("LEFT")
                    if l2.SetWordWrap then l2:SetWordWrap(false) end
                    l2:SetText("|cffbbbbbb" .. tr.where .. "|r")

                    y = y + 36
                end
                y = y + 6
            end
            AddTrainerSection("Alliance Mining Trainers (Stormwind & Ironforge)", ns.Data.AllianceProfTrainers.mining or {})
            AddTrainerSection("Alliance Blacksmithing & Armorsmith Trainers", ns.Data.AllianceProfTrainers.blacksmithing or {})
            local cons = {}
            for i = 1, #(ns.Data.TankConsumables or {}) do
                local cItem = ns.Data.TankConsumables[i]
                table.insert(cons, { tier = cItem.cat, who = cItem.name, where = cItem.note })
            end
            if #cons > 0 then
                AddTrainerSection("WoW: Forever 1.60.1 Tank Consumables & First Aid Potions", cons)
            end
        end

        content:SetHeight(math.max(148, y + 6))
    end
end

--------------------------------------------------------------------------------
-- Main Tabbed Control Panel Window & Safe Gamepad Capture
--------------------------------------------------------------------------------
function GUI.UpdateGamepadCapture()
    if not mainFrame then return end
    local shouldEnable = mainFrame:IsShown()
        and ns.db and ns.db.gamepad and ns.db.gamepad.enableGUINav
        and not (InCombatLockdown and InCombatLockdown())
    if type(mainFrame.EnableGamePadButton) == "function" then
        pcall(mainFrame.EnableGamePadButton, mainFrame, shouldEnable and true or false)
    end
    if padLegendText then
        local pad = ns.GetPadIcons(13)
        if ns.IsGamepadActive() or (ns.db and ns.db.gamepad and ns.db.gamepad.enableGUINav) then
            padLegendText:SetText(string.format(
                "|cff66ccffController:|r %s/%s Switch Tabs  •  [D-Pad] Move  •  %s Click/Toggle  •  %s Close  •  %s/%s Scroll",
                pad.LB, pad.RB, pad.A, pad.B, pad.X, pad.Y
            ))
        else
            padLegendText:SetText("|cff888888Slash Commands: /tank  |  /tank sync  |  /tank grab st  |  /tank gamepad  |  /tank scan|r")
        end
    end
end

function GUI.SelectTab(idx)
    activeTab = idx
    focusIndex = 0
    if ns.db and ns.db.gui then
        ns.db.gui.lastTab = idx
    end
    for i = 1, #tabPanels do
        if i == idx then
            tabPanels[i]:Show()
            if tabPanels[i].Refresh then
                tabPanels[i]:Refresh()
            end
            tabButtons[i]:Disable()
        else
            tabPanels[i]:Hide()
            tabButtons[i]:Enable()
        end
    end
    if ns.IsGamepadActive() then
        MoveFocus(1)
    elseif focusRing then
        focusRing:Hide()
    end
    GUI.UpdateGamepadCapture()
end

function GUI.ApplyAlpha()
    if not mainFrame then return end
    local a = (ns.db and ns.db.gui and ns.db.gui.alpha) or 1.0
    if ns.ClampAlpha then
        a = ns.ClampAlpha(a, 0.3)
    end
    mainFrame:SetAlpha(a)
end

function GUI.ApplyStyle()
    if mainFrame then
        ns.ApplyBackdropStyle(mainFrame, BACKDROP_DARK, 0.06, 0.07, 0.10, 0.96, 0.78, 0.61, 0.43, 1.0)
    end
    for i = 1, #styledFrames do
        local e = styledFrames[i]
        ns.ApplyBackdropStyle(e.frame, e.def, e.bg[1], e.bg[2], e.bg[3], e.bg[4], e.br[1], e.br[2], e.br[3], e.br[4])
    end
end

function GUI.RefreshAll()
    GUI.ApplyAlpha()
    if mainFrame and mainFrame:IsShown() and tabPanels[activeTab] and tabPanels[activeTab].Refresh then
        tabPanels[activeTab]:Refresh()
    end
    GUI.UpdateGamepadCapture()
    GUI.UpdateLauncher()
end

local function CreateMainFrame()
    if mainFrame then return mainFrame end

    local f = CreateFrame("Frame", "HumanTankEasyModeGUI", UIParent, "BackdropTemplate")
    f:SetSize(674, 524)
    f:SetPoint(ns.db.gui.point or "CENTER", UIParent, ns.db.gui.relPoint or ns.db.gui.point or "CENTER", ns.db.gui.x or 0, ns.db.gui.y or 0)
    ns.ApplyBackdropStyle(f, BACKDROP_DARK, 0.06, 0.07, 0.10, 0.96, 0.78, 0.61, 0.43, 1.0)
    f:SetFrameStrata("DIALOG")
    ns.MakeFrameDraggable(f, {
        addTitleHandle = { height = 34, rightInset = 36 },
        onSavePos = function(pt, relPt, x, y)
            ns.db.gui.point = pt
            ns.db.gui.relPoint = relPt
            ns.db.gui.x = x
            ns.db.gui.y = y
        end,
    })

    -- Safe native Gamepad button handler (ONLY active while GUI is shown!)
    f:SetScript("OnGamePadButtonDown", HandleGamePadButton)
    f:SetScript("OnShow", function()
        GUI.ApplyAlpha()
        GUI.ApplyStyle()
        GUI.UpdateGamepadCapture()
    end)
    f:SetScript("OnHide", function(self)
        if type(self.EnableGamePadButton) == "function" then
            pcall(self.EnableGamePadButton, self, false)
        end
        if focusRing then focusRing:Hide() end
    end)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "HumanTankEasyModeGUI")
    end

    -- Golden Gamepad Focus Highlight Ring
    focusRing = CreateFrame("Frame", nil, f, "BackdropTemplate")
    focusRing:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
    })
    focusRing:SetBackdropBorderColor(0.0, 1.0, 0.55, 1.0)
    focusRing:EnableMouse(false)
    if type(focusRing.SetMouseClickEnabled) == "function" then
        pcall(focusRing.SetMouseClickEnabled, focusRing, false)
    end
    focusRing:Hide()

    -- Header Bar
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    icon:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText(ns.displayName .. "  |cff888888v" .. ns.version .. " (WoW: Forever + Gamepad)|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    ns.WireCloseButton(closeBtn, f, function()
        GUI.Toggle()
    end)

    -- Navigation Tabs (7 tabs cleanly fitted across 674px)
    local tabDefs = {
        { label = "Dashboard",  builder = BuildDashboardTab },
        { label = "1-Button",   builder = BuildCombatTab },
        { label = "Loot",       builder = BuildLootTab },
        { label = "Talents",    builder = BuildTalentsTab },
        { label = "Legacy",     builder = BuildLegacyTab },
        { label = "Trainer",    builder = BuildTrainerTab },
        { label = "Mine & BS",  builder = BuildProfessionsTab },
    }

    for i = 1, #tabDefs do
        local def = tabDefs[i]
        local tb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tb:SetSize(90, 24)
        tb:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * 93, -40)
        tb:SetText(def.label)
        tb:SetScript("OnClick", function()
            ns.PlayClickSound(true)
            GUI.SelectTab(i)
        end)
        tabButtons[i] = tb

        local panel = CreateFrame("Frame", nil, f)
        panel:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -68)
        panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 24)
        panel:Hide()
        def.builder(panel)
        tabPanels[i] = panel
    end

    -- Bottom Controller / Slash Legend Strip
    padLegendText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    padLegendText:SetPoint("BOTTOM", f, "BOTTOM", 0, 7)

    mainFrame = f
    local startTab = (ns.db.gui and ns.db.gui.lastTab) or 1
    if startTab < 1 or startTab > #tabDefs then startTab = 1 end
    GUI.SelectTab(startTab)
    return f
end

function GUI.OpenToTab(idx)
    local f = CreateMainFrame()
    if not f:IsShown() then
        f:Show()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        end
    end
    GUI.SelectTab(idx or 1)
end

function GUI.Toggle()
    local f = CreateMainFrame()
    if f:IsShown() then
        f:Hide()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_CLOSE then
            PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
        end
    else
        f:Show()
        GUI.SelectTab(activeTab)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        end
    end
end

-- Automatically disable GUI gamepad capture if player enters combat!
ns.RegisterCallback("PLAYER_REGEN_DISABLED", function()
    if mainFrame and type(mainFrame.EnableGamePadButton) == "function" then
        pcall(mainFrame.EnableGamePadButton, mainFrame, false)
    end
end)

--------------------------------------------------------------------------------
-- Circular Minimap Shield Button (Safe Fallback if Minimap is Hidden)
--------------------------------------------------------------------------------
local function UpdateMinimapPos()
    if not launcherBtn then return end
    if Minimap and type(Minimap.GetCenter) == "function" then
        local rad = math.rad((ns.db and ns.db.minimapAngle) or 215)
        launcherBtn:ClearAllPoints()
        launcherBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * 80, math.sin(rad) * 80)
    else
        launcherBtn:ClearAllPoints()
        launcherBtn:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -190, -140)
    end
end

function GUI.UpdateLauncher()
    if not launcherBtn then return end
    if ns.db and ns.db.showMinimapButton then
        launcherBtn:Show()
        UpdateMinimapPos()
    else
        launcherBtn:Hide()
    end
end

local function CreateLauncherButton()
    if launcherBtn then return end
    local parent = Minimap or UIParent
    local btn = CreateFrame("Button", "HumanTankEasyModeLauncher", parent)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    if btn.SetHighlightTexture then
        btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    end

    local tex = btn:CreateTexture(nil, "BACKGROUND")
    tex:SetSize(20, 20)
    tex:SetPoint("CENTER", btn, "CENTER", 0, 1)
    tex:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance")
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:RegisterForDrag("RightButton")
    btn:SetScript("OnDragStart", function(self)
        if Minimap and type(Minimap.GetCenter) == "function" and type(GetCursorPosition) == "function" then
            self:SetScript("OnUpdate", function()
                local mx, my = Minimap:GetCenter()
                local cx, cy = GetCursorPosition()
                local scale = (Minimap.GetEffectiveScale and Minimap:GetEffectiveScale()) or 1
                if mx and my and cx and cy then
                    ns.db.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
                    UpdateMinimapPos()
                end
            end)
        end
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if not mainFrame or not mainFrame:IsShown() then
                GUI.Toggle()
            end
            GUI.SelectTab(2)
        else
            GUI.Toggle()
        end
    end)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Human Tank: Easy Mode v" .. ns.version, 0.78, 0.61, 0.43)
        GameTooltip:AddLine("|cff00ff96Left-Click:|r Open Tank Control Panel", 1, 1, 1)
        GameTooltip:AddLine("|cffffcc00Right-Click:|r Open 1-Button & Gamepad Macros", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cffaaaaaaRight-Drag:|r Move around Minimap", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    launcherBtn = btn
    GUI.UpdateLauncher()
end

--------------------------------------------------------------------------------
-- Modern WoW: Forever Settings API Launcher (Esc -> Options -> AddOns)
--------------------------------------------------------------------------------
local function RegisterBlizzardSettingsPanel()
    if not (Settings and type(Settings.RegisterCanvasLayoutCategory) == "function") then
        return
    end
    local canvas = CreateFrame("Frame")
    canvas.name = "Human Tank: Easy Mode"

    local title = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(ns.displayName .. " v" .. ns.version)

    local desc = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")
    desc:SetText("All-in-one Human Protection Warrior Tank suite for WoW: Forever (Interface 16001) with full Native Gamepad / Controller support, 1-Button Tank Macros, Loot Compare, 1-60 Talents, 16-Point Legacy Tree, Trainer Helper, Healer Mana Brake, and Vendor QoL.")

    local openBtn = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
    openBtn:SetSize(250, 30)
    openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -18)
    openBtn:SetText("Open Easy Mode Control Panel (/tank)")
    openBtn:SetScript("OnClick", function()
        GUI.Toggle()
    end)

    local category = Settings.RegisterCanvasLayoutCategory(canvas, "Human Tank: Easy Mode")
    Settings.RegisterAddOnCategory(category)
end

ns.RegisterCallback("PLAYER_LOGIN", function()
    CreateLauncherButton()
    RegisterBlizzardSettingsPanel()
end)
