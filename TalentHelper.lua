local _, ns = ...

local TalentHelper = {}
ns.TalentHelper = TalentHelper

local sidePanel = nil
local nextGlowFrame = nil
local wrongGlowPool = {}
local hookedTalentFrame = nil
local tooltipEventRegistered = false

--------------------------------------------------------------------------------
-- Helpers: Name Normalization & Preset Step Parsing
--------------------------------------------------------------------------------
local function NormName(s)
    if type(s) ~= "string" then return "" end
    return string.lower(string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function ParseRanks(rankStr)
    local cur, maxR = string.match(tostring(rankStr or "1/1"), "(%d+)%s*/%s*(%d+)")
    return tonumber(cur) or 1, tonumber(maxR) or 1
end

function TalentHelper.GetActiveTalentPreset()
    local key = (ns.db and ns.db.talents and ns.db.talents.preset) or "LEVELING"
    return ns.Data.TalentPresets[key] or ns.Data.TalentPresets.LEVELING, key
end

function TalentHelper.GetRecommendationForLevel(level)
    level = level or ns.SafeNumber(UnitLevel("player"), 1)
    local preset = TalentHelper.GetActiveTalentPreset()

    -- If live C_Traits audit is available, prefer actual next unspent talent step!
    local audit = TalentHelper.AuditCurrentBuild()
    if audit and audit.apiAvailable then
        if audit.status == "RESET_RECOMMENDED" then
            return {
                status = "RESET",
                text = string.format("|cffff5555%d misspent pt(s)!|r Reset at Warrior Trainer (or check Tab 4: Talents).", audit.wrongPoints),
                step = audit.nextStep and audit.nextStep.step or preset.steps[1],
                audit = audit,
            }
        elseif audit.nextStep then
            local s = audit.nextStep.step
            return {
                status = "NOW",
                text = string.format(
                    "Next: |cff00ff96%s -> %s|r (%d/%d -> %d/%d) — %s",
                    s.tree, s.talent,
                    audit.nextStep.currentRank, audit.nextStep.maxRank,
                    audit.nextStep.targetRank, audit.nextStep.maxRank,
                    s.note
                ),
                step = s,
                audit = audit,
            }
        elseif audit.status == "COMPLETE" then
            return {
                status = "DONE",
                text = "Build complete! All points match " .. preset.label .. " (" .. preset.split .. ").",
                step = preset.steps[#preset.steps],
                audit = audit,
            }
        end
    end

    if level < 10 then
        return {
            status = "WAIT",
            text = "Talents unlock at Level 10 (or earlier with the Legacy 'Talented' perk!). First 5 points go into Protection -> Shield Specialization.",
            step = preset.steps[1],
        }
    end
    for i = 1, #preset.steps do
        local s = preset.steps[i]
        if level >= s.lvStart and level <= s.lvEnd then
            return {
                status = "NOW",
                text = string.format("Lv %d: Put point in |cff00ff96%s -> %s|r (Target %s) — %s", level, s.tree, s.talent, s.ranks, s.note),
                step = s,
            }
        end
    end
    return {
        status = "DONE",
        text = "Level 60 complete! All 51 points allocated in " .. preset.label .. " (" .. preset.split .. ").",
        step = preset.steps[#preset.steps],
    }
end

--------------------------------------------------------------------------------
-- 1. Live WoW: Forever 16001 C_Traits / C_ClassTalents Inspector
--------------------------------------------------------------------------------
local function ResolveNodeName(configID, nodeInfo)
    if not nodeInfo or not (C_Traits and type(C_Traits.GetEntryInfo) == "function") then
        return nil, nil
    end

    local entryID = nil
    if nodeInfo.activeEntry and nodeInfo.activeEntry.entryID and not ns.IsSecret(nodeInfo.activeEntry.entryID) then
        entryID = nodeInfo.activeEntry.entryID
    elseif type(nodeInfo.entryIDs) == "table" and nodeInfo.entryIDs[1] and not ns.IsSecret(nodeInfo.entryIDs[1]) then
        entryID = nodeInfo.entryIDs[1]
    end
    if not entryID then return nil, nil end

    local okE, entryInfo = pcall(C_Traits.GetEntryInfo, configID, entryID)
    if not okE or type(entryInfo) ~= "table" or not entryInfo.definitionID or ns.IsSecret(entryInfo.definitionID) then
        return nil, nil
    end

    if type(C_Traits.GetDefinitionInfo) == "function" then
        local okD, defInfo = pcall(C_Traits.GetDefinitionInfo, entryInfo.definitionID)
        if okD and type(defInfo) == "table" then
            if defInfo.overrideName and not ns.IsSecret(defInfo.overrideName) and defInfo.overrideName ~= "" then
                return defInfo.overrideName, ns.SafeNumber(defInfo.spellID, nil)
            end
            if defInfo.spellID and not ns.IsSecret(defInfo.spellID) and C_Spell and type(C_Spell.GetSpellInfo) == "function" then
                local sp = C_Spell.GetSpellInfo(defInfo.spellID)
                if sp and sp.name and not ns.IsSecret(sp.name) then
                    return sp.name, defInfo.spellID
                end
            end
        end
    end
    return nil, nil
end

function TalentHelper.ScanLiveTalents()
    local scan = {
        apiAvailable = false,
        configID = nil,
        spent = 0,
        unspent = 0,
        byName = {},
        byNodeID = {},
        spentNodes = {},
    }

    if not (C_ClassTalents and type(C_ClassTalents.GetActiveConfigID) == "function"
        and C_Traits and type(C_Traits.GetConfigInfo) == "function"
        and type(C_Traits.GetTreeNodes) == "function"
        and type(C_Traits.GetNodeInfo) == "function") then
        return scan
    end

    local okCfg, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if not okCfg or not configID or ns.IsSecret(configID) or configID == 0 then
        return scan
    end

    local okInfo, configInfo = pcall(C_Traits.GetConfigInfo, configID)
    if not okInfo or type(configInfo) ~= "table" or type(configInfo.treeIDs) ~= "table" or #configInfo.treeIDs == 0 then
        return scan
    end

    scan.apiAvailable = true
    scan.configID = configID

    local currencySpent = 0
    local currencyUnspent = 0
    local nodeSpentSum = 0

    for t = 1, #configInfo.treeIDs do
        local treeID = configInfo.treeIDs[t]
        if treeID and not ns.IsSecret(treeID) then
            if type(C_Traits.GetTreeCurrencyInfo) == "function" then
                local okCur, currencies = pcall(C_Traits.GetTreeCurrencyInfo, configID, treeID, false)
                if okCur and type(currencies) == "table" then
                    for c = 1, #currencies do
                        local cur = currencies[c]
                        if type(cur) == "table" then
                            currencySpent = currencySpent + ns.SafeNumber(cur.spent, 0)
                            currencyUnspent = currencyUnspent + ns.SafeNumber(cur.quantity, 0)
                        end
                    end
                end
            end

            local okNodes, nodeIDs = pcall(C_Traits.GetTreeNodes, treeID)
            if okNodes and type(nodeIDs) == "table" then
                for n = 1, #nodeIDs do
                    local nodeID = nodeIDs[n]
                    if nodeID and not ns.IsSecret(nodeID) then
                        local okN, nodeInfo = pcall(C_Traits.GetNodeInfo, configID, nodeID)
                        if okN and type(nodeInfo) == "table" then
                            -- Use ranksPurchased first so free baseline granted nodes are never counted as misspent!
                            local ranks = 0
                            if type(nodeInfo.ranksPurchased) == "number" and not ns.IsSecret(nodeInfo.ranksPurchased) then
                                ranks = nodeInfo.ranksPurchased
                            elseif type(nodeInfo.currentRank) == "number" and not ns.IsSecret(nodeInfo.currentRank) then
                                ranks = nodeInfo.currentRank
                            elseif type(nodeInfo.activeRank) == "number" and not ns.IsSecret(nodeInfo.activeRank) then
                                ranks = nodeInfo.activeRank
                            end
                            local maxRanks = ns.SafeNumber(nodeInfo.maxRanks, 1)
                            local name, spellID = ResolveNodeName(configID, nodeInfo)
                            if name and name ~= "" then
                                local norm = NormName(name)
                                local rec = {
                                    nodeID = nodeID,
                                    treeID = treeID,
                                    name = name,
                                    norm = norm,
                                    spellID = spellID,
                                    ranks = ranks,
                                    maxRanks = maxRanks,
                                }
                                scan.byNodeID[nodeID] = rec
                                -- Prefer keeping highest purchased rank if duplicate names ever appear
                                if not scan.byName[norm] or ranks > scan.byName[norm].ranks then
                                    scan.byName[norm] = rec
                                end
                                if ranks > 0 then
                                    nodeSpentSum = nodeSpentSum + ranks
                                    table.insert(scan.spentNodes, rec)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    scan.spent = math.max(currencySpent, nodeSpentSum)
    scan.unspent = currencyUnspent
    return scan
end

function TalentHelper.GetTalentTreeSummary()
    local level = ns.SafeNumber(UnitLevel("player"), 1)
    local totalExpected = math.max(0, math.min(51, level - 9))
    local scan = TalentHelper.ScanLiveTalents()
    return {
        level = level,
        expectedTotal = totalExpected,
        spent = scan.apiAvailable and scan.spent or nil,
        unspent = scan.apiAvailable and scan.unspent or 0,
    }
end

--------------------------------------------------------------------------------
-- 2. Live Build Auditor: Exact Next Talent + Misspent Point & Reset Detector
--------------------------------------------------------------------------------
function TalentHelper.AuditCurrentBuild(overridePresetKey)
    local preset, presetKey
    if overridePresetKey and ns.Data.TalentPresets[overridePresetKey] then
        presetKey = overridePresetKey
        preset = ns.Data.TalentPresets[overridePresetKey]
    else
        preset, presetKey = TalentHelper.GetActiveTalentPreset()
    end

    local level = ns.SafeNumber(UnitLevel("player"), 1)
    local scan = TalentHelper.ScanLiveTalents()

    -- Compile full Lv 60 target max ranks and step targets for this preset
    local fullBuildMax = {}
    local stepEntries = {}
    local runningMax = {}
    for i = 1, #preset.steps do
        local s = preset.steps[i]
        local norm = NormName(s.talent)
        local targetRank, maxRank = ParseRanks(s.ranks)
        local prevRank = runningMax[norm] or 0
        local delta = math.max(1, targetRank - prevRank)
        runningMax[norm] = math.max(prevRank, targetRank)
        fullBuildMax[norm] = math.max(fullBuildMax[norm] or 0, targetRank)
        table.insert(stepEntries, {
            index = i,
            step = s,
            norm = norm,
            targetRank = targetRank,
            maxRank = maxRank,
            delta = delta,
        })
    end

    -- Total talent budget (automatically accounts for Legacy 'Talented' bonus points!)
    local levelExpected = math.max(0, math.min(51, level - 9))
    local totalBudget = scan.apiAvailable and math.max(scan.spent + scan.unspent, levelExpected) or levelExpected

    -- Expected ranks up to current budget (for detecting out-of-order early picks)
    local expectedByNow = {}
    local budgetLeft = math.max(scan.spent, totalBudget)
    for i = 1, #stepEntries do
        if budgetLeft <= 0 then break end
        local e = stepEntries[i]
        local curExp = expectedByNow[e.norm] or 0
        local need = math.max(0, e.targetRank - curExp)
        local add = math.min(budgetLeft, need)
        if add > 0 then
            expectedByNow[e.norm] = curExp + add
            budgetLeft = budgetLeft - add
        end
    end

    local wrongTalents = {}
    local wrongNodeIDs = {}
    local wrongPoints = 0
    local earlyTalents = {}
    local earlyPoints = 0

    if scan.apiAvailable then
        for i = 1, #scan.spentNodes do
            local node = scan.spentNodes[i]
            local allowedFinal = fullBuildMax[node.norm] or 0
            if node.ranks > allowedFinal then
                local excess = node.ranks - allowedFinal
                wrongPoints = wrongPoints + excess
                wrongNodeIDs[node.nodeID] = true
                local reason = (allowedFinal == 0)
                    and ("Not in " .. preset.label)
                    or string.format("Over-invested (%d/%d; build uses %d)", node.ranks, node.maxRanks, allowedFinal)
                table.insert(wrongTalents, {
                    name = node.name,
                    ranks = node.ranks,
                    allowedMax = allowedFinal,
                    excess = excess,
                    nodeID = node.nodeID,
                    reason = reason,
                })
            else
                local expNow = expectedByNow[node.norm] or 0
                if node.ranks > expNow then
                    local diff = node.ranks - expNow
                    earlyPoints = earlyPoints + diff
                    table.insert(earlyTalents, {
                        name = node.name,
                        ranks = node.ranks,
                        expectedNow = expNow,
                        finalMax = allowedFinal,
                        nodeID = node.nodeID,
                    })
                end
            end
        end
    end

    -- Determine exact next incomplete step & next 4 upcoming steps
    local nextStep = nil
    local upcomingSteps = {}
    for i = 1, #stepEntries do
        local e = stepEntries[i]
        local live = scan.byName[e.norm]
        local curRank = live and live.ranks or 0
        local incomplete
        if scan.apiAvailable then
            incomplete = (curRank < e.targetRank)
        else
            incomplete = (level <= e.step.lvEnd)
        end
        if incomplete then
            local info = {
                index = e.index,
                step = e.step,
                norm = e.norm,
                currentRank = curRank,
                targetRank = e.targetRank,
                maxRank = e.maxRank,
                nodeID = live and live.nodeID or nil,
            }
            if not nextStep then
                nextStep = info
            elseif #upcomingSteps < 4 then
                table.insert(upcomingSteps, info)
            end
        end
    end

    -- Compute overall status & reset advice
    local status = "ON_TRACK"
    local statusTitle = "BUILD ON TRACK"
    local resetAdvice = nil

    if not scan.apiAvailable and level < 10 then
        status = "WAIT"
        statusTitle = "UNLOCKS AT LEVEL 10"
    elseif scan.apiAvailable and totalBudget == 0 and scan.spent == 0 then
        status = "WAIT"
        statusTitle = "UNLOCKS AT LEVEL 10 (OR EARLIER WITH LEGACY 'TALENTED')"
    elseif wrongPoints > 0 then
        status = "RESET_RECOMMENDED"
        statusTitle = string.format("%d MISSPENT PT%s — RESET RECOMMENDED!", wrongPoints, wrongPoints == 1 and "" or "S")
        resetAdvice = "Visit a Warrior Trainer (Stormwind Old Town Barracks: Wu Shen / Ander Germaine, or Ironforge Military Ward) to reset your talents, then follow the green NEXT highlights! (Or switch build preset if you meant Dungeon/Raid spec.)"
    elseif earlyPoints > 0 then
        status = "MINOR_ORDER"
        statusTitle = string.format("ON BUILD (%d PT%s TAKEN EARLY)", earlyPoints, earlyPoints == 1 and "" or "S")
        resetAdvice = "All spent points belong in your Lv 60 build — no reset needed unless you want key Protection talents sooner."
    elseif not nextStep then
        status = "COMPLETE"
        statusTitle = "BUILD COMPLETE!"
    else
        status = "ON_TRACK"
        statusTitle = string.format("BUILD ON TRACK (%d spent%s)", scan.spent, scan.unspent > 0 and (", " .. scan.unspent .. " ready!") or "")
    end

    return {
        preset = preset,
        presetKey = presetKey,
        level = level,
        apiAvailable = scan.apiAvailable,
        spent = scan.spent,
        unspent = scan.unspent,
        totalBudget = totalBudget,
        byName = scan.byName,
        byNodeID = scan.byNodeID,
        fullBuildMax = fullBuildMax,
        expectedByNow = expectedByNow,
        wrongTalents = wrongTalents,
        wrongNodeIDs = wrongNodeIDs,
        wrongPoints = wrongPoints,
        earlyTalents = earlyTalents,
        earlyPoints = earlyPoints,
        nextStep = nextStep,
        upcomingSteps = upcomingSteps,
        status = status,
        statusTitle = statusTitle,
        resetAdvice = resetAdvice,
    }
end

function TalentHelper.PrintAuditToChat()
    local a = TalentHelper.AuditCurrentBuild()
    ns.Print(string.format("|cffffd100[Talent Audit — %s]|r %s", a.preset.label, a.statusTitle))
    if a.wrongPoints > 0 then
        for i = 1, #a.wrongTalents do
            local w = a.wrongTalents[i]
            ns.Print(string.format("  |cffff5555• %s (%d pt%s)|r — %s", w.name, w.excess, w.excess == 1 and "" or "s", w.reason))
        end
        ns.Print("  |cffffcc00Suggestion:|r " .. (a.resetAdvice or ""))
    elseif a.nextStep then
        local s = a.nextStep.step
        ns.Print(string.format("  |cff00ff96Next Point -> %s -> %s (%d/%d -> %d/%d)|r: %s", s.tree, s.talent, a.nextStep.currentRank, a.nextStep.maxRank, a.nextStep.targetRank, a.nextStep.maxRank, s.note))
    end
end

--------------------------------------------------------------------------------
-- 3. Live Blizzard Talent Window Side Panel & Node Glow Highlight (Forever 16001)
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

local function GetBlizzardTalentFrame()
    if PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame then
        return PlayerSpellsFrame.TalentsFrame
    end
    if ClassTalentFrame and ClassTalentFrame.TalentsTab then
        return ClassTalentFrame.TalentsTab
    end
    if PlayerTalentFrame then
        return PlayerTalentFrame
    end
    return nil
end

local function HideAllNodeHighlights()
    if nextGlowFrame then
        nextGlowFrame:Hide()
    end
    for i = 1, #wrongGlowPool do
        wrongGlowPool[i]:Hide()
    end
end

local function EnsureNextGlowFrame(parent)
    if not nextGlowFrame then
        local f = CreateFrame("Frame", "HumanTankNextTalentGlow", parent, "BackdropTemplate")
        f:SetBackdrop({
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14,
        })
        f:SetBackdropBorderColor(0.0, 1.0, 0.45, 1.0)
        if f.EnableMouse then f:EnableMouse(false) end

        local pill = CreateFrame("Frame", nil, f, "BackdropTemplate")
        pill:SetSize(44, 16)
        pill:SetPoint("BOTTOM", f, "TOP", 0, -2)
        pill:SetBackdrop(BACKDROP_CARD)
        pill:SetBackdropColor(0.0, 0.35, 0.16, 0.96)
        pill:SetBackdropBorderColor(0.0, 1.0, 0.45, 1.0)
        if pill.EnableMouse then pill:EnableMouse(false) end

        local lbl = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("CENTER", pill, "CENTER", 0, 0)
        lbl:SetText("|cff00ff96NEXT|r")
        f.pill = pill
        f.label = lbl
        nextGlowFrame = f
    end
    return nextGlowFrame
end

local function GetWrongGlowFrame(idx, parent)
    if not wrongGlowPool[idx] then
        local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        f:SetBackdrop({
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
        })
        f:SetBackdropBorderColor(1.0, 0.25, 0.25, 0.95)
        if f.EnableMouse then f:EnableMouse(false) end

        local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
        lbl:SetText("|cffff4444!|r")
        f.label = lbl
        wrongGlowPool[idx] = f
    end
    return wrongGlowPool[idx]
end

local function UpdateTalentNodeHighlights(talentsFrame, audit)
    HideAllNodeHighlights()
    if not talentsFrame or not talentsFrame:IsShown() then return end
    if not (ns.db and ns.db.enabled and ns.db.talents and ns.db.talents.highlightNextNode) then return end
    if not audit or not audit.apiAvailable then return end

    local nextNodeID = audit.nextStep and audit.nextStep.nodeID or nil
    local wrongCount = 0

    -- Forever's ClassTalentsFrameMixin exposes EnumerateAllTalentButtons()
    if type(talentsFrame.EnumerateAllTalentButtons) == "function" then
        local ok, iter, state, init = pcall(talentsFrame.EnumerateAllTalentButtons, talentsFrame)
        if ok and type(iter) == "function" then
            for btn in iter, state, init do
                if btn and btn:IsShown() then
                    local btnNodeID = (type(btn.GetNodeID) == "function" and btn:GetNodeID()) or btn.nodeID
                    if btnNodeID and not ns.IsSecret(btnNodeID) then
                        if nextNodeID and btnNodeID == nextNodeID then
                            local glow = EnsureNextGlowFrame(talentsFrame)
                            glow:SetParent(btn)
                            glow:ClearAllPoints()
                            glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -4, 4)
                            glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 4, -4)
                            glow:SetFrameLevel((btn.GetFrameLevel and btn:GetFrameLevel() or 10) + 8)
                            glow:Show()
                        elseif audit.wrongNodeIDs and audit.wrongNodeIDs[btnNodeID] then
                            wrongCount = wrongCount + 1
                            local wg = GetWrongGlowFrame(wrongCount, talentsFrame)
                            wg:SetParent(btn)
                            wg:ClearAllPoints()
                            wg:SetPoint("TOPLEFT", btn, "TOPLEFT", -3, 3)
                            wg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 3, -3)
                            wg:SetFrameLevel((btn.GetFrameLevel and btn:GetFrameLevel() or 10) + 6)
                            wg:Show()
                        end
                    end
                end
            end
        end
    end
