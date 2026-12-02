local _, ns = ...

local Wizard = {}
ns.Wizard = Wizard

local wizFrame = nil
local currentStep = 1
local TOTAL_STEPS = 4
local focusables = {}
local focusIdx = 0
local focusRing = nil

-- Temporary wizard choices before clicking Finish
local choices = {
    control = "AUTO",        -- XBOX, PLAYSTATION, KBM, AUTO
    combatStyle = "BRAINOFF",-- BRAINOFF, SPLIT
    template = "LEVELING",   -- LEVELING, DUNGEON, RAID, PROFESSIONS
    applyCVars = true,
    autoTrain = true,
    autoVendor = true,
    manaBrake = true,
    syncMacros = true,
}

local BACKDROP_WIZ = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

local BACKDROP_OPT = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 12, edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

--------------------------------------------------------------------------------
-- Gamepad Focus & Navigation Helpers (Active ONLY While Wizard Is Shown!)
--------------------------------------------------------------------------------
local function UpdateFocusRing()
    if not focusRing then return end
    local w = focusables[focusIdx]
    if not w or not w:IsShown() then
        focusRing:Hide()
        return
    end
    focusRing:SetParent(w)
    focusRing:ClearAllPoints()
    focusRing:SetPoint("TOPLEFT", w, "TOPLEFT", -3, 3)
    focusRing:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 3, -3)
    focusRing:SetFrameLevel((w.GetFrameLevel and w:GetFrameLevel() or 10) + 5)
    focusRing:Show()
end

local function MoveFocus(delta)
    if #focusables == 0 then return end
    local tries = 0
    local nxt = focusIdx
    repeat
        nxt = nxt + delta
        if nxt < 1 then nxt = #focusables end
        if nxt > #focusables then nxt = 1 end
        tries = tries + 1
        local w = focusables[nxt]
        local enabled = (not w.IsEnabled) or w:IsEnabled()
        if w and w:IsShown() and enabled then
            focusIdx = nxt
            UpdateFocusRing()
            return
        end
    until tries >= #focusables
end

local function ActivateFocused()
    local w = focusables[focusIdx]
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

