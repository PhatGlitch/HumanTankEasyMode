local addonName, ns = ...

ns.addonName = addonName
ns.displayName = "|cffc79c6eHuman Tank:|r |cff00ff96Easy Mode|r"
ns.version = "1.10.0"

--------------------------------------------------------------------------------
-- Secret-Value & Modern WoW: Forever (Interface 16001) Safety Helpers
--------------------------------------------------------------------------------
function ns.IsSecret(val)
    return type(issecretvalue) == "function" and issecretvalue(val)
end

function ns.SafeValue(val, fallback)
    if val == nil or ns.IsSecret(val) then
        return fallback
    end
    return val
end

function ns.SafeString(val, fallback)
    if type(val) ~= "string" or ns.IsSecret(val) then
        return fallback or ""
    end
    return val
end

function ns.SafeNumber(val, fallback)
    if type(val) ~= "number" or ns.IsSecret(val) then
        return fallback or 0
    end
    return val
end

function ns.SafeBool(val, fallback)
    if type(val) ~= "boolean" or ns.IsSecret(val) then
        return fallback or false
    end
    return val
end

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(ns.displayName .. " " .. tostring(msg))
    else
        print(ns.displayName .. " " .. tostring(msg))
    end
end

function ns.PlayClickSound(on)
    if type(PlaySound) ~= "function" or not SOUNDKIT then
        return
    end
    if on == false then
        if SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        end
    else
        if SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
    end
end

function ns.FormatCopper(copper)
    copper = ns.SafeNumber(copper, 0)
    if type(GetCoinTextureString) == "function" then
        return GetCoinTextureString(copper)
    end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 then
        return string.format("%dg %ds %dc", g, s, c)
    elseif s > 0 then
        return string.format("%ds %dc", s, c)
    end
    return string.format("%dc", c)
end

--------------------------------------------------------------------------------
-- WoW: Forever Native Gamepad Detection & Controller Icon Labels
--------------------------------------------------------------------------------
function ns.IsClientGamepadEnabled()
    if C_GamePad and type(C_GamePad.IsEnabled) == "function" then
        local ok, enabled = pcall(C_GamePad.IsEnabled)
        if ok and enabled then
            return true
        end
    end
    if type(GetCVarBool) == "function" then
        local ok, val = pcall(GetCVarBool, "GamePadEnable")
        if ok and val then
            return true
        end
    end
    return false
end

function ns.IsGamepadActive()
    local mode = (ns.db and ns.db.gamepad and ns.db.gamepad.mode) or "AUTO"
    if mode == "ON" then
        return true
    elseif mode == "OFF" then
        return false
    end
    return ns.IsClientGamepadEnabled()
end

function ns.GetPadLabels()
    local style = (ns.db and ns.db.gamepad and ns.db.gamepad.iconStyle) or "PLAYSTATION"
    if style == "PLAYSTATION" then
        return {
            A = "X", B = "Circle", X = "Square", Y = "Triangle",
            LB = "L1", RB = "R1", LT = "L2", RT = "R2",
        }
    end
    return {
        A = "A", B = "B", X = "X", Y = "Y",
        LB = "LB", RB = "RB", LT = "LT", RT = "RT",
    }
end

--------------------------------------------------------------------------------
-- Blizzard Built-In Forever 16001 Controller Button Atlas Resolver
-- Uses WoW's native UITextureAtlas gamepad glyphs (C_Texture.GetAtlasInfo +
-- GetBindingText / KEY_PAD*) with exact aspect-ratio markup!
--------------------------------------------------------------------------------
local atlasCache = {} -- [style] = { [padKey] = { atlas = string|false, aspect = number } }

