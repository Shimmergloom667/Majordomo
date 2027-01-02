local _, ns = ...
local L = ns.L

local FlyoutMenu = {}
ns.FlyoutMenu = FlyoutMenu

local OPTION_BTN_SIZE = 34
local OPTION_GAP = 6
local PANEL_PAD = 8

local secureHeader = nil
local slots = {} -- [menuKey] = { key, anchorButton, hostFrame, frame, panelBgFrame, titleText, closeBtn, optionButtons, ... }
local wrappedAnchors = setmetatable({}, { __mode = "k" })
local paused = false

local function GetMenuStyle()
    local style = ns.db and ns.db.ui and ns.db.ui.menuStyle
    if style == "radial" or style == "flyout" or style == "expand" then
        return style
    end
    return "radial"
end

function FlyoutMenu.GetStyle()
    return GetMenuStyle()
end

local function GetMenuTrigger()
    local trig = ns.db and ns.db.ui and ns.db.ui.menuTrigger
    if trig == "hover" or trig == "rightclick" then
        return trig
    end
    return "rightclick"
end

function FlyoutMenu.GetTrigger()
    return GetMenuTrigger()
end

local function IsHideAssignedEnabled()
    return (ns.db and ns.db.ui and ns.db.ui.hideAssignedInFlyout == true) and true or false
end

function FlyoutMenu.IsHideAssignedEnabled()
    return IsHideAssignedEnabled()
end

local function GetUseKeyDown()
    if C_CVar and type(C_CVar.GetCVarBool) == "function" then
        local ok, val = pcall(C_CVar.GetCVarBool, "ActionButtonUseKeyDown")
        if ok then
            return val and true or false
        end
    end
    if type(GetCVarBool) == "function" then
        local ok, val = pcall(GetCVarBool, "ActionButtonUseKeyDown")
        if ok then
            return val and true or false
        end
    end
    return false
end

local function SyncHeaderAttributes()
    if not secureHeader or ns.IsInCombat() then
        return
    end
    secureHeader:SetAttribute("md_hover", (not paused) and (GetMenuTrigger() == "hover"))
    secureHeader:SetAttribute("md_paused", paused and true or false)
    secureHeader:SetAttribute("md_keydown", GetUseKeyDown())
end

local function EnsureSecureHeader()
    if secureHeader then
        return secureHeader
    end
    if type(CreateFrame) ~= "function" then
        return nil
    end
    local ok, hdr = pcall(CreateFrame, "Frame", "MajordomoSecureFlyoutHeader", UIParent, "SecureHandlerBaseTemplate")
    if not ok or not hdr then
        return nil
    end
    if type(hdr.Execute) == "function" then
        pcall(hdr.Execute, hdr, [[
            flyouts = newtable()
        ]])
    end
    secureHeader = hdr
    SyncHeaderAttributes()
    return secureHeader
end

