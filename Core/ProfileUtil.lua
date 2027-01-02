local _, ns = ...

local ProfileUtil = {}
ns.ProfileUtil = ProfileUtil

local PREFIX = "MD1:"
local FORMAT_VERSION = 1

local VALID_THEMES = { modern = true, blizzard = true, ellesmere = true }
local VALID_MODERN_SCHEMES = {
    wow = true, red = true, yellow = true, blue = true,
    green = true, purple = true, dark = true, bright = true, class = true,
}
local VALID_MENUS = { radial = true, flyout = true, expand = true }
local VALID_MENU_TRIGGERS = { rightclick = true, hover = true }
local VALID_DIR_LR = { left = true, right = true }
local VALID_DIR_UD = { up = true, down = true }
local VALID_ORIENT = { horizontal = true, vertical = true }
local VALID_SCREEN = { off = true, toast = true, banner = true, errors = true }
local VALID_PARTY_DOTS = { off = true, all = true, missing = true }
local VALID_DISPEL_SCOPE = { self = true, group = true }
local VALID_POINTS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true,
    LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function ClampInt(val, minVal, maxVal, fallback)
    if type(val) ~= "number" then
        return fallback
    end
    local n = math.floor(val + 0.5)
    if n < minVal then
        return minVal
    elseif n > maxVal then
        return maxVal
    end
    return n
end

local function SanitizePos(pos)
    if type(pos) ~= "table" then
        return nil
    end
    if not VALID_POINTS[pos.point] then
        return nil
    end
    local rel = VALID_POINTS[pos.relativePoint] and pos.relativePoint or pos.point
    local x = ClampInt(pos.x, -4000, 4000, 0)
    local y = ClampInt(pos.y, -4000, 4000, 0)
    return {
        point = pos.point,
        relativePoint = rel,
        x = x,
        y = y,
    }
end

local function GetZlibMethod()
    if Enum and Enum.CompressionMethod and Enum.CompressionMethod.Zlib ~= nil then
        return Enum.CompressionMethod.Zlib
    end
    return 1
end

function ProfileUtil.IsAvailable()
    return (C_EncodingUtil
        and type(C_EncodingUtil.SerializeCBOR) == "function"
        and type(C_EncodingUtil.DeserializeCBOR) == "function"
        and type(C_EncodingUtil.CompressString) == "function"
        and type(C_EncodingUtil.DecompressString) == "function"
        and type(C_EncodingUtil.EncodeBase64) == "function"
        and type(C_EncodingUtil.DecodeBase64) == "function") and true or false
end