-- Candidate Blizzard built-in atlas names per logical PAD token & style
local BLIZZ_ATLAS_CANDIDATES = {
    PLAYSTATION = {
        PAD1         = { "Gamepad_Shp_1_64", "Gamepad_Shp_1_32", "Gamepad_Shp_Cross_64", "Gamepad_PS_Cross_64", "Gamepad_PS_1_64", "Gamepad_Gen_1_64", "Gamepad_Gen_1_32" },
        PAD2         = { "Gamepad_Shp_2_64", "Gamepad_Shp_2_32", "Gamepad_Shp_Circle_64", "Gamepad_PS_Circle_64", "Gamepad_PS_2_64", "Gamepad_Gen_2_64", "Gamepad_Gen_2_32" },
        PAD3         = { "Gamepad_Shp_3_64", "Gamepad_Shp_3_32", "Gamepad_Shp_Square_64", "Gamepad_PS_Square_64", "Gamepad_PS_3_64", "Gamepad_Gen_3_64", "Gamepad_Gen_3_32" },
        PAD4         = { "Gamepad_Shp_4_64", "Gamepad_Shp_4_32", "Gamepad_Shp_Triangle_64", "Gamepad_PS_Triangle_64", "Gamepad_PS_4_64", "Gamepad_Gen_4_64", "Gamepad_Gen_4_32" },
        PADLSHOULDER = { "Gamepad_Shp_LShoulder_64", "Gamepad_Shp_LShoulder_32", "Gamepad_Shp_L1_64", "Gamepad_PS_L1_64", "Gamepad_Gen_LShoulder_64", "Gamepad_Gen_LShoulder_32" },
        PADRSHOULDER = { "Gamepad_Shp_RShoulder_64", "Gamepad_Shp_RShoulder_32", "Gamepad_Shp_R1_64", "Gamepad_PS_R1_64", "Gamepad_Gen_RShoulder_64", "Gamepad_Gen_RShoulder_32" },
        PADLTRIGGER  = { "Gamepad_Shp_LTrigger_64", "Gamepad_Shp_LTrigger_32", "Gamepad_Shp_L2_64", "Gamepad_PS_L2_64", "Gamepad_Gen_LTrigger_64", "Gamepad_Gen_LTrigger_32" },
        PADRTRIGGER  = { "Gamepad_Shp_RTrigger_64", "Gamepad_Shp_RTrigger_32", "Gamepad_Shp_R2_64", "Gamepad_PS_R2_64", "Gamepad_Gen_RTrigger_64", "Gamepad_Gen_RTrigger_32" },
        PADDUP       = { "Gamepad_Shp_Up_64", "Gamepad_Gen_Up_64", "Gamepad_Gen_Up_32", "Gamepad_Shp_DUp_64", "Gamepad_Gen_DUp_64", "Gamepad_Gen_DPadUp_64" },
        PADDDOWN     = { "Gamepad_Shp_Down_64", "Gamepad_Gen_Down_64", "Gamepad_Gen_Down_32", "Gamepad_Shp_DDown_64", "Gamepad_Gen_DDown_64", "Gamepad_Gen_DPadDown_64" },
        PADDLEFT     = { "Gamepad_Shp_Left_64", "Gamepad_Gen_Left_64", "Gamepad_Gen_Left_32", "Gamepad_Shp_DLeft_64", "Gamepad_Gen_DLeft_64", "Gamepad_Gen_DPadLeft_64" },
        PADDRIGHT    = { "Gamepad_Shp_Right_64", "Gamepad_Gen_Right_64", "Gamepad_Gen_Right_32", "Gamepad_Shp_DRight_64", "Gamepad_Gen_DRight_64", "Gamepad_Gen_DPadRight_64" },
        PADLSTICK    = { "Gamepad_Shp_LStickIn_64", "Gamepad_Gen_LStickIn_64", "Gamepad_Gen_LStickIn_32", "Gamepad_Shp_L3_64" },
        PADRSTICK    = { "Gamepad_Shp_RStickIn_64", "Gamepad_Gen_RStickIn_64", "Gamepad_Gen_RStickIn_32", "Gamepad_Shp_R3_64" },
        PADBACK      = { "Gamepad_Shp_Back_64", "Gamepad_Gen_Back_64", "Gamepad_Gen_Back_32", "Gamepad_Shp_Share_64" },
        PADFORWARD   = { "Gamepad_Shp_Forward_64", "Gamepad_Gen_Forward_64", "Gamepad_Gen_Forward_32", "Gamepad_Shp_Options_64" },
    },
    XBOX = {
        PAD1         = { "Gamepad_Ltr_1_64", "Gamepad_Ltr_1_32", "Gamepad_Ltr_A_64", "Gamepad_Xbox_A_64", "Gamepad_Gen_1_64", "Gamepad_Gen_1_32" },
        PAD2         = { "Gamepad_Ltr_2_64", "Gamepad_Ltr_2_32", "Gamepad_Ltr_B_64", "Gamepad_Xbox_B_64", "Gamepad_Gen_2_64", "Gamepad_Gen_2_32" },
        PAD3         = { "Gamepad_Ltr_3_64", "Gamepad_Ltr_3_32", "Gamepad_Ltr_X_64", "Gamepad_Xbox_X_64", "Gamepad_Gen_3_64", "Gamepad_Gen_3_32" },
        PAD4         = { "Gamepad_Ltr_4_64", "Gamepad_Ltr_4_32", "Gamepad_Ltr_Y_64", "Gamepad_Xbox_Y_64", "Gamepad_Gen_4_64", "Gamepad_Gen_4_32" },
        PADLSHOULDER = { "Gamepad_Ltr_LShoulder_64", "Gamepad_Ltr_LShoulder_32", "Gamepad_Ltr_LB_64", "Gamepad_Gen_LShoulder_64", "Gamepad_Gen_LShoulder_32" },
        PADRSHOULDER = { "Gamepad_Ltr_RShoulder_64", "Gamepad_Ltr_RShoulder_32", "Gamepad_Ltr_RB_64", "Gamepad_Gen_RShoulder_64", "Gamepad_Gen_RShoulder_32" },
        PADLTRIGGER  = { "Gamepad_Ltr_LTrigger_64", "Gamepad_Ltr_LTrigger_32", "Gamepad_Ltr_LT_64", "Gamepad_Gen_LTrigger_64", "Gamepad_Gen_LTrigger_32" },
        PADRTRIGGER  = { "Gamepad_Ltr_RTrigger_64", "Gamepad_Ltr_RTrigger_32", "Gamepad_Ltr_RT_64", "Gamepad_Gen_RTrigger_64", "Gamepad_Gen_RTrigger_32" },
        PADDUP       = { "Gamepad_Ltr_Up_64", "Gamepad_Gen_Up_64", "Gamepad_Gen_Up_32", "Gamepad_Gen_DUp_64", "Gamepad_Gen_DPadUp_64" },
        PADDDOWN     = { "Gamepad_Ltr_Down_64", "Gamepad_Gen_Down_64", "Gamepad_Gen_Down_32", "Gamepad_Gen_DDown_64", "Gamepad_Gen_DPadDown_64" },
        PADDLEFT     = { "Gamepad_Ltr_Left_64", "Gamepad_Gen_Left_64", "Gamepad_Gen_Left_32", "Gamepad_Gen_DLeft_64", "Gamepad_Gen_DPadLeft_64" },
        PADDRIGHT    = { "Gamepad_Ltr_Right_64", "Gamepad_Gen_Right_64", "Gamepad_Gen_Right_32", "Gamepad_Gen_DRight_64", "Gamepad_Gen_DPadRight_64" },
        PADLSTICK    = { "Gamepad_Ltr_LStickIn_64", "Gamepad_Gen_LStickIn_64", "Gamepad_Gen_LStickIn_32" },
        PADRSTICK    = { "Gamepad_Ltr_RStickIn_64", "Gamepad_Gen_RStickIn_64", "Gamepad_Gen_RStickIn_32" },
        PADBACK      = { "Gamepad_Ltr_Back_64", "Gamepad_Gen_Back_64", "Gamepad_Gen_Back_32" },
        PADFORWARD   = { "Gamepad_Ltr_Forward_64", "Gamepad_Gen_Forward_64", "Gamepad_Gen_Forward_32" },
    },
}

local PAD_TEXT_FALLBACK = {
    PLAYSTATION = {
        PAD1 = "X", PAD2 = "Circle", PAD3 = "Square", PAD4 = "Triangle",
        PADLSHOULDER = "L1", PADRSHOULDER = "R1", PADLTRIGGER = "L2", PADRTRIGGER = "R2",
        PADDUP = "D-Up", PADDDOWN = "D-Dn", PADDLEFT = "D-Lt", PADDRIGHT = "D-Rt",
        PADLSTICK = "L3", PADRSTICK = "R3", PADBACK = "Share", PADFORWARD = "Opt",
    },
    XBOX = {
        PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y",
        PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLTRIGGER = "LT", PADRTRIGGER = "RT",
        PADDUP = "D-Up", PADDDOWN = "D-Dn", PADDLEFT = "D-Lt", PADDRIGHT = "D-Rt",
        PADLSTICK = "LS", PADRSTICK = "RS", PADBACK = "View", PADFORWARD = "Menu",
    },
}

local function ProbeAtlasInfoSafe(atlasName)
    if type(atlasName) ~= "string" or atlasName == "" then return nil end
    if C_Texture and type(C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(C_Texture.GetAtlasInfo, atlasName)
        if ok and type(info) == "table" and not ns.IsSecret(info) then
            local w = (type(info.width) == "number" and not ns.IsSecret(info.width) and info.width > 0) and info.width or 1
            local h = (type(info.height) == "number" and not ns.IsSecret(info.height) and info.height > 0) and info.height or 1
            return { atlas = atlasName, aspect = w / h }
        end
    end
    return nil
end

local function ExtractLiveClientAtlas(padKey, style)
    local sources = {}
    if type(GetBindingText) == "function" then
        local ok, txt = pcall(GetBindingText, padKey)
        if ok and type(txt) == "string" and not ns.IsSecret(txt) and txt ~= "" then
            table.insert(sources, txt)
        end
        local ok2, txt2 = pcall(GetBindingText, padKey, "KEY_")
        if ok2 and type(txt2) == "string" and not ns.IsSecret(txt2) and txt2 ~= "" then
            table.insert(sources, txt2)
        end
    end
    local gStr = _G and _G["KEY_" .. padKey]
    if type(gStr) == "string" and not ns.IsSecret(gStr) and gStr ~= "" then
        table.insert(sources, gStr)
    end

    for i = 1, #sources do
        local aName = string.match(sources[i], "|A:([^:|]+)")
        if aName and aName ~= "" then
            -- If user explicitly chose PlayStation vs Xbox, try swapping style prefix on the client's live atlas!
            local swapped = nil
            if style == "PLAYSTATION" then
                if string.find(aName, "_Ltr_", 1, true) then
                    swapped = string.gsub(aName, "_Ltr_", "_Shp_")
                elseif string.find(aName, "_Rev_", 1, true) then
                    swapped = string.gsub(aName, "_Rev_", "_Shp_")
                elseif string.find(aName, "Xbox", 1, true) then
                    swapped = string.gsub(aName, "Xbox", "PS")
                end
            else
                if string.find(aName, "_Shp_", 1, true) then
                    swapped = string.gsub(aName, "_Shp_", "_Ltr_")
                elseif string.find(aName, "_Rev_", 1, true) then
                    swapped = string.gsub(aName, "_Rev_", "_Ltr_")
                elseif string.find(aName, "_PS_", 1, true) then
                    swapped = string.gsub(aName, "_PS_", "_Xbox_")
                end
            end
            if swapped then
                local hitSwap = ProbeAtlasInfoSafe(swapped)
                if hitSwap then return hitSwap end
            end
            local hitLive = ProbeAtlasInfoSafe(aName)
            if hitLive then return hitLive end
            return { atlas = aName, aspect = 1 }
        end
    end
    return nil
end

function ns.ClearGamepadAtlasCache()
    atlasCache = {}
end

function ns.ResolveGamepadAtlas(padKey, styleOverride)
    local style = styleOverride or (ns.db and ns.db.gamepad and ns.db.gamepad.iconStyle) or "PLAYSTATION"
    style = (style == "XBOX") and "XBOX" or "PLAYSTATION"
    atlasCache[style] = atlasCache[style] or {}

    local cached = atlasCache[style][padKey]
    if cached ~= nil then
        return (cached.atlas ~= false) and cached or nil
    end

    -- 1) Probe known Blizzard Forever 16001 / Retail Gamepad atlases via C_Texture.GetAtlasInfo
    local list = BLIZZ_ATLAS_CANDIDATES[style] and BLIZZ_ATLAS_CANDIDATES[style][padKey]
    if list then
        for i = 1, #list do
            local hit = ProbeAtlasInfoSafe(list[i])
            if hit then
                atlasCache[style][padKey] = hit
                return hit
            end
        end
    end

    -- 2) Extract Blizzard's exact live atlas directly from GetBindingText / KEY_PAD*
    local live = ExtractLiveClientAtlas(padKey, style)
    if live then
        atlasCache[style][padKey] = live
        return live
    end

    atlasCache[style][padKey] = { atlas = false, aspect = 1 }
    return nil
