local _, ns = ...

local QoL = {}
ns.QoL = QoL

local manaBanner = nil
local manaTicker = nil
local lastManaSound = 0

local HEALER_CLASSES = {
    PRIEST = true,
    PALADIN = true,
    DRUID = true,
    SHAMAN = true,
}

--------------------------------------------------------------------------------
-- 1. Auto-Sell Grey Trash & Auto-Repair Tank Armor at Vendors
--------------------------------------------------------------------------------
local function OnMerchantShow()
    if not (ns.db and ns.db.enabled and ns.db.qol) then
        return
    end
    local q = ns.db.qol

    -- Auto-Sell Poor (Grey) Quality Items (strictly skip 0-value / hasNoValue items!)
    local vendorAcceptsJunk = true
    if C_MerchantFrame and type(C_MerchantFrame.IsSellAllJunkEnabled) == "function" then
        local ok, canSell = pcall(C_MerchantFrame.IsSellAllJunkEnabled)
        if ok and canSell == false then
            vendorAcceptsJunk = false
        end
    end

    if q.autoSellGreys and vendorAcceptsJunk
        and C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerItemInfo) == "function"
        and type(C_Container.UseContainerItem) == "function" then
        local soldCount = 0
        local totalEarned = 0
        for bag = 0, 4 do
            local numSlots = ns.SafeNumber(C_Container.GetContainerNumSlots(bag), 0)
            for slot = 1, numSlots do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and not ns.IsSecret(info.quality) and info.quality == 0
                    and not info.isLocked and not info.hasNoValue then
                    local sellPrice = 0
                    if info.hyperlink and not ns.IsSecret(info.hyperlink) and C_Item and type(C_Item.GetItemInfo) == "function" then
                        local _, _, _, _, _, _, _, _, _, _, price = C_Item.GetItemInfo(info.hyperlink)
                        if price and not ns.IsSecret(price) then
                            sellPrice = price
                        end
                    end
                    if sellPrice > 0 then
                        totalEarned = totalEarned + (sellPrice * ns.SafeNumber(info.stackCount, 1))
                        C_Container.UseContainerItem(bag, slot)
                        soldCount = soldCount + 1
                    end
                end
            end
        end
        if soldCount > 0 then
            local earnedStr = (totalEarned > 0) and (" for " .. ns.FormatCopper(totalEarned)) or ""
            ns.Print(string.format("Auto-sold |cffaaaaaa%d grey trash item(s)|r%s.", soldCount, earnedStr))
        end
    end

    -- Auto-Repair Equipped Tank Gear
    local repairSpent = 0
    if q.autoRepair and type(CanMerchantRepair) == "function" and CanMerchantRepair()
        and type(GetRepairAllCost) == "function" and type(RepairAllItems) == "function" then
        local cost, canRepair = GetRepairAllCost()
        cost = ns.SafeNumber(cost, 0)
        if canRepair and cost > 0 then
            local money = ns.SafeNumber(GetMoney and GetMoney() or 0, 0)
            if money >= cost then
                RepairAllItems()
                repairSpent = cost
                ns.Print("Auto-repaired Tank gear for |cffffd100" .. ns.FormatCopper(cost) .. "|r.")
            else
                ns.Print("|cffff5555Not enough gold|r to auto-repair (" .. ns.FormatCopper(cost) .. " needed).")
            end
        end
    end

    -- Auto-Buy Level-Appropriate Healing Potions (Opt-In Toggle)
    if q.autoBuyHealingItems then
        QoL.AutoBuyHealingItems(repairSpent)
    end
end