end

function TalentHelper.ApplyAlpha()
    if not sidePanel then return end
    local a = (ns.db and ns.db.gui and ns.db.gui.alpha) or 1.0
    if ns.ClampAlpha then
        a = ns.ClampAlpha(a, 0.3)
    end
    sidePanel:SetAlpha(a)
end

function TalentHelper.ApplyStyle()
    if not sidePanel then return end
    ns.ApplyBackdropStyle(sidePanel, BACKDROP_DARK, 0.06, 0.07, 0.10, 0.96, 0.78, 0.61, 0.43, 1.0)
    if sidePanel.auditCard then
        ns.ApplyBackdropStyle(sidePanel.auditCard, BACKDROP_CARD, 0.08, 0.20, 0.13, 0.95, 0.0, 0.85, 0.45, 0.9)
    end
    if sidePanel.nextCard then
        ns.ApplyBackdropStyle(sidePanel.nextCard, BACKDROP_CARD, 0.08, 0.22, 0.14, 0.95, 0.0, 0.9, 0.45, 0.9)
    end
    if sidePanel.upCard then
        ns.ApplyBackdropStyle(sidePanel.upCard, BACKDROP_CARD, 0.09, 0.10, 0.14, 0.92, 0.4, 0.34, 0.26, 0.8)
    end
    if sidePanel:IsShown() then
        TalentHelper.RefreshTalentOverlay()
    end
