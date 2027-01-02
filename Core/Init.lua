local addonName, ns = ...
local L = ns.L

local DB_SCHEMA_VERSION = 19

ns.modules = {}
ns.activeModule = nil
ns.pendingCombatRefresh = false

local auraRefreshScheduled = false

function ns.Print(text)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(string.format("|cff33ccff[%s]|r %s", addonName, tostring(text)))
    end
end

function ns.GetVersion()
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        return C_AddOns.GetAddOnMetadata(addonName, "Version") or "0.0.0"
    end
    return "0.0.0"
end

function ns.CopyTable(src)
    if type(src) ~= "table" then
        return src
    end
    local copy = {}
    for k, v in pairs(src) do
        copy[k] = ns.CopyTable(v)
    end
    return copy
end

function ns.FormatDuration(seconds)
    if type(seconds) ~= "number" then
        return ""
    end
    if seconds == math.huge then
        return "--"
    end
    if seconds <= 0 then
        return "0s"
    end
    if seconds >= 3600 then
        return string.format("%dh", math.floor(seconds / 3600))
    end
    if seconds >= 60 then
        return string.format("%dm", math.floor(seconds / 60))
    end
    return string.format("%ds", math.floor(seconds))
end

function ns.RegisterModule(classFile, moduleDef)
    if type(classFile) ~= "string" or type(moduleDef) ~= "table" then
        return
    end
    ns.modules[classFile] = moduleDef
end

function ns.IsInCombat()
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

function ns.IsSecret(value)
    if type(issecretvalue) ~= "function" then
        return false
    end
    local ok, secret = pcall(issecretvalue, value)
    return (not ok) or (secret and true or false)
end