local VENDOR_HEAL_POTIONS = {
    ["major healing potion"]      = { rank = 7, minLevel = 45 },
    ["combat healing potion"]     = { rank = 6, minLevel = 35 },
    ["superior healing potion"]   = { rank = 6, minLevel = 35 },
    ["greater healing potion"]    = { rank = 5, minLevel = 21 },
    ["healing potion"]            = { rank = 4, minLevel = 12 },
    ["discolored healing potion"] = { rank = 3, minLevel = 5  },
    ["lesser healing potion"]     = { rank = 2, minLevel = 3  },
    ["minor healing potion"]      = { rank = 1, minLevel = 1  },
}

local function GetMerchantItemDataSafe(index)
    if C_MerchantFrame and type(C_MerchantFrame.GetItemInfo) == "function" then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, index)
        if ok and type(info) == "table" and not ns.IsSecret(info) then
            local name = ns.SafeString(info.name, "")
            if name ~= "" then
                return {
                    index = index,
                    name = name,
                    price = ns.SafeNumber(info.price, 0),
                    stackCount = math.max(1, ns.SafeNumber(info.stackCount, 1)),
                    numAvailable = ns.SafeNumber(info.numAvailable, -1),
                    isPurchasable = (info.isPurchasable == nil) or ns.SafeBool(info.isPurchasable, true),
                    isUsable = (info.isUsable == nil) or ns.SafeBool(info.isUsable, true),
                    hasExtendedCost = ns.SafeBool(info.hasExtendedCost, false),
                }
            end
        end
    end
    if type(GetMerchantItemInfo) == "function" then
        local ok, name, _, price, qty, numAvail, isPurch, isUsable, extCost = pcall(GetMerchantItemInfo, index)
        if ok and type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
            return {
                index = index,
                name = name,
                price = ns.SafeNumber(price, 0),
                stackCount = math.max(1, ns.SafeNumber(qty, 1)),
                numAvailable = ns.SafeNumber(numAvail, -1),
                isPurchasable = (isPurch == nil) or ns.SafeBool(isPurch, true),
                isUsable = (isUsable == nil) or ns.SafeBool(isUsable, true),
                hasExtendedCost = ns.SafeBool(extCost, false),
            }
        end
    end
    return nil
end

function QoL.AutoBuyHealingItems(reservedCopper)
    if not (ns.db and ns.db.enabled and ns.db.qol and ns.db.qol.autoBuyHealingItems) then
        return 0
    end
    if type(GetMerchantNumItems) ~= "function" or type(BuyMerchantItem) ~= "function" then
        return 0
    end

    local targetCount = math.max(1, math.min(20, ns.SafeNumber(ns.db.qol.healingPotionTargetCount, 5)))
    local currentCount = 0
    if ns.OneButton and ns.OneButton.RefreshBagPotions and ns.OneButton.GetHealingItemsSummary then
        ns.OneButton.RefreshBagPotions()
        local sum = ns.OneButton.GetHealingItemsSummary()
        currentCount = sum.totalPotions or 0
    end

    local needed = targetCount - currentCount
    if needed <= 0 then
        return 0
    end

    local playerLevel = ns.GetPlayerInfo().level
    local customLower = (ns.db.combat and type(ns.db.combat.potionName) == "string" and ns.db.combat.potionName ~= "")
        and string.lower(ns.db.combat.potionName) or nil
    local numItems = ns.SafeNumber(GetMerchantNumItems(), 0)
    local best = nil

    for i = 1, numItems do
        local item = GetMerchantItemDataSafe(i)
        if item and item.isPurchasable and item.isUsable and (not item.hasExtendedCost)
           and item.price > 0 and (item.numAvailable == -1 or item.numAvailable > 0) then
            local low = string.lower(item.name)
            local meta = VENDOR_HEAL_POTIONS[low]
            local rank = nil
            if meta and playerLevel >= meta.minLevel then
                rank = meta.rank
            elseif customLower and low == customLower and not meta then
                rank = 8
            end
            if rank and (not best or rank > best.rank) then
                item.rank = rank
                best = item
            end
        end
    end

    if not best then
        return 0
    end

    local money = math.max(0, ns.SafeNumber(GetMoney and GetMoney() or 0, 0) - (reservedCopper or 0))
    local stacksNeeded = math.ceil(needed / best.stackCount)
    if best.numAvailable > 0 then
        stacksNeeded = math.min(stacksNeeded, best.numAvailable)
    end
    local affordableStacks = math.floor(money / best.price)
    local buyStacks = math.min(stacksNeeded, affordableStacks)
    if buyStacks <= 0 then
        ns.Print("|cffffaa33Not enough gold|r to auto-buy |cff00ff96" .. best.name .. "|r (" .. ns.FormatCopper(best.price) .. " each).")
        return 0
    end

    local maxStack = 5
    if type(GetMerchantItemMaxStack) == "function" then
        local okM, ms = pcall(GetMerchantItemMaxStack, best.index)
        if okM and type(ms) == "number" and not ns.IsSecret(ms) and ms >= 1 then
            maxStack = ms
        end
    end

    local remaining = buyStacks
    while remaining > 0 do
        local chunk = math.min(remaining, maxStack)
        BuyMerchantItem(best.index, chunk)
        remaining = remaining - chunk
    end

    local totalBought = buyStacks * best.stackCount
    local totalCost = buyStacks * best.price
    QoL._lastAutoBoughtTime = (type(GetTime) == "function" and GetTime()) or 1
    ns.Print(string.format("Auto-bought |cff00ff96%dx %s|r for |cffffd100%s|r (target: %d).",
        totalBought, best.name, ns.FormatCopper(totalCost), targetCount))
    return totalBought
