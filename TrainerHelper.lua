local _, ns = ...

local TrainerHelper = {}
ns.TrainerHelper = TrainerHelper

local sidePanel = nil

--------------------------------------------------------------------------------
-- Priority Lookup & Filtering Helpers
--------------------------------------------------------------------------------
local PRIORITY_COLOR = {
    MUST = "|cff00ff66[MUST BUY]|r",
    OPT  = "|cffffcc00[OPTIONAL]|r",
    SKIP = "|cff888888[SKIP]|r",
}

function TrainerHelper.FormatPriority(prio)
    return PRIORITY_COLOR[prio] or "|cffffffff[INFO]|r"
end

function TrainerHelper.GetSpellPriority(spellName, rankNum)
    if not spellName then return "OPT", "" end
    local bestMatch = nil
    for i = 1, #ns.Data.TrainerSpells do
        local e = ns.Data.TrainerSpells[i]
        if e.name == spellName then
            if rankNum and e.rank == rankNum then
                return e.priority, e.note
            end
            bestMatch = e
        end
    end
    if bestMatch then
        return bestMatch.priority, bestMatch.note
    end
    return "OPT", "Warrior trainer ability."
end

-- Returns list of trainer spell records filtered by mode ("AVAILABLE", "UPCOMING", "ALL")
function TrainerHelper.GetFilteredSpells(mode, playerLevel)
    playerLevel = playerLevel or ns.SafeNumber(UnitLevel("player"), 1)
    mode = mode or (ns.db and ns.db.trainer and ns.db.trainer.filterMode) or "AVAILABLE"
    local hideSkip = ns.db and ns.db.trainer and ns.db.trainer.hideSkipSpells
    local out = {}

    for i = 1, #ns.Data.TrainerSpells do
        local s = ns.Data.TrainerSpells[i]
        local keep = true
        if hideSkip and s.priority == "SKIP" then
            keep = false
        elseif mode == "AVAILABLE" then
            -- Show current level and recent 6 levels so player catches anything missed
            keep = (s.level <= playerLevel and s.level >= math.max(1, playerLevel - 6))
        elseif mode == "UPCOMING" then
            keep = (s.level > playerLevel and s.level <= playerLevel + 10)
        end
        if keep then
            table.insert(out, s)
        end
    end
    return out
end

function TrainerHelper.GetSpellsAtLevel(lv)
    local out = {}
    for i = 1, #ns.Data.TrainerSpells do
        local s = ns.Data.TrainerSpells[i]
        if s.level == lv then
            table.insert(out, s)
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- Live Class Trainer Integration (Side Panel + 1-Click Train Must-Buy)
--------------------------------------------------------------------------------
local function ParseRankNumber(subText)
    if type(subText) ~= "string" or ns.IsSecret(subText) then
        return 1
    end
    return tonumber(string.match(subText, "(%d+)")) or 1
end

function TrainerHelper.ScanLiveTrainerServices()
    local results = { mustBuy = {}, optional = {}, skip = {} }
    if type(GetNumTrainerServices) ~= "function" or type(GetTrainerServiceInfo) ~= "function" then
        return results
    end

    local num = ns.SafeNumber(GetNumTrainerServices(), 0)
    for i = 1, num do
        local serviceName, serviceSubText, serviceType = GetTrainerServiceInfo(i)
        if serviceType == "available" and serviceName and not ns.IsSecret(serviceName) then
            local rankNum = ParseRankNumber(serviceSubText)
            local prio, note = TrainerHelper.GetSpellPriority(serviceName, rankNum)
            local cost = 0
            if type(GetTrainerServiceCost) == "function" then
                cost = ns.SafeNumber(GetTrainerServiceCost(i), 0)
            end
            local entry = {
                index = i,
                name = serviceName,
                subText = ns.SafeString(serviceSubText, ""),
                rank = rankNum,
                priority = prio,
                note = note,
                cost = cost,
            }
            if prio == "MUST" then
                table.insert(results.mustBuy, entry)
            elseif prio == "SKIP" then
                table.insert(results.skip, entry)
            else
                table.insert(results.optional, entry)
            end
        end
    end
    return results
end

