local _, ns = ...

local ThreatMeter = {}
ns.ThreatMeter = ThreatMeter

local meterFrame = nil
local rows = {}
local MAX_ROWS = 6
local lastAggroSound = 0

local CLASS_COLORS = {
    WARRIOR = { 0.78, 0.61, 0.43 },
    PALADIN = { 0.96, 0.55, 0.73 },
    HUNTER  = { 0.67, 0.83, 0.45 },
    ROGUE   = { 1.00, 0.96, 0.41 },
    PRIEST  = { 1.00, 1.00, 1.00 },
    SHAMAN  = { 0.00, 0.44, 0.87 },
    MAGE    = { 0.25, 0.78, 0.92 },
    WARLOCK = { 0.53, 0.53, 0.93 },
    DRUID   = { 1.00, 0.49, 0.04 },
}

--------------------------------------------------------------------------------
-- Formatting Helpers (Strictly Guarded for Plain Values Only)
--------------------------------------------------------------------------------
local function FormatShortThreat(val)
    if type(val) ~= "number" or ns.IsSecret(val) then
        return ""
    end
    local display = val / 100
    if math.abs(display) >= 10000 then
        return string.format("%.1fk", display / 1000)
    elseif math.abs(display) >= 1000 then
        return string.format("%.2fk", display / 1000)
    end
    return string.format("%d", math.floor(display + 0.5))
end

local function GetUnitColor(unit, isPlayer)
    if isPlayer then
        return 0.78, 0.61, 0.43
    end
    if type(UnitClass) == "function" then
        local _, cls = UnitClass(unit)
        cls = ns.SafeString(cls, "")
        local col = CLASS_COLORS[cls]
        if col then
            return col[1], col[2], col[3]
        end
    end
    return 0.55, 0.65, 0.78
end

local function CollectGroupUnits()
    local units = { "player" }
    local inRaid = (type(IsInRaid) == "function") and ns.SafeBool(IsInRaid(), false)
    local inGroup = (type(IsInGroup) == "function") and ns.SafeBool(IsInGroup(), false)

    if inRaid then
        local count = ns.SafeNumber(GetNumGroupMembers and GetNumGroupMembers(), 0)
        for i = 1, math.min(count, 40) do
            local u = "raid" .. i
            local isSelf = (type(UnitIsUnit) == "function") and ns.SafeBool(UnitIsUnit(u, "player"), false)
            if not isSelf then
                table.insert(units, u)
            end
        end
    elseif inGroup then
        for i = 1, 4 do
            local u = "party" .. i
            if type(UnitExists) ~= "function" or ns.SafeBool(UnitExists(u), false) then
                table.insert(units, u)
            end
        end
    end
    return units
end

--------------------------------------------------------------------------------
-- Secret-Value-Safe Tank Threat Meter Renderer
--------------------------------------------------------------------------------
local function SetRowPlain(row, idx, name, pct, threatVal, r, g, b, isPlayer, isDanger)
    row:Show()
    row.bar:SetMinMaxValues(0, 100)
    row.bar:SetValue(math.max(0, math.min(100, pct)))
    if isDanger then
        row.bar:SetStatusBarColor(0.92, 0.18, 0.18, 0.95)
    elseif isPlayer then
        row.bar:SetStatusBarColor(0.16, 0.72, 0.34, 0.95)
    else
        row.bar:SetStatusBarColor(r, g, b, 0.88)
    end

    local prefix = isPlayer and "|cffffd100[TANK]|r " or (idx .. ". ")
    row.leftText:SetText(prefix .. (name or "Unit"))

    local valStr = FormatShortThreat(threatVal)
    if valStr ~= "" then
        row.rightText:SetText(string.format("%s  |cffffffff%.0f%%|r", valStr, pct))
    else
        row.rightText:SetText(string.format("|cffffffff%.0f%%|r", pct))
    end
end