end

--------------------------------------------------------------------------------
-- 2. Secret-Value-Safe Out-of-Combat Healer Mana Brake Banner
--------------------------------------------------------------------------------
local function CheckHealerMana()
    if not manaBanner then return end
    if not (ns.db and ns.db.enabled and ns.db.qol and ns.db.qol.enableManaBrake) then
        manaBanner:Hide()
        return
    end

    -- Never evaluate combat unit power (strictly out-of-combat pull-check!)
    if (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and ns.SafeBool(UnitAffectingCombat("player"), false)) then
        manaBanner:Hide()
        return
    end

    local inGroup = (type(IsInGroup) == "function") and ns.SafeBool(IsInGroup(), false)
    local inRaid = (type(IsInRaid) == "function") and ns.SafeBool(IsInRaid(), false)
    if not inGroup or inRaid then
        manaBanner:Hide()
        return
    end

    local threshold = ns.db.qol.manaBrakeThreshold or 35
    local lowestPct = nil
    local lowestName = nil

    for i = 1, 4 do
        local unit = "party" .. i
        local exists = ns.SafeBool(UnitExists and UnitExists(unit), false)
        local dead = ns.SafeBool(UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit), true)
        local connected = ns.SafeBool(UnitIsConnected and UnitIsConnected(unit), false)

        if exists and not dead and connected then
            local role = (type(UnitGroupRolesAssigned) == "function") and ns.SafeString(UnitGroupRolesAssigned(unit), "NONE") or "NONE"
            local _, cls = UnitClass(unit)
            cls = ns.SafeString(cls, "")
            local powerType = ns.SafeNumber(UnitPowerType and UnitPowerType(unit), -1)

            local isHealer = (role == "HEALER") or (role == "NONE" and HEALER_CLASSES[cls] and powerType == 0)
            if isHealer and powerType == 0 then
                local curM = UnitPower and UnitPower(unit, 0)
                local maxM = UnitPowerMax and UnitPowerMax(unit, 0)
                -- Strict WoW: Forever 16001 Secret-Value guard before ANY arithmetic!
                if not ns.IsSecret(curM) and not ns.IsSecret(maxM)
                    and type(curM) == "number" and type(maxM) == "number" and maxM > 0 then
                    local pct = math.floor((curM / maxM) * 100)
                    if lowestPct == nil or pct < lowestPct then
                        lowestPct = pct
                        lowestName = ns.SafeString(UnitName(unit), "Healer")
                    end
                end
            end
        end
    end

    if lowestPct and lowestPct < threshold then
        manaBanner.text:SetText(string.format("|cff66ccffHOLD PULL — Healer (%s) Mana: %d%%|r", lowestName or "Healer", lowestPct))
        manaBanner:Show()
        if ns.db.qol.manaBrakeSound and type(PlaySound) == "function" and SOUNDKIT and SOUNDKIT.RAID_WARNING then
            local now = (type(GetTime) == "function") and GetTime() or 0
            if now - lastManaSound > 10 then
                PlaySound(SOUNDKIT.RAID_WARNING)
                lastManaSound = now
            end
        end
    else
        manaBanner:Hide()
    end