--------------------------------------------------------------------------------
-- Apply Selected Wizard Templates & Automation
--------------------------------------------------------------------------------
function Wizard.ApplyChoices()
    local db = ns.db
    if not db then return end

    -- 1. Control Style
    if choices.control == "XBOX" then
        db.gamepad.mode = "ON"
        db.gamepad.iconStyle = "XBOX"
        db.gamepad.compactStatusHUD = true
        db.gamepad.enableGUINav = true
    elseif choices.control == "PLAYSTATION" then
        db.gamepad.mode = "ON"
        db.gamepad.iconStyle = "PLAYSTATION"
        db.gamepad.compactStatusHUD = true
        db.gamepad.enableGUINav = true
    elseif choices.control == "KBM" then
        db.gamepad.mode = "OFF"
        db.gamepad.compactStatusHUD = false
    else
        db.gamepad.mode = "AUTO"
        db.gamepad.compactStatusHUD = true
    end

    -- 2. Combat Mode
    db.combat.combatStyle = choices.combatStyle
    db.combat.autoTargetNext = true
    db.combat.autoDefensiveStance = true
    db.combat.weaveShieldBlock = true
    db.combat.includeWillToSurvive = true

    -- 3. Build & Loot Template
    if choices.template == "LEVELING" then
        db.talents.preset = "LEVELING"
        db.legacy.preset = "TANK_LEVELING"
        db.loot.preset = "LEVELING"
    elseif choices.template == "DUNGEON" then
        db.talents.preset = "DUNGEON"
        db.legacy.preset = "TANK_RAID"
        db.loot.preset = "BALANCED"
    elseif choices.template == "RAID" then
        db.talents.preset = "RAID"
        db.legacy.preset = "TANK_RAID"
        db.loot.preset = "SURVIVAL"
    elseif choices.template == "PROFESSIONS" then
        db.talents.preset = "LEVELING"
        db.legacy.preset = "TANK_PROFESSIONS"
        db.loot.preset = "BALANCED"
    end

    -- 4. Automation QoL
    db.trainer.autoTrainMustBuy = choices.autoTrain and true or false
    db.qol.autoRepair = choices.autoVendor and true or false
    db.qol.autoSellGreys = choices.autoVendor and true or false
    db.qol.enableManaBrake = choices.manaBrake and true or false
    db.compat.autoResolveOverlaps = (choices.autoCompat ~= false)
    db.wizardCompleted = true

    if choices.applyCVars and ns.QoL and ns.QoL.ApplyEasyControllerCVars then
        ns.QoL.ApplyEasyControllerCVars(true)
    end
    if ns.Compat and ns.Compat.AutoResolve then
        ns.Compat.AutoResolve(false)
    end
    if ns.OneButton and ns.OneButton.ApplySettings then
        ns.OneButton.ApplySettings()
    end
    if ns.QoL and ns.QoL.ApplySettings then
        ns.QoL.ApplySettings()
    end
    if choices.syncMacros and ns.OneButton and ns.OneButton.SyncBlizzardMacros then
        ns.OneButton.SyncBlizzardMacros(true)
    end
    if ns.GUI and ns.GUI.RefreshAll then
        ns.GUI.RefreshAll()
    end

    local pad = ns.GetPadIcons(14)
    if choices.combatStyle == "BRAINOFF" then
        ns.Print("|cff00ff96Easy Mode Setup Complete!|r True 1-Button Brain-Off macros synced to /macro.")
        ns.Print(string.format("Drop |cff00ff96TANK|r on |cff66ccff%s+%s|r (main attack!), |cff00ff96NUKE|r on |cff66ccff%s+%s|r (Revenge/Victory Rush), |cff00ff96HEAL|r on |cff66ccff%s+%s|r (Potion/Bandage), and |cff00ff96PULL / KICK / SAVE|r on |cff66ccff%s|r!", pad.RT, pad.X, pad.RT, pad.Y, pad.RT, pad.A, pad.LT))
    else
        ns.Print("|cff00ff96Easy Mode Setup Complete!|r Split ST + AoE Tank macros synced to /macro. Type |cff00ff96/tank|r anytime to customize!")
    end
end

--------------------------------------------------------------------------------
-- Render Wizard Step UI
--------------------------------------------------------------------------------
local function ClearStepContent()
    if not wizFrame or not wizFrame.body then return end
    if wizFrame.body._items then
        for i = 1, #wizFrame.body._items do
            wizFrame.body._items[i]:Hide()
        end
    end
    wizFrame.body._items = {}
    focusables = {}
    focusIdx = 0
end

local function Track(w)
    wizFrame.body._items = wizFrame.body._items or {}
    table.insert(wizFrame.body._items, w)
    return w
end

local function AddChoiceCard(yOffset, isSelected, title, desc, onSelect)
    local btn = Track(CreateFrame("Button", nil, wizFrame.body, "BackdropTemplate"))
    btn:SetSize(496, 54)
    btn:SetPoint("TOP", wizFrame.body, "TOP", 0, yOffset)
    btn:SetBackdrop(BACKDROP_OPT)
    if isSelected then
        btn:SetBackdropColor(0.08, 0.25, 0.14, 0.96)
        btn:SetBackdropBorderColor(0.0, 0.95, 0.45, 1.0)
    else
        btn:SetBackdropColor(0.11, 0.12, 0.16, 0.92)
        btn:SetBackdropBorderColor(0.42, 0.35, 0.26, 0.85)
    end

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetColorTexture(1, 0.88, 0.55, 0.12)

    local badge = isSelected and "|cff00ff66[SELECTED]|r " or "|cff888888[ ]|r "
    local t = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t:SetPoint("TOPLEFT", btn, "TOPLEFT", 12, -8)
    t:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -12, -8)
    t:SetJustifyH("LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    t:SetText(badge .. "|cffffd100" .. title .. "|r")

    local d = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d:SetPoint("TOPLEFT", btn, "TOPLEFT", 12, -26)
    d:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -12, 6)
    d:SetJustifyH("LEFT")
    d:SetJustifyV("TOP")
    d:SetText("|cffcccccc" .. desc .. "|r")

    btn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        onSelect()
        Wizard.RenderStep()
    end)

    table.insert(focusables, btn)
    return btn