end

local function EnsureSidePanel(talentsFrame)
    if sidePanel then
        sidePanel:SetParent(talentsFrame)
        sidePanel:ClearAllPoints()
        sidePanel:SetPoint("TOPLEFT", talentsFrame, "TOPRIGHT", 8, 0)
        TalentHelper.ApplyAlpha()
        return sidePanel
    end

    local f = CreateFrame("Frame", "HumanTankTalentSidePanel", talentsFrame, "BackdropTemplate")
    f:SetSize(278, 424)
    f:SetPoint("TOPLEFT", talentsFrame, "TOPRIGHT", 8, 0)
    ns.ApplyBackdropStyle(f, BACKDROP_DARK, 0.06, 0.07, 0.10, 0.96, 0.78, 0.61, 0.43, 1.0)
    f:SetFrameStrata("HIGH")
    ns.MakeFrameDraggable(f, {
        addTitleHandle = { height = 28, rightInset = 32 },
    })
    local a = (ns.db and ns.db.gui and ns.db.gui.alpha) or 1.0
    f:SetAlpha(ns.ClampAlpha and ns.ClampAlpha(a, 0.3) or a)

    local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    hdr:SetText("|cffc79c6eHuman Tank:|r |cff00ff96Talent Guide|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    ns.WireCloseButton(closeBtn, f)

    -- Preset Cycle Button
    local presetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    presetBtn:SetSize(254, 22)
    presetBtn:SetPoint("TOP", f, "TOP", 0, -32)
    presetBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        local nxt = { LEVELING = "DUNGEON", DUNGEON = "RAID", RAID = "LEVELING" }
        ns.db.talents.preset = nxt[ns.db.talents.preset or "LEVELING"] or "LEVELING"
        TalentHelper.RefreshTalentOverlay()
        if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
    end)
    f.presetBtn = presetBtn

    -- Live Build Audit Banner Card
    local auditCard = CreateFrame("Frame", nil, f, "BackdropTemplate")
    auditCard:SetSize(254, 114)
    auditCard:SetPoint("TOP", presetBtn, "BOTTOM", 0, -8)
    ns.ApplyBackdropStyle(auditCard, BACKDROP_CARD, 0.08, 0.20, 0.13, 0.95, 0.0, 0.85, 0.45, 0.9)
    f.auditCard = auditCard

    local auditTitle = auditCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    auditTitle:SetPoint("TOPLEFT", auditCard, "TOPLEFT", 8, -7)
    auditTitle:SetPoint("TOPRIGHT", auditCard, "TOPRIGHT", -8, -7)
    auditTitle:SetJustifyH("LEFT")
    f.auditTitle = auditTitle

    local auditBody = auditCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    auditBody:SetPoint("TOPLEFT", auditTitle, "BOTTOMLEFT", 0, -4)
    auditBody:SetPoint("BOTTOMRIGHT", auditCard, "BOTTOMRIGHT", -8, 6)
    auditBody:SetJustifyH("LEFT")
    auditBody:SetJustifyV("TOP")
    auditBody:SetSpacing(2)
    f.auditBody = auditBody

    -- Next Point To Click Card
    local nextCard = CreateFrame("Frame", nil, f, "BackdropTemplate")
    nextCard:SetSize(254, 92)
    nextCard:SetPoint("TOP", auditCard, "BOTTOM", 0, -8)
    ns.ApplyBackdropStyle(nextCard, BACKDROP_CARD, 0.08, 0.22, 0.14, 0.95, 0.0, 0.9, 0.45, 0.9)
    f.nextCard = nextCard

    local nextTitle = nextCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nextTitle:SetPoint("TOPLEFT", nextCard, "TOPLEFT", 8, -7)
    nextTitle:SetText("|cff00ff96NEXT POINT TO CLICK:|r")

    local nextBody = nextCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nextBody:SetPoint("TOPLEFT", nextTitle, "BOTTOMLEFT", 0, -4)
    nextBody:SetPoint("BOTTOMRIGHT", nextCard, "BOTTOMRIGHT", -8, 6)
    nextBody:SetJustifyH("LEFT")
    nextBody:SetJustifyV("TOP")
    nextBody:SetSpacing(2)
    f.nextBody = nextBody

    -- Upcoming Steps Preview
    local upCard = CreateFrame("Frame", nil, f, "BackdropTemplate")
    upCard:SetSize(254, 114)
    upCard:SetPoint("TOP", nextCard, "BOTTOM", 0, -8)
    ns.ApplyBackdropStyle(upCard, BACKDROP_CARD, 0.09, 0.10, 0.14, 0.92, 0.4, 0.34, 0.26, 0.8)
    f.upCard = upCard

    local upTitle = upCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    upTitle:SetPoint("TOPLEFT", upCard, "TOPLEFT", 8, -7)
    upTitle:SetText("|cffc79c6eComing Up Next:|r")

    local upBody = upCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    upBody:SetPoint("TOPLEFT", upTitle, "BOTTOMLEFT", 0, -4)
    upBody:SetPoint("BOTTOMRIGHT", upCard, "BOTTOMRIGHT", -8, 6)
    upBody:SetJustifyH("LEFT")
    upBody:SetJustifyV("TOP")
    upBody:SetSpacing(2)
    f.upBody = upBody

    -- Bottom Open Full Guide Button
    local fullBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    fullBtn:SetSize(254, 24)
    fullBtn:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    fullBtn:SetText("Open Full 1-60 Guide (/tank talents)")
    fullBtn:SetScript("OnClick", function()
        ns.PlayClickSound(true)
        if ns.GUI and ns.GUI.OpenToTab then
            ns.GUI.OpenToTab(4)
        end
    end)

    sidePanel = f
    return f