end

local BACKDROP_MANA = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function CreateManaBanner()
    if manaBanner then return end
    local f = CreateFrame("Frame", "HumanTankManaBanner", UIParent, "BackdropTemplate")
    f:SetSize(356, 30)
    f:SetPoint(ns.db.qol.manaPoint or "TOP", UIParent, ns.db.qol.manaRelPoint or ns.db.qol.manaPoint or "TOP", ns.db.qol.manaX or 0, ns.db.qol.manaY or -110)
    ns.ApplyBackdropStyle(f, BACKDROP_MANA, 0.05, 0.16, 0.42, 0.92, 0.35, 0.72, 1.0, 0.95)
    ns.MakeFrameDraggable(f, {
        canDragFn = function()
            local unlocked = not (ns.db and ns.db.qol and ns.db.qol.lockManaBanner)
            local shiftHeld = (type(IsShiftKeyDown) == "function") and IsShiftKeyDown()
            return unlocked or shiftHeld
        end,
        onSavePos = function(pt, relPt, x, y)
            ns.db.qol.manaPoint = pt
            ns.db.qol.manaRelPoint = relPt
            ns.db.qol.manaX = x
            ns.db.qol.manaY = y
        end,
    })

    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    txt:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.text = txt
    f:Hide()
    manaBanner = f
    QoL.ApplyAlpha()

    if C_Timer and type(C_Timer.NewTicker) == "function" then
        manaTicker = C_Timer.NewTicker(0.6, CheckHealerMana)
    end
end

function QoL.ApplyAlpha()
    if not manaBanner then return end
    local a = (ns.db and ns.db.combat and ns.db.combat.hudAlpha) or 1.0
    if ns.ClampAlpha then
        a = ns.ClampAlpha(a, 0.2)
    end
    manaBanner:SetAlpha(a)
end

function QoL.ApplyStyle()
    if not manaBanner then return end
    ns.ApplyBackdropStyle(manaBanner, BACKDROP_MANA, 0.05, 0.16, 0.42, 0.92, 0.35, 0.72, 1.0, 0.95)
end

function QoL.CheckHealerManaNow()
    CheckHealerMana()
end

function QoL.ApplySettings()
    if manaBanner then
        manaBanner:SetMovable(not (ns.db and ns.db.qol and ns.db.qol.lockManaBanner))
        QoL.ApplyAlpha()
        QoL.ApplyStyle()
        CheckHealerMana()
    end
    if QoL.ApplyErrorFilter then
        QoL.ApplyErrorFilter()
    end
end

--------------------------------------------------------------------------------
-- 3. 1-Click Easy Mode Controller & Zero-Spam CVar Helper
--------------------------------------------------------------------------------
local function SafeSetCVar(name, value)
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    if C_CVar and type(C_CVar.SetCVar) == "function" then
        if type(C_CVar.GetCVarInfo) == "function" then
            local val = C_CVar.GetCVarInfo(name)
            if val == nil then
                return false
            end
        end
        local ok = pcall(C_CVar.SetCVar, name, tostring(value))
        return ok
    elseif type(SetCVar) == "function" then
        local ok = pcall(SetCVar, name, tostring(value))
        return ok
    end
    return false