local function InitSavedVariables()
    if type(_G.MajordomoDB) ~= "table" then
        _G.MajordomoDB = {}
    end

    local db = _G.MajordomoDB
    if type(db.schemaVersion) ~= "number" then
        db.schemaVersion = 1
    end
    if type(db.enabledModules) ~= "table" then
        db.enabledModules = {}
    end
    if type(db.moduleConfig) ~= "table" then
        db.moduleConfig = {}
    end
    if type(db.hiddenActions) ~= "table" then
        db.hiddenActions = {}
    end
    if type(db.keybinds) ~= "table" then
        db.keybinds = {}
    end

    -- Schema v1 -> v2 -> v3 -> v4 -> v5 -> v6 -> v7 -> v8 migration (non-destructive)
    if type(db.ui) ~= "table" then
        db.ui = {}
    end
    if db.ui.shown == nil then
        db.ui.shown = true
    end
    if db.ui.minimized == nil then
        db.ui.minimized = false
    end
    if db.ui.locked == nil then
        db.ui.locked = false
    end
    if type(db.ui.point) ~= "string" then
        db.ui.point = "CENTER"
    end
    if type(db.ui.relativePoint) ~= "string" then
        db.ui.relativePoint = "CENTER"
    end
    if type(db.ui.x) ~= "number" then
        db.ui.x = 0
    end
    if type(db.ui.y) ~= "number" then
        db.ui.y = 0
    end
    local function NormalizePos(pos, fallback)
        if type(pos) ~= "table" then
            pos = {}
        end
        if type(pos.point) ~= "string" then
            pos.point = fallback.point
        end
        if type(pos.relativePoint) ~= "string" then
            pos.relativePoint = fallback.relativePoint
        end
        if type(pos.x) ~= "number" then
            pos.x = fallback.x
        end
        if type(pos.y) ~= "number" then
            pos.y = fallback.y
        end
        return pos
    end
    local legacyPos = {
        point = db.ui.point,
        relativePoint = db.ui.relativePoint,
        x = db.ui.x,
        y = db.ui.y,
    }
    db.ui.fullPos = NormalizePos(db.ui.fullPos, legacyPos)
    db.ui.miniPos = NormalizePos(db.ui.miniPos, legacyPos)
    local isLegacySchema = (db.schemaVersion < 18)
    if db.ui.theme ~= "blizzard" and db.ui.theme ~= "modern" and db.ui.theme ~= "ellesmere" then
        db.ui.theme = "blizzard"
    end
    local validModernSchemes = {
        wow = true, red = true, yellow = true, blue = true,
        green = true, purple = true, dark = true, bright = true, class = true,
    }
    if not validModernSchemes[db.ui.modernScheme] then
        if isLegacySchema and db.ui.theme == "modern" then
            db.ui.modernScheme = "blue"
        else
            db.ui.modernScheme = "wow"
        end
    end
    if db.ui.menuStyle ~= "radial" and db.ui.menuStyle ~= "flyout" and db.ui.menuStyle ~= "expand" then
        db.ui.menuStyle = "radial"
    end
    if db.ui.menuDirFull ~= "left" and db.ui.menuDirFull ~= "right" then
        db.ui.menuDirFull = "left"
    end
    if db.ui.menuDirMiniH ~= "up" and db.ui.menuDirMiniH ~= "down" then
        db.ui.menuDirMiniH = "up"
    end
    if db.ui.menuDirMiniV ~= "left" and db.ui.menuDirMiniV ~= "right" then
        db.ui.menuDirMiniV = "left"
    end
    if db.ui.menuTrigger ~= "rightclick" and db.ui.menuTrigger ~= "hover" then
        db.ui.menuTrigger = "rightclick"
    end
    if db.ui.hideAssignedInFlyout == nil then
        db.ui.hideAssignedInFlyout = false
    end
    if db.ui.miniOrientation ~= "horizontal" and db.ui.miniOrientation ~= "vertical" then
        db.ui.miniOrientation = "horizontal"
    end
    if type(db.ui.miniMaxPerLine) ~= "number" then
        db.ui.miniMaxPerLine = 0
    else
        local wrapVal = math.floor(db.ui.miniMaxPerLine)
        if wrapVal < 2 or wrapVal > 12 then
            db.ui.miniMaxPerLine = 0
        else
            db.ui.miniMaxPerLine = wrapVal
        end
    end
    if type(db.ui.miniButtonSize) ~= "number" then
        db.ui.miniButtonSize = 32
    else
        local sz = math.floor(db.ui.miniButtonSize + 0.5)
        db.ui.miniButtonSize = math.max(24, math.min(64, sz))
    end
    if type(db.ui.miniGap) ~= "number" then
        db.ui.miniGap = 5
    else
        local g = math.floor(db.ui.miniGap + 0.5)
        db.ui.miniGap = math.max(0, math.min(16, g))
    end
    if type(db.ui.miniPad) ~= "number" then
        db.ui.miniPad = 7
    else
        local pad = math.floor(db.ui.miniPad + 0.5)
        db.ui.miniPad = math.max(0, math.min(16, pad))
    end
    if type(db.ui.fullScale) ~= "number" then
        db.ui.fullScale = 1.0
    else
        local pct = math.floor((db.ui.fullScale * 100) + 0.5)
        db.ui.fullScale = math.max(70, math.min(150, pct)) / 100
    end
    if db.ui.miniFrameless == nil then
        db.ui.miniFrameless = false
    end
    if type(db.ui.idleOpacity) ~= "number" then
        db.ui.idleOpacity = 100
    else
        local op = math.floor(db.ui.idleOpacity + 0.5)
        db.ui.idleOpacity = math.max(30, math.min(100, op))
    end
    if db.ui.autoHighlight == nil then
        db.ui.autoHighlight = true
    end
    if db.ui.showDurationBar == nil then
        db.ui.showDurationBar = true
    end
    if db.ui.showCooldownSweep == nil then
        db.ui.showCooldownSweep = true
    end
    if db.ui.partyDotsMode ~= "off" and db.ui.partyDotsMode ~= "all" and db.ui.partyDotsMode ~= "missing" then
        db.ui.partyDotsMode = "all"
    end
    if db.ui.pulseOnWarn == nil then
        db.ui.pulseOnWarn = false
    end
    if db.ui.showSolo == nil then
        db.ui.showSolo = true
    end
    if db.ui.showGroup == nil then
        db.ui.showGroup = true
    end
    if db.ui.hideInCombat == nil then
        db.ui.hideInCombat = false
    end
    if db.ui.snapToGrid == nil then
        db.ui.snapToGrid = true
    end
    if db.ui.showGrid == nil then
        db.ui.showGrid = false
    end
    if type(db.ui.minimap) ~= "table" then
        db.ui.minimap = {}
    end
    if db.ui.minimap.hide == nil then
        db.ui.minimap.hide = false
    end
    if type(db.ui.minimap.minimapPos) ~= "number" then
        db.ui.minimap.minimapPos = 220
    end
    if type(db.buffRefreshThreshold) ~= "number" or db.buffRefreshThreshold < 0 then
        db.buffRefreshThreshold = 300
    end
    if type(db.reagents) ~= "table" then
        db.reagents = {}
    end
    local rdb = db.reagents
    if rdb.autoBuy == nil then
        rdb.autoBuy = false
    end
    if rdb.showVendorButton == nil then
        rdb.showVendorButton = true
    end
    if rdb.warnVisual == nil then
        rdb.warnVisual = true
    end
    if rdb.warnOnThresholdCross == nil then
        rdb.warnOnThresholdCross = true
    end
    if rdb.warnOnCapitalEnter == nil then
        rdb.warnOnCapitalEnter = true
    end
    if rdb.warnOnLowCast == nil then
        rdb.warnOnLowCast = true
    end
    if rdb.notifyChat == nil then
        rdb.notifyChat = true
    end
    if rdb.notifyScreen ~= "off" and rdb.notifyScreen ~= "toast" and rdb.notifyScreen ~= "banner" and rdb.notifyScreen ~= "errors" then
        rdb.notifyScreen = "toast"
    end
    rdb.toastPos = NormalizePos(rdb.toastPos, {
        point = "TOP",
        relativePoint = "TOP",
        x = 0,
        y = -180,
    })
    if type(rdb.items) ~= "table" then
        rdb.items = {}
    end
    if type(rdb.customItems) ~= "table" then
        rdb.customItems = {}
    end
    if rdb.ammoEnabled == nil then
        rdb.ammoEnabled = true
    end
    if rdb.ammoTrackBoth == nil then
        rdb.ammoTrackBoth = false
    end
    if rdb.showFoodButton == nil then
        rdb.showFoodButton = true
    end
    if rdb.showCampButton == nil then
        rdb.showCampButton = true
    end
    if rdb.showWeaponEnhButton == nil then
        rdb.showWeaponEnhButton = true
    end
    if rdb.trackWeaponEnh == nil then
        rdb.trackWeaponEnh = true
    end
    if rdb.autoRepair == nil then
        rdb.autoRepair = false
    end
    if rdb.warnDurability == nil then
        rdb.warnDurability = true
    end
    if type(rdb.durabilityThreshold) ~= "number" then
        rdb.durabilityThreshold = 30
    else
        rdb.durabilityThreshold = math.max(5, math.min(90, math.floor(rdb.durabilityThreshold + 0.5)))
    end
    if type(db.bankCache) ~= "table" then
        db.bankCache = {}
    end
    if type(db.mailCache) ~= "table" then
        db.mailCache = {}
    end
    if type(db.shopping) ~= "table" then
        db.shopping = {}
    end
    local sdb = db.shopping
    if sdb.activeTab ~= "supplies" and sdb.activeTab ~= "onetime" and sdb.activeTab ~= "crafting" then
        sdb.activeTab = "supplies"
    end
    if type(sdb.winW) ~= "number" then
        sdb.winW = 424
    else
        sdb.winW = math.max(360, math.min(660, math.floor(sdb.winW + 0.5)))
    end
    if type(sdb.winH) ~= "number" then
        sdb.winH = 480
    else
        sdb.winH = math.max(360, math.min(760, math.floor(sdb.winH + 0.5)))
    end
    sdb.winPos = NormalizePos(sdb.winPos, {
        point = "CENTER",
        relativePoint = "CENTER",
        x = 0,
        y = 40,
    })
    if type(sdb.collapsed) ~= "table" then
        sdb.collapsed = {}
    end
    if sdb.craftIncludeBank == nil then
        sdb.craftIncludeBank = true
    end
    if sdb.craftIncludeAlts == nil then
        sdb.craftIncludeAlts = false
    end
    if sdb.autoOpenAtAH == nil then
        sdb.autoOpenAtAH = false
    end
    if sdb.autoOpenAtProf == nil then
        sdb.autoOpenAtProf = false
    end
    if sdb.autoOpenAtMerchant == nil then
        sdb.autoOpenAtMerchant = true
    end
    if type(sdb.oneTime) ~= "table" then
        sdb.oneTime = {}
    end
    if type(sdb.craftByChar) ~= "table" then
        sdb.craftByChar = {}
    end
    if type(db.wardrobe) ~= "table" then
        db.wardrobe = {}
    end
    local wdb = db.wardrobe
    if wdb.enabled == nil then wdb.enabled = true end
    if wdb.showTooltipTags == nil then wdb.showTooltipTags = true end
    if wdb.autoEnabled == nil then wdb.autoEnabled = true end
    if wdb.frozen == nil then wdb.frozen = false end
    if wdb.disableAutoInInstance == nil then wdb.disableAutoInInstance = true end
    if wdb.autoSpecSwitch == nil then wdb.autoSpecSwitch = false end
    if wdb.warnReadyCheck == nil then wdb.warnReadyCheck = true end
    if wdb.protectOnUseTrinkets == nil then wdb.protectOnUseTrinkets = true end
    if type(wdb.perChar) ~= "table" then wdb.perChar = {} end
    if type(wdb.customWeights) ~= "table" then wdb.customWeights = {} end
    if type(db.alerts) ~= "table" then
        db.alerts = {}
    end
    local adb = db.alerts
    if adb.dispelEnabled == nil then
        adb.dispelEnabled = true
    end
    if adb.dispelScope ~= "self" and adb.dispelScope ~= "group" then
        adb.dispelScope = "group"
    end
    if adb.dispelChannel ~= "off" and adb.dispelChannel ~= "toast" and adb.dispelChannel ~= "banner" and adb.dispelChannel ~= "errors" then
        adb.dispelChannel = "toast"
    end
    if adb.dispelChat == nil then
        adb.dispelChat = false
    end
    if adb.dispelSound == nil then
        adb.dispelSound = true
    end
    if adb.readyCheckEnabled == nil then
        adb.readyCheckEnabled = true
    end
    if adb.readyCheckChannel ~= "off" and adb.readyCheckChannel ~= "toast" and adb.readyCheckChannel ~= "banner" and adb.readyCheckChannel ~= "errors" then
        adb.readyCheckChannel = "toast"
    end
    if adb.readyCheckChat == nil then
        adb.readyCheckChat = false
    end
    if adb.dispelGridEnabled == nil then
        adb.dispelGridEnabled = true
    end
    if type(adb.dispelGridSize) ~= "number" then
        adb.dispelGridSize = 24
    else
        adb.dispelGridSize = math.max(18, math.min(36, math.floor(adb.dispelGridSize + 0.5)))
    end
    if type(adb.dispelGridIdleOpacity) ~= "number" then
        adb.dispelGridIdleOpacity = 35
    else
        adb.dispelGridIdleOpacity = math.max(15, math.min(100, math.floor(adb.dispelGridIdleOpacity + 0.5)))
    end
    adb.dispelGridPos = NormalizePos(adb.dispelGridPos, {
        point = "CENTER",
        relativePoint = "CENTER",
        x = -220,
        y = -80,
    })
    if db.onboardingCompleted == nil then
        db.onboardingCompleted = false
    end
    if type(db.lastSeenTourVersion) ~= "number" then
        db.lastSeenTourVersion = 0
    end

    if db.schemaVersion < DB_SCHEMA_VERSION then
        db.schemaVersion = DB_SCHEMA_VERSION
    end

    ns.db = db