end

function ns.GetPadButtonMarkup(padKey, size, styleOverride)
    local style = styleOverride or (ns.db and ns.db.gamepad and ns.db.gamepad.iconStyle) or "PLAYSTATION"
    style = (style == "XBOX") and "XBOX" or "PLAYSTATION"
    local h = size or 15
    local info = ns.ResolveGamepadAtlas(padKey, style)
    if info and info.atlas then
        local w = math.max(h, math.floor((h * (info.aspect or 1)) + 0.5))
        return string.format("|A:%s:%d:%d:0:0|a", info.atlas, h, w)
    end
    return (PAD_TEXT_FALLBACK[style] and PAD_TEXT_FALLBACK[style][padKey]) or padKey
end

-- Inline Blizzard built-in PlayStation / Xbox controller button atlases
function ns.GetPadIcons(size, styleOverride)
    local h = size or 15
    local style = styleOverride or (ns.db and ns.db.gamepad and ns.db.gamepad.iconStyle) or "PLAYSTATION"
    local function btn(padKey)
        return ns.GetPadButtonMarkup(padKey, h, style)
    end
    return {
        A       = btn("PAD1"),
        B       = btn("PAD2"),
        X       = btn("PAD3"),
        Y       = btn("PAD4"),
        LB      = btn("PADLSHOULDER"),
        RB      = btn("PADRSHOULDER"),
        LT      = btn("PADLTRIGGER"),
        RT      = btn("PADRTRIGGER"),
        DUP     = btn("PADDUP"),
        DDOWN   = btn("PADDDOWN"),
        DLEFT   = btn("PADDLEFT"),
        DRIGHT  = btn("PADDRIGHT"),
        LSTICK  = btn("PADLSTICK"),
        RSTICK  = btn("PADRSTICK"),
        BACK    = btn("PADBACK"),
        FORWARD = btn("PADFORWARD"),
    }
end

function ns.PrintGamepadAtlasDebug()
    ns.ClearGamepadAtlasCache()
    local style = (ns.db and ns.db.gamepad and ns.db.gamepad.iconStyle) or "PLAYSTATION"
    local keys = { "PAD1", "PAD2", "PAD3", "PAD4", "PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT" }
    local devStyle = "n/a"
    if C_GamePad and type(C_GamePad.GetActiveDeviceID) == "function" and type(C_GamePad.GetDeviceMappedState) == "function" then
        local okId, devId = pcall(C_GamePad.GetActiveDeviceID)
        if okId and devId then
            local okS, st = pcall(C_GamePad.GetDeviceMappedState, devId)
            if okS and type(st) == "table" and st.labelStyle then
                devStyle = tostring(st.labelStyle)
            end
        end
    end
    ns.Print(string.format("|cff00ff96Built-In Gamepad Atlas Debug|r (Style: %s | Device labelStyle: %s):", style, devStyle))
    for i = 1, #keys do
        local k = keys[i]
        local info = ns.ResolveGamepadAtlas(k, style)
        local preview = ns.GetPadButtonMarkup(k, 16, style)
        local rawBT = (type(GetBindingText) == "function") and select(2, pcall(GetBindingText, k)) or "nil"
        local rawEsc = type(rawBT) == "string" and string.gsub(rawBT, "|", "||") or tostring(rawBT)
        ns.Print(string.format("  %s  |cffffd100%s|r -> Atlas: |cff66ccff%s|r  |cff888888(GetBindingText: %s)|r",
            preview, k, info and info.atlas or "NONE (text fallback)", rawEsc))
    end
end

-- Read WoW's native GamePad modifier emulation CVars (Shift/Ctrl/Alt -> L2/R2/L1/etc.)
local function GetSafeCVarString(name)
    if C_CVar and type(C_CVar.GetCVar) == "function" then
        local ok, val = pcall(C_CVar.GetCVar, name)
        if ok and type(val) == "string" and not ns.IsSecret(val) then
            return val
        end
    elseif type(GetCVar) == "function" then
        local ok, val = pcall(GetCVar, name)
        if ok and type(val) == "string" and not ns.IsSecret(val) then
            return val
        end
    end
    return nil
end

function ns.GetGamepadEmulatedMods()
    local map = {}
    local checks = {
        { mod = "SHIFT", cvar = "GamePadEmulateShift" },
        { mod = "CTRL",  cvar = "GamePadEmulateCtrl"  },
        { mod = "ALT",   cvar = "GamePadEmulateAlt"   },
    }
    for i = 1, #checks do
        local v = GetSafeCVarString(checks[i].cvar)
        if v and v ~= "" then
            local up = string.upper(v)
            if up ~= "NONE" and string.sub(up, 1, 3) == "PAD" then
                map[checks[i].mod] = up
            end
        end
    end
    return map
end

function ns.IsGamepadBindingString(rawKey)
    if type(rawKey) ~= "string" or rawKey == "" or ns.IsSecret(rawKey) then
        return false
    end
    local up = string.upper(rawKey)
    return string.find(up, "PAD", 1, true) ~= nil
end