end

local function AddWizardCheckbox(yOffset, checked, label, desc, onToggle)
    local row = Track(CreateFrame("Frame", nil, wizFrame.body, "BackdropTemplate"))
    row:SetSize(496, 44)
    row:SetPoint("TOP", wizFrame.body, "TOP", 0, yOffset)
    row:SetBackdrop(BACKDROP_OPT)
    row:SetBackdropColor(0.11, 0.12, 0.16, 0.92)
    row:SetBackdropBorderColor(0.42, 0.35, 0.26, 0.85)

    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("LEFT", row, "LEFT", 10, 0)
    cb:SetChecked(checked)
    cb:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        ns.PlayClickSound(v)
        onToggle(v)
    end)

    local t = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t:SetPoint("TOPLEFT", row, "TOPLEFT", 42, -6)
    t:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -6)
    t:SetJustifyH("LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    t:SetText("|cffffffff" .. label .. "|r")

    local d = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 42, 6)
    d:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 6)
    d:SetJustifyH("LEFT")
    if d.SetWordWrap then d:SetWordWrap(false) end
    d:SetText("|cffaaaaaa" .. desc .. "|r")

    table.insert(focusables, cb)
    return cb
end

function Wizard.RenderStep()
    if not wizFrame then return end
    ClearStepContent()

    wizFrame.stepTitle:SetText(string.format("Step %d of %d", currentStep, TOTAL_STEPS))

    if currentStep == 1 then
        local xb = ns.GetPadIcons(13, "XBOX")
        local ps = ns.GetPadIcons(13, "PLAYSTATION")
        wizFrame.subtitle:SetText("How are you playing WoW: Forever? (You can change this anytime in /tank)")
        AddChoiceCard(-6, choices.control == "XBOX",
            "Gamepad Mode — Xbox Controller  " .. xb.X .. " " .. xb.Y .. " " .. xb.B .. " " .. xb.A,
            "6 controller macros, Xbox " .. xb.X .. "/" .. xb.Y .. "/" .. xb.B .. "/" .. xb.A .. " icons & Compact Status Strip.",
            function() choices.control = "XBOX" end)
        AddChoiceCard(-68, choices.control == "PLAYSTATION",
            "Gamepad Mode — PlayStation Controller  " .. ps.X .. " " .. ps.Y .. " " .. ps.B .. " " .. ps.A,
            "6 controller macros, PlayStation " .. ps.X .. "/" .. ps.Y .. "/" .. ps.B .. "/" .. ps.A .. " icons & Compact Status Strip.",
            function() choices.control = "PLAYSTATION" end)
        AddChoiceCard(-130, choices.control == "KBM", "Keyboard & Mouse Mode",
            "Full clickable 4-button Tank Action Bar HUD with Shift/Ctrl/Alt modifiers & Mouseover Taunt.",
            function() choices.control = "KBM" end)
        AddChoiceCard(-192, choices.control == "AUTO", "Auto-Detect (Switch Automatically)",
            "Automatically detects whether WoW: Forever's native Gamepad Mode is turned on.",
            function() choices.control = "AUTO" end)

    elseif currentStep == 2 then
        wizFrame.subtitle:SetText("Pick your fighting style — how simple do you want combat?")
        AddChoiceCard(-16, choices.combatStyle == "BRAINOFF", "TRUE 1-Button 'Brain-Off' Mode (Recommended!)",
            "Tap ONE button (TANK): Battle Shout -> Charge -> Def Stance -> Shield Block -> Human Stun-Break -> Zero-Stall ST+AoE Threat + Cleave! Tap REV for Revenge.",
            function() choices.combatStyle = "BRAINOFF" end)
        AddChoiceCard(-92, choices.combatStyle == "SPLIT", "Split Single-Target + AoE Tank Mode",
            "Separate 1-Button Single Target (1TGT) and 1-Button AoE Pack (AOE) buttons for finer pull control.",
            function() choices.combatStyle = "SPLIT" end)

    elseif currentStep == 3 then
        wizFrame.subtitle:SetText("Pick your Human Protection Warrior Build, Legacy Tree & Loot Template:")
        AddChoiceCard(-6, choices.template == "LEVELING", "Easy Mode Leveling 1-59 + Dungeons (Recommended!)",
            "Talents: Leveling Prot (0/17/34)  •  Legacy: Thrill of Adventure + Talented  •  Loot: Leveling Tank Weights.",
            function() choices.template = "LEVELING" end)
        AddChoiceCard(-68, choices.template == "DUNGEON", "Level 60 Dungeon Tank (Balanced)",
            "Talents: Dungeon Farming (2/17/32)  •  Legacy: Lv60 Raid/Dungeon (Reinforce -40% repair)  •  Loot: Balanced.",
            function() choices.template = "DUNGEON" end)
        AddChoiceCard(-130, choices.template == "RAID", "Level 60 Raid Main Tank (Max Survival)",
            "Talents: Raid MT (5/15/31)  •  Legacy: Reinforce + Permanence + Gourmand  •  Loot: Max Mitigation (440 Def).",
            function() choices.template = "RAID" end)
        AddChoiceCard(-192, choices.template == "PROFESSIONS", "Tank + Blacksmithing / Mining Gold Maker",
            "Talents: Leveling Prot (0/17/34)  •  Legacy: Thrill of Adventure + Bountiful Harvest  •  Loot: Balanced.",
            function() choices.template = "PROFESSIONS" end)

    elseif currentStep == 4 then
        local compatSummary = (ns.Compat and ns.Compat.GetSummaryLine) and (" (" .. ns.Compat.GetSummaryLine() .. ")") or ""
        wizFrame.subtitle:SetText("Easy Mode Automation & Addon Compatibility" .. compatSummary)
        AddWizardCheckbox(-4, choices.applyCVars, "Apply Easy Mode Controller CVars",
            "Turns on Action Targeting (face mob to target), Auto-Loot, Fast Key-Down & Quiet Macro Error Speech.",
            function(v) choices.applyCVars = v end)
        AddWizardCheckbox(-54, choices.autoTrain, "Auto-Train [MUST BUY] Tank Spells at Warrior Trainer",
            "Automatically buys essential Tank spells & ranks while skipping gold-wasting DPS ranks!",
            function(v) choices.autoTrain = v end)
        AddWizardCheckbox(-104, choices.autoVendor, "Auto-Repair Tank Gear & Auto-Sell Grey Trash",
            "Saves clicks at every vendor — repairs armor and sells junk automatically.",
            function(v) choices.autoVendor = v end)
        AddWizardCheckbox(-154, choices.manaBrake, "Out-of-Combat Healer Mana Brake (<35% Warning)",
            "Shows a blue HOLD PULL banner between dungeon pulls if your healer needs to drink.",
            function(v) choices.manaBrake = v end)
        AddWizardCheckbox(-204, choices.autoCompat ~= false, "Auto-Yield Overlapping Features (Pawn / Leatrix / ConsolePort)",
            "Auto-disables our duplicate module if another addon already does it (manage in /tank compat).",
            function(v) choices.autoCompat = v end)
    end

    -- Navigation Footer State
    if currentStep <= 1 then
        wizFrame.backBtn:Disable()
    else
        wizFrame.backBtn:Enable()
    end

    if currentStep >= TOTAL_STEPS then
        wizFrame.nextBtn:SetText("Finish & Activate!")
    else
        wizFrame.nextBtn:SetText("Next Step >")
    end

    table.insert(focusables, wizFrame.nextBtn)
    if currentStep > 1 then
        table.insert(focusables, wizFrame.backBtn)
    end

    local previewStyle = (choices.control == "PLAYSTATION" or choices.control == "XBOX") and choices.control or nil
    local pad = ns.GetPadIcons(13, previewStyle)
    wizFrame.legend:SetText(string.format(
        "|cff66ccffGamepad:|r [D-Pad] Select  •  %s Choose  •  %s/%s Prev/Next Step  •  %s Skip",
        pad.A, pad.LB, pad.RB, pad.B
    ))

    if ns.IsGamepadActive() then
        MoveFocus(1)
    elseif focusRing then
        focusRing:Hide()
    end