function TrainerHelper.TrainAllMustBuy()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Cannot train spells in combat.|r")
        return
    end
    if type(BuyTrainerService) ~= "function" then
        ns.Print("|cffff5555Talk to a Warrior Trainer first!|r")
        return
    end
    local scan = TrainerHelper.ScanLiveTrainerServices()
    if #scan.mustBuy == 0 then
        ns.Print("All |cff00ff66[MUST BUY]|r Tank spells available right now are already learned!")
        return
    end

    local bought = 0
    -- Buy from highest index down so shifting indices don't skip items
    for i = #scan.mustBuy, 1, -1 do
        local e = scan.mustBuy[i]
        local money = ns.SafeNumber(GetMoney and GetMoney() or 0, 0)
        if money >= e.cost then
            BuyTrainerService(e.index)
            bought = bought + 1
        end
    end

    if bought > 0 then
        ns.Print(string.format("Trained |cff00ff66%d Must-Buy Tank spell(s)|r! Saved your gold on skipped DPS ranks.", bought))
    else
        ns.Print("|cffffcc00Not enough coin|r to train the available Must-Buy Tank spells.")
    end
end

local function FormatCopper(copper)
    copper = ns.SafeNumber(copper, 0)
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 then
        return string.format("%dg %ds", g, s)
    elseif s > 0 then
        return string.format("%ds %dc", s, c)
    end
    return string.format("%dc", c)
end