-- Convert any raw WoW binding string (e.g. "PADRTRIGGER-PAD3", "CTRL-PAD4", "SHIFT-Q")
-- into a compact PlayStation/Xbox icon string for HUD & menus!
function ns.FormatBindingString(rawKey, size, styleOverride, plainText)
    if type(rawKey) ~= "string" or rawKey == "" or ns.IsSecret(rawKey) then
        return nil
    end
    local style = styleOverride or (ns.db and ns.db.gamepad and ns.db.gamepad.iconStyle) or "PLAYSTATION"
    local isPS = (style == "PLAYSTATION")
    local pad = plainText and ns.GetPadLabels() or ns.GetPadIcons(size or 14, style)
    if plainText and styleOverride then
        if isPS then
            pad = { A = "X", B = "Circle", X = "Square", Y = "Triangle", LB = "L1", RB = "R1", LT = "L2", RT = "R2" }
        else
            pad = { A = "A", B = "B", X = "X", Y = "Y", LB = "LB", RB = "RB", LT = "LT", RT = "RT" }
        end
    end

    -- Split binding by '-' while preserving a literal '-' key at the end (e.g. "SHIFT--")
    local tokens = {}
    local str = rawKey
    local trailingDash = false
    if str == "-" then
        tokens[1] = "-"
    else
        if string.sub(str, -2) == "--" then
            trailingDash = true
            str = string.sub(str, 1, -3)
        end
        for tok in string.gmatch(str, "[^%-]+") do
            table.insert(tokens, tok)
        end
        if trailingDash then
            table.insert(tokens, "-")
        end
    end
    if #tokens == 0 then return nil end

    local emuMods = ns.IsGamepadActive() and ns.GetGamepadEmulatedMods() or {}
    local hasPadToken = ns.IsGamepadBindingString(rawKey)
    local out = {}

    local function MapToken(tok)
        local up = string.upper(tok)
        -- Translate Shift/Ctrl/Alt to emulated controller trigger/bumper when combined with a PAD button
        if hasPadToken then
            if (up == "SHIFT" or up == "LSHIFT" or up == "RSHIFT") and emuMods.SHIFT then
                up = emuMods.SHIFT
            elseif (up == "CTRL" or up == "LCTRL" or up == "RCTRL") and emuMods.CTRL then
                up = emuMods.CTRL
            elseif (up == "ALT" or up == "LALT" or up == "RALT") and emuMods.ALT then
                up = emuMods.ALT
            end
        end

        if up == "PAD1" then return pad.A
        elseif up == "PAD2" then return pad.B
        elseif up == "PAD3" then return pad.X
        elseif up == "PAD4" then return pad.Y
        elseif up == "PADLTRIGGER" then return pad.LT
        elseif up == "PADRTRIGGER" then return pad.RT
        elseif up == "PADLSHOULDER" then return pad.LB
        elseif up == "PADRSHOULDER" then return pad.RB
        elseif up == "PADDUP" then return pad.DUP or "D-Up"
        elseif up == "PADDDOWN" then return pad.DDOWN or "D-Dn"
        elseif up == "PADDLEFT" then return pad.DLEFT or "D-Lt"
        elseif up == "PADDRIGHT" then return pad.DRIGHT or "D-Rt"
        elseif up == "PADLSTICK" then return pad.LSTICK or (isPS and "L3" or "LS")
        elseif up == "PADRSTICK" then return pad.RSTICK or (isPS and "R3" or "RS")
        elseif up == "PADBACK" then return pad.BACK or (isPS and "Share" or "View")
        elseif up == "PADFORWARD" then return pad.FORWARD or (isPS and "Opt" or "Menu")
        elseif up == "PADPADDLE1" then return "P1"
        elseif up == "PADPADDLE2" then return "P2"
        elseif up == "PADPADDLE3" then return "P3"
        elseif up == "PADPADDLE4" then return "P4"
        elseif up == "PAD5" then return "P5"
        elseif up == "PAD6" then return "P6"
        elseif up == "SHIFT" or up == "LSHIFT" or up == "RSHIFT" then return "S"
        elseif up == "CTRL" or up == "LCTRL" or up == "RCTRL" then return "C"
        elseif up == "ALT" or up == "LALT" or up == "RALT" then return "A"
        elseif up == "SPACE" then return "Space"
        elseif up == "MOUSEWHEELUP" then return "MWU"
        elseif up == "MOUSEWHEELDOWN" then return "MWD"
        elseif up == "BUTTON3" then return "M3"
        elseif up == "BUTTON4" then return "M4"
        elseif up == "BUTTON5" then return "M5"
        elseif string.sub(up, 1, 6) == "NUMPAD" then return "N" .. string.sub(up, 7)
        end
        return tok
    end

    for i = 1, #tokens do
        table.insert(out, MapToken(tokens[i]))
    end
    return table.concat(out, "+")
end

function ns.SetGamepadIconStyle(style, silent)
    if not (ns.db and ns.db.gamepad) then return end
    local target = style
    if not target or target == "" then
        target = (ns.db.gamepad.iconStyle == "XBOX") and "PLAYSTATION" or "XBOX"
    else
        local up = string.upper(tostring(target))
        if up == "PS" or up == "PS4" or up == "PS5" or up == "PLAYSTATION" or up == "SONY" then
            target = "PLAYSTATION"
        else
            target = "XBOX"
        end
    end
    ns.db.gamepad.iconStyle = target
    ns.ClearGamepadAtlasCache()

    if ns.OneButton then
        if ns.OneButton.ForceRefreshCoach then
            ns.OneButton.ForceRefreshCoach()
        end
        if ns.OneButton.ApplySettings then
            ns.OneButton.ApplySettings()
        end
    end
    if ns.GUI and ns.GUI.RefreshAll then
        ns.GUI.RefreshAll()
    end
    if ns.Wizard and ns.Wizard.RefreshIfOpen then
        ns.Wizard.RefreshIfOpen()
    end

    if not silent then
        local pad = ns.GetPadIcons(14, target)
        local label = (target == "PLAYSTATION") and ("PlayStation " .. pad.X .. pad.Y .. pad.B .. pad.A) or ("Xbox " .. pad.X .. pad.Y .. pad.B .. pad.A)
        ns.Print("Controller icons switched to: |cff66ccff" .. label .. "|r")
    end
end

function ns.ClampAlpha(val, minAlpha)
    local lo = minAlpha or 0.2
    local a = tonumber(val) or 1.0
    if a > 1.0 then
        a = a / 100
    end
    if a < lo then a = lo end
    if a > 1.0 then a = 1.0 end
    return math.floor(a * 100 + 0.5) / 100
end

function ns.ApplyAllAlphas()
    if ns.OneButton and ns.OneButton.ApplyAlpha then ns.OneButton.ApplyAlpha() end
    if ns.ThreatMeter and ns.ThreatMeter.ApplyAlpha then ns.ThreatMeter.ApplyAlpha() end
    if ns.QoL and ns.QoL.ApplyAlpha then ns.QoL.ApplyAlpha() end
    if ns.GUI and ns.GUI.ApplyAlpha then ns.GUI.ApplyAlpha() end
    if ns.TalentHelper and ns.TalentHelper.ApplyAlpha then ns.TalentHelper.ApplyAlpha() end
    if ns.TrainerHelper and ns.TrainerHelper.ApplyAlpha then ns.TrainerHelper.ApplyAlpha() end
    if ns.Wizard and ns.Wizard.ApplyAlpha then ns.Wizard.ApplyAlpha() end
    if ns.Compat and ns.Compat.ApplyAlpha then ns.Compat.ApplyAlpha() end
end

ns.BACKDROP_BORDERLESS = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 0,
    insets = { left = 0, right = 0, top = 0, bottom = 0 },
}

function ns.IsBorderlessUI()
    return not (ns.db and ns.db.gui and ns.db.gui.borderless == false)
end

function ns.ApplyBackdropStyle(frame, borderedDef, bgR, bgG, bgB, bgA, brR, brG, brB, brA)
    if not frame or type(frame.SetBackdrop) ~= "function" then return end
    local borderless = ns.IsBorderlessUI()
    local targetDef = borderless and ns.BACKDROP_BORDERLESS or borderedDef
    local inCombat = InCombatLockdown and InCombatLockdown()
    if targetDef and (not inCombat or not frame._htemBackdropInit) then
        frame:SetBackdrop(targetDef)
        frame._htemBackdropInit = true
        frame._htemBorderlessApplied = borderless
    end
    if bgR then
        frame:SetBackdropColor(bgR, bgG, bgB, bgA or 0.92)
    end
    if type(frame.SetBackdropBorderColor) == "function" then
        if borderless then
            frame:SetBackdropBorderColor(0, 0, 0, 0)
        elseif brR then
            frame:SetBackdropBorderColor(brR, brG, brB, brA or 1.0)
        end
    end