local function SetRowSecret(row, name, secretPct, r, g, b, isPlayer)
    row:Show()
    -- C-side StatusBar accepts secret numbers directly with ZERO Lua arithmetic/comparison!
    row.bar:SetMinMaxValues(0, 100)
    row.bar:SetValue(secretPct)
    if isPlayer then
        row.bar:SetStatusBarColor(0.16, 0.72, 0.34, 0.95)
    else
        row.bar:SetStatusBarColor(r, g, b, 0.85)
    end

    local prefix = isPlayer and "|cffffd100[TANK]|r " or ""
    row.leftText:SetText(prefix .. (name or "Ally"))
    -- SetFormattedText safely formats secret numbers on the C side!
    if type(row.rightText.SetFormattedText) == "function" then
        local ok = pcall(row.rightText.SetFormattedText, row.rightText, "%.0f%%", secretPct)
        if not ok then
            row.rightText:SetText("--%")
        end
    else
        row.rightText:SetText("Live")
    end
end

function ThreatMeter.Update()
    if not meterFrame then return end
    local db = ns.db and ns.db.threat
    if not (ns.db and ns.db.enabled and db and db.enabled) then
        meterFrame:Hide()
        return
    end

    local inCombat = (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and ns.SafeBool(UnitAffectingCombat("player"), false))
    local inGroup = (type(IsInGroup) == "function") and ns.SafeBool(IsInGroup(), false)

    -- Preview mode when unlocked out of combat, or hide according to user preference
    if db.onlyInCombat and not inCombat then
        if db.lock then
            meterFrame:Hide()
            return
        end
    end
    if db.onlyInGroup and not inGroup and db.lock then
        meterFrame:Hide()
        return
    end

    meterFrame:Show()

    local hasTarget = (type(UnitExists) == "function") and ns.SafeBool(UnitExists("target"), false)
    local canAttack = hasTarget and (type(UnitCanAttack) == "function") and ns.SafeBool(UnitCanAttack("player", "target"), false)

    if not canAttack or type(UnitDetailedThreatSituation) ~= "function" then
        meterFrame.badgeText:SetText(db.lock and "|cffaaaaaaNo Hostile Target|r" or "|cff88ccffTank Threat (Drag to Move)|r")
        meterFrame.headerBg:SetColorTexture(0.12, 0.13, 0.18, 0.95)
        for i = 1, MAX_ROWS do
            if i == 1 and not db.lock then
                SetRowPlain(rows[i], 1, "You (Tank Preview)", 100, 125000, 0.78, 0.61, 0.43, true, false)
            elseif i == 2 and not db.lock then
                SetRowPlain(rows[i], 2, "Top DPS Preview", 72, 90000, 0.25, 0.78, 0.92, false, false)
            else
                rows[i]:Hide()
            end
        end
        return
    end

    local units = CollectGroupUnits()
    local plainEntries = {}
    local secretEntries = {}
    local anySecret = false
    local playerIsTanking = nil
    local playerStatus = nil
    local playerThreatVal = nil

    for i = 1, #units do
        local u = units[i]
        local isPlayer = (u == "player")
        local isTanking, status, scaledPct, rawPct, threatVal = UnitDetailedThreatSituation(u, "target")
        if scaledPct ~= nil then
            local uName = ns.SafeString(UnitName and UnitName(u), isPlayer and "You" or u)
            local r, g, b = GetUnitColor(u, isPlayer)

            if isPlayer then
                if not ns.IsSecret(isTanking) then playerIsTanking = isTanking end
                if not ns.IsSecret(status) then playerStatus = status end
                if not ns.IsSecret(threatVal) then playerThreatVal = threatVal end
            end

            if ns.IsSecret(scaledPct) or ns.IsSecret(threatVal) then
                anySecret = true
                table.insert(secretEntries, {
                    unit = u, name = uName, pct = scaledPct,
                    r = r, g = g, b = b, isPlayer = isPlayer,
                })
            else
                table.insert(plainEntries, {
                    unit = u, name = uName,
                    pct = ns.SafeNumber(scaledPct, 0),
                    rawPct = ns.SafeNumber(rawPct, 0),
                    threatVal = ns.SafeNumber(threatVal, 0),
                    status = ns.SafeNumber(status, 0),
                    isTanking = ns.SafeBool(isTanking, false),
                    r = r, g = g, b = b, isPlayer = isPlayer,
                })
            end
        end
    end

    -- Render Mode A: Secret-Value-Safe Direct C-Side Bars (Restricted Instances / Bosses)
    if anySecret then
        -- Merge any plain entries into secretEntries without doing arithmetic on secrets
        for i = 1, #plainEntries do
            table.insert(secretEntries, plainEntries[i])
        end

        -- Pin Player (Tank) first, then allies
        local ordered = {}
        for i = 1, #secretEntries do
            if secretEntries[i].isPlayer then table.insert(ordered, secretEntries[i]) end
        end
        for i = 1, #secretEntries do
            if not secretEntries[i].isPlayer then table.insert(ordered, secretEntries[i]) end
        end

        if playerStatus == 3 or playerIsTanking == true then
            meterFrame.badgeText:SetText("|cff00ff66TANKING — HOLDING AGGRO|r")
            meterFrame.headerBg:SetColorTexture(0.06, 0.24, 0.12, 0.95)
        elseif playerStatus == 2 then
            meterFrame.badgeText:SetText("|cffffcc00THREAT CLOSE — BUILD AGGRO!|r")
            meterFrame.headerBg:SetColorTexture(0.32, 0.22, 0.04, 0.95)
        elseif playerStatus ~= nil and playerStatus < 2 then
            meterFrame.badgeText:SetText("|cffff4444AGGRO LOST — PRESS TAUNT!|r")
            meterFrame.headerBg:SetColorTexture(0.42, 0.06, 0.06, 0.95)
        else
            local tgtName = ns.SafeString(UnitName and UnitName("target"), "Target")
            meterFrame.badgeText:SetText("|cff66ccffTank Threat:|r " .. tgtName)
            meterFrame.headerBg:SetColorTexture(0.10, 0.14, 0.22, 0.95)
        end

        for i = 1, MAX_ROWS do
            local e = ordered[i]
            if e then
                SetRowSecret(rows[i], e.name, e.pct, e.r, e.g, e.b, e.isPlayer)
            else
                rows[i]:Hide()
            end
        end
        return
    end

    -- Render Mode B: Full Tank Analytics (Plain Values — Lead Calculation & DPS Warning!)
    table.sort(plainEntries, function(a, b)
        if a.threatVal ~= b.threatVal then
            return a.threatVal > b.threatVal
        end
        return a.pct > b.pct
    end)

    local warnThreshold = db.warnThreshold or 80
    local topNonTankPct = 0
    local topNonTankName = nil
    local leadDiff = nil

    for i = 1, #plainEntries do
        local e = plainEntries[i]
        if not e.isPlayer and topNonTankName == nil then
            topNonTankPct = e.pct
            topNonTankName = e.name
            if playerThreatVal then
                leadDiff = playerThreatVal - e.threatVal
            end
            break
        end
    end

    -- Tank-Specific Status Header (Safe / Lead / Aggro Lost!)
    if playerIsTanking == false or (playerStatus ~= nil and playerStatus < 2) then
        local holder = plainEntries[1] and plainEntries[1].name or "Ally"
        meterFrame.badgeText:SetText("|cffff4444LOST AGGRO (" .. holder .. ") — TAUNT!|r")
        meterFrame.headerBg:SetColorTexture(0.45, 0.06, 0.06, 0.96)
        if db.aggroAlertSound and inCombat and type(PlaySound) == "function" and SOUNDKIT and SOUNDKIT.RAID_WARNING then
            local now = (type(GetTime) == "function") and GetTime() or 0
            if now - lastAggroSound > 4 then
                PlaySound(SOUNDKIT.RAID_WARNING)
                lastAggroSound = now
            end
        end
    elseif topNonTankName and topNonTankPct >= warnThreshold then
        local leadStr = leadDiff and (" (Lead: +" .. FormatShortThreat(leadDiff) .. ")") or ""
        meterFrame.badgeText:SetText(string.format("|cffffcc00WATCH %s (%.0f%%)%s|r", topNonTankName, topNonTankPct, leadStr))
        meterFrame.headerBg:SetColorTexture(0.32, 0.22, 0.04, 0.95)
    else
        local leadStr = (leadDiff and leadDiff > 0) and ("  |cff00ff96Lead +" .. FormatShortThreat(leadDiff) .. "|r") or ""
        meterFrame.badgeText:SetText("|cff00ff66TANKING SAFE|r" .. leadStr)
        meterFrame.headerBg:SetColorTexture(0.06, 0.24, 0.12, 0.95)
    end

    for i = 1, MAX_ROWS do
        local e = plainEntries[i]
        if e then
            local danger = (not e.isPlayer) and (e.isTanking or e.pct >= warnThreshold)
            SetRowPlain(rows[i], i, e.name, e.pct, e.threatVal, e.r, e.g, e.b, e.isPlayer, danger)
        else
            rows[i]:Hide()
        end
    end