end

function TalentHelper.RefreshTalentOverlay()
    local talentsFrame = GetBlizzardTalentFrame()
    if not talentsFrame or not talentsFrame:IsShown() then
        if sidePanel then sidePanel:Hide() end
        HideAllNodeHighlights()
        return
    end
    if not (ns.db and ns.db.enabled and ns.db.talents and ns.db.talents.showOverlay) then
        if sidePanel then sidePanel:Hide() end
        HideAllNodeHighlights()
        return
    end

    local f = EnsureSidePanel(talentsFrame)
    local audit = TalentHelper.AuditCurrentBuild()

    f.presetBtn:SetText("Build: " .. audit.preset.split .. " (Click to Switch)")

    local borderless = ns.IsBorderlessUI and ns.IsBorderlessUI()
    if audit.status == "RESET_RECOMMENDED" then
        f.auditCard:SetBackdropColor(0.28, 0.08, 0.08, 0.96)
        f.auditCard:SetBackdropBorderColor(borderless and 0 or 1.0, borderless and 0 or 0.30, borderless and 0 or 0.30, borderless and 0 or 1.0)
        f.auditTitle:SetText("|cffff4444" .. audit.statusTitle .. "|r")
        local lines = {}
        for i = 1, math.min(3, #audit.wrongTalents) do
            local w = audit.wrongTalents[i]
            table.insert(lines, string.format("• |cffff9999%s|r (%d pt%s)", w.name, w.excess, w.excess == 1 and "" or "s"))
        end
        if #audit.wrongTalents > 3 then
            table.insert(lines, string.format("• ...and %d more talent(s)", #audit.wrongTalents - 3))
        end
        table.insert(lines, "|cffffcc00Tip:|r Visit a Warrior Trainer (Stormwind Old Town / Ironforge) to reset your tree!")
        f.auditBody:SetText(table.concat(lines, "\n"))
    elseif audit.status == "MINOR_ORDER" then
        f.auditCard:SetBackdropColor(0.24, 0.19, 0.07, 0.95)
        f.auditCard:SetBackdropBorderColor(borderless and 0 or 1.0, borderless and 0 or 0.78, borderless and 0 or 0.2, borderless and 0 or 0.95)
        f.auditTitle:SetText("|cffffcc00" .. audit.statusTitle .. "|r")
        f.auditBody:SetText("You picked a later build talent early, which is fine — no reset required unless you want core Prot talents sooner!")
    else
        f.auditCard:SetBackdropColor(0.08, 0.20, 0.13, 0.95)
        f.auditCard:SetBackdropBorderColor(borderless and 0 or 0.0, borderless and 0 or 0.85, borderless and 0 or 0.45, borderless and 0 or 0.9)
        f.auditTitle:SetText("|cff00ff66" .. audit.statusTitle .. "|r")
        local ptLine = audit.apiAvailable
            and string.format("Spent: |cffffffff%d|r  •  Unspent: |cff00ff96%d|r  •  Lv |cffffffff%d|r", audit.spent, audit.unspent, audit.level)
            or string.format("Level |cffffffff%d|r — Follow the 1-60 order below!", audit.level)
        f.auditBody:SetText(ptLine .. "\nAll spent points match your " .. audit.preset.label .. " build.")
    end

    if audit.nextStep then
        local s = audit.nextStep.step
        f.nextBody:SetText(string.format(
            "|cffffd100%s -> %s|r  (%d/%d -> %d/%d)\n|cffdddddd%s|r",
            s.tree, s.talent,
            audit.nextStep.currentRank, audit.nextStep.maxRank,
            audit.nextStep.targetRank, audit.nextStep.maxRank,
            s.note
        ))
    else
        f.nextBody:SetText("|cff00ff66All 51 build points complete!|r\nYou are fully spec'd for " .. audit.preset.label .. ".")
    end

    local upLines = {}
    for i = 1, #audit.upcomingSteps do
        local u = audit.upcomingSteps[i]
        table.insert(upLines, string.format("• %s -> |cffffffff%s|r (%s)", u.step.tree, u.step.talent, u.step.ranks))
    end
    if #upLines == 0 then
        upLines[1] = "|cffaaaaaaNo remaining steps in this preset.|r"
    end
    f.upBody:SetText(table.concat(upLines, "\n"))

    f:Show()
    UpdateTalentNodeHighlights(talentsFrame, audit)
end

local function HookBlizzardTalentFrame()
    local tf = GetBlizzardTalentFrame()
    if not tf or hookedTalentFrame == tf then return end
    hookedTalentFrame = tf

    if type(tf.HookScript) == "function" then
        tf:HookScript("OnShow", function()
            TalentHelper.RefreshTalentOverlay()
        end)
        tf:HookScript("OnHide", function()
            if sidePanel then sidePanel:Hide() end
            HideAllNodeHighlights()
        end)
    end
    if tf:IsShown() then
        TalentHelper.RefreshTalentOverlay()
    end
end

--------------------------------------------------------------------------------
-- 4. Talent Hover Tooltip Tagging (WoW: Forever EventRegistry Callback)
--------------------------------------------------------------------------------
local function TooltipAlreadyHasTalentTag(tooltip)
    if not tooltip or not tooltip.GetName then return false end
    local name = tooltip:GetName()
    if not name then return false end
    local numLines = (tooltip.NumLines and tooltip:NumLines()) or 0
    for i = 1, numLines do
        local fs = _G[name .. "TextLeft" .. i]
        if fs and fs.GetText then
            local txt = fs:GetText()
            if txt and not ns.IsSecret(txt) and string.find(txt, "HTEM Build:", 1, true) then
                return true
            end
        end
    end
    return false
end

function TalentHelper.AnnotateTalentTooltip(nodeID, tooltip)
    if not (ns.db and ns.db.enabled and ns.db.talents and ns.db.talents.tagTalentTooltips) then
        return
    end
    tooltip = tooltip or GameTooltip
    if not tooltip or not nodeID or ns.IsSecret(nodeID) then return end
    if TooltipAlreadyHasTalentTag(tooltip) then return end

    local audit = TalentHelper.AuditCurrentBuild()
    if not audit or not audit.apiAvailable then return end
    local node = audit.byNodeID[nodeID]
    if not node then return end

    local allowedMax = audit.fullBuildMax[node.norm] or 0
    local isNext = audit.nextStep and audit.nextStep.nodeID == nodeID

    tooltip:AddLine(" ")
    if isNext then
        tooltip:AddLine(
            string.format("|cff00ff96HTEM Build: CLICK NEXT!|r (%d/%d -> %d/%d) — %s",
                audit.nextStep.currentRank, audit.nextStep.maxRank,
                audit.nextStep.targetRank, audit.nextStep.maxRank,
                audit.nextStep.step.note),
            1, 1, 1, true
        )
    elseif audit.wrongNodeIDs and audit.wrongNodeIDs[nodeID] then
        local excess = node.ranks - allowedMax
        tooltip:AddLine(
            string.format("|cffff5555HTEM Build: MISSPENT (%d pt%s)!|r Not in %s — Warrior Trainer reset suggested.",
                excess, excess == 1 and "" or "s", audit.preset.label),
            1, 1, 1, true
        )
    elseif allowedMax > 0 then
        if node.ranks >= allowedMax then
            tooltip:AddLine(string.format("|cff00ff66HTEM Build: Complete (%d/%d)|r for %s.", node.ranks, allowedMax, audit.preset.split), 1, 1, 1, true)
        else
            tooltip:AddLine(string.format("|cffffd100HTEM Build: Planned (%d/%d)|r in %s.", node.ranks, allowedMax, audit.preset.split), 1, 1, 1, true)
        end
    else
        tooltip:AddLine("|cff888888HTEM Build: Skip for " .. audit.preset.label .. ".|r", 1, 1, 1, true)
    end
    if tooltip.Show then pcall(tooltip.Show, tooltip) end
end

local function RegisterTalentTooltipHook()
    if tooltipEventRegistered then return end
    if EventRegistry and type(EventRegistry.RegisterCallback) == "function" then
        pcall(EventRegistry.RegisterCallback, EventRegistry, "TalentDisplay.TooltipCreated", function(_, button, tooltip)
            if not button then return end
            local nodeID = (type(button.GetNodeID) == "function" and button:GetNodeID()) or button.nodeID
            TalentHelper.AnnotateTalentTooltip(nodeID, tooltip or GameTooltip)
        end, TalentHelper)
        tooltipEventRegistered = true
    end
end

--------------------------------------------------------------------------------
-- 5. WoW: Forever Legacy Skill Tree Point Assistant (16-Point Launch Cap)
--------------------------------------------------------------------------------
function TalentHelper.GetActiveLegacyPreset()
    local key = (ns.db and ns.db.legacy and ns.db.legacy.preset) or "TANK_LEVELING"
    return ns.Data.LegacyPresets[key] or ns.Data.LegacyPresets.TANK_LEVELING, key
end

function TalentHelper.GetLegacyStepKey(presetKey, idx)
    return tostring(presetKey) .. ":" .. tostring(idx)
end

function TalentHelper.IsLegacyStepChecked(presetKey, idx)
    if not (ns.db and ns.db.legacy and ns.db.legacy.checkedSteps) then
        return false
    end
    return ns.db.legacy.checkedSteps[TalentHelper.GetLegacyStepKey(presetKey, idx)] == true
end

function TalentHelper.ToggleLegacyStep(presetKey, idx)
    if not (ns.db and ns.db.legacy) then return false end
    ns.db.legacy.checkedSteps = ns.db.legacy.checkedSteps or {}
    local k = TalentHelper.GetLegacyStepKey(presetKey, idx)
    ns.db.legacy.checkedSteps[k] = not ns.db.legacy.checkedSteps[k]
    return ns.db.legacy.checkedSteps[k]
end

function TalentHelper.GetNextLegacyStep()
    local preset, key = TalentHelper.GetActiveLegacyPreset()
    for i = 1, #preset.steps do
        if not TalentHelper.IsLegacyStepChecked(key, i) then
            return preset.steps[i], i, key
        end
    end
    return nil, nil, key
end

--------------------------------------------------------------------------------
-- 6. Event Wiring: Login Audit, Level-Up Reminder, Live Tree Updates
--------------------------------------------------------------------------------
ns.RegisterCallback("ADDON_LOADED", function(_, loadedName)
    if loadedName == "Blizzard_PlayerSpells" or loadedName == "Blizzard_ClassTalentUI" or loadedName == "Blizzard_TalentUI" then
        HookBlizzardTalentFrame()
    end
end)

ns.RegisterCallback("PLAYER_LOGIN", function()
    HookBlizzardTalentFrame()
    RegisterTalentTooltipHook()
    if ns.db and ns.db.enabled and ns.db.talents and ns.db.talents.warnMisspent then
        local audit = TalentHelper.AuditCurrentBuild()
        if audit and audit.wrongPoints and audit.wrongPoints > 0 then
            ns.Print(string.format(
                "|cffff5555[Talent Warning]|r Found |cffffffff%d misspent talent point(s)|r for %s! Open your Talent Tree or type |cff00ff96/tank talents|r to see which points to reset.",
                audit.wrongPoints, audit.preset.label
            ))
        end
    end
end)

local function OnTalentsChanged()
    TalentHelper.RefreshTalentOverlay()
    if ns.GUI and ns.GUI.RefreshAll then
        ns.GUI.RefreshAll()
    end
end

ns.RegisterCallback("TRAIT_CONFIG_UPDATED", OnTalentsChanged)
ns.RegisterCallback("PLAYER_TALENT_UPDATE", OnTalentsChanged)
ns.RegisterCallback("ACTIVE_TALENT_GROUP_CHANGED", OnTalentsChanged)

ns.RegisterCallback("PLAYER_LEVEL_UP", function(_, newLevel)
    if not (ns.db and ns.db.enabled) then return end
    local lv = ns.SafeNumber(newLevel, ns.SafeNumber(UnitLevel("player"), 1))
    if lv >= 10 then
        local rec = TalentHelper.GetRecommendationForLevel(lv)
        if rec and rec.text then
            ns.Print("|cffffcc00[Talent Point!]|r " .. rec.text)
        end
    end
    OnTalentsChanged()
end)