end

function ns.ApplyAllStyles()
    if ns.OneButton and ns.OneButton.ApplyStyle then ns.OneButton.ApplyStyle() end
    if ns.ThreatMeter and ns.ThreatMeter.ApplyStyle then ns.ThreatMeter.ApplyStyle() end
    if ns.QoL and ns.QoL.ApplyStyle then ns.QoL.ApplyStyle() end
    if ns.GUI and ns.GUI.ApplyStyle then ns.GUI.ApplyStyle() end
    if ns.TalentHelper and ns.TalentHelper.ApplyStyle then ns.TalentHelper.ApplyStyle() end
    if ns.TrainerHelper and ns.TrainerHelper.ApplyStyle then ns.TrainerHelper.ApplyStyle() end
    if ns.Wizard and ns.Wizard.ApplyStyle then ns.Wizard.ApplyStyle() end
    if ns.Compat and ns.Compat.ApplyStyle then ns.Compat.ApplyStyle() end
end

--------------------------------------------------------------------------------
-- Reliable Forever 16001 Close Buttons & Click-and-Drag Frame Helpers
--------------------------------------------------------------------------------
function ns.WireCloseButton(btn, targetFrame, onCloseFn)
    if not btn or not targetFrame then return btn end
    btn:EnableMouse(true)
    if type(btn.SetMouseClickEnabled) == "function" then
        pcall(btn.SetMouseClickEnabled, btn, true)
    end
    if type(btn.RegisterForClicks) == "function" then
        btn:RegisterForClicks("AnyUp")
    end
    local baseLvl = (type(targetFrame.GetFrameLevel) == "function") and ns.SafeNumber(targetFrame:GetFrameLevel(), 10) or 10
    btn:SetFrameLevel(baseLvl + 15)
    targetFrame.closeBtn = btn
    btn:SetScript("OnClick", function()
        if type(onCloseFn) == "function" then
            onCloseFn()
        else
            targetFrame:Hide()
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_CLOSE then
                PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
            end
        end
    end)
    return btn
end

function ns.MakeFrameDraggable(frame, opts)
    if not frame then return frame end
    opts = opts or {}

    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    if type(frame.SetMouseClickEnabled) == "function" then
        pcall(frame.SetMouseClickEnabled, frame, true)
    end
    frame:RegisterForDrag("LeftButton")

    local function CanDrag()
        if type(opts.canDragFn) == "function" then
            return opts.canDragFn() and true or false
        end
        return true
    end

    local function StartDrag(forceBypass)
        if frame._htemDragging then return end
        if not forceBypass and not CanDrag() then
            if type(opts.onBlockedDrag) == "function" then
                opts.onBlockedDrag()
            end
            return
        end
        local isProtected = (type(frame.IsProtected) == "function") and frame:IsProtected()
        if not isProtected or not (InCombatLockdown and InCombatLockdown()) then
            pcall(frame.SetMovable, frame, true)
        end
        local ok = pcall(frame.StartMoving, frame)
        if ok then
            frame._htemDragging = true
        end
    end

    local function StopDrag()
        if not frame._htemDragging then return end
        frame._htemDragging = false
        pcall(frame.StopMovingOrSizing, frame)
        if type(opts.onSavePos) == "function" then
            local ok, pt, _, relPt, x, y = pcall(frame.GetPoint, frame, 1)
            if ok and pt then
                local safePt = ns.SafeString(pt, "CENTER")
                local safeRel = ns.SafeString(relPt, safePt)
                local safeX = math.floor(ns.SafeNumber(x, 0) + 0.5)
                local safeY = math.floor(ns.SafeNumber(y, 0) + 0.5)
                opts.onSavePos(safePt, safeRel, safeX, safeY)
            end
        end
    end

    frame:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            StartDrag()
        end
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then
            StopDrag()
        elseif button == "RightButton" and type(opts.onRightClick) == "function" then
            opts.onRightClick()
        end
    end)
    frame:SetScript("OnDragStart", function(_, button)
        if not button or button == "LeftButton" then
            StartDrag()
        end
    end)
    frame:SetScript("OnDragStop", function()
        StopDrag()
    end)
    frame:HookScript("OnHide", function()
        StopDrag()
    end)

    if opts.addTitleHandle then
        local th = (type(opts.addTitleHandle) == "table") and opts.addTitleHandle or {}
        local h = CreateFrame("Frame", nil, frame)
        h:SetPoint("TOPLEFT", frame, "TOPLEFT", th.leftInset or 2, -2)
        h:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(th.rightInset or 36), -2)
        h:SetHeight(th.height or 34)
        local baseLvl = (type(frame.GetFrameLevel) == "function") and ns.SafeNumber(frame:GetFrameLevel(), 10) or 10
        h:SetFrameLevel(baseLvl + 5)
        h:EnableMouse(true)
        if type(h.SetMouseClickEnabled) == "function" then
            pcall(h.SetMouseClickEnabled, h, true)
        end
        h:RegisterForDrag("LeftButton")
        local forceHandle = th.alwaysDraggable and true or false
        h:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" then
                StartDrag(forceHandle)
            end
        end)
        h:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then
                StopDrag()
            elseif button == "RightButton" and type(opts.onRightClick) == "function" then
                opts.onRightClick()
            end
        end)
        h:SetScript("OnDragStart", function(_, button)
            if not button or button == "LeftButton" then
                StartDrag(forceHandle)
            end
        end)
        h:SetScript("OnDragStop", function()
            StopDrag()
        end)
        frame._htemDragHandle = h
    end

    if type(opts.extraDragTargets) == "table" then
        for i = 1, #opts.extraDragTargets do
            local child = opts.extraDragTargets[i]
            if child and type(child.RegisterForDrag) == "function" and type(child.HookScript) == "function" then
                child:RegisterForDrag("LeftButton")
                child:HookScript("OnDragStart", function(_, button)
                    if not button or button == "LeftButton" then
                        StartDrag()
                    end
                end)
                child:HookScript("OnDragStop", function()
                    StopDrag()
                end)
            end
        end
    end

    return frame
end

--------------------------------------------------------------------------------
-- Player Identity & Spell/Equipment Inspection (Forever 16001 Safe)
--------------------------------------------------------------------------------
function ns.GetPlayerInfo()
    local _, classToken = UnitClass("player")
    local _, raceToken = UnitRace("player")
    local level = ns.SafeNumber(UnitLevel("player"), 1)
    local name = ns.SafeString(UnitName("player"), "Warrior")
    return {
        name = name,
        classToken = ns.SafeString(classToken, "UNKNOWN"),
        raceToken = ns.SafeString(raceToken, "UNKNOWN"),
        level = level,
        isWarrior = (classToken == "WARRIOR"),
        isHuman = (raceToken == "Human"),
    }
end

function ns.IsShieldEquipped()
    local link = GetInventoryItemLink("player", 17)
    if not link or ns.IsSecret(link) then
        return false
    end
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        local _, _, _, _, _, _, itemSubType, _, equipLoc = C_Item.GetItemInfo(link)
        if equipLoc == "INVTYPE_SHIELD" then
            return true
        end
        if itemSubType and not ns.IsSecret(itemSubType) and itemSubType == "Shields" then
            return true
        end
    end
    if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local _, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
        if equipLoc == "INVTYPE_SHIELD" then
            return true
        end
    end
    return false
end

function ns.KnowsSpellByName(spellName)
    if not spellName or spellName == "" then
        return false
    end
    if C_SpellBook and type(C_SpellBook.FindSpellBookSlotForSpell) == "function" then
        local slot = C_SpellBook.FindSpellBookSlotForSpell(spellName)
        if slot and not ns.IsSecret(slot) and slot > 0 then
            return true
        end
    end
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
        local info = C_Spell.GetSpellInfo(spellName)
        if info and info.spellID and not ns.IsSecret(info.spellID) then
            if type(IsPlayerSpell) == "function" and IsPlayerSpell(info.spellID) then
                return true
            end
            if type(IsSpellKnown) == "function" and IsSpellKnown(info.spellID) then
                return true
            end
        end
    end
    return false