local function UpdateSidePanel()
    if not sidePanel or not sidePanel:IsShown() then return end
    local scan = TrainerHelper.ScanLiveTrainerServices()

    local lines = {}
    local mustCost = 0
    table.insert(lines, "|cff00ff66MUST BUY FOR TANKING (" .. #scan.mustBuy .. "):|r")
    if #scan.mustBuy == 0 then
        table.insert(lines, "  |cffaaaaaaNone available right now — you're caught up!|r")
    else
        for i = 1, #scan.mustBuy do
            local e = scan.mustBuy[i]
            mustCost = mustCost + e.cost
            local rStr = (e.subText ~= "" and (" (" .. e.subText .. ")") or "")
            table.insert(lines, string.format("  |cff00ff66+|r %s%s - |cffffd100%s|r", e.name, rStr, FormatCopper(e.cost)))
        end
    end

    table.insert(lines, " ")
    table.insert(lines, "|cffffcc00OPTIONAL (" .. #scan.optional .. "):|r")
    if #scan.optional == 0 then
        table.insert(lines, "  |cffaaaaaaNone|r")
    else
        for i = 1, math.min(#scan.optional, 6) do
            local e = scan.optional[i]
            local rStr = (e.subText ~= "" and (" (" .. e.subText .. ")") or "")
            table.insert(lines, string.format("  |cffffcc00~|r %s%s - %s", e.name, rStr, FormatCopper(e.cost)))
        end
    end

    table.insert(lines, " ")
    table.insert(lines, "|cff888888SKIP TO SAVE GOLD (" .. #scan.skip .. "):|r")
    if #scan.skip == 0 then
        table.insert(lines, "  |cffaaaaaaNone|r")
    else
        for i = 1, math.min(#scan.skip, 6) do
            local e = scan.skip[i]
            local rStr = (e.subText ~= "" and (" (" .. e.subText .. ")") or "")
            table.insert(lines, string.format("  |cff888888-|r %s%s", e.name, rStr))
        end
    end

    sidePanel.bodyText:SetText(table.concat(lines, "\n"))
    sidePanel.trainBtn:SetText("Train Must-Buy (" .. FormatCopper(mustCost) .. ")")
    if #scan.mustBuy > 0 then
        sidePanel.trainBtn:Enable()
    else
        sidePanel.trainBtn:Disable()
    end
end

local BACKDROP_TRAINER = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

local function EnsureSidePanel()
    if sidePanel then return sidePanel end

    local parent = ClassTrainerFrame or UIParent
    local f = CreateFrame("Frame", "HumanTankTrainerPanel", parent, "BackdropTemplate")
    f:SetSize(250, 320)
    if ClassTrainerFrame then
        f:SetPoint("TOPLEFT", ClassTrainerFrame, "TOPRIGHT", 6, -12)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 260, 0)
    end
    ns.ApplyBackdropStyle(f, BACKDROP_TRAINER, 0.08, 0.09, 0.12, 0.96, 0.78, 0.61, 0.43, 1)
    ns.MakeFrameDraggable(f, {
        addTitleHandle = { height = 28, rightInset = 32 },
    })
    f:Hide()

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    title:SetText("|cffc79c6eTank Trainer Helper|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    ns.WireCloseButton(closeBtn, f)

    local bodyText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bodyText:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -34)
    bodyText:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 42)
    bodyText:SetJustifyH("LEFT")
    bodyText:SetJustifyV("TOP")
    f.bodyText = bodyText

    local trainBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    trainBtn:SetSize(226, 26)
    trainBtn:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    trainBtn:SetText("Train All Must-Buy")
    trainBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        TrainerHelper.TrainAllMustBuy()
    end)
    f.trainBtn = trainBtn

    sidePanel = f
    TrainerHelper.ApplyAlpha()
    return f
end

function TrainerHelper.ApplyAlpha()
    if not sidePanel then return end
    local a = (ns.db and ns.db.gui and ns.db.gui.alpha) or 1.0
    if ns.ClampAlpha then
        a = ns.ClampAlpha(a, 0.3)
    end
    sidePanel:SetAlpha(a)
end

function TrainerHelper.ApplyStyle()
    if not sidePanel then return end
    ns.ApplyBackdropStyle(sidePanel, BACKDROP_TRAINER, 0.08, 0.09, 0.12, 0.96, 0.78, 0.61, 0.43, 1)
end

--------------------------------------------------------------------------------
-- Events: Trainer Window & Level-Up Tank Milestone Alerts
--------------------------------------------------------------------------------
ns.RegisterCallback("TRAINER_SHOW", function()
    if not (ns.db and ns.db.enabled and ns.db.trainer and ns.db.trainer.enabled) then
        return
    end
    local info = ns.GetPlayerInfo()
    if not info.isWarrior then return end

    if ns.db.trainer.showSidePanel then
        local panel = EnsureSidePanel()
        if ClassTrainerFrame then
            panel:SetParent(ClassTrainerFrame)
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", ClassTrainerFrame, "TOPRIGHT", 6, -12)
        end
        panel:Show()
        UpdateSidePanel()
    end

    if ns.db.trainer.autoTrainMustBuy and not (InCombatLockdown and InCombatLockdown()) then
        local function DoAutoTrain()
            local scan = TrainerHelper.ScanLiveTrainerServices()
            if #scan.mustBuy > 0 then
                TrainerHelper.TrainAllMustBuy()
                UpdateSidePanel()
            end
        end
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(0.35, DoAutoTrain)
        else
            DoAutoTrain()
        end
    end
end)

ns.RegisterCallback("TRAINER_UPDATE", function()
    if sidePanel and sidePanel:IsShown() then
        UpdateSidePanel()
    end
end)

ns.RegisterCallback("TRAINER_CLOSED", function()
    if sidePanel then
        sidePanel:Hide()
    end
end)

ns.RegisterCallback("PLAYER_LEVEL_UP", function(_, newLevel)
    if not (ns.db and ns.db.enabled and ns.db.trainer and ns.db.trainer.enabled and ns.db.trainer.levelUpAlerts) then
        return
    end
    local info = ns.GetPlayerInfo()
    if not info.isWarrior then return end

    local lv = ns.SafeNumber(newLevel, info.level)
    local spells = TrainerHelper.GetSpellsAtLevel(lv)
    local mustList = {}
    for i = 1, #spells do
        if spells[i].priority == "MUST" then
            local suffix = (spells[i].rank > 1) and (" R" .. spells[i].rank) or ""
            table.insert(mustList, spells[i].name .. suffix)
        end
    end

    if #mustList > 0 then
        ns.Print(string.format("|cff00ff66[Lv %d Trainer Visit!]|r Must-Buy Tank Spells: |cffffffff%s|r", lv, table.concat(mustList, ", ")))
    end
    if lv == 10 then
        ns.Print("|cffffcc00[Human Warrior Quest!]|r Grab 'Bartleby's Mug' from your trainer (Goldshire / Stormwind) to unlock |cff00ff96Defensive Stance|r!")
    elseif lv == 20 then
        ns.Print("|cffffcc00[Lv 20 Power Spike!]|r Visit Stormwind Barracks immediately for |cff00ff96Victory Rush|r (free 10% heal!) & |cff00ff96Cleave|r!")
    elseif lv == 40 then
        ns.Print("|cffffcc00[Lv 40 Tank Milestone!]|r Train |cff00ff96Plate Mail|r, pick |cff00ff96Shield Slam|r, and run |cff00ff96/tank sync|r to upgrade your 1-Button macro!")
    end
end)