function ProfileUtil.BuildSnapshot(db, opts)
    opts = opts or {}
    if type(db) ~= "table" then
        return nil
    end

    local ui = type(db.ui) == "table" and db.ui or {}
    local uiSnap = {
        theme = VALID_THEMES[ui.theme] and ui.theme or "blizzard",
        modernScheme = VALID_MODERN_SCHEMES[ui.modernScheme] and ui.modernScheme or "wow",
        minimized = ui.minimized and true or false,
        menuStyle = VALID_MENUS[ui.menuStyle] and ui.menuStyle or "radial",
        menuDirFull = VALID_DIR_LR[ui.menuDirFull] and ui.menuDirFull or "left",
        menuDirMiniH = VALID_DIR_UD[ui.menuDirMiniH] and ui.menuDirMiniH or "up",
        menuDirMiniV = VALID_DIR_LR[ui.menuDirMiniV] and ui.menuDirMiniV or "left",
        menuTrigger = VALID_MENU_TRIGGERS[ui.menuTrigger] and ui.menuTrigger or "rightclick",
        hideAssignedInFlyout = ui.hideAssignedInFlyout and true or false,
        miniOrientation = VALID_ORIENT[ui.miniOrientation] and ui.miniOrientation or "horizontal",
        miniMaxPerLine = ClampInt(ui.miniMaxPerLine, 0, 12, 0),
        miniButtonSize = ClampInt(ui.miniButtonSize, 24, 64, 32),
        miniGap = ClampInt(ui.miniGap, 0, 16, 5),
        miniPad = ClampInt(ui.miniPad, 0, 16, 7),
        fullScalePct = ClampInt((type(ui.fullScale) == "number" and ui.fullScale * 100 or 100), 70, 150, 100),
        miniFrameless = ui.miniFrameless and true or false,
        idleOpacity = ClampInt(ui.idleOpacity, 30, 100, 100),
        autoHighlight = ui.autoHighlight ~= false,
        showDurationBar = ui.showDurationBar ~= false,
        showCooldownSweep = ui.showCooldownSweep ~= false,
        partyDotsMode = VALID_PARTY_DOTS[ui.partyDotsMode] and ui.partyDotsMode or "all",
        pulseOnWarn = ui.pulseOnWarn and true or false,
        showSolo = ui.showSolo ~= false,
        showGroup = ui.showGroup ~= false,
        hideInCombat = ui.hideInCombat and true or false,
        minimapHide = (type(ui.minimap) == "table" and ui.minimap.hide) and true or false,
    }
    if uiSnap.miniMaxPerLine < 2 then
        uiSnap.miniMaxPerLine = 0
    end

    if opts.includePositions then
        uiSnap.fullPos = SanitizePos(ui.fullPos)
        uiSnap.miniPos = SanitizePos(ui.miniPos)
    end

    local rdb = type(db.reagents) == "table" and db.reagents or {}
    local reagentsSnap = {
        autoBuy = rdb.autoBuy and true or false,
        showVendorButton = rdb.showVendorButton ~= false,
        warnVisual = rdb.warnVisual ~= false,
        warnOnThresholdCross = rdb.warnOnThresholdCross ~= false,
        warnOnCapitalEnter = rdb.warnOnCapitalEnter ~= false,
        warnOnLowCast = rdb.warnOnLowCast ~= false,
        notifyChat = rdb.notifyChat ~= false,
        notifyScreen = VALID_SCREEN[rdb.notifyScreen] and rdb.notifyScreen or "toast",
        items = {},
    }
    if type(rdb.items) == "table" then
        for itemID, entry in pairs(rdb.items) do
            if type(itemID) == "number" and type(entry) == "table" then
                reagentsSnap.items[itemID] = {
                    low = ClampInt(entry.low, 0, 999, 0),
                    target = ClampInt(entry.target, 0, 999, 0),
                }
            end
        end
    end
    if opts.includePositions then
        reagentsSnap.toastPos = SanitizePos(rdb.toastPos)
    end

    local threshold = ClampInt(db.buffRefreshThreshold, 0, 3600, 300)

    local hiddenSnap = {}
    if type(db.hiddenActions) == "table" then
        for modId, tbl in pairs(db.hiddenActions) do
            if type(modId) == "string" and type(tbl) == "table" then
                local copy = {}
                local hasAny = false
                for k, v in pairs(tbl) do
                    if type(k) == "string" and v == true then
                        copy[k] = true
                        hasAny = true
                    end
                end
                if hasAny then
                    hiddenSnap[modId] = copy
                end
            end
        end
    end

    local bindsSnap = {}
    if type(db.keybinds) == "table" then
        for modId, tbl in pairs(db.keybinds) do
            if type(modId) == "string" and type(tbl) == "table" then
                local copy = {}
                local hasAny = false
                for k, v in pairs(tbl) do
                    if type(k) == "string" and type(v) == "string" and v ~= "" then
                        copy[k] = v
                        hasAny = true
                    end
                end
                if hasAny then
                    bindsSnap[modId] = copy
                end
            end
        end
    end

    local adb = type(db.alerts) == "table" and db.alerts or {}
    local alertsSnap = {
        dispelEnabled = adb.dispelEnabled ~= false,
        dispelScope = VALID_DISPEL_SCOPE[adb.dispelScope] and adb.dispelScope or "group",
        dispelChannel = VALID_SCREEN[adb.dispelChannel] and adb.dispelChannel or "toast",
        dispelChat = adb.dispelChat and true or false,
        dispelSound = adb.dispelSound ~= false,
        readyCheckEnabled = adb.readyCheckEnabled ~= false,
        readyCheckChannel = VALID_SCREEN[adb.readyCheckChannel] and adb.readyCheckChannel or "toast",
        readyCheckChat = adb.readyCheckChat and true or false,
        dispelGridEnabled = adb.dispelGridEnabled ~= false,
        dispelGridSize = ClampInt(adb.dispelGridSize, 18, 36, 24),
        dispelGridIdleOpacity = ClampInt(adb.dispelGridIdleOpacity, 15, 100, 35),
    }
    if opts.includePositions then
        alertsSnap.dispelGridPos = SanitizePos(adb.dispelGridPos)
    end

    return {
        v = FORMAT_VERSION,
        ui = uiSnap,
        buffRefreshThreshold = threshold,
        reagents = reagentsSnap,
        alerts = alertsSnap,
        hiddenActions = hiddenSnap,
        keybinds = bindsSnap,
    }