end

function ns.GetSpellIconByName(spellName, fallbackIcon)
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" and spellName then
        local info = C_Spell.GetSpellInfo(spellName)
        if info and info.iconID and not ns.IsSecret(info.iconID) then
            return info.iconID
        end
    end
    return fallbackIcon or "Interface\\Icons\\Ability_Warrior_DefensiveStance"
end

function ns.GetCurrentStanceName()
    if type(GetShapeshiftForm) ~= "function" then
        return "Unknown"
    end
    local idx = ns.SafeNumber(GetShapeshiftForm(), 0)
    if idx == 0 then
        return "No Stance"
    end
    if type(GetShapeshiftFormInfo) == "function" then
        local _, _, _, spellID = GetShapeshiftFormInfo(idx)
        if spellID and not ns.IsSecret(spellID) and C_Spell and C_Spell.GetSpellInfo then
            local info = C_Spell.GetSpellInfo(spellID)
            if info and info.name and not ns.IsSecret(info.name) then
                return info.name
            end
        end
    end
    if idx == 1 then return "Battle Stance" end
    if idx == 2 then return "Defensive Stance" end
    if idx == 3 then return "Berserker Stance" end
    return "Stance " .. tostring(idx)
end

--------------------------------------------------------------------------------
-- Default Settings & SavedVariables Initialization
--------------------------------------------------------------------------------
ns.DEFAULT_DB = {
    enabled = true,
    wizardCompleted = false,
    showMinimapButton = true,
    minimapAngle = 215,
    warriorOnlyWarning = true,

    -- Gamepad / Controller Mode (WoW: Forever Native Gamepad)
    gamepad = {
        mode = "AUTO",            -- "AUTO", "ON", "OFF"
        enableGUINav = true,      -- LB/RB tabs, D-Pad navigate, A click, B close
        iconStyle = "PLAYSTATION", -- "PLAYSTATION" or "XBOX"
        compactStatusHUD = true,  -- Collapse click buttons in Gamepad Mode (keep Health/Rage/Shield strip)
    },

    -- One-Button Combat HUD & Macro Builder
    combat = {
        combatStyle = "BRAINOFF",        -- "BRAINOFF" (True 1-Button HTEM_ALL) or "SPLIT" (ST + AOE)
        showHUD = true,
        lockHUD = false,
        hudScale = 1.0,
        hudAlpha = 1.0,
        showHealthBar = true,
        showShieldWarning = true,
        autoTargetNext = true,           -- /startattack [combat] grabs next live mob on kill
        cycleAoETargets = false,         -- /targetenemy [combat] auto-tabs mobs on AoE press
        autoDefensiveStance = true,
        weaveShieldBlock = true,
        queueCleaveInAll = true,         -- Off-GCD Cleave inside True 1-Button HTEM_ALL
        skipChargeInMacro = false,       -- Workaround if Forever's Vanguard talent breaks /use Charge in macros
        includeRevengeInAll = false,     -- Off by default so HTEM_ALL is 100% zero-stall vs casters
        includeBloodrageInCombat = false,
        includeBloodrageOnShift = true,
        includeVictoryRush = true,
        includeRend = false,
        includeWillToSurvive = true,
        lowHealthAlertSound = true,      -- Audio ping (max 1 per 8s) when about to die / HP dropping fast
        warnNoHealingItems = true,       -- Warn when you have 0 Healing Potions / Healthstones in bags
        potionName = "Major Healing Potion",
        hudPoint = "CENTER",
        hudRelPoint = "CENTER",
        hudX = 0,
        hudY = -180,
    },

    -- Tank QoL: Vendor Automation, Controller CVars, Error Filter & Healer Mana Brake
    qol = {
        autoRepair = true,
        autoSellGreys = true,
        autoBuyHealingItems = false,     -- Opt-in: auto-buy level-appropriate Healing Potions at vendors
        healingPotionTargetCount = 5,    -- Top up Healing Potions to this count when auto-buy is enabled
        hideCombatErrorSpam = true,      -- Suppress 'Ability is not ready yet' / 'Not enough rage' red text & voice
        enableManaBrake = true,
        manaBrakeThreshold = 35,
        manaBrakeSound = true,
        lockManaBanner = false,
        manaPoint = "TOP",
        manaRelPoint = "TOP",
        manaX = 0,
        manaY = -110,
    },

    -- Tank Loot Compare
    loot = {
        enabled = true,
        preset = "BALANCED", -- BALANCED, LEVELING, SURVIVAL, THREAT, CUSTOM
        showScore = true,
        showPercent = true,
        showAdvice = true,
        customWeights = {
            STAMINA = 2.6,
            ARMOR = 0.14,
            STRENGTH = 1.8,
            AGILITY = 2.0,
            DEFENSE = 1.5,
            BLOCK_VALUE = 1.9,
            BLOCK_CHANCE = 1.2,
            DODGE = 1.6,
            PARRY = 1.7,
            HIT = 2.8,
            EXPERTISE = 3.0,
            CRIT = 1.3,
            ATTACK_POWER = 0.85,
            HASTE = 0.4,
            WEAPON_DPS = 2.2,
        },
    },

    -- Class Talent Helper & Legacy Tree Assistant
    talents = {
        preset = "LEVELING",       -- LEVELING, DUNGEON, RAID
        showOverlay = true,        -- Dock live Tank Talent Helper beside Blizzard's Talent Tree
        highlightNextNode = true,  -- Draw glowing NEXT badge on the recommended talent button
        tagTalentTooltips = true,  -- Tag talent hover tooltips with build target & misspent warnings
        warnMisspent = true,       -- Warn when spent talent points deviate from chosen build
    },
    legacy = {
        preset = "TANK_LEVELING", -- TANK_LEVELING, TANK_RAID, TANK_PROFESSIONS
        checkedSteps = {},
    },

    -- Warrior Trainer Assistant
    trainer = {
        enabled = true,
        showSidePanel = true,
        autoTrainMustBuy = false, -- Opt-in (can be enabled in First-Run Wizard!)
        levelUpAlerts = true,
        hideSkipSpells = false,
        filterMode = "AVAILABLE", -- AVAILABLE, UPCOMING, ALL
    },

    -- Mining & Blacksmithing Tank Helper (WoW: Forever 1.60.1)
    professions = {
        enabled = true,
        showMaterialTooltips = true,     -- Tag ores/bars/stones/BS tank mats in tooltips
        weaponStoneReminder = true,      -- Out-of-combat reminder when Sharpening/Weightstone expires
        findMineralsReminder = true,     -- Out-of-combat reminder if Find Minerals tracking is off
        checkedMilestones = {},          -- Interactive tank craftables & Armor/Defense checklist
    },

    -- Tank Threat Meter (Forever 16001 Secret-Value Safe — Questie-Safe Default on Left)
    threat = {
        enabled = true,
        lock = true,
        onlyInCombat = true,
        onlyInGroup = false,
        warnThreshold = 80,
        aggroAlertSound = true,
        scale = 1.0,
        alpha = 1.0,
        posPreset = 1,
        point = "LEFT",
        relPoint = "LEFT",
        x = 24,
        y = -40,
    },

    -- Addon Compatibility & Overlap Resolver
    compat = {
        autoResolveOverlaps = true,
        overrides = {},
    },

    -- GUI Frame Position, Opacity & Borderless Style
    gui = {
        point = "CENTER",
        relPoint = "CENTER",
        x = 0,
        y = 0,
        lastTab = 1,
        alpha = 1.0,
        borderless = true,
    },
}