end

--------------------------------------------------------------------------------
-- Frame Creation & Settings
--------------------------------------------------------------------------------
local POSITION_PRESETS = {
    { label = "Left Side (Questie-Safe)",        point = "LEFT",       x = 24,   y = -40 },
    { label = "Bottom-Left (Above Chat)",        point = "BOTTOMLEFT", x = 24,   y = 225 },
    { label = "Right Side (Clear of Questie)",   point = "RIGHT",      x = -320, y = -40 },
    { label = "Top-Left (Below Controller Bar)", point = "TOPLEFT",    x = 24,   y = -135 },
}

local BACKDROP_THREAT = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

function ThreatMeter.ApplyAlpha()
    if not meterFrame then return end
    local a = (ns.db and ns.db.threat and ns.db.threat.alpha) or 1.0
    if ns.ClampAlpha then
        a = ns.ClampAlpha(a, 0.2)
    end
    meterFrame:SetAlpha(a)
end

function ThreatMeter.ApplyStyle()
    if not meterFrame then return end
    ns.ApplyBackdropStyle(meterFrame, BACKDROP_THREAT, 0.06, 0.07, 0.10, 0.90, 0.78, 0.61, 0.43, 0.90)
end

function ThreatMeter.ApplySettings()
    if not meterFrame then return end
    local db = ns.db and ns.db.threat
    if not db then return end
    meterFrame:SetScale(db.scale or 1.0)
    ThreatMeter.ApplyAlpha()
    ThreatMeter.ApplyStyle()
    meterFrame:SetMovable(true)
    ThreatMeter.Update()