end

local function ActivatePlayerModule()
    local _, playerClass = UnitClass("player")
    local mod = playerClass and ns.modules[playerClass]
    if not mod then
        return
    end

    if ns.db.enabledModules[playerClass] == nil then
        ns.db.enabledModules[playerClass] = true
    end
    if not ns.db.enabledModules[playerClass] then
        return
    end

    ns.activeModule = mod
    if type(mod.OnInitialize) == "function" then
        mod.OnInitialize(ns)
    end
end

function ns.RequestRefresh(reason)
    if not ns.activeModule then
        return
    end

    if ns.IsInCombat() then
        ns.pendingCombatRefresh = true
        if ns.UI and ns.UI.UpdateCombatIndicator then
            ns.UI.UpdateCombatIndicator(true)
        end
        return
    end

    ns.pendingCombatRefresh = false

    if type(ns.activeModule.RefreshState) == "function" then
        ns.activeModule.RefreshState(ns, reason)
    end
    if ns.ReagentManager and ns.ReagentManager.Refresh then
        ns.ReagentManager.Refresh(reason)
    end
    if ns.UI and ns.UI.Refresh then
        ns.UI.Refresh(reason)
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

local function ScheduleAuraRefresh()
    if auraRefreshScheduled or ns.IsInCombat() then
        if ns.IsInCombat() then
            ns.pendingCombatRefresh = true
        end
        return
    end
    auraRefreshScheduled = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.25, function()
            auraRefreshScheduled = false
            ns.RequestRefresh("UNIT_AURA")
        end)
    else
        auraRefreshScheduled = false
        ns.RequestRefresh("UNIT_AURA")
    end