local function CopyDefaults(src, dst)
    if type(dst) ~= "table" then
        dst = {}
    end
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

function ns.InitDB()
    HumanTankEasyModeDB = CopyDefaults(ns.DEFAULT_DB, HumanTankEasyModeDB)
    HumanTankEasyModeCharDB = HumanTankEasyModeCharDB or {}
    ns.db = HumanTankEasyModeDB
    ns.charDB = HumanTankEasyModeCharDB
end

function ns.ResetDefaults()
    HumanTankEasyModeDB = CopyDefaults(ns.DEFAULT_DB, {})
    ns.db = HumanTankEasyModeDB
    if ns.OneButton and ns.OneButton.ApplySettings then
        ns.OneButton.ApplySettings()
    end
    if ns.ThreatMeter and ns.ThreatMeter.ApplySettings then
        ns.ThreatMeter.ApplySettings()
    end
    if ns.QoL and ns.QoL.ApplySettings then
        ns.QoL.ApplySettings()
    end
    ns.ApplyAllAlphas()
    ns.ApplyAllStyles()
    if ns.GUI and ns.GUI.RefreshAll then
        ns.GUI.RefreshAll()
    end
    ns.Print("Settings reset to Easy Mode defaults.")
end

--------------------------------------------------------------------------------
-- Central Event Dispatcher (Single Frame, Zero Combat Log)
--------------------------------------------------------------------------------
ns.events = {}
local eventFrame = CreateFrame("Frame")
ns.eventFrame = eventFrame

function ns.RegisterCallback(eventName, fn)
    if not ns.events[eventName] then
        ns.events[eventName] = {}
        pcall(eventFrame.RegisterEvent, eventFrame, eventName)
    end
    table.insert(ns.events[eventName], fn)
end

eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local loaded = ...
        if loaded == addonName then
            ns.InitDB()
            if C_AddOns and type(C_AddOns.GetAddOnMetadata) == "function" then
                local ver = C_AddOns.GetAddOnMetadata(addonName, "Version")
                if ver and not ns.IsSecret(ver) then
                    ns.version = ver
                end
            end
        end
    end

    local handlers = ns.events[event]
    if handlers then
        for i = 1, #handlers do
            handlers[i](event, ...)
        end
    end
end)

eventFrame:RegisterEvent("ADDON_LOADED")

ns.RegisterCallback("PLAYER_LOGIN", function()
    local info = ns.GetPlayerInfo()
    local padStr = ns.IsGamepadActive() and " |cff66ccff[Gamepad Mode]|r" or ""
    ns.Print("v" .. ns.version .. padStr .. " loaded for " .. info.name .. " (Lv " .. info.level .. "). Type |cff00ff96/tank|r (GUI) or |cff00ff96/tank wizard|r (Setup Wizard).")
    if ns.db and ns.db.warriorOnlyWarning and not info.isWarrior then
        ns.Print("|cffffcc00Heads up:|r You are on a " .. info.classToken .. ". Tailored for Human Protection Warriors, though Loot/Legacy/GUI tools still open for planning.")
    elseif ns.db and ns.db.warriorOnlyWarning and info.isWarrior and not info.isHuman then
        ns.Print("|cffffcc00Note:|r You are a " .. info.raceToken .. " Warrior. All Protection features work great; Human-specific Will to Survive will auto-adapt.")
    end
end)

--------------------------------------------------------------------------------
-- Global Addon Compartment Handler & Slash Commands
--------------------------------------------------------------------------------
function HumanTankEasyMode_OnCompartmentClick()
    if ns.GUI and ns.GUI.Toggle then
        ns.GUI.Toggle()
    end
end

SLASH_HUMANTANKEASYMODE1 = "/htem"
SLASH_HUMANTANKEASYMODE2 = "/tank"
SLASH_HUMANTANKEASYMODE3 = "/humantank"