end

function ProfileUtil.Export(db, opts)
    if not ProfileUtil.IsAvailable() then
        return nil, "UNAVAILABLE"
    end
    local snap = ProfileUtil.BuildSnapshot(db or ns.db, opts)
    if not snap then
        return nil, "NO_DB"
    end

    local okSer, cbor = pcall(C_EncodingUtil.SerializeCBOR, snap)
    if not okSer or type(cbor) ~= "string" then
        return nil, "ENCODE_FAILED"
    end

    local okComp, compressed = pcall(C_EncodingUtil.CompressString, cbor, GetZlibMethod())
    if not okComp or type(compressed) ~= "string" then
        return nil, "ENCODE_FAILED"
    end

    local okB64, b64 = pcall(C_EncodingUtil.EncodeBase64, compressed)
    if not okB64 or type(b64) ~= "string" then
        return nil, "ENCODE_FAILED"
    end

    return PREFIX .. b64, nil
end

function ProfileUtil.Decode(rawString)
    if not ProfileUtil.IsAvailable() then
        return nil, "UNAVAILABLE"
    end
    if type(rawString) ~= "string" then
        return nil, "INVALID_FORMAT"
    end
    local cleaned = string.gsub(rawString, "%s+", "")
    if string.sub(cleaned, 1, #PREFIX) ~= PREFIX then
        return nil, "INVALID_PREFIX"
    end
    local payload = string.sub(cleaned, #PREFIX + 1)
    if payload == "" then
        return nil, "INVALID_FORMAT"
    end

    local okB64, compressed = pcall(C_EncodingUtil.DecodeBase64, payload)
    if not okB64 or type(compressed) ~= "string" or compressed == "" then
        return nil, "DECODE_FAILED"
    end

    local okDecomp, cbor = pcall(C_EncodingUtil.DecompressString, compressed, GetZlibMethod())
    if not okDecomp or type(cbor) ~= "string" or cbor == "" then
        return nil, "DECOMPRESS_FAILED"
    end

    local okDeser, data = pcall(C_EncodingUtil.DeserializeCBOR, cbor)
    if not okDeser or type(data) ~= "table" then
        return nil, "DESERIALIZE_FAILED"
    end

    if data.v ~= FORMAT_VERSION or type(data.ui) ~= "table" then
        return nil, "UNSUPPORTED_VERSION"
    end

    return data, nil
end

function ProfileUtil.ApplySnapshot(db, data, opts)
    opts = opts or {}
    if type(db) ~= "table" or type(data) ~= "table" then
        return false, "INVALID_DATA"
    end
    if ns.IsInCombat and ns.IsInCombat() then
        return false, "COMBAT"
    end

    if type(db.ui) ~= "table" then
        db.ui = {}
    end
    local ui = db.ui
    local srcUI = type(data.ui) == "table" and data.ui or {}

    if VALID_THEMES[srcUI.theme] then
        ui.theme = srcUI.theme
    end
    if VALID_MODERN_SCHEMES[srcUI.modernScheme] then
        ui.modernScheme = srcUI.modernScheme
    end
    if type(srcUI.minimized) == "boolean" then
        ui.minimized = srcUI.minimized
    end
    if VALID_MENUS[srcUI.menuStyle] then
        ui.menuStyle = srcUI.menuStyle
    end
    if VALID_DIR_LR[srcUI.menuDirFull] then
        ui.menuDirFull = srcUI.menuDirFull
    end
    if VALID_DIR_UD[srcUI.menuDirMiniH] then
        ui.menuDirMiniH = srcUI.menuDirMiniH
    end
    if VALID_DIR_LR[srcUI.menuDirMiniV] then
        ui.menuDirMiniV = srcUI.menuDirMiniV
    end
    if VALID_MENU_TRIGGERS[srcUI.menuTrigger] then
        ui.menuTrigger = srcUI.menuTrigger
    end
    if type(srcUI.hideAssignedInFlyout) == "boolean" then
        ui.hideAssignedInFlyout = srcUI.hideAssignedInFlyout
    end
    if VALID_ORIENT[srcUI.miniOrientation] then
        ui.miniOrientation = srcUI.miniOrientation
    end
    if type(srcUI.miniMaxPerLine) == "number" then
        local wrap = ClampInt(srcUI.miniMaxPerLine, 0, 12, 0)
        ui.miniMaxPerLine = (wrap >= 2) and wrap or 0
    end
    if type(srcUI.miniButtonSize) == "number" then
        ui.miniButtonSize = ClampInt(srcUI.miniButtonSize, 24, 64, 32)
    end
    if type(srcUI.miniGap) == "number" then
        ui.miniGap = ClampInt(srcUI.miniGap, 0, 16, 5)
    end
    if type(srcUI.miniPad) == "number" then
        ui.miniPad = ClampInt(srcUI.miniPad, 0, 16, 7)
    end
    if type(srcUI.fullScalePct) == "number" then
        ui.fullScale = ClampInt(srcUI.fullScalePct, 70, 150, 100) / 100
    end
    if type(srcUI.miniFrameless) == "boolean" then
        ui.miniFrameless = srcUI.miniFrameless
    end
    if type(srcUI.idleOpacity) == "number" then
        ui.idleOpacity = ClampInt(srcUI.idleOpacity, 30, 100, 100)
    end
    if type(srcUI.autoHighlight) == "boolean" then
        ui.autoHighlight = srcUI.autoHighlight
    end
    if type(srcUI.showDurationBar) == "boolean" then
        ui.showDurationBar = srcUI.showDurationBar
    end
    if type(srcUI.showCooldownSweep) == "boolean" then
        ui.showCooldownSweep = srcUI.showCooldownSweep
    end
    if VALID_PARTY_DOTS[srcUI.partyDotsMode] then
        ui.partyDotsMode = srcUI.partyDotsMode
    end
    if type(srcUI.pulseOnWarn) == "boolean" then
        ui.pulseOnWarn = srcUI.pulseOnWarn
    end
    if type(srcUI.showSolo) == "boolean" then
        ui.showSolo = srcUI.showSolo
    end
    if type(srcUI.showGroup) == "boolean" then
        ui.showGroup = srcUI.showGroup
    end
    if type(srcUI.hideInCombat) == "boolean" then
        ui.hideInCombat = srcUI.hideInCombat
    end
    if type(srcUI.minimapHide) == "boolean" then
        if type(ui.minimap) ~= "table" then
            ui.minimap = {}
        end
        ui.minimap.hide = srcUI.minimapHide
    end

    if opts.applyPositions ~= false then
        local fp = SanitizePos(srcUI.fullPos)
        if fp then
            ui.fullPos = fp
        end
        local mp = SanitizePos(srcUI.miniPos)
        if mp then
            ui.miniPos = mp
        end
    end

    if type(data.buffRefreshThreshold) == "number" then
        db.buffRefreshThreshold = ClampInt(data.buffRefreshThreshold, 0, 3600, 300)
    end

    if type(data.reagents) == "table" then
        if type(db.reagents) ~= "table" then
            db.reagents = {}
        end
        local rdb = db.reagents
        local srcR = data.reagents
        local boolKeys = {
            "autoBuy",
            "showVendorButton",
            "warnVisual",
            "warnOnThresholdCross",
            "warnOnCapitalEnter",
            "warnOnLowCast",
            "notifyChat",
        }
        for i = 1, #boolKeys do
            local k = boolKeys[i]
            if type(srcR[k]) == "boolean" then
                rdb[k] = srcR[k]
            end
        end
        if VALID_SCREEN[srcR.notifyScreen] then
            rdb.notifyScreen = srcR.notifyScreen
        end
        if type(srcR.items) == "table" then
            if type(rdb.items) ~= "table" then
                rdb.items = {}
            end
            for itemID, entry in pairs(srcR.items) do
                if type(itemID) == "number" and type(entry) == "table" then
                    rdb.items[itemID] = {
                        low = ClampInt(entry.low, 0, 999, 0),
                        target = ClampInt(entry.target, 0, 999, 0),
                    }
                end
            end
        end
        if opts.applyPositions ~= false then
            local tp = SanitizePos(srcR.toastPos)
            if tp then
                rdb.toastPos = tp
            end
        end
    end

    if type(data.alerts) == "table" then
        if type(db.alerts) ~= "table" then
            db.alerts = {}
        end
        local adb = db.alerts
        local srcA = data.alerts
        if type(srcA.dispelEnabled) == "boolean" then
            adb.dispelEnabled = srcA.dispelEnabled
        end
        if VALID_DISPEL_SCOPE[srcA.dispelScope] then
            adb.dispelScope = srcA.dispelScope
        end
        if VALID_SCREEN[srcA.dispelChannel] then
            adb.dispelChannel = srcA.dispelChannel
        end
        if type(srcA.dispelChat) == "boolean" then
            adb.dispelChat = srcA.dispelChat
        end
        if type(srcA.dispelSound) == "boolean" then
            adb.dispelSound = srcA.dispelSound
        end
        if type(srcA.readyCheckEnabled) == "boolean" then
            adb.readyCheckEnabled = srcA.readyCheckEnabled
        end
        if VALID_SCREEN[srcA.readyCheckChannel] then
            adb.readyCheckChannel = srcA.readyCheckChannel
        end
        if type(srcA.readyCheckChat) == "boolean" then
            adb.readyCheckChat = srcA.readyCheckChat
        end
        if type(srcA.dispelGridEnabled) == "boolean" then
            adb.dispelGridEnabled = srcA.dispelGridEnabled
        end
        if type(srcA.dispelGridSize) == "number" then
            adb.dispelGridSize = ClampInt(srcA.dispelGridSize, 18, 36, 24)
        end
        if type(srcA.dispelGridIdleOpacity) == "number" then
            adb.dispelGridIdleOpacity = ClampInt(srcA.dispelGridIdleOpacity, 15, 100, 35)
        end
        if opts.applyPositions ~= false then
            local gp = SanitizePos(srcA.dispelGridPos)
            if gp then
                adb.dispelGridPos = gp
            end
        end
    end

    if type(data.hiddenActions) == "table" then
        if type(db.hiddenActions) ~= "table" then
            db.hiddenActions = {}
        end
        for modId, tbl in pairs(data.hiddenActions) do
            if type(modId) == "string" and type(tbl) == "table" then
                local clean = {}
                for k, v in pairs(tbl) do
                    if type(k) == "string" and v == true then
                        clean[k] = true
                    end
                end
                db.hiddenActions[modId] = clean
            end
        end
    end

    if type(data.keybinds) == "table" then
        if type(db.keybinds) ~= "table" then
            db.keybinds = {}
        end
        for modId, tbl in pairs(data.keybinds) do
            if type(modId) == "string" and type(tbl) == "table" then
                local clean = {}
                for k, v in pairs(tbl) do
                    if type(k) == "string" and type(v) == "string" and v ~= "" and #v <= 32 then
                        clean[k] = v
                    end
                end
                db.keybinds[modId] = clean
            end
        end
    end

    return true, nil
end

function ProfileUtil.Import(rawString, opts)
    if ns.IsInCombat and ns.IsInCombat() then
        return false, "COMBAT"
    end
    local data, decodeErr = ProfileUtil.Decode(rawString)
    if not data then
        return false, decodeErr
    end
    local ok, applyErr = ProfileUtil.ApplySnapshot(ns.db, data, opts)
    if not ok then
        return false, applyErr
    end

    if ns.Theme and ns.Theme.ApplyAll then
        ns.Theme.ApplyAll()
    end
    if ns.MinimapButton and ns.MinimapButton.SetShown and ns.db and ns.db.ui and ns.db.ui.minimap then
        ns.MinimapButton.SetShown(not ns.db.ui.minimap.hide, false)
    end
    if ns.UI and ns.UI.ApplyImportedLayout then
        ns.UI.ApplyImportedLayout()
    elseif ns.UI and ns.UI.SetShown and ns.db and ns.db.ui then
        ns.UI.SetShown(ns.db.ui.shown)
    end
    if ns.KeybindMode and ns.KeybindMode.ApplyAll then
        ns.KeybindMode.ApplyAll()
    end
    if ns.ReagentManager and ns.ReagentManager.RestoreToastPosition then
        ns.ReagentManager.RestoreToastPosition()
    end
    if ns.DispelGrid and ns.DispelGrid.RebuildRoster then
        ns.DispelGrid.RebuildRoster()
    end
    if ns.DispelAlert and ns.DispelAlert.RebuildCombatBanner then
        ns.DispelAlert.RebuildCombatBanner()
    end
    if ns.RequestRefresh then
        ns.RequestRefresh("PROFILE_IMPORT")
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end

    return true, nil
end