end

local function PrintHelp()
    ns.Print(string.format(L.HELP_HEADER, addonName))
    ns.Print(L.HELP_TOGGLE)
    ns.Print(L.HELP_SHOW_HIDE)
    ns.Print(L.HELP_CONFIG)
    ns.Print(L.HELP_SETUP)
    ns.Print(L.HELP_THEME)
    ns.Print(L.HELP_MENU)
    ns.Print(L.HELP_BAR)
    ns.Print(L.HELP_SCALE)
    ns.Print(L.HELP_MINIMAP)
    ns.Print(L.HELP_LOCK)
    ns.Print(L.HELP_UNLOCK)
    ns.Print(L.HELP_BIND)
    ns.Print(L.HELP_RESET)
    if ns.activeModule and type(ns.activeModule.GetTradeConfig) == "function" then
        ns.Print(L.HELP_AUTOTRADE)
    end
    ns.Print(L.HELP_REAGENTS)
    if ns.activeModule and type(ns.activeModule.GetHelpLines) == "function" then
        local lines = ns.activeModule.GetHelpLines(ns)
        if type(lines) == "table" then
            for i = 1, #lines do
                ns.Print(lines[i])
            end
        end
    end
    ns.Print(L.HELP_STATUS)
    ns.Print(L.HELP_VERSION)
end