SlashCmdList["HUMANTANKEASYMODE"] = function(msg)
    local cmd, arg, arg2 = string.match(string.lower(msg or ""), "^%s*(%S*)%s*(%S*)%s*(%S*)")
    cmd = cmd or ""
    arg = arg or ""
    arg2 = arg2 or ""

    if cmd == "" or cmd == "gui" or cmd == "config" or cmd == "options" then
        if ns.GUI and ns.GUI.Toggle then
            ns.GUI.Toggle()
        end
    elseif cmd == "wizard" or cmd == "setup" then
        if ns.Wizard and ns.Wizard.Open then
            ns.Wizard.Open(1)
        end
    elseif cmd == "hud" then
        ns.db.combat.showHUD = not ns.db.combat.showHUD
        if ns.OneButton and ns.OneButton.ApplySettings then
            ns.OneButton.ApplySettings()
        end
        ns.Print("One-Button Tank Bar: " .. (ns.db.combat.showHUD and "|cff00ff00Shown|r" or "|cffff5555Hidden|r"))
    elseif cmd == "sync" or cmd == "macros" then
        if ns.OneButton and ns.OneButton.SyncBlizzardMacros then
            ns.OneButton.SyncBlizzardMacros()
        end
    elseif cmd == "grab" then
        local map = {
            all = "ALL", tank = "ALL",
            proc = "PROC", rev = "PROC", nuke = "PROC",
            st = "ST", aoe = "AOE",
            taunt = "TAUNT", pull = "TAUNT",
            kick = "KICK",
            save = "SAVE",
            human = "HUMAN", heal = "HUMAN",
        }
        local defaultKey = (ns.db.combat.combatStyle == "BRAINOFF") and "ALL" or "ST"
        local targetKey = map[arg] or defaultKey
        if ns.OneButton and ns.OneButton.GrabMacro then
            ns.OneButton.GrabMacro(targetKey)
        end
    elseif cmd == "gamepad" or cmd == "pad" then
        if arg == "xbox" or arg == "xb" or arg == "ps" or arg == "ps4" or arg == "ps5" or arg == "playstation" then
            ns.SetGamepadIconStyle(arg)
        else
            local order = { AUTO = "ON", ON = "OFF", OFF = "AUTO" }
            ns.db.gamepad.mode = order[ns.db.gamepad.mode or "AUTO"] or "AUTO"
            if ns.OneButton and ns.OneButton.ApplySettings then
                ns.OneButton.ApplySettings()
            end
            if ns.GUI and ns.GUI.RefreshAll then
                ns.GUI.RefreshAll()
            end
            ns.Print("Gamepad Mode set to: |cff66ccff" .. ns.db.gamepad.mode .. "|r (Active: " .. (ns.IsGamepadActive() and "|cff00ff66YES|r" or "|cffaaaaaaNO|r") .. ")")
        end
    elseif cmd == "icons" or cmd == "controller" then
        if arg == "debug" then
            ns.PrintGamepadAtlasDebug()
        else
            ns.SetGamepadIconStyle(arg)
        end
    elseif cmd == "icondebug" or cmd == "atlasdebug" then
        ns.PrintGamepadAtlasDebug()
    elseif cmd == "xbox" then
        ns.SetGamepadIconStyle("XBOX")
    elseif cmd == "ps" or cmd == "ps4" or cmd == "ps5" or cmd == "playstation" then
        ns.SetGamepadIconStyle("PLAYSTATION")
    elseif cmd == "alpha" or cmd == "opacity" or cmd == "transparency" then
        if arg == "reset" or arg == "100" then
            ns.db.combat.hudAlpha = 1.0
            ns.db.threat.alpha = 1.0
            ns.db.gui.alpha = 1.0
            ns.ApplyAllAlphas()
            if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
            ns.Print("All UI transparency reset to |cff00ff96100%|r (solid).")
        elseif arg == "hud" and tonumber(arg2) then
            ns.db.combat.hudAlpha = ns.ClampAlpha(tonumber(arg2), 0.2)
            ns.ApplyAllAlphas()
            if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
            ns.Print(string.format("Tank HUD & Mana Banner opacity set to |cff00ff96%.0f%%|r.", ns.db.combat.hudAlpha * 100))
        elseif arg == "threat" and tonumber(arg2) then
            ns.db.threat.alpha = ns.ClampAlpha(tonumber(arg2), 0.2)
            ns.ApplyAllAlphas()
            if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
            ns.Print(string.format("Tank Threat Meter opacity set to |cff00ff96%.0f%%|r.", ns.db.threat.alpha * 100))
        elseif (arg == "menu" or arg == "gui" or arg == "panels") and tonumber(arg2) then
            ns.db.gui.alpha = ns.ClampAlpha(tonumber(arg2), 0.3)
            ns.ApplyAllAlphas()
            if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
            ns.Print(string.format("Main Menu & Side Panels opacity set to |cff00ff96%.0f%%|r.", ns.db.gui.alpha * 100))
        elseif tonumber(arg) then
            local val = tonumber(arg)
            ns.db.combat.hudAlpha = ns.ClampAlpha(val, 0.2)
            ns.db.threat.alpha = ns.ClampAlpha(val, 0.2)
            ns.db.gui.alpha = ns.ClampAlpha(val, 0.3)
            ns.ApplyAllAlphas()
            if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
            ns.Print(string.format("UI Opacity set — HUD: |cff00ff96%.0f%%|r, Threat: |cff00ff96%.0f%%|r, Menus: |cff00ff96%.0f%%|r.",
                ns.db.combat.hudAlpha * 100, ns.db.threat.alpha * 100, ns.db.gui.alpha * 100))
        else
            ns.Print(string.format("UI Opacity — HUD: |cff00ff96%.0f%%|r | Threat: |cff00ff96%.0f%%|r | Menus: |cff00ff96%.0f%%|r. Usage: /tank alpha 70  or  /tank alpha hud 60  or  /tank alpha threat 50  or  /tank alpha menu 80",
                (ns.db.combat.hudAlpha or 1.0) * 100, (ns.db.threat.alpha or 1.0) * 100, (ns.db.gui.alpha or 1.0) * 100))
        end
    elseif cmd == "borderless" or cmd == "borders" or cmd == "border" then
        if arg == "on" or arg == "true" or arg == "1" then
            ns.db.gui.borderless = true
        elseif arg == "off" or arg == "false" or arg == "0" then
            ns.db.gui.borderless = false
        else
            ns.db.gui.borderless = not ns.IsBorderlessUI()
        end
        ns.ApplyAllStyles()
        if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
        ns.Print("Borderless UI: " .. (ns.IsBorderlessUI() and "|cff00ff96ON (Clean Flat Panels)|r" or "|cffffcc00OFF (Classic Gold Borders)|r"))
    elseif cmd == "autobuy" or cmd == "potions" or cmd == "pots" then
        local num = tonumber(arg)
        if num and num >= 1 then
            ns.db.qol.autoBuyHealingItems = true
            ns.db.qol.healingPotionTargetCount = math.max(1, math.min(20, math.floor(num)))
        elseif arg == "on" or arg == "true" then
            ns.db.qol.autoBuyHealingItems = true
        elseif arg == "off" or arg == "false" or arg == "0" then
            ns.db.qol.autoBuyHealingItems = false
        else
            ns.db.qol.autoBuyHealingItems = not ns.db.qol.autoBuyHealingItems
        end
        if ns.GUI and ns.GUI.RefreshAll then ns.GUI.RefreshAll() end
        local cnt = ns.db.qol.healingPotionTargetCount or 5
        ns.Print("Auto-Buy Healing Potions at Vendors: " .. (ns.db.qol.autoBuyHealingItems and ("|cff00ff96ON (Top up to " .. cnt .. ")|r") or "|cffff5555OFF|r"))
    elseif cmd == "healdebug" then
        if ns.OneButton and ns.OneButton.PrintHealDebug then
            ns.OneButton.PrintHealDebug()
        end
    elseif cmd == "binds" or cmd == "bindings" or cmd == "keys" then
        if ns.OneButton and ns.OneButton.PrintDetectedBindings then
            ns.OneButton.PrintDetectedBindings()
        end
    elseif cmd == "testalert" or cmd == "testalerts" or cmd == "preview" then
        if ns.OneButton and ns.OneButton.TriggerAlertPreview then
            ns.OneButton.TriggerAlertPreview()
        end
    elseif cmd == "bags" or cmd == "scan" then
        if ns.LootCompare and ns.LootCompare.ScanBagsToChat then
            ns.LootCompare.ScanBagsToChat()
        end
    elseif cmd == "equip" then
        if ns.LootCompare and ns.LootCompare.EquipBagUpgrades then
            ns.LootCompare.EquipBagUpgrades()
        end
    elseif cmd == "cvars" then
        if ns.QoL and ns.QoL.ApplyEasyControllerCVars then
            ns.QoL.ApplyEasyControllerCVars()
        end
    elseif cmd == "threat" then
        if arg == "lock" then
            ns.db.threat.lock = not ns.db.threat.lock
            ns.ThreatMeter.ApplySettings()
            ns.Print("Tank Threat Meter: " .. (ns.db.threat.lock and "|cffffcc00Locked (Auto-Hides OOC)|r" or "|cff88ccffUnlocked (Drag to Move)|r"))
        elseif arg == "pos" or arg == "move" then
            if ns.ThreatMeter and ns.ThreatMeter.CyclePosition then
                ns.ThreatMeter.CyclePosition()
            end
        elseif arg == "reset" then
            ns.ThreatMeter.ResetPosition()
            ns.Print("Tank Threat Meter position reset (Left side — clear of Questie).")
        else
            ns.db.threat.enabled = not ns.db.threat.enabled
            ns.ThreatMeter.ApplySettings()
            ns.Print("Tank Threat Meter: " .. (ns.db.threat.enabled and "|cff00ff66Enabled|r" or "|cffff5555Disabled|r"))
        end
    elseif cmd == "talents" or cmd == "talent" or cmd == "audit" then
        if ns.TalentHelper and ns.TalentHelper.PrintAuditToChat then
            ns.TalentHelper.PrintAuditToChat()
        end
        if cmd ~= "audit" and ns.GUI and ns.GUI.OpenToTab then
            ns.GUI.OpenToTab(4)
        end
    elseif cmd == "prof" or cmd == "mine" or cmd == "mining" or cmd == "bs" or cmd == "blacksmithing" then
        if ns.GUI and ns.GUI.OpenToTab then
            ns.GUI.OpenToTab(7)
        elseif ns.GUI and ns.GUI.Toggle then
            ns.GUI.Toggle()
        end
    elseif cmd == "stone" then
        if ns.Professions and ns.Professions.GrabStoneMacro then
            ns.Professions.GrabStoneMacro()
        end
    elseif cmd == "compat" or cmd == "overlaps" or cmd == "addons" then
        if ns.Compat and ns.Compat.ShowWindow then
            ns.Compat.ShowWindow()
        end
    elseif cmd == "reset" then
        ns.ResetDefaults()
    else
        ns.Print("Commands: |cff00ff96/tank|r (GUI), |cff00ff96/tank binds|r, |cff00ff96/tank alpha 70|r, |cff00ff96/tank borderless|r, |cff00ff96/tank xbox|r / |cff00ff96/tank ps|r, |cff00ff96/tank talents|r, |cff00ff96/tank threat|r, |cff00ff96/tank sync|r.")
    end
end