end

function ThreatMeter.ResetPosition()
    local p = POSITION_PRESETS[1]
    if ns.db and ns.db.threat then
        ns.db.threat.posPreset = 1
        ns.db.threat.point = p.point
        ns.db.threat.relPoint = p.point
        ns.db.threat.x = p.x
        ns.db.threat.y = p.y
    end
    if meterFrame then
        meterFrame:ClearAllPoints()
        meterFrame:SetPoint(p.point, UIParent, p.point, p.x, p.y)
    end
end

function ThreatMeter.CyclePosition()
    if not (ns.db and ns.db.threat) then return end
    local idx = (ns.db.threat.posPreset or 1) + 1
    if idx > #POSITION_PRESETS then idx = 1 end
    local p = POSITION_PRESETS[idx]
    ns.db.threat.posPreset = idx
    ns.db.threat.point = p.point
    ns.db.threat.relPoint = p.point
    ns.db.threat.x = p.x
    ns.db.threat.y = p.y
    if meterFrame then
        meterFrame:ClearAllPoints()
        meterFrame:SetPoint(p.point, UIParent, p.point, p.x, p.y)
        ThreatMeter.Update()
    end
    ns.Print("Tank Threat Meter moved to: |cff00ff96" .. p.label .. "|r")
end

local function CreateThreatFrame()
    if meterFrame then return end
    local db = ns.db.threat

    -- Auto-migrate legacy v1.4-v1.6.0 default (RIGHT, -36, -40) which overlapped Questie Tracker!
    if db.point == "RIGHT" and db.x == -36 and db.y == -40 then
        db.point = "LEFT"
        db.x = 24
        db.y = -40
        db.posPreset = 1
        db.lock = true
    end

    local f = CreateFrame("Frame", "HumanTankThreatMeter", UIParent, "BackdropTemplate")
    f:SetSize(236, 26 + MAX_ROWS * 19 + 8)
    f:SetPoint(db.point or "LEFT", UIParent, db.relPoint or db.point or "LEFT", db.x or 24, db.y or -40)
    ns.ApplyBackdropStyle(f, BACKDROP_THREAT, 0.06, 0.07, 0.10, 0.90, 0.78, 0.61, 0.43, 0.90)
    local lastLockHint = 0
    ns.MakeFrameDraggable(f, {
        addTitleHandle = { leftInset = 2, rightInset = 2, height = 26, alwaysDraggable = true },
        canDragFn = function()
            local unlocked = not (ns.db and ns.db.threat and ns.db.threat.lock)
            local shiftHeld = (type(IsShiftKeyDown) == "function") and IsShiftKeyDown()
            return unlocked or shiftHeld
        end,
        onBlockedDrag = function()
            local now = (type(GetTime) == "function") and GetTime() or 0
            if now - lastLockHint > 4 then
                lastLockHint = now
                ns.Print("Threat Meter body is locked — |cff00ff96drag the top header bar|r, |cff00ff96Shift+Drag|r, or run |cff00ff96/tank threat lock|r to unlock.")
            end
        end,
        onSavePos = function(pt, relPt, x, y)
            ns.db.threat.point = pt
            ns.db.threat.relPoint = relPt
            ns.db.threat.x = x
            ns.db.threat.y = y
        end,
    })

    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    headerBg:SetHeight(20)
    headerBg:SetColorTexture(0.12, 0.13, 0.18, 0.95)
    f.headerBg = headerBg

    local badgeText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badgeText:SetPoint("CENTER", headerBg, "CENTER", 0, 0)
    badgeText:SetText("Tank Threat Meter")
    f.badgeText = badgeText

    -- 6 Tank Threat Bars with 80% DPS Warning Tick Mark
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(224, 17)
        row:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -26 - (i - 1) * 19)

        local bar = CreateFrame("StatusBar", nil, row)
        bar:SetAllPoints(row)
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(0)
        row.bar = bar

        local bg = bar:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(bar)
        bg:SetColorTexture(0.08, 0.08, 0.11, 0.85)

        -- Subtle 80% Danger Warning Line (helps Tanks spot DPS catching up at a glance!)
        local tick = bar:CreateTexture(nil, "OVERLAY")
        tick:SetSize(1, 17)
        tick:SetPoint("LEFT", bar, "LEFT", math.floor(224 * 0.80), 0)
        tick:SetColorTexture(1, 0.85, 0.2, 0.45)

        local leftText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        leftText:SetPoint("LEFT", bar, "LEFT", 4, 0)
        leftText:SetJustifyH("LEFT")
        row.leftText = leftText

        local rightText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rightText:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
        rightText:SetJustifyH("RIGHT")
        row.rightText = rightText

        row:Hide()
        rows[i] = row
    end

    meterFrame = f
    ThreatMeter.frame = f
    ThreatMeter.ApplySettings()
end

--------------------------------------------------------------------------------
-- Events (100% Native Threat & Target Events — Zero Combat Log!)
--------------------------------------------------------------------------------
ns.RegisterCallback("PLAYER_LOGIN", CreateThreatFrame)
ns.RegisterCallback("UNIT_THREAT_LIST_UPDATE", ThreatMeter.Update)
ns.RegisterCallback("UNIT_THREAT_SITUATION_UPDATE", ThreatMeter.Update)
ns.RegisterCallback("PLAYER_TARGET_CHANGED", ThreatMeter.Update)
ns.RegisterCallback("GROUP_ROSTER_UPDATE", ThreatMeter.Update)
ns.RegisterCallback("PLAYER_REGEN_DISABLED", ThreatMeter.Update)
ns.RegisterCallback("PLAYER_REGEN_ENABLED", ThreatMeter.Update)