local function HandleSlashCommand(input)
    local trimmed = strtrim and strtrim(input or "") or (input or "")
    local cmd, arg = string.match(trimmed, "^(%S+)%s*(.*)$")
    cmd = cmd and string.lower(cmd) or ""
    arg = arg and string.lower(strtrim and strtrim(arg) or arg) or ""

    if cmd == "" then
        if ns.UI and ns.UI.ToggleShown then
            ns.UI.ToggleShown()
        else
            PrintHelp()
        end
        return
    end

    if cmd == "help" then
        PrintHelp()
        return
    end

    if cmd == "config" or cmd == "settings" or cmd == "options" then
        if ns.Settings and ns.Settings.Toggle then
            ns.Settings.Toggle()
        end
        return
    end

    if cmd == "setup" or cmd == "tour" or cmd == "wizard" then
        if ns.Onboarding and ns.Onboarding.Open then
            ns.Onboarding.Open(1)
        end
        return
    end

    if cmd == "theme" or cmd == "look" then
        local t1, t2 = string.match(arg, "^(%S+)%s*(%S*)$")
        t1 = t1 or ""
        t2 = t2 or ""
        if ns.Theme and t1 == "modern" and t2 ~= "" and ns.Theme.IsValidModernScheme and ns.Theme.IsValidModernScheme(t2) then
            ns.Theme.SetModernScheme(t2, true, true)
        elseif ns.Theme and ns.Theme.SetTheme and (t1 == "blizzard" or t1 == "modern" or t1 == "ellesmere") and t2 == "" then
            ns.Theme.SetTheme(t1, true)
        elseif ns.Theme and ns.Theme.IsValidModernScheme and ns.Theme.IsValidModernScheme(t1) and t2 == "" then
            ns.Theme.SetModernScheme(t1, true, true)
        else
            ns.Print(L.HELP_THEME)
        end
        return
    end

    if cmd == "menu" then
        if ns.FlyoutMenu and ns.FlyoutMenu.SetStyle and (arg == "radial" or arg == "flyout" or arg == "expand") then
            ns.FlyoutMenu.SetStyle(arg, true)
            return
        end
        local sub, dir = string.match(arg, "^(%S+)%s+(%S+)$")
        if sub == "full" and (dir == "left" or dir == "right") and ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            ns.FlyoutMenu.SetDirection("full", dir, true)
            return
        end
        if sub == "mini" and ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            if dir == "up" or dir == "down" then
                ns.FlyoutMenu.SetDirection("miniH", dir, true)
                return
            elseif dir == "left" or dir == "right" then
                ns.FlyoutMenu.SetDirection("miniV", dir, true)
                return
            end
        end
        ns.Print(L.HELP_MENU)
        return
    end

    if cmd == "bar" or cmd == "layout" then
        local tokens = {}
        for tok in string.gmatch(arg, "%S+") do
            tokens[#tokens + 1] = tok
        end

        if #tokens == 1 and tokens[1] == "reset" then
            if ns.UI and ns.UI.ResetLayout then
                ns.UI.ResetLayout(true)
            end
            return
        end

        local orientVal = nil
        local wrapVal = nil
        local sizeVal = nil
        local gapVal = nil
        local padVal = nil
        local valid = false
        local invalid = false

        local i = 1
        while i <= #tokens do
            local tok = tokens[i]
            if tok == "horizontal" or tok == "hor" or tok == "h" then
                orientVal = "horizontal"
                valid = true
            elseif tok == "vertical" or tok == "vert" or tok == "v" then
                orientVal = "vertical"
                valid = true
            elseif tok == "auto" or tok == "0" then
                wrapVal = 0
                valid = true
            elseif tok == "size" then
                local n = tonumber(tokens[i + 1])
                if n and n == math.floor(n) and n >= 24 and n <= 64 then
                    sizeVal = n
                    valid = true
                    i = i + 1
                else
                    invalid = true
                end
            elseif tok == "gap" or tok == "spacing" then
                local n = tonumber(tokens[i + 1])
                if n and n == math.floor(n) and n >= 0 and n <= 16 then
                    gapVal = n
                    valid = true
                    i = i + 1
                else
                    invalid = true
                end
            elseif tok == "pad" or tok == "padding" then
                local n = tonumber(tokens[i + 1])
                if n and n == math.floor(n) and n >= 0 and n <= 16 then
                    padVal = n
                    valid = true
                    i = i + 1
                else
                    invalid = true
                end
            else
                local n = tonumber(tok)
                if n and n == math.floor(n) and n >= 2 and n <= 12 then
                    wrapVal = n
                    valid = true
                else
                    invalid = true
                end
            end
            i = i + 1
        end

        if (not valid) or invalid then
            ns.Print(L.HELP_BAR)
            return
        end

        if orientVal and ns.UI and ns.UI.SetMiniOrientation then
            ns.UI.SetMiniOrientation(orientVal, true)
        end
        if wrapVal ~= nil and ns.UI and ns.UI.SetMiniMaxPerLine then
            ns.UI.SetMiniMaxPerLine(wrapVal, true)
        end
        if sizeVal ~= nil and ns.UI and ns.UI.SetMiniButtonSize then
            ns.UI.SetMiniButtonSize(sizeVal, true)
        end
        if gapVal ~= nil and ns.UI and ns.UI.SetMiniGap then
            ns.UI.SetMiniGap(gapVal, true)
        end
        if padVal ~= nil and ns.UI and ns.UI.SetMiniPad then
            ns.UI.SetMiniPad(padVal, true)
        end
        return
    end

    if cmd == "scale" then
        if arg == "reset" or arg == "default" then
            if ns.UI and ns.UI.SetFullScalePercent then
                ns.UI.SetFullScalePercent(100, true)
            end
            return
        end
        local cleaned = string.gsub(arg, "%%$", "")
        local n = tonumber(cleaned)
        if n and n >= 70 and n <= 150 and n == math.floor(n) then
            if ns.UI and ns.UI.SetFullScalePercent then
                ns.UI.SetFullScalePercent(n, true)
            end
        else
            ns.Print(L.HELP_SCALE)
        end
        return
    end

    if cmd == "show" then
        if ns.UI and ns.UI.SetShown then
            ns.UI.SetShown(true)
        end
        return
    end

    if cmd == "hide" then
        if ns.UI and ns.UI.SetShown then
            ns.UI.SetShown(false)
        end
        return
    end

    if cmd == "mini" or cmd == "minimize" then
        if ns.UI and ns.UI.ToggleMinimized then
            ns.UI.ToggleMinimized()
        end
        return
    end

    if cmd == "minimap" then
        if ns.MinimapButton and ns.MinimapButton.Toggle then
            ns.MinimapButton.Toggle(true)
        end
        return
    end

    if cmd == "lock" then
        if ns.UI and ns.UI.ToggleLocked then
            ns.UI.ToggleLocked()
        end
        return
    end

    if cmd == "unlock" or cmd == "move" then
        if ns.LayoutMode and ns.LayoutMode.Toggle then
            ns.LayoutMode.Toggle()
        end
        return
    end

    if cmd == "bind" or cmd == "kb" or cmd == "keybind" then
        if ns.KeybindMode and ns.KeybindMode.Toggle then
            ns.KeybindMode.Toggle()
        end
        return
    end

    if cmd == "reset" then
        if ns.UI and ns.UI.ResetPosition then
            ns.UI.ResetPosition()
        end
        return
    end

    if cmd == "autotrade" then
        if ns.activeModule and type(ns.activeModule.GetTradeConfig) == "function"
            and ns.TradeManager and ns.TradeManager.ToggleAutoTrade
        then
            ns.TradeManager.ToggleAutoTrade()
        else
            ns.Print(L.UNKNOWN_COMMAND)
        end
        return
    end

    if cmd == "reagents" or cmd == "restock" or cmd == "supplies" then
        if ns.ReagentManager and ns.ReagentManager.HandleSlashCommand then
            ns.ReagentManager.HandleSlashCommand(arg)
        else
            ns.Print(L.UNKNOWN_COMMAND)
        end
        return
    end

    if cmd == "list" or cmd == "shop" or cmd == "shopping" then
        if ns.ShoppingList and ns.ShoppingList.HandleSlashCommand then
            ns.ShoppingList.HandleSlashCommand(arg)
        else
            ns.Print(L.UNKNOWN_COMMAND)
        end
        return
    end

    if cmd == "food" then
        if ns.BuffFood and ns.BuffFood.SetEnabled and ns.BuffFood.IsEnabled then
            local nextState = not ns.BuffFood.IsEnabled()
            ns.BuffFood.SetEnabled(nextState)
            ns.Print(nextState and L.BUFF_FOOD_BTN_ON or L.BUFF_FOOD_BTN_OFF)
        end
        return
    end

    if cmd == "oil" or cmd == "stone" or cmd == "weapon" then
        if ns.WeaponEnhancement and ns.WeaponEnhancement.HandleSlashCommand then
            ns.WeaponEnhancement.HandleSlashCommand(arg)
        end
        return
    end

    if cmd == "camp" or cmd == "consumables" then
        if ns.CampConsumables and ns.CampConsumables.HandleSlashCommand then
            ns.CampConsumables.HandleSlashCommand(arg)
        end
        return
    end

    if cmd == "wardrobe" or cmd == "gear" or cmd == "outfit" then
        if ns.WardrobeUI and ns.WardrobeUI.HandleSlashCommand then
            ns.WardrobeUI.HandleSlashCommand(arg)
        end
        return
    end

    if cmd == "repair" then
        local rdb = ns.db and ns.db.reagents
        if arg == "auto" and rdb then
            rdb.autoRepair = not rdb.autoRepair
            ns.Print(rdb.autoRepair and L.REPAIR_AUTO_ON or L.REPAIR_AUTO_OFF)
            if ns.Settings and ns.Settings.Refresh then
                ns.Settings.Refresh()
            end
        elseif ns.ReagentManager and ns.ReagentManager.GetDurabilityStatus then
            local dur = ns.ReagentManager.GetDurabilityStatus()
            ns.Print(string.format(L.REPAIR_STATUS_LINE, dur.minPct, dur.avgPct, (rdb and rdb.autoRepair) and L.ON or L.OFF))
        end
        return
    end

    if cmd == "readycheck" or cmd == "rc" then
        if ns.ReadyCheck and ns.ReadyCheck.Run then
            ns.ReadyCheck.Run(true)
        end
        return
    end

    if cmd == "status" then
        local schema = (ns.db and ns.db.schemaVersion) or DB_SCHEMA_VERSION
        local modName = (ns.activeModule and ns.activeModule.displayName) or L.NO_ACTIVE_MODULE
        local themeName = ns.Theme and ns.Theme.GetEffectiveTheme and ns.Theme.GetEffectiveTheme() or "blizzard"
        if themeName == "modern" and ns.Theme and ns.Theme.GetModernScheme then
            themeName = "modern/" .. ns.Theme.GetModernScheme()
        end
        local menuStyle = (ns.db and ns.db.ui and ns.db.ui.menuStyle) or "radial"
        local barOrient = (ns.db and ns.db.ui and ns.db.ui.miniOrientation) or "horizontal"
        local barWrap = (ns.db and ns.db.ui and ns.db.ui.miniMaxPerLine) or 0
        local barSize = (ns.UI and ns.UI.GetMiniButtonSize and ns.UI.GetMiniButtonSize()) or 32
        local barSummary = (barWrap >= 2)
            and string.format("%s/%d %dpx", barOrient, barWrap, barSize)
            or string.format("%s %dpx", barOrient, barSize)
        local hasTrade = ns.activeModule and type(ns.activeModule.GetTradeConfig) == "function"
        local autoTradeText = L.OFF
        if hasTrade and ns.TradeManager and ns.TradeManager.IsAutoTradeEnabled then
            autoTradeText = ns.TradeManager.IsAutoTradeEnabled() and L.ON or L.OFF
        elseif not hasTrade then
            autoTradeText = "-"
        end
        ns.Print(string.format(L.STATUS_TEXT, schema, modName, themeName, menuStyle, barSummary, autoTradeText))
        return
    end

    if cmd == "version" then
        local currentVer = ns.GetVersion()
        ns.Print(string.format(L.VERSION_TEXT, addonName, currentVer))
        local highestSeen = ns.VersionCheck and ns.VersionCheck.GetHighestSeen and ns.VersionCheck.GetHighestSeen()
        if highestSeen then
            ns.Print(string.format(L.VERSION_UPDATE_AVAILABLE, highestSeen, currentVer))
        end
        return
    end

    if ns.activeModule and type(ns.activeModule.HandleSlashCommand) == "function" then
        if ns.activeModule.HandleSlashCommand(ns, cmd, arg) then
            return
        end
    end

    ns.Print(L.UNKNOWN_COMMAND)
end

local function RegisterSlashCommands()
    _G.SLASH_MAJORDOMO1 = "/majordomo"
    _G.SLASH_MAJORDOMO2 = "/md"
    _G.SlashCmdList["MAJORDOMO"] = HandleSlashCommand
end

local function IsRelevantAuraUnit(unit)
    if unit == "player" or unit == "pet" then
        return true
    end
    if type(unit) ~= "string" then
        return false
    end
    return string.sub(unit, 1, 5) == "party" or string.sub(unit, 1, 4) == "raid"
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(self, event, arg1, _, arg3)
    if event == "ADDON_LOADED" and arg1 == addonName then
        self:UnregisterEvent("ADDON_LOADED")
        InitSavedVariables()
        RegisterSlashCommands()
        ActivatePlayerModule()

        if ns.Theme and ns.Theme.Init then
            ns.Theme.Init()
        end
        if ns.BuffScanner and ns.BuffScanner.Init then
            ns.BuffScanner.Init()
        end
        if ns.SpecInspector and ns.SpecInspector.Init then
            ns.SpecInspector.Init()
        end
        if ns.FlyoutMenu and ns.FlyoutMenu.Init then
            ns.FlyoutMenu.Init()
        end
        if ns.TradeManager and ns.TradeManager.Init then
            ns.TradeManager.Init()
        end
        if ns.Toast and ns.Toast.Init then
            ns.Toast.Init()
        end
        if ns.ReagentManager and ns.ReagentManager.Init then
            ns.ReagentManager.Init()
        end
        if ns.ShoppingList and ns.ShoppingList.Init then
            ns.ShoppingList.Init()
        end
        if ns.Wardrobe and ns.Wardrobe.Init then
            ns.Wardrobe.Init()
        end
        if ns.WardrobeUI and ns.WardrobeUI.Init then
            ns.WardrobeUI.Init()
        end
        if ns.ReadyCheck and ns.ReadyCheck.Init then
            ns.ReadyCheck.Init()
        end
        if ns.DispelAlert and ns.DispelAlert.Init then
            ns.DispelAlert.Init()
        end
        if ns.DispelGrid and ns.DispelGrid.Init then
            ns.DispelGrid.Init()
        end
        if ns.KeybindMode and ns.KeybindMode.Init then
            ns.KeybindMode.Init()
        end
        if ns.LayoutMode and ns.LayoutMode.Init then
            ns.LayoutMode.Init()
        end
        if ns.Onboarding and ns.Onboarding.Init then
            ns.Onboarding.Init()
        end
        if ns.Settings and ns.Settings.Init then
            ns.Settings.Init()
        end
        if ns.UI and ns.UI.Init then
            ns.UI.Init()
        end
        if ns.KeybindMode and ns.KeybindMode.ApplyAll then
            ns.KeybindMode.ApplyAll()
        end
        if ns.MinimapButton and ns.MinimapButton.Init then
            ns.MinimapButton.Init()
        end
        if ns.VersionCheck and ns.VersionCheck.Init then
            ns.VersionCheck.Init()
        end

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("UNIT_AURA")
        self:RegisterEvent("PLAYER_TOTEM_UPDATE")
        self:RegisterEvent("UPDATE_MULTI_CAST_ACTIONBAR")
        self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
        self:RegisterEvent("UNIT_INVENTORY_CHANGED")
        self:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
        self:RegisterEvent("UPDATE_STEALTH")
        self:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
        self:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        self:RegisterEvent("READY_CHECK")
        self:RegisterEvent("UNIT_PET")
        self:RegisterEvent("UNIT_HAPPINESS")
        self:RegisterEvent("PET_BAR_UPDATE")
        self:RegisterEvent("PET_UI_UPDATE")
        self:RegisterEvent("UNIT_PET_TRAINING_POINTS")
        self:RegisterEvent("MINIMAP_UPDATE_TRACKING")

        if C_Timer and C_Timer.NewTicker then
            C_Timer.NewTicker(5, function()
                if not ns.IsInCombat() and ns.activeModule and ns.db and ns.db.ui and ns.db.ui.shown then
                    ns.RequestRefresh("TIMER")
                end
            end)
            C_Timer.NewTicker(0.5, function()
                if ns.activeModule and ns.db and ns.db.ui and ns.db.ui.shown and ns.UI and ns.UI.UpdateTimers then
                    ns.UI.UpdateTimers()
                end
            end)
        end

        ns.RequestRefresh("ADDON_LOADED")
        ns.Print(string.format(L.ADDON_LOADED, addonName, ns.GetVersion()))
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.FlyoutMenu and ns.FlyoutMenu.Hide then
            ns.FlyoutMenu.Hide()
        end
        if ns.LayoutMode and ns.LayoutMode.Exit then
            ns.LayoutMode.Exit()
        end
        if ns.KeybindMode and ns.KeybindMode.Exit then
            ns.KeybindMode.Exit()
        end
        if ns.Onboarding and ns.Onboarding.CloseForCombat then
            ns.Onboarding.CloseForCombat()
        end
        if ns.UI and ns.UI.UpdateCombatIndicator then
            ns.UI.UpdateCombatIndicator(true)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.KeybindMode and ns.KeybindMode.HasPendingApply and ns.KeybindMode.HasPendingApply() then
            ns.KeybindMode.ApplyAll()
        end
        if ns.DispelGrid and ns.DispelGrid.HasPendingRebuild and ns.DispelGrid.HasPendingRebuild() then
            ns.DispelGrid.RebuildRoster()
        end
        if ns.DispelAlert and ns.DispelAlert.HasPendingBannerRebuild and ns.DispelAlert.HasPendingBannerRebuild() then
            ns.DispelAlert.RebuildCombatBanner()
        end
        ns.RequestRefresh("PLAYER_REGEN_ENABLED")
    elseif event == "UNIT_AURA" then
        if IsRelevantAuraUnit(arg1) then
            if ns.DispelAlert and ns.DispelAlert.HandleUnitAura then
                ns.DispelAlert.HandleUnitAura(arg1)
            end
            if ns.DispelGrid and ns.DispelGrid.UpdateUnit then
                ns.DispelGrid.UpdateUnit(arg1)
            end
            ScheduleAuraRefresh()
        end
    elseif event == "READY_CHECK" then
        if ns.ReadyCheck and ns.ReadyCheck.Run then
            ns.ReadyCheck.Run(false)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" and ns.activeModule and type(ns.activeModule.OnPlayerSpellCast) == "function" then
            local changed = ns.activeModule.OnPlayerSpellCast(ns, arg3)
            if changed then
                if ns.IsInCombat() then
                    if ns.UI and ns.UI.Refresh then
                        ns.UI.Refresh("COMBAT_CAST")
                    end
                else
                    ns.RequestRefresh("UNIT_SPELLCAST_SUCCEEDED")
                end
            end
        end
    elseif event == "PLAYER_TOTEM_UPDATE" then
        if ns.activeModule and type(ns.activeModule.OnTotemUpdate) == "function" then
            local changed = ns.activeModule.OnTotemUpdate(ns, arg1)
            if ns.IsInCombat() then
                if changed and ns.UI and ns.UI.Refresh then
                    ns.UI.Refresh("COMBAT_TOTEM")
                end
            else
                ns.RequestRefresh("PLAYER_TOTEM_UPDATE")
            end
        elseif not ns.IsInCombat() then
            ns.RequestRefresh("PLAYER_TOTEM_UPDATE")
        end
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if arg1 == "player" then
            if ns.IsInCombat() then
                local changed = false
                if ns.WeaponEnhancement and ns.WeaponEnhancement.RefreshState then
                    ns.WeaponEnhancement.RefreshState(ns)
                    changed = true
                end
                if ns.activeModule and type(ns.activeModule.OnCombatStateChange) == "function" then
                    if ns.activeModule.OnCombatStateChange(ns, event) then
                        changed = true
                    end
                end
                if changed and ns.UI and ns.UI.Refresh then
                    ns.UI.Refresh("COMBAT_INV")
                end
            else
                ns.RequestRefresh("UNIT_INVENTORY_CHANGED")
            end
        end
    elseif event == "UPDATE_SHAPESHIFT_FORM" or event == "UPDATE_STEALTH"
        or event == "UNIT_PET" or event == "UNIT_HAPPINESS" or event == "PET_BAR_UPDATE"
        or event == "PET_UI_UPDATE" or event == "UNIT_PET_TRAINING_POINTS"
        or event == "MINIMAP_UPDATE_TRACKING"
    then
        if event == "UNIT_PET" and arg1 ~= nil and arg1 ~= "player" then
            return
        end
        if ns.IsInCombat() then
            if ns.activeModule and type(ns.activeModule.OnCombatStateChange) == "function" then
                if ns.activeModule.OnCombatStateChange(ns, event) and ns.UI and ns.UI.Refresh then
                    ns.UI.Refresh("COMBAT_STATE")
                end
            end
        else
            ns.RequestRefresh(event)
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        if ns.IsInCombat() then
            if ns.activeModule and type(ns.activeModule.OnCombatStateChange) == "function" then
                if ns.activeModule.OnCombatStateChange(ns, event) and ns.UI and ns.UI.Refresh then
                    ns.UI.Refresh("COMBAT_BAG")
                end
            end
        else
            ns.RequestRefresh("BAG_UPDATE_DELAYED")
        end
    elseif event == "UPDATE_INVENTORY_DURABILITY" then
        if not ns.IsInCombat() then
            ns.RequestRefresh("UPDATE_INVENTORY_DURABILITY")
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if ns.UI and ns.UI.UpdateCooldowns then
            ns.UI.UpdateCooldowns()
        end
    else
        if event == "GROUP_ROSTER_UPDATE" or event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
            if ns.DispelGrid and ns.DispelGrid.RebuildRoster then
                ns.DispelGrid.RebuildRoster()
            end
            if ns.DispelAlert and ns.DispelAlert.RebuildCombatBanner then
                ns.DispelAlert.RebuildCombatBanner()
            end
        end
        if event == "PLAYER_ENTERING_WORLD" and ns.Onboarding and ns.Onboarding.TryAutoOpen then
            ns.Onboarding.TryAutoOpen()
        end
        ns.RequestRefresh(event)
    end
end)