end

local function HandleWizardPad(self, button)
    if not self:IsShown() then return end
    local handled = true
    if button == "PADDUP" or button == "PADDLEFT" then
        MoveFocus(-1)
    elseif button == "PADDDOWN" or button == "PADDRIGHT" then
        MoveFocus(1)
    elseif button == "PAD1" then
        if self.closeBtn and self.closeBtn:IsMouseOver() then
            Wizard.Close(true)
        else
            ActivateFocused()
        end
    elseif button == "PAD2" then
        Wizard.Close(true)
    elseif button == "PADLSHOULDER" then
        if currentStep > 1 then
            ns.PlayClickSound(true)
            currentStep = currentStep - 1
            Wizard.RenderStep()
        end
    elseif button == "PADRSHOULDER" then
        ns.PlayClickSound(true)
        if currentStep < TOTAL_STEPS then
            currentStep = currentStep + 1
            Wizard.RenderStep()
        else
            Wizard.ApplyChoices()
            Wizard.Close(false)
        end
    else
        handled = false
    end
    if self.SetPropagateKeyboardInput then
        pcall(self.SetPropagateKeyboardInput, self, not handled)
    end
end

local function CreateWizardFrame()
    if wizFrame then return wizFrame end

    local f = CreateFrame("Frame", "HumanTankSetupWizard", UIParent, "BackdropTemplate")
    f:SetSize(540, 396)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    ns.ApplyBackdropStyle(f, BACKDROP_WIZ, 0.06, 0.07, 0.10, 0.98, 0.78, 0.61, 0.43, 1.0)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    ns.MakeFrameDraggable(f, {
        addTitleHandle = { height = 38, rightInset = 36 },
    })
    f:SetScript("OnGamePadButtonDown", HandleWizardPad)
    f:SetScript("OnShow", function(self)
        if type(self.EnableGamePadButton) == "function" and not (InCombatLockdown and InCombatLockdown()) then
            pcall(self.EnableGamePadButton, self, true)
        end
    end)
    f:SetScript("OnHide", function(self)
        if type(self.EnableGamePadButton) == "function" then
            pcall(self.EnableGamePadButton, self, false)
        end
        if focusRing then focusRing:Hide() end
    end)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "HumanTankSetupWizard")
    end

    focusRing = CreateFrame("Frame", nil, f, "BackdropTemplate")
    focusRing:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
    focusRing:SetBackdropBorderColor(0.0, 1.0, 0.55, 1.0)
    focusRing:EnableMouse(false)
    if type(focusRing.SetMouseClickEnabled) == "function" then
        pcall(focusRing.SetMouseClickEnabled, focusRing, false)
    end
    focusRing:Hide()

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    icon:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    hdr:SetPoint("LEFT", icon, "RIGHT", 10, 4)
    hdr:SetText(ns.displayName .. " — First-Run Setup Wizard")

    local stepTitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepTitle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, -16)
    f.stepTitle = stepTitle

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    ns.WireCloseButton(closeBtn, f, function() Wizard.Close(true) end)

    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    subtitle:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -48)
    subtitle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -48)
    subtitle:SetJustifyH("LEFT")
    f.subtitle = subtitle

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -74)
    body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 62)
    f.body = body

    local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    skipBtn:SetSize(96, 26)
    skipBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 26)
    skipBtn:SetText("Skip Setup")
    skipBtn:SetScript("OnClick", function()
        ns.PlayClickSound(false)
        Wizard.Close(true)
    end)

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(96, 26)
    backBtn:SetPoint("LEFT", skipBtn, "RIGHT", 8, 0)
    backBtn:SetText("< Back")
    backBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        if currentStep > 1 then
            currentStep = currentStep - 1
            Wizard.RenderStep()
        end
    end)
    f.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(210, 28)
    nextBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 25)
    nextBtn:SetText("Next Step >")
    nextBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        if currentStep < TOTAL_STEPS then
            currentStep = currentStep + 1
            Wizard.RenderStep()
        else
            Wizard.ApplyChoices()
            Wizard.Close(false)
        end
    end)
    f.nextBtn = nextBtn

    local legend = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    legend:SetPoint("BOTTOM", f, "BOTTOM", 0, 7)
    f.legend = legend

    wizFrame = f
    Wizard.ApplyAlpha()
    return f