-- Pure option filter: when hideAssigned is enabled, removes the option currently
-- selected/active on the main button (preferring opt.selected, falling back to
-- matching primarySpellID) so the flyout never duplicates the visible main icon.
function FlyoutMenu.FilterOptions(options, primarySpellID, hideAssigned)
    if type(options) ~= "table" then
        return {}
    end
    if not hideAssigned then
        return options
    end

    local hasSelected = false
    for i = 1, #options do
        if options[i] and options[i].selected == true then
            hasSelected = true
            break
        end
    end

    local filtered = {}
    for i = 1, #options do
        local opt = options[i]
        if opt then
            local skip = false
            if hasSelected then
                skip = (opt.selected == true)
            elseif primarySpellID ~= nil then
                skip = (opt.spellID ~= nil and opt.spellID == primarySpellID)
            end
            if not skip then
                filtered[#filtered + 1] = opt
            end
        end
    end

    return filtered
end

function FlyoutMenu.GetDirection(slot)
    local ui = ns.db and ns.db.ui
    if slot == "full" then
        return (ui and ui.menuDirFull == "right") and "right" or "left"
    elseif slot == "miniH" then
        return (ui and ui.menuDirMiniH == "down") and "down" or "up"
    elseif slot == "miniV" then
        return (ui and ui.menuDirMiniV == "right") and "right" or "left"
    end
    return "left"
end

function FlyoutMenu.SetDirection(slot, dir, announce)
    if not (ns.db and ns.db.ui) then
        return
    end
    local key, validA, validB
    if slot == "full" then
        key, validA, validB = "menuDirFull", "left", "right"
    elseif slot == "miniH" then
        key, validA, validB = "menuDirMiniH", "up", "down"
    elseif slot == "miniV" then
        key, validA, validB = "menuDirMiniV", "left", "right"
    else
        return
    end
    if dir ~= validA and dir ~= validB then
        return
    end
    ns.db.ui[key] = dir
    FlyoutMenu.Hide()
    FlyoutMenu.RelayoutAll()

    if announce then
        local dirLabel = (dir == "up" and L.DIR_UP)
            or (dir == "down" and L.DIR_DOWN)
            or (dir == "right" and L.DIR_RIGHT)
            or L.DIR_LEFT
        ns.Print(string.format(L.MENU_DIR_CHANGED, dirLabel))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function FlyoutMenu.ResetDirections()
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.menuDirFull = "left"
    ns.db.ui.menuDirMiniH = "up"
    ns.db.ui.menuDirMiniV = "left"
    FlyoutMenu.Hide()
    FlyoutMenu.RelayoutAll()
end

function FlyoutMenu.SetStyle(style, announce)
    if style ~= "radial" and style ~= "flyout" and style ~= "expand" then
        return
    end
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.menuStyle = style
    FlyoutMenu.Hide()
    FlyoutMenu.RelayoutAll()

    if announce then
        local label = (style == "flyout" and L.MENU_STYLE_FLYOUT)
            or (style == "expand" and L.MENU_STYLE_EXPAND)
            or L.MENU_STYLE_RADIAL
        ns.Print(string.format(L.MENU_STYLE_CHANGED, label))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function FlyoutMenu.SetTrigger(trigger, announce)
    if trigger ~= "rightclick" and trigger ~= "hover" then
        return
    end
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.menuTrigger = trigger
    FlyoutMenu.Hide()
    SyncHeaderAttributes()
    FlyoutMenu.RelayoutAll()

    if announce then
        local label = (trigger == "hover") and L.MENU_TRIGGER_HOVER or L.MENU_TRIGGER_RIGHTCLICK
        ns.Print(string.format(L.MENU_TRIGGER_CHANGED, label))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function FlyoutMenu.SetHideAssigned(enabled, announce)
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.hideAssignedInFlyout = enabled and true or false
    FlyoutMenu.Hide()
    if ns.RequestRefresh then
        ns.RequestRefresh("FLYOUT_FILTER")
    end
    if announce then
        ns.Print(ns.db.ui.hideAssignedInFlyout and L.MENU_HIDE_ASSIGNED_ON or L.MENU_HIDE_ASSIGNED_OFF)
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function FlyoutMenu.SetPaused(isPaused)
    paused = isPaused and true or false
    if paused then
        FlyoutMenu.Hide()
    end
    SyncHeaderAttributes()
end

-- Restricted-environment snippets (no closures, pure Lua 5.1 restricted subset)
local ANCHOR_ONCLICK_PRE = [[
if button == "RightButton" then
    if control:GetAttribute("md_paused") then
        return false
    end
    local flyout = self:GetFrameRef("md_flyout")
    if not flyout or not flyout:GetAttribute("md_enabled") then
        return
    end
    if not down then
        if flyout:IsShown() then
            flyout:UnregisterAutoHide()
            flyout:Hide()
        else
            for f in pairs(flyouts) do
                if f ~= flyout and f:IsShown() then
                    f:UnregisterAutoHide()
                    f:Hide()
                end
            end
            flyout:UnregisterAutoHide()
            flyout:Show()
        end
    end
    return false
end
]]

local ANCHOR_ONENTER_PRE = [[
if control:GetAttribute("md_paused") or not control:GetAttribute("md_hover") then
    return
end
local flyout = self:GetFrameRef("md_flyout")
if not flyout or not flyout:GetAttribute("md_enabled") then
    return
end
for f in pairs(flyouts) do
    if f ~= flyout and f:IsShown() then
        f:UnregisterAutoHide()
        f:Hide()
    end
end
flyout:Show()
flyout:RegisterAutoHide(0.20)
flyout:AddToAutoHide(self)
local count = flyout:GetAttribute("md_count") or 0
for i = 1, count do
    local child = flyout:GetFrameRef("child" .. i)
    if child and child:IsShown() then
        flyout:AddToAutoHide(child)
    end
end
]]

local CHILD_ONCLICK_PRE = [[
if button == "LeftButton" then
    return nil, "close"
elseif button == "RightButton" then
    if not down then
        local flyout = self:GetFrameRef("md_flyout")
        if flyout then
            flyout:UnregisterAutoHide()
            flyout:Hide()
        end
    end
    return false
end
]]

local CHILD_ONCLICK_POST = [[
if message == "close" then
    local useKeyDown = control:GetAttribute("md_keydown")
    if (useKeyDown and down) or ((not useKeyDown) and (not down)) then
        local flyout = self:GetFrameRef("md_flyout")
        if flyout then
            flyout:UnregisterAutoHide()
            flyout:Hide()
        end
    end
end
]]

local function SafeSanitizeKey(key)
    local s = tostring(key or "Slot")
    s = string.gsub(s, "[^%w_]", "_")
    return s
end

local function ApplySlotTheme(entry)
    if not (entry and entry.frame) then
        return
    end
    local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
    if not p then
        return
    end

    if entry.panelBgFrame then
        if ns.Theme.ApplyDualBackdrop then
            ns.Theme.ApplyDualBackdrop(entry.panelBgFrame, true)
        elseif ns.Theme.ApplyBackdrop then
            ns.Theme.ApplyBackdrop(entry.panelBgFrame, true)
        end
        if GetMenuStyle() == "radial" then
            entry.panelBgFrame:Hide()
        else
            entry.panelBgFrame:Show()
        end
    end

    if entry.titleText then
        entry.titleText:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        if ns.Theme.ApplyFont then
            ns.Theme.ApplyFont(entry.titleText, 11)
        end
    end
    if entry.closeBtn and entry.closeBtn.SetBackdrop and ns.Theme.PaintThemedButton then
        ns.Theme.PaintThemedButton(entry.closeBtn, false, false)
    end
    for i = 1, #entry.optionButtons do
        if entry.optionButtons[i].ApplyTheme then
            entry.optionButtons[i]:ApplyTheme()
        end
    end
end

local function ApplyAllThemes()
    for _, entry in pairs(slots) do
        ApplySlotTheme(entry)
    end
end

local function CreateSecureCloseButton(parent, ownerFrame)
    local okSec, cb = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate,SecureHandlerClickTemplate")
    if not okSec or not cb then
        cb = CreateFrame("Button", nil, parent)
    end
    cb:SetSize(18, 18)
    if cb.RegisterForClicks then
        cb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end

    local lbl = cb.CreateFontString and cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") or nil
    if lbl then
        lbl:SetPoint("CENTER", cb, "CENTER", 0, 0)
        lbl:SetText("X")
        cb.label = lbl
    end

    if cb.SetFrameRef and ownerFrame then
        pcall(cb.SetFrameRef, cb, "md_flyout", ownerFrame)
    end
    if cb.SetAttribute then
        cb:SetAttribute("_onclick", [[
            local f = self:GetFrameRef("md_flyout")
            if f then
                f:UnregisterAutoHide()
                f:Hide()
            end
        ]])
    end

    if cb.SetBackdrop and ns.Theme and ns.Theme.PaintThemedButton then
        ns.Theme.PaintThemedButton(cb, false, false)
    end
    return cb
end

local function EnsureSlot(menuKey)
    local existing = slots[menuKey]
    if existing then
        return existing
    end

    local hdr = EnsureSecureHeader()
    local safeKey = SafeSanitizeKey(menuKey)
    local okFrame, frame = pcall(CreateFrame, "Frame", "MajordomoFlyoutFrame_" .. safeKey, UIParent, "SecureHandlerBaseTemplate")
    if not okFrame or not frame then
        frame = CreateFrame("Frame", "MajordomoFlyoutFrame_" .. safeKey, UIParent)
    end
    if frame.SetFrameStrata then
        frame:SetFrameStrata("DIALOG")
    end
    if frame.SetFrameLevel then
        frame:SetFrameLevel(30)
    end
    if frame.SetClampedToScreen then
        frame:SetClampedToScreen(true)
    end
    if frame.EnableMouse then
        frame:EnableMouse(true)
    end
    frame:Hide()

    local panelBgFrame = CreateFrame("Frame", nil, frame)
    if panelBgFrame.SetAllPoints then
        panelBgFrame:SetAllPoints(frame)
    end
    if panelBgFrame.SetFrameLevel and frame.GetFrameLevel then
        panelBgFrame:SetFrameLevel(frame:GetFrameLevel())
    end
    if panelBgFrame.EnableMouse then
        panelBgFrame:EnableMouse(false)
    end

    local fgOverlay = CreateFrame("Frame", nil, frame)
    if fgOverlay.SetAllPoints then
        fgOverlay:SetAllPoints(frame)
    end
    if fgOverlay.SetFrameLevel and frame.GetFrameLevel then
        fgOverlay:SetFrameLevel(frame:GetFrameLevel() + 10)
    end
    if fgOverlay.EnableMouse then
        fgOverlay:EnableMouse(false)
    end

    local titleText = fgOverlay.CreateFontString and fgOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall") or nil
    if titleText then
        titleText:SetPoint("TOPLEFT", fgOverlay, "TOPLEFT", 10, -7)
        titleText:SetJustifyH("LEFT")
    end

    local closeBtn = CreateSecureCloseButton(fgOverlay, frame)
    if closeBtn.SetPoint then
        closeBtn:SetPoint("TOPRIGHT", fgOverlay, "TOPRIGHT", -5, -5)
    end

    if hdr and type(hdr.SetFrameRef) == "function" and type(hdr.Execute) == "function" then
        pcall(hdr.SetFrameRef, hdr, "md_reg", frame)
        pcall(hdr.Execute, hdr, [[
            local f = self:GetFrameRef("md_reg")
            if f then
                flyouts[f] = true
            end
        ]])
    end

    local entry = {
        key = menuKey,
        safeKey = safeKey,
        frame = frame,
        panelBgFrame = panelBgFrame,
        fgOverlay = fgOverlay,
        titleText = titleText,
        closeBtn = closeBtn,
        optionButtons = {},
        anchorButton = nil,
        hostFrame = nil,
        title = "",
        visibleCount = 0,
    }
    slots[menuKey] = entry
    ApplySlotTheme(entry)
    return entry
end

local function EnsureAnchorWrapped(anchorButton)
    if not anchorButton or wrappedAnchors[anchorButton] then
        return
    end
    local hdr = EnsureSecureHeader()
    if hdr and type(hdr.WrapScript) == "function" then
        pcall(hdr.WrapScript, hdr, anchorButton, "OnClick", ANCHOR_ONCLICK_PRE)
        pcall(hdr.WrapScript, hdr, anchorButton, "OnEnter", ANCHOR_ONENTER_PRE)
    end
    wrappedAnchors[anchorButton] = true
end

local function EnsureOptionButton(entry, index)
    if entry.optionButtons[index] then
        return entry.optionButtons[index]
    end
    local frame = entry.frame
    local btnName = "MajordomoFlyoutOpt_" .. entry.safeKey .. "_" .. index
    local btn = ns.SecureButtons.CreateActionButton(frame, btnName, OPTION_BTN_SIZE)
    if btn.SetFrameLevel and frame.GetFrameLevel then
        btn:SetFrameLevel(frame:GetFrameLevel() + 10)
    end

    local hdr = EnsureSecureHeader()
    if type(SecureHandlerSetFrameRef) == "function" then
        pcall(SecureHandlerSetFrameRef, frame, "child" .. index, btn)
        pcall(SecureHandlerSetFrameRef, btn, "md_flyout", frame)
    elseif frame.SetFrameRef then
        pcall(frame.SetFrameRef, frame, "child" .. index, btn)
    end
    if hdr and type(hdr.WrapScript) == "function" then
        pcall(hdr.WrapScript, hdr, btn, "OnClick", CHILD_ONCLICK_PRE, CHILD_ONCLICK_POST)
    end

    entry.optionButtons[index] = btn
    return btn
end

function FlyoutMenu.Hide()
    if ns.IsInCombat() then
        return
    end
    for _, entry in pairs(slots) do
        if entry.frame then
            if type(UnregisterAutoHide) == "function" then
                pcall(UnregisterAutoHide, entry.frame)
            end
            if entry.frame.IsShown and entry.frame:IsShown() then
                entry.frame:Hide()
            end
        end
    end
end

function FlyoutMenu.IsOpenFor(key)
    local entry = slots[key]
    return (entry and entry.frame and entry.frame.IsShown and entry.frame:IsShown()) and true or false
end

local function GetMiniLayout()
    local isMini = ns.db and ns.db.ui and ns.db.ui.minimized and true or false
    if not isMini then
        return false, "horizontal", 1, 1
    end
    if ns.UI and ns.UI.GetMiniGridInfo then
        local orient, cols, rows = ns.UI.GetMiniGridInfo()
        return true, orient, cols, rows
    end
    local orient = (ns.db and ns.db.ui and ns.db.ui.miniOrientation == "vertical") and "vertical" or "horizontal"
    return true, orient, 1, 1
end

local function GetMenuMetrics()
    local isMini = ns.db and ns.db.ui and ns.db.ui.minimized and true or false
    if isMini then
        local btnSize = (ns.UI and ns.UI.GetMiniButtonSize and ns.UI.GetMiniButtonSize()) or OPTION_BTN_SIZE
        return btnSize, 1.0
    end
    local fullScale = (ns.UI and ns.UI.GetFullScale and ns.UI.GetFullScale()) or 1.0
    return OPTION_BTN_SIZE, fullScale
end

local function GetScaledViewport(frame)
    local uiScale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    local frameScale = (frame and frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
    if frameScale <= 0 then
        frameScale = 1
    end
    local ratio = uiScale / frameScale
    local uiW = ((UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280) * ratio
    local uiH = ((UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 720) * ratio
    return uiW, uiH
end

local function GetScaleToMenu(sourceFrame, menu)
    local srcScale = (sourceFrame and sourceFrame.GetEffectiveScale and sourceFrame:GetEffectiveScale()) or 1
    local dstScale = (menu and menu.GetEffectiveScale and menu:GetEffectiveScale()) or 1
    if dstScale <= 0 then
        return 1
    end
    return srcScale / dstScale
end

local function ResetHitRectInsets(frame)
    if frame and frame.SetHitRectInsets then
        frame:SetHitRectInsets(0, 0, 0, 0)
    end
end

local function LayoutRadial(entry, count, btnSize)
    local frame = entry.frame
    local anchorButton = entry.anchorButton
    local isHover = (GetMenuTrigger() == "hover")

    if entry.titleText then
        entry.titleText:Hide()
    end
    ResetHitRectInsets(frame)

    if isHover then
        -- Place the transparent hover-catcher container just beneath the anchor button so
        -- left-clicking the anchor button stays unobstructed while moving to ring items.
        local anchorStrata = (anchorButton.GetFrameStrata and anchorButton:GetFrameStrata()) or "MEDIUM"
        local anchorLevel = (anchorButton.GetFrameLevel and anchorButton:GetFrameLevel()) or 10
        if frame.SetFrameStrata then
            frame:SetFrameStrata(anchorStrata)
        end
        if frame.SetFrameLevel then
            frame:SetFrameLevel(math.max(1, anchorLevel - 1))
        end
        for i = 1, count do
            local btn = entry.optionButtons[i]
            if btn.SetFrameStrata then
                btn:SetFrameStrata("DIALOG")
            end
            if btn.SetFrameLevel then
                btn:SetFrameLevel(40)
            end
        end
        if entry.closeBtn then
            entry.closeBtn:Hide()
        end
    else
        if frame.SetFrameStrata then
            frame:SetFrameStrata("DIALOG")
        end
        if frame.SetFrameLevel then
            frame:SetFrameLevel(30)
        end
        for i = 1, count do
            local btn = entry.optionButtons[i]
            if btn.SetFrameStrata then
                btn:SetFrameStrata("DIALOG")
            end
            if btn.SetFrameLevel then
                btn:SetFrameLevel(40)
            end
        end
    end

    local isMini, miniOrient, miniCols = GetMiniLayout()
    local useSideFan = (not isMini) or (miniOrient == "vertical" and miniCols <= 1)
    local uiW = select(1, GetScaledViewport(frame))
    local sizeScale = btnSize / OPTION_BTN_SIZE

    local baseRadius = 44
    if count >= 4 and count <= 6 then
        baseRadius = 54
    elseif count >= 7 then
        baseRadius = 66
    end
    local radius = math.floor((baseRadius * sizeScale) + 0.5)

    local diameter = (radius * 2) + btnSize + 14
    frame:SetSize(diameter, diameter)

    local ax = anchorButton.GetCenter and select(1, anchorButton:GetCenter()) or nil
    local a2m = GetScaleToMenu(anchorButton, frame)
    ax = ax and (ax * a2m) or nil
    local cx = ax or (uiW / 2)

    if not useSideFan then
        if frame.ClearAllPoints then
            frame:ClearAllPoints()
        end
        frame:SetPoint("CENTER", anchorButton, "CENTER", 0, 0)

        if entry.closeBtn and not isHover then
            if entry.closeBtn.ClearAllPoints then
                entry.closeBtn:ClearAllPoints()
            end
            entry.closeBtn:SetPoint("CENTER", frame, "CENTER", 0, 0)
            entry.closeBtn:Show()
        end

        for i = 1, count do
            local btn = entry.optionButtons[i]
            local angle = (math.pi / 2) - ((i - 1) * (2 * math.pi / count))
            local ox = math.cos(angle) * radius
            local oy = math.sin(angle) * radius
            if btn.ClearAllPoints then
                btn:ClearAllPoints()
            end
            btn:SetPoint("CENTER", frame, "CENTER", ox, oy)
            btn:Show()
        end
    else
        local baseArcRadius = 46
        if count >= 4 and count <= 6 then
            baseArcRadius = 54
        elseif count >= 7 then
            baseArcRadius = 64
        end
        local arcRadius = math.floor((baseArcRadius * sizeScale) + 0.5)

        local fanDiameter = (arcRadius * 2) + btnSize + 14
        frame:SetSize(fanDiameter, fanDiameter)

        local prefDir = isMini and FlyoutMenu.GetDirection("miniV") or FlyoutMenu.GetDirection("full")
        local fitsLeft = (cx - arcRadius - (btnSize / 2) - 8) >= 0
        local fitsRight = (cx + arcRadius + (btnSize / 2) + 8) <= uiW
        local openLeft = (prefDir == "left")
        if openLeft and (not fitsLeft) and fitsRight then
            openLeft = false
        elseif (not openLeft) and (not fitsRight) and fitsLeft then
            openLeft = true
        end
        local baseAngle = openLeft and math.pi or 0

        if frame.ClearAllPoints then
            frame:ClearAllPoints()
        end
        frame:SetPoint("CENTER", anchorButton, "CENTER", 0, 0)

        if entry.closeBtn and not isHover then
            if entry.closeBtn.ClearAllPoints then
                entry.closeBtn:ClearAllPoints()
            end
            entry.closeBtn:SetPoint("CENTER", frame, "CENTER", 0, 0)
            entry.closeBtn:Show()
        end

        if count == 1 then
            local btn = entry.optionButtons[1]
            if btn.ClearAllPoints then
                btn:ClearAllPoints()
            end
            btn:SetPoint("CENTER", frame, "CENTER", math.cos(baseAngle) * arcRadius, 0)
            btn:Show()
        else
            local spread = (count == 2) and (math.pi * 0.42)
                or ((count <= 4) and (math.pi * 0.68) or (math.pi * 0.86))
            local step = spread / (count - 1)
            local startAngle = baseAngle - (spread / 2)
            for i = 1, count do
                local btn = entry.optionButtons[i]
                local angle = startAngle + ((i - 1) * step)
                local ox = math.cos(angle) * arcRadius
                local oy = math.sin(angle) * arcRadius
                if btn.ClearAllPoints then
                    btn:ClearAllPoints()
                end
                btn:SetPoint("CENTER", frame, "CENTER", ox, oy)
                btn:Show()
            end
        end
    end
end

local function LayoutFlyout(entry, count, btnSize)
    local frame = entry.frame
    local anchorButton = entry.anchorButton
    local hostFrame = entry.hostFrame

    if frame.SetFrameStrata then
        frame:SetFrameStrata("DIALOG")
    end
    if frame.SetFrameLevel then
        frame:SetFrameLevel(30)
    end
    for i = 1, count do
        local btn = entry.optionButtons[i]
        if btn.SetFrameStrata then
            btn:SetFrameStrata("DIALOG")
        end
        if btn.SetFrameLevel then
            btn:SetFrameLevel(40)
        end
    end
    if entry.titleText then
        entry.titleText:Hide()
    end
    if entry.closeBtn then
        entry.closeBtn:Hide()
    end
    ResetHitRectInsets(frame)

    local isMini, miniOrient = GetMiniLayout()
    local uiW, uiH = GetScaledViewport(frame)
    local a2m = GetScaleToMenu(anchorButton, frame)
    local h2m = GetScaleToMenu(hostFrame or anchorButton, frame)

    local gap = isMini and ((ns.UI and ns.UI.GetMiniGap and ns.UI.GetMiniGap()) or OPTION_GAP) or 4
    local pad = isMini and ((ns.UI and ns.UI.GetMiniPad and ns.UI.GetMiniPad()) or 4) or 4
    local edgeGap = 3

    local ax = anchorButton.GetCenter and select(1, anchorButton:GetCenter()) or nil
    local ay = anchorButton.GetCenter and select(2, anchorButton:GetCenter()) or nil
    ax = ax and (ax * a2m) or (uiW / 2)
    ay = ay and (ay * a2m) or (uiH / 2)

    if frame.ClearAllPoints then
        frame:ClearAllPoints()
    end

    if isMini and miniOrient ~= "vertical" then
        local hostBottom = ((hostFrame and hostFrame.GetBottom and hostFrame:GetBottom())
            or (anchorButton.GetBottom and anchorButton:GetBottom()) or ay) * h2m
        local hostTop = ((hostFrame and hostFrame.GetTop and hostFrame:GetTop())
            or (anchorButton.GetTop and anchorButton:GetTop()) or ay) * h2m
        local spaceAbove = math.max(0, uiH - hostTop - edgeGap - 6)
        local spaceBelow = math.max(0, hostBottom - edgeGap - 6)
        local fullSpanH = (pad * 2) + (count * btnSize) + ((count - 1) * gap)

        local preferUp = (FlyoutMenu.GetDirection("miniH") ~= "down")
        local openUp = preferUp
        if preferUp and spaceAbove < fullSpanH and spaceBelow > spaceAbove then
            openUp = false
        elseif (not preferUp) and spaceBelow < fullSpanH and spaceAbove > spaceBelow then
            openUp = true
        end

        local availH = openUp and spaceAbove or spaceBelow
        local maxRows = math.max(1, math.floor((availH - (pad * 2) + gap) / (btnSize + gap)))
        local rows = math.min(count, maxRows)
        local cols = math.ceil(count / rows)

        local width = (pad * 2) + (cols * btnSize) + ((cols - 1) * gap)
        local height = (pad * 2) + (rows * btnSize) + ((rows - 1) * gap)
        frame:SetSize(width, height)

        -- Anchor directly to anchorButton so the flyout moves with the bar and stays gapless for hover.
        local bridge = edgeGap + 2
        if openUp then
            frame:SetPoint("BOTTOM", anchorButton, "TOP", 0, edgeGap)
            if frame.SetHitRectInsets then
                frame:SetHitRectInsets(0, 0, 0, -bridge)
            end
        else
            frame:SetPoint("TOP", anchorButton, "BOTTOM", 0, -edgeGap)
            if frame.SetHitRectInsets then
                frame:SetHitRectInsets(0, 0, -bridge, 0)
            end
        end

        for i = 1, count do
            local btn = entry.optionButtons[i]
            local row = (i - 1) % rows
            local col = math.floor((i - 1) / rows)
            local bx = pad + col * (btnSize + gap)
            if btn.ClearAllPoints then
                btn:ClearAllPoints()
            end
            if openUp then
                local by = pad + row * (btnSize + gap)
                btn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", bx, by)
            else
                local by = -(pad + row * (btnSize + gap))
                btn:SetPoint("TOPLEFT", frame, "TOPLEFT", bx, by)
            end
            btn:Show()
        end
    else
        local edgeLeft, edgeRight, preferRight
        if not isMini then
            edgeLeft = ((anchorButton.GetLeft and anchorButton:GetLeft()) or (ax - (btnSize / 2))) * a2m
            edgeRight = ((anchorButton.GetRight and anchorButton:GetRight()) or (ax + (btnSize / 2))) * a2m
            preferRight = (FlyoutMenu.GetDirection("full") == "right")
        else
            edgeLeft = ((hostFrame and hostFrame.GetLeft and hostFrame:GetLeft())
                or (anchorButton.GetLeft and anchorButton:GetLeft()) or ax) * h2m
            edgeRight = ((hostFrame and hostFrame.GetRight and hostFrame:GetRight())
                or (anchorButton.GetRight and anchorButton:GetRight()) or ax) * h2m
            preferRight = (FlyoutMenu.GetDirection("miniV") == "right")
        end

        local spaceRight = math.max(0, uiW - edgeRight - edgeGap - 6)
        local spaceLeft = math.max(0, edgeLeft - edgeGap - 6)
        local fullSpanW = (pad * 2) + (count * btnSize) + ((count - 1) * gap)

        local openRight = preferRight
        if preferRight and spaceRight < fullSpanW and spaceLeft > spaceRight then
            openRight = false
        elseif (not preferRight) and spaceLeft < fullSpanW and spaceRight > spaceLeft then
            openRight = true
        end

        local availW = openRight and spaceRight or spaceLeft
        local maxCols = math.max(1, math.floor((availW - (pad * 2) + gap) / (btnSize + gap)))
        local cols = math.min(count, maxCols)
        local rows = math.ceil(count / cols)

        local width = (pad * 2) + (cols * btnSize) + ((cols - 1) * gap)
        local height = (pad * 2) + (rows * btnSize) + ((rows - 1) * gap)
        frame:SetSize(width, height)

        local bridge = edgeGap + 2
        if openRight then
            frame:SetPoint("LEFT", anchorButton, "RIGHT", edgeGap, 0)
            if frame.SetHitRectInsets then
                frame:SetHitRectInsets(-bridge, 0, 0, 0)
            end
        else
            frame:SetPoint("RIGHT", anchorButton, "LEFT", -edgeGap, 0)
            if frame.SetHitRectInsets then
                frame:SetHitRectInsets(0, -bridge, 0, 0)
            end
        end

        for i = 1, count do
            local btn = entry.optionButtons[i]
            local col = (i - 1) % cols
            local row = math.floor((i - 1) / cols)
            local by = -(pad + row * (btnSize + gap))
            if btn.ClearAllPoints then
                btn:ClearAllPoints()
            end
            if openRight then
                local bx = pad + col * (btnSize + gap)
                btn:SetPoint("TOPLEFT", frame, "TOPLEFT", bx, by)
            else
                local bx = -(pad + col * (btnSize + gap))
                btn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", bx, by)
            end
            btn:Show()
        end
    end
end

local function LayoutExpand(entry, count, btnSize)
    local frame = entry.frame
    local hostFrame = entry.hostFrame or entry.anchorButton
    local title = entry.title or ""

    if frame.SetFrameStrata then
        frame:SetFrameStrata("DIALOG")
    end
    if frame.SetFrameLevel then
        frame:SetFrameLevel(30)
    end
    for i = 1, count do
        local btn = entry.optionButtons[i]
        if btn.SetFrameStrata then
            btn:SetFrameStrata("DIALOG")
        end
        if btn.SetFrameLevel then
            btn:SetFrameLevel(40)
        end
    end
    ResetHitRectInsets(frame)

    local maxPerRow = 6
    local cols = math.min(count, maxPerRow)
    local rows = math.ceil(count / maxPerRow)
    local headerH = 24

    local isMini, miniOrient = GetMiniLayout()
    local uiW, uiH = GetScaledViewport(frame)
    local h2m = GetScaleToMenu(hostFrame, frame)
    local hostWidth = ((hostFrame and hostFrame.GetWidth and hostFrame:GetWidth()) or 252) * h2m
    local neededWidth = (PANEL_PAD * 2) + (cols * btnSize) + ((cols - 1) * OPTION_GAP)
    local width = (isMini and miniOrient == "vertical")
        and math.max(118, neededWidth)
        or math.max(hostWidth, neededWidth)
    local height = headerH + PANEL_PAD + (rows * btnSize) + ((rows - 1) * OPTION_GAP)

    frame:SetSize(width, height)
    if entry.titleText then
        entry.titleText:SetText(title)
        entry.titleText:Show()
    end
    if entry.closeBtn then
        if entry.closeBtn.ClearAllPoints then
            entry.closeBtn:ClearAllPoints()
        end
        entry.closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)
        entry.closeBtn:Show()
    end

    if frame.ClearAllPoints then
        frame:ClearAllPoints()
    end
    if isMini and miniOrient == "vertical" then
        local hostLeft = ((hostFrame and hostFrame.GetLeft and hostFrame:GetLeft()) or 0) * h2m
        local hostRight = ((hostFrame and hostFrame.GetRight and hostFrame:GetRight()) or 0) * h2m
        local preferRight = (FlyoutMenu.GetDirection("miniV") == "right")
        local fitsRight = (hostRight + width + 10) <= uiW
        local fitsLeft = (hostLeft - width - 10) >= 0
        local openRight = preferRight
        if preferRight and (not fitsRight) and fitsLeft then
            openRight = false
        elseif (not preferRight) and (not fitsLeft) and fitsRight then
            openRight = true
        end
        if openRight then
            frame:SetPoint("TOPLEFT", hostFrame, "TOPRIGHT", 4, 0)
            if frame.SetHitRectInsets then
                frame:SetHitRectInsets(-8, 0, 0, 0)
            end
        else
            frame:SetPoint("TOPRIGHT", hostFrame, "TOPLEFT", -4, 0)
            if frame.SetHitRectInsets then
                frame:SetHitRectInsets(0, -8, 0, 0)
            end
        end
    else
        local bottomEdge = ((hostFrame and hostFrame.GetBottom and hostFrame:GetBottom()) or 200) * h2m
        local topEdge = ((hostFrame and hostFrame.GetTop and hostFrame:GetTop()) or (bottomEdge + 50)) * h2m
        local preferUp
        if isMini then
            preferUp = (FlyoutMenu.GetDirection("miniH") ~= "down")
        else
            local hostCenterY = (bottomEdge + topEdge) / 2
            preferUp = hostCenterY < (uiH * 0.5)
        end
        local fitsUp = (topEdge + height + 8) <= uiH
        local fitsDown = (bottomEdge - height - 8) >= 8
        local openUp = preferUp
        if preferUp and (not fitsUp) and fitsDown then
            openUp = false
        elseif (not preferUp) and (not fitsDown) and fitsUp then
            openUp = true
        end
        if openUp then
            frame:SetPoint("BOTTOMLEFT", hostFrame, "TOPLEFT", 0, 4)
            if frame.SetHitRectInsets then
                frame:SetHitRectInsets(0, 0, 0, -8)
            end
        else
            frame:SetPoint("TOPLEFT", hostFrame, "BOTTOMLEFT", 0, -4)
            if frame.SetHitRectInsets then
                frame:SetHitRectInsets(0, 0, -8, 0)
            end
        end
    end

    for i = 1, count do
        local btn = entry.optionButtons[i]
        local col = (i - 1) % maxPerRow
        local row = math.floor((i - 1) / maxPerRow)
        local x = PANEL_PAD + col * (btnSize + OPTION_GAP)
        local y = -(headerH + row * (btnSize + OPTION_GAP))
        if btn.ClearAllPoints then
            btn:ClearAllPoints()
        end
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        btn:Show()
    end
end

local function LayoutSlot(entry)
    if not (entry and entry.frame and entry.anchorButton) or ns.IsInCombat() then
        return
    end
    local count = entry.visibleCount or 0
    if count <= 0 then
        entry.frame:Hide()
        return
    end

    ApplySlotTheme(entry)
    local btnSize, menuScale = GetMenuMetrics()
    if entry.frame.SetScale then
        entry.frame:SetScale(menuScale)
    end
    for i = 1, count do
        local btn = entry.optionButtons[i]
        if btn then
            if btn.SetButtonSize then
                btn:SetButtonSize(btnSize)
            else
                btn:SetSize(btnSize, btnSize)
            end
        end
    end

    local style = GetMenuStyle()
    if style == "flyout" then
        LayoutFlyout(entry, count, btnSize)
    elseif style == "expand" then
        LayoutExpand(entry, count, btnSize)
    else
        LayoutRadial(entry, count, btnSize)
    end
end

function FlyoutMenu.RelayoutAll()
    if ns.IsInCombat() then
        ns.pendingCombatRefresh = true
        return
    end
    SyncHeaderAttributes()
    for _, entry in pairs(slots) do
        if entry.visibleCount and entry.visibleCount > 0 then
            LayoutSlot(entry)
        elseif entry.frame then
            entry.frame:Hide()
        end
    end
end

-- Synchronizes the pre-built secure flyout container for an action button out of combat.
-- Returns true if at least one option is available in the menu, false otherwise.
function FlyoutMenu.SyncButton(anchorButton, hostFrame, menuKey, title, options, onSelect, primarySpellID)
    if not anchorButton or not menuKey then
        return false
    end
    local visibleOptions = FlyoutMenu.FilterOptions(options, primarySpellID, IsHideAssignedEnabled())
    local hasMenu = (#visibleOptions > 0)

    if ns.IsInCombat() then
        ns.pendingCombatRefresh = true
        return hasMenu
    end

    SyncHeaderAttributes()

    if not hasMenu then
        FlyoutMenu.UnbindButton(anchorButton, menuKey)
        return false
    end

    local entry = EnsureSlot(menuKey)
    EnsureAnchorWrapped(anchorButton)

    entry.anchorButton = anchorButton
    entry.hostFrame = hostFrame
    entry.title = title or ""
    entry.visibleCount = #visibleOptions

    if type(SecureHandlerSetFrameRef) == "function" then
        pcall(SecureHandlerSetFrameRef, anchorButton, "md_flyout", entry.frame)
        pcall(SecureHandlerSetFrameRef, entry.frame, "owner", anchorButton)
    elseif entry.frame.SetFrameRef then
        pcall(entry.frame.SetFrameRef, entry.frame, "owner", anchorButton)
    end

    local btnSize = select(1, GetMenuMetrics())

    for i = 1, #entry.optionButtons do
        entry.optionButtons[i]:Hide()
    end

    for i = 1, #visibleOptions do
        local opt = visibleOptions[i]
        local btn = EnsureOptionButton(entry, i)
        if btn.SetButtonSize then
            btn:SetButtonSize(btnSize)
        else
            btn:SetSize(btnSize, btnSize)
        end

        local isSelectOnly = (opt.selectOnly == true)
        local isMacroAction = (not isSelectOnly) and (type(opt.macrotext) == "string" and opt.macrotext ~= "")
        local isItemAction = (not isSelectOnly) and (not isMacroAction) and (opt.itemID ~= nil)
        local isLearned = (opt.learned ~= false) and ((opt.spellID ~= nil) or isItemAction or isMacroAction)
        local isActionable = isLearned or isSelectOnly

        if isMacroAction and btn.SetMacroAction then
            btn:SetMacroAction(opt.macrotext, opt.iconTexture, opt.iconSpellID, opt.itemID)
        elseif isItemAction and btn.SetItemAction then
            btn:SetItemAction(opt.itemID, opt.targetSlot, opt.iconTexture)
        else
            btn:SetSpellAction(
                (isLearned and not isItemAction and not isMacroAction) and opt.spellID or nil,
                opt.unit,
                opt.iconSpellID or opt.spellID,
                opt.iconTexture
            )
            if isSelectOnly and opt.itemID then
                btn.currentItemID = opt.itemID
            end
        end
        if isSelectOnly and opt.desaturate ~= true and btn.icon and btn.icon.SetDesaturated then
            btn.icon:SetDesaturated(false)
        end
        if btn.SetTopBadge then
            btn:SetTopBadge(opt.shortLabel or "")
        end
        if btn.SetBadge then
            btn:SetBadge(opt.badge or "")
        end
        if btn.SetHasMenu then
            btn:SetHasMenu(false)
        end

        if btn.SetBorderState then
            if not isActionable then
                btn:SetBorderState("disabled")
            elseif opt.selected then
                btn:SetBorderState("selected")
            else
                btn:SetBorderState("normal")
            end
        end

        btn.onLeftPostClick = function()
            if not isActionable then
                return
            end
            -- During combat: keep the spell cast purely situational without mutating the
            -- default slot assignment or calling protected MultiCast APIs.
            if ns.IsInCombat() then
                if ns.RequestRefresh then
                    ns.RequestRefresh("FLYOUT_COMBAT_CAST")
                end
                return
            end
            if type(onSelect) == "function" then
                onSelect(opt, not isSelectOnly)
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(0.05, function()
                    FlyoutMenu.Hide()
                    if ns.RequestRefresh then
                        ns.RequestRefresh("FLYOUT_CAST")
                    end
                end)
            else
                FlyoutMenu.Hide()
                if ns.RequestRefresh then
                    ns.RequestRefresh("FLYOUT_CAST")
                end
            end
        end

        btn.onRightClick = function()
            if not isActionable then
                return
            end
            if ns.IsInCombat() then
                ns.Print(L.COMBAT_BLOCKED)
                return
            end
            if type(onSelect) == "function" then
                onSelect(opt, false)
            end
            FlyoutMenu.Hide()
            if ns.RequestRefresh then
                ns.RequestRefresh("FLYOUT_SELECT")
            end
        end

        btn.tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if opt.label then
                tooltip:AddLine(opt.label, 0.90, 0.94, 1.0)
            end
            if opt.extraLine then
                tooltip:AddLine(opt.extraLine, 0.78, 0.85, 0.95)
            end
            if isSelectOnly then
                tooltip:AddLine(L.TIP_FLYOUT_SELECT_ONLY, 0.60, 0.90, 0.65)
            elseif isLearned then
                if ns.IsInCombat() then
                    tooltip:AddLine(L.TIP_FLYOUT_COMBAT_CAST, 0.60, 0.90, 0.65)
                else
                    tooltip:AddLine(L.TIP_FLYOUT_ACTIONS, 0.60, 0.90, 0.65)
                end
            else
                tooltip:AddLine(L.LABEL_NOT_LEARNED, 0.90, 0.40, 0.40)
            end
        end
    end

    if entry.frame.SetAttribute then
        entry.frame:SetAttribute("md_count", #visibleOptions)
        entry.frame:SetAttribute("md_enabled", true)
    end

    LayoutSlot(entry)
    return true
end

function FlyoutMenu.UnbindButton(_, menuKey)
    if ns.IsInCombat() then
        ns.pendingCombatRefresh = true
        return
    end
    local entry = menuKey and slots[menuKey] or nil
    if entry and entry.frame then
        entry.visibleCount = 0
        if entry.frame.SetAttribute then
            entry.frame:SetAttribute("md_count", 0)
            entry.frame:SetAttribute("md_enabled", false)
        end
        entry.frame:Hide()
    end
end

-- Legacy/manual toggle helper (out of combat); in combat, SecureHandler wrappers
-- handle opening/closing directly without calling insecure Lua.
function FlyoutMenu.Toggle(anchorButton, hostFrame, menuKey, title, options, onSelect, primarySpellID)
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    if type(options) ~= "table" or #options == 0 then
        return
    end

    if FlyoutMenu.IsOpenFor(menuKey) then
        FlyoutMenu.Hide()
        return
    end

    FlyoutMenu.Hide()
    local hasMenu = FlyoutMenu.SyncButton(anchorButton, hostFrame, menuKey, title, options, onSelect, primarySpellID)
    if hasMenu and slots[menuKey] and slots[menuKey].frame then
        slots[menuKey].frame:Show()
    end
end

function FlyoutMenu.Init()
    EnsureSecureHeader()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyAllThemes)
    end
end