end

function QoL.ApplyEasyControllerCVars(silent)
    if InCombatLockdown and InCombatLockdown() then
        if not silent then
            ns.Print("|cffff5555Leave combat before applying Easy Mode CVars.|r")
        end
        return false
    end
    local applied = {}
    -- Action Targeting: automatically targets whichever enemy you face with your thumbstick!
    if SafeSetCVar("SoftTargetEnemy", "3") then table.insert(applied, "Action Targeting") end
    -- Auto-Loot: 1-press Interact loots everything
    if SafeSetCVar("autoLootDefault", "1") then table.insert(applied, "Auto-Loot") end
    -- Key-down cast responsiveness + Press & Hold Casting (where supported by client)
    if SafeSetCVar("ActionButtonUseKeyDown", "1") then table.insert(applied, "Fast Key-Down") end
    if SafeSetCVar("ActionButtonPressAndHold", "1") or SafeSetCVar("PressAndHoldCasting", "1") then
        table.insert(applied, "Press & Hold")
    end
    -- Silence spoken error spam ("I can't do that yet!") while tapping 1-button macro
    if SafeSetCVar("Sound_EnableErrorSpeech", "0") then table.insert(applied, "Quiet Error Speech") end

    if not silent then
        if #applied > 0 then
            ns.Print("Applied Easy Mode Controller settings: |cff00ff96" .. table.concat(applied, ", ") .. "|r.")
        else
            ns.Print("Open Esc -> Options -> Gameplay -> Combat to enable Action Targeting.")
        end
    end
    return true
end

function QoL.RestoreDefaultCVars()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("|cffff5555Leave combat before restoring CVars.|r")
        return false
    end
    SafeSetCVar("Sound_EnableErrorSpeech", "1")
    SafeSetCVar("SoftTargetEnemy", "1")
    ns.Print("Restored Error Speech (ON) and default SoftTargetEnemy.")
    return true
end

--------------------------------------------------------------------------------
-- 3B. Smart Macro-Tap Error Filter (Hides "Ability is not ready yet" / "Not enough rage")
--     Preserves important warnings ("Inventory is full", "Out of range", etc.)
--     100% Secret-Value Safe on WoW: Forever 16001!
--------------------------------------------------------------------------------
local errorFilterFrame = nil
local SPAM_ERROR_STRINGS = nil

local function BuildSpamErrorSet()
    local set = {
        ["ability is not ready yet."] = true,
        ["ability is not ready yet"] = true,
        ["spell is not ready yet."] = true,
        ["spell is not ready yet"] = true,
        ["item is not ready yet."] = true,
        ["item is not ready yet"] = true,
        ["not enough rage"] = true,
        ["not enough rage."] = true,
        ["another action is in progress"] = true,
        ["another action is in progress."] = true,
        ["you can't do that yet."] = true,
        ["you can't do that yet"] = true,
        ["there is nothing to attack."] = true,
        ["there is nothing to attack"] = true,
        ["can't do that while moving"] = true,
        ["you are already in that stance."] = true,
    }
    local globals = {
        ERR_ABILITY_COOLDOWN,
        ERR_SPELL_COOLDOWN,
        ERR_ITEM_COOLDOWN,
        ERR_OUT_OF_RAGE,
        SPELL_FAILED_NOT_READY,
        SPELL_FAILED_SPELL_IN_PROGRESS,
        ERR_NO_ATTACK_TARGET,
        ERR_GENERIC_NO_TARGET,
    }
    for i = 1, #globals do
        local g = globals[i]
        if type(g) == "string" and g ~= "" then
            set[string.lower(g)] = true
        end
    end
    return set
end