end

function Wizard.ApplyAlpha()
    if not wizFrame then return end
    local a = (ns.db and ns.db.gui and ns.db.gui.alpha) or 1.0
    if ns.ClampAlpha then
        a = ns.ClampAlpha(a, 0.3)
    end
    wizFrame:SetAlpha(a)
end

function Wizard.ApplyStyle()
    if not wizFrame then return end
    ns.ApplyBackdropStyle(wizFrame, BACKDROP_WIZ, 0.06, 0.07, 0.10, 0.98, 0.78, 0.61, 0.43, 1.0)
end

function Wizard.RefreshIfOpen()
    if wizFrame and wizFrame:IsShown() then
        Wizard.RenderStep()
    end
end

function Wizard.Open(step)
    local f = CreateWizardFrame()
    Wizard.ApplyAlpha()
    -- Pre-fill choices from current DB / detected hardware
    if ns.IsClientGamepadEnabled() and (not ns.db.wizardCompleted) then
        choices.control = "PLAYSTATION"
    elseif ns.db and ns.db.gamepad then
        if ns.db.gamepad.mode == "ON" then
            choices.control = (ns.db.gamepad.iconStyle == "PLAYSTATION") and "PLAYSTATION" or "XBOX"
        elseif ns.db.gamepad.mode == "OFF" then
            choices.control = "KBM"
        else
            choices.control = "AUTO"
        end
    end
    choices.combatStyle = (ns.db and ns.db.combat and ns.db.combat.combatStyle) or "BRAINOFF"
    currentStep = step or 1
    f:Show()
    Wizard.RenderStep()
end

function Wizard.Close(markSkipped)
    if markSkipped and ns.db then
        ns.db.wizardCompleted = true
    end
    if wizFrame then
        wizFrame:Hide()
    end
end

-- Auto-open on first login (after 1.5s delay so game UI settles)
ns.RegisterCallback("PLAYER_LOGIN", function()
    if ns.db and not ns.db.wizardCompleted then
        local function LaunchIfSafe()
            if not (InCombatLockdown and InCombatLockdown()) and ns.db and not ns.db.wizardCompleted then
                Wizard.Open(1)
            end
        end
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(1.5, LaunchIfSafe)
        else
            LaunchIfSafe()
        end
    end
end)

ns.RegisterCallback("PLAYER_REGEN_DISABLED", function()
    if wizFrame and type(wizFrame.EnableGamePadButton) == "function" then
        pcall(wizFrame.EnableGamePadButton, wizFrame, false)
    end
end)
