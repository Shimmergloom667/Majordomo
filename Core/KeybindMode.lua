local _, ns = ...
local L = ns.L

local KeybindMode = {}
ns.KeybindMode = KeybindMode

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local IGNORED_KEYS = {
    UNKNOWN = true,
    LSHIFT = true,
    RSHIFT = true,
    LCTRL = true,
    RCTRL = true,
    LALT = true,
    RALT = true,
    LeftButton = true,
    RightButton = true,
}

local MOUSE_MAP = {
    MiddleButton = "BUTTON3",
    Button4 = "BUTTON4",
    Button5 = "BUTTON5",
}

local ownerFrame = nil
local bannerFrame = nil
local bannerStatusFS = nil
local bannerClearBtn = nil
local bannerDoneBtn = nil
local catchers = {}
local active = false
local hoveredCatcher = nil
local pendingApply = false

function KeybindMode.NormalizeKey(rawKey, shift, ctrl, alt)
    if type(rawKey) ~= "string" or rawKey == "" then
        return nil
    end
    if IGNORED_KEYS[rawKey] then
        return nil
    end
    local base = MOUSE_MAP[rawKey] or string.upper(rawKey)
    if base == "ESCAPE" then
        return "ESCAPE"
    end
    local parts = {}
    if alt then
        parts[#parts + 1] = "ALT"
    end
    if ctrl then
        parts[#parts + 1] = "CTRL"
    end
    if shift then
        parts[#parts + 1] = "SHIFT"
    end
    parts[#parts + 1] = base
    return table.concat(parts, "-")
end

function KeybindMode.FormatKeyShort(keyStr)
    if type(keyStr) ~= "string" or keyStr == "" then
        return ""
    end
    local s = keyStr
    s = string.gsub(s, "SHIFT%-", "S-")
    s = string.gsub(s, "CTRL%-", "C-")
    s = string.gsub(s, "ALT%-", "A-")
    s = string.gsub(s, "MOUSEWHEELUP", "WU")
    s = string.gsub(s, "MOUSEWHEELDOWN", "WD")
    s = string.gsub(s, "NUMPAD", "N")
    s = string.gsub(s, "BUTTON", "M")
    s = string.gsub(s, "SPACE", "SP")
    s = string.gsub(s, "BACKSPACE", "BS")
    s = string.gsub(s, "CAPSLOCK", "CL")
    s = string.gsub(s, "DELETE", "DEL")
    s = string.gsub(s, "INSERT", "INS")
    s = string.gsub(s, "PAGEUP", "PU")
    s = string.gsub(s, "PAGEDOWN", "PD")
    return s
end

local function EnsureModuleTable(modId, create)
    if not (ns.db and type(modId) == "string" and modId ~= "") then
        return nil
    end
    if type(ns.db.keybinds) ~= "table" then
        if not create then
            return nil
        end
        ns.db.keybinds = {}
    end
    if type(ns.db.keybinds[modId]) ~= "table" then
        if not create then
            return nil
        end
        ns.db.keybinds[modId] = {}
    end
    return ns.db.keybinds[modId]
end

function KeybindMode.GetBind(modId, actionKey)
    local tbl = EnsureModuleTable(modId, false)
    if not tbl then
        return nil
    end
    local val = tbl[actionKey]
    return (type(val) == "string" and val ~= "") and val or nil
end

function KeybindMode.SetBind(modId, actionKey, keyStr)
    if type(actionKey) ~= "string" or actionKey == "" or type(keyStr) ~= "string" or keyStr == "" then
        return false
    end
    local tbl = EnsureModuleTable(modId, true)
    if not tbl then
        return false
    end
    -- Remove duplicate binding from any other action in the same module.
    for k, existing in pairs(tbl) do
        if k ~= actionKey and existing == keyStr then
            tbl[k] = nil
        end
    end
    tbl[actionKey] = keyStr
    return true
end

function KeybindMode.ClearBind(modId, actionKey)
    local tbl = EnsureModuleTable(modId, false)
    if not tbl then
        return false
    end
    if tbl[actionKey] ~= nil then
        tbl[actionKey] = nil
        return true
    end
    return false
end

function KeybindMode.ClearModuleBinds(modId)
    if ns.db and type(ns.db.keybinds) == "table" and modId then
        ns.db.keybinds[modId] = {}
    end
end

local function EnsureOwnerFrame()
    if ownerFrame then
        return ownerFrame
    end
    if type(CreateFrame) == "function" and UIParent then
        ownerFrame = CreateFrame("Frame", "MajordomoKeybindOwner", UIParent)
    end
    return ownerFrame
end

function KeybindMode.ApplyAll()
    if ns.IsInCombat and ns.IsInCombat() then
        pendingApply = true
        ns.pendingCombatRefresh = true
        return false
    end
    pendingApply = false

    local owner = EnsureOwnerFrame()
    if owner and type(ClearOverrideBindings) == "function" then
        pcall(ClearOverrideBindings, owner)
    end

    local modId = ns.activeModule and ns.activeModule.id
    local buttons = ns.UI and ns.UI.GetActionButtons and ns.UI.GetActionButtons() or {}
    for i = 1, #buttons do
        local item = buttons[i]
        local keyStr = modId and KeybindMode.GetBind(modId, item.key) or nil
        if item.button and item.button.SetKeybindText then
            item.button:SetKeybindText(keyStr and KeybindMode.FormatKeyShort(keyStr) or "")
        end
        if keyStr and owner and item.globalName and type(SetOverrideBindingClick) == "function" then
            pcall(SetOverrideBindingClick, owner, false, keyStr, item.globalName, "LeftButton")
        end
    end
    return true
end

function KeybindMode.HasPendingApply()
    return pendingApply
end

function KeybindMode.IsActive()
    return active
end

local function UpdateCatcherVisuals()
    local modId = ns.activeModule and ns.activeModule.id
    for i = 1, #catchers do
        local c = catchers[i]
        if c:IsShown() and c._mdActionKey then
            local bind = modId and KeybindMode.GetBind(modId, c._mdActionKey) or nil
            c.keyFS:SetText(bind and KeybindMode.FormatKeyShort(bind) or "")
            if hoveredCatcher == c then
                c:SetBackdropColor(0.16, 0.72, 0.42, 0.36)
                c:SetBackdropBorderColor(0.28, 0.96, 0.56, 1.0)
            elseif bind then
                c:SetBackdropColor(0.16, 0.46, 0.80, 0.28)
                c:SetBackdropBorderColor(0.42, 0.76, 1.00, 0.95)
            else
                c:SetBackdropColor(0.12, 0.30, 0.52, 0.22)
                c:SetBackdropBorderColor(0.36, 0.62, 0.92, 0.80)
            end
        end
    end
end

local function HandleCaptureInput(rawKey)
    if not active then
        return
    end
    local norm = KeybindMode.NormalizeKey(
        rawKey,
        IsShiftKeyDown and IsShiftKeyDown() or false,
        IsControlKeyDown and IsControlKeyDown() or false,
        IsAltKeyDown and IsAltKeyDown() or false
    )
    if not norm then
        return
    end

    local modId = ns.activeModule and ns.activeModule.id
    if norm == "ESCAPE" then
        if hoveredCatcher and hoveredCatcher._mdActionKey and modId then
            KeybindMode.ClearBind(modId, hoveredCatcher._mdActionKey)
            KeybindMode.ApplyAll()
            UpdateCatcherVisuals()
            if bannerStatusFS then
                bannerStatusFS:SetText(string.format(L.KEYBIND_CLEARED, hoveredCatcher._mdLabel or hoveredCatcher._mdActionKey))
            end
        else
            KeybindMode.Exit()
        end
        return
    end

    if hoveredCatcher and hoveredCatcher._mdActionKey and modId then
        KeybindMode.SetBind(modId, hoveredCatcher._mdActionKey, norm)
        KeybindMode.ApplyAll()
        UpdateCatcherVisuals()
        if bannerStatusFS then
            bannerStatusFS:SetText(string.format(L.KEYBIND_BOUND, hoveredCatcher._mdLabel or hoveredCatcher._mdActionKey, norm))
        end
    end
end

local function EnsureCatcher(index)
    if catchers[index] then
        return catchers[index]
    end
    local c = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
    c:SetFrameStrata("FULLSCREEN_DIALOG")
    c:SetFrameLevel(45)
    c:SetBackdrop(FLAT_BACKDROP)
    c:EnableMouse(true)
    c:EnableMouseWheel(true)
    c:RegisterForClicks("AnyDown")

    local fs = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", c, "CENTER", 0, 0)
    fs:SetTextColor(1.0, 0.94, 0.62)
    c.keyFS = fs

    c:SetScript("OnEnter", function(self)
        hoveredCatcher = self
        UpdateCatcherVisuals()
        local modId = ns.activeModule and ns.activeModule.id
        local bind = modId and KeybindMode.GetBind(modId, self._mdActionKey) or L.KEYBIND_NONE
        if bannerStatusFS then
            bannerStatusFS:SetText(string.format(L.KEYBIND_HOVER_STATUS, self._mdLabel or self._mdActionKey, bind))
        end
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self._mdLabel or self._mdActionKey, 1.0, 0.85, 0.25)
            GameTooltip:AddLine(string.format(L.KEYBIND_TIP_CURRENT, bind), 0.9, 0.95, 1.0)
            GameTooltip:AddLine(L.KEYBIND_TIP_HELP, 0.72, 0.78, 0.86, true)
            GameTooltip:Show()
        end
    end)

    c:SetScript("OnLeave", function(self)
        if hoveredCatcher == self then
            hoveredCatcher = nil
        end
        UpdateCatcherVisuals()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    c:SetScript("OnClick", function(_, mouseBtn)
        HandleCaptureInput(mouseBtn)
    end)

    c:SetScript("OnMouseWheel", function(_, delta)
        HandleCaptureInput(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    end)

    c:Hide()
    catchers[index] = c
    return c
end

local function EnsureBanner()
    if bannerFrame then
        return bannerFrame
    end
    local f = CreateFrame("Frame", "MajordomoKeybindBar", UIParent, "BackdropTemplate")
    f:SetSize(560, 56)
    f:SetPoint("TOP", UIParent, "TOP", 0, -24)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetFrameLevel(50)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:EnableKeyboard(false)
    f:SetScript("OnKeyDown", function(_, key)
        HandleCaptureInput(key)
    end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -9)
    title:SetText(L.KEYBIND_BAR_TITLE)
    f.titleFS = title

    bannerStatusFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bannerStatusFS:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 10)
    bannerStatusFS:SetPoint("RIGHT", f, "RIGHT", -190, 0)
    bannerStatusFS:SetJustifyH("LEFT")
    bannerStatusFS:SetWordWrap(false)
    bannerStatusFS:SetText(L.KEYBIND_BAR_HINT)

    bannerDoneBtn = ns.Theme.CreateThemedButton(f, 76, 24, L.BTN_DONE, function()
        KeybindMode.Exit()
    end)
    bannerDoneBtn:SetPoint("RIGHT", f, "RIGHT", -12, 0)

    bannerClearBtn = ns.Theme.CreateThemedButton(f, 92, 24, L.BTN_KEYBIND_CLEAR_ALL, function()
        local modId = ns.activeModule and ns.activeModule.id
        if modId then
            KeybindMode.ClearModuleBinds(modId)
            KeybindMode.ApplyAll()
            UpdateCatcherVisuals()
            bannerStatusFS:SetText(L.KEYBIND_ALL_CLEARED)
        end
    end)
    bannerClearBtn:SetPoint("RIGHT", bannerDoneBtn, "LEFT", -8, 0)

    f:Hide()
    bannerFrame = f
    return f
end

local function ApplyBannerTheme()
    if not bannerFrame then
        return
    end
    local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
    if ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(bannerFrame, { isPopup = true })
    end
    if p then
        bannerFrame.titleFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        ns.Theme.ApplyFont(bannerFrame.titleFS, 12)
        bannerStatusFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(bannerStatusFS, 11)
    end
    ns.Theme.PaintThemedButton(bannerDoneBtn, true, false)
    ns.Theme.PaintThemedButton(bannerClearBtn, false, false)
end

function KeybindMode.Enter()
    if active then
        return
    end
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    if ns.LayoutMode and ns.LayoutMode.IsActive and ns.LayoutMode.IsActive() then
        ns.LayoutMode.Exit()
    end
    if ns.UI and ns.UI.SetShown and ns.db and ns.db.ui and not ns.db.ui.shown then
        ns.UI.SetShown(true)
    end

    local bar = EnsureBanner()
    ApplyBannerTheme()
    active = true
    if ns.FlyoutMenu and ns.FlyoutMenu.SetPaused then
        ns.FlyoutMenu.SetPaused(true)
    end
    hoveredCatcher = nil
    bannerStatusFS:SetText(L.KEYBIND_BAR_HINT)
    bar:Show()
    bar:EnableKeyboard(true)
    if bar.SetPropagateKeyboardInput then
        pcall(bar.SetPropagateKeyboardInput, bar, false)
    end

    local buttons = ns.UI and ns.UI.GetActionButtons and ns.UI.GetActionButtons() or {}
    local used = 0
    for i = 1, #buttons do
        local item = buttons[i]
        if item.visible ~= false and item.button and item.button:IsShown() then
            used = used + 1
            local c = EnsureCatcher(used)
            c._mdActionKey = item.key
            c._mdLabel = (item.titleFS and item.titleFS.GetText and item.titleFS:GetText()) or item.key
            c:ClearAllPoints()
            c:SetAllPoints(item.button)
            c:Show()
        end
    end
    for i = used + 1, #catchers do
        catchers[i]:Hide()
    end
    UpdateCatcherVisuals()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function KeybindMode.Exit()
    if not active then
        return
    end
    active = false
    hoveredCatcher = nil
    if ns.FlyoutMenu and ns.FlyoutMenu.SetPaused then
        ns.FlyoutMenu.SetPaused(false)
    end
    if bannerFrame then
        bannerFrame:EnableKeyboard(false)
        bannerFrame:Hide()
    end
    for i = 1, #catchers do
        catchers[i]:Hide()
    end
    if GameTooltip then
        GameTooltip:Hide()
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function KeybindMode.Toggle()
    if active then
        KeybindMode.Exit()
    else
        KeybindMode.Enter()
    end
end

function KeybindMode.Init()
    EnsureOwnerFrame()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyBannerTheme)
    end
end