local function ShouldSuppressError(msg)
    if msg == nil then return false end
    -- Never compare or inspect Secret Values — always pass secrets untouched!
    if ns.IsSecret(msg) or type(msg) ~= "string" then
        return false
    end
    if not SPAM_ERROR_STRINGS then
        SPAM_ERROR_STRINGS = BuildSpamErrorSet()
    end
    local lower = string.lower(msg)
    if SPAM_ERROR_STRINGS[lower] then
        return true
    end
    if string.find(lower, "not ready yet", 1, true)
        or string.find(lower, "not enough rage", 1, true)
        or string.find(lower, "another action is in progress", 1, true)
        or string.find(lower, "must be in defensive stance", 1, true)
        or string.find(lower, "must be in battle stance", 1, true)
        or string.find(lower, "must be in berserker stance", 1, true) then
        return true
    end
    return false
end

function QoL.ApplyErrorFilter()
    if not UIErrorsFrame then return end
    local active = ns.db and ns.db.enabled and ns.db.qol and ns.db.qol.hideCombatErrorSpam

    if active then
        if not errorFilterFrame then
            errorFilterFrame = CreateFrame("Frame")
            errorFilterFrame:SetScript("OnEvent", function(_, _, _, message)
                if not UIErrorsFrame or not message then return end
                if ShouldSuppressError(message) then
                    return
                end
                if type(UIErrorsFrame.AddMessage) == "function" then
                    UIErrorsFrame:AddMessage(message, 1.0, 0.1, 0.1, 1.0)
                end
            end)
        end
        if type(UIErrorsFrame.UnregisterEvent) == "function" then
            pcall(UIErrorsFrame.UnregisterEvent, UIErrorsFrame, "UI_ERROR_MESSAGE")
        end
        pcall(errorFilterFrame.RegisterEvent, errorFilterFrame, "UI_ERROR_MESSAGE")
        -- Also quiet spoken voice ("I can't do that yet") when out of combat
        SafeSetCVar("Sound_EnableErrorSpeech", "0")
    else
        if errorFilterFrame and type(errorFilterFrame.UnregisterEvent) == "function" then
            pcall(errorFilterFrame.UnregisterEvent, errorFilterFrame, "UI_ERROR_MESSAGE")
        end
        if type(UIErrorsFrame.RegisterEvent) == "function" then
            pcall(UIErrorsFrame.RegisterEvent, UIErrorsFrame, "UI_ERROR_MESSAGE")
        end
    end
end

QoL._ShouldSuppressError = ShouldSuppressError

--------------------------------------------------------------------------------
-- 4. Gamepad Active State Watcher (Zero Conflict with Blizzard Gamepad UI)
--------------------------------------------------------------------------------
local function OnGamepadStateChanged()
    if ns.ClearGamepadAtlasCache then
        ns.ClearGamepadAtlasCache()
    end
    if ns.OneButton and ns.OneButton.ApplySettings then
        ns.OneButton.ApplySettings()
    end
    if ns.GUI and ns.GUI.RefreshAll then
        ns.GUI.RefreshAll()
    end
end

ns.RegisterCallback("PLAYER_LOGIN", function()
    CreateManaBanner()
    QoL.ApplyErrorFilter()
end)

ns.RegisterCallback("MERCHANT_SHOW", OnMerchantShow)
ns.RegisterCallback("PLAYER_REGEN_DISABLED", function()
    if manaBanner then manaBanner:Hide() end
end)
ns.RegisterCallback("PLAYER_REGEN_ENABLED", CheckHealerMana)
ns.RegisterCallback("GAME_PAD_ACTIVE_CHANGED", OnGamepadStateChanged)
ns.RegisterCallback("GAME_PAD_CONNECTED", OnGamepadStateChanged)
ns.RegisterCallback("GAME_PAD_DISCONNECTED", OnGamepadStateChanged)
ns.RegisterCallback("CVAR_UPDATE", function(_, cvarName)
    if cvarName == "GamePadEnable" then
        OnGamepadStateChanged()
    end
end)
