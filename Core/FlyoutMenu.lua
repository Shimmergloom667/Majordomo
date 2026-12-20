local _, ns = ...
local L = ns.L

local FlyoutMenu = {}
ns.FlyoutMenu = FlyoutMenu

local OPTION_BTN_SIZE = 34
local OPTION_GAP = 6
local PANEL_PAD = 8

local menuFrame = nil
local panelBgFrame = nil
local titleText = nil
local closeBtn = nil
local optionButtons = {}
local activeKey = nil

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

function FlyoutMenu.SetStyle(style, announce)
    if style ~= "radial" and style ~= "flyout" and style ~= "expand" then
        return
    end
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.menuStyle = style
    FlyoutMenu.Hide()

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

local function ApplyMenuTheme()
    if not menuFrame then
        return
    end
    local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
    if not p then
        return
    end

    if panelBgFrame then
        ns.Theme.ApplyDualBackdrop(panelBgFrame, true)
        if GetMenuStyle() == "radial" then
            panelBgFrame:Hide()
        else
            panelBgFrame:Show()
        end
    end

    if titleText then
        titleText:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        ns.Theme.ApplyFont(titleText, 11)
    end
    if closeBtn then
        ns.Theme.PaintThemedButton(closeBtn, false, false)
    end
    for i = 1, #optionButtons do
        if optionButtons[i].ApplyTheme then
            optionButtons[i]:ApplyTheme()
        end
    end
end

local function EnsureMenuFrame()
    if menuFrame then
        return menuFrame
    end

    local frame = CreateFrame("Frame", "MajordomoFlyoutFrame", UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(30)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)
    frame:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "MajordomoFlyoutFrame")
    end

    panelBgFrame = CreateFrame("Frame", nil, frame)
    panelBgFrame:SetAllPoints(frame)
    panelBgFrame:SetFrameLevel(frame:GetFrameLevel())
    panelBgFrame:EnableMouse(true)

    local fgOverlay = CreateFrame("Frame", nil, frame)
    fgOverlay:SetAllPoints(frame)
    fgOverlay:SetFrameLevel(frame:GetFrameLevel() + 10)

    titleText = fgOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleText:SetPoint("TOPLEFT", fgOverlay, "TOPLEFT", 10, -7)
    titleText:SetJustifyH("LEFT")

    local cb = ns.Theme.CreateThemedButton(fgOverlay, 18, 18, "X", function()
        FlyoutMenu.Hide()
    end)
    -- Allow both left-click and right-click to close the selection menu intuitively.
    cb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    cb:SetPoint("TOPRIGHT", fgOverlay, "TOPRIGHT", -5, -5)
    closeBtn = cb

    menuFrame = frame
    ApplyMenuTheme()
    return frame
end

local function EnsureOptionButton(index)
    if optionButtons[index] then
        return optionButtons[index]
    end
    local frame = EnsureMenuFrame()
    local btn = ns.SecureButtons.CreateActionButton(frame, "MajordomoFlyoutOption" .. index, OPTION_BTN_SIZE)
    btn:SetFrameLevel(frame:GetFrameLevel() + 10)
    optionButtons[index] = btn
    return btn
end

function FlyoutMenu.Hide()
    if not menuFrame or not menuFrame:IsShown() then
        activeKey = nil
        return
    end
    if ns.IsInCombat() then
        return
    end
    menuFrame:Hide()
    for i = 1, #optionButtons do
        optionButtons[i]:Hide()
    end
    activeKey = nil
end

function FlyoutMenu.IsOpenFor(key)
    return menuFrame and menuFrame:IsShown() and activeKey == key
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

local function LayoutRadial(anchorButton, _, count)
    local frame = menuFrame
    titleText:Hide()

    local isMini, miniOrient, miniCols = GetMiniLayout()
    local useSideFan = (not isMini) or (miniOrient == "vertical" and miniCols <= 1)
    local uiW = UIParent:GetWidth() or 1280
    local uiH = UIParent:GetHeight() or 720

    local radius = 44
    if count >= 4 and count <= 6 then
        radius = 54
    elseif count >= 7 then
        radius = 66
    end

    local diameter = (radius * 2) + OPTION_BTN_SIZE + 14
    frame:SetSize(diameter, diameter)

    local ax, ay = anchorButton:GetCenter()
    local cx, cy = ax or (uiW / 2), ay or (uiH / 2)

    if not useSideFan then
        -- Compact horizontal (or multi-column) mini-bar: radial ring directly centered on the clicked icon.
        local half = diameter / 2
        cx = math.max(half + 6, math.min(uiW - half - 6, cx))
        cy = math.max(half + 6, math.min(uiH - half - 6, cy))
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)

        closeBtn:ClearAllPoints()
        closeBtn:SetPoint("CENTER", frame, "CENTER", 0, 0)
        closeBtn:Show()

        for i = 1, count do
            local btn = optionButtons[i]
            local angle = (math.pi / 2) - ((i - 1) * (2 * math.pi / count))
            local ox = math.cos(angle) * radius
            local oy = math.sin(angle) * radius
            btn:ClearAllPoints()
            btn:SetPoint("CENTER", frame, "CENTER", ox, oy)
            btn:Show()
        end
    else
        -- Full vertical window: keep X centered right on the clicked icon and fan outward to the left
        -- (minimal mouse travel, zero overlap with neighbor icons or row text; flips right at left screen edge).
        local arcRadius = 46
        if count >= 4 and count <= 6 then
            arcRadius = 54
        elseif count >= 7 then
            arcRadius = 64
        end

        local fanDiameter = (arcRadius * 2) + OPTION_BTN_SIZE + 14
        frame:SetSize(fanDiameter, fanDiameter)

        local openLeft = (ax - arcRadius - (OPTION_BTN_SIZE / 2) - 8) >= 0
        local baseAngle = openLeft and math.pi or 0

        local halfH = fanDiameter / 2
        local clampedY = math.max(halfH + 6, math.min(uiH - halfH - 6, cy))

        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, clampedY)

        closeBtn:ClearAllPoints()
        closeBtn:SetPoint("CENTER", frame, "CENTER", 0, 0)
        closeBtn:Show()

        if count == 1 then
            local btn = optionButtons[1]
            btn:ClearAllPoints()
            btn:SetPoint("CENTER", frame, "CENTER", math.cos(baseAngle) * arcRadius, 0)
            btn:Show()
        else
            local spread = (count == 2) and (math.pi * 0.42)
                or ((count <= 4) and (math.pi * 0.68) or (math.pi * 0.86))
            local step = spread / (count - 1)
            local startAngle = baseAngle - (spread / 2)
            for i = 1, count do
                local btn = optionButtons[i]
                local angle = startAngle + ((i - 1) * step)
                local ox = math.cos(angle) * arcRadius
                local oy = math.sin(angle) * arcRadius
                btn:ClearAllPoints()
                btn:SetPoint("CENTER", frame, "CENTER", ox, oy)
                btn:Show()
            end
        end
    end
end

local function LayoutFlyout(anchorButton, hostFrame, count, title)
    local frame = menuFrame
    local maxPerRow = 6
    local cols = math.min(count, maxPerRow)
    local rows = math.ceil(count / maxPerRow)
    local headerH = 24

    local width = (PANEL_PAD * 2) + (cols * OPTION_BTN_SIZE) + ((cols - 1) * OPTION_GAP)
    local height = headerH + PANEL_PAD + (rows * OPTION_BTN_SIZE) + ((rows - 1) * OPTION_GAP)
    width = math.max(width, 118)

    frame:SetSize(width, height)
    titleText:SetText(title or "")
    titleText:Show()
    closeBtn:ClearAllPoints()
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)
    closeBtn:Show()

    local isMini, miniOrient = GetMiniLayout()
    local uiW = UIParent:GetWidth() or 1280

    frame:ClearAllPoints()
    if isMini and miniOrient ~= "vertical" then
        -- Horizontal mini-bar (single or multi-row): dock outside hostFrame's bottom/top edge aligned to the clicked icon.
        local anchorLeft = anchorButton:GetLeft() or ((hostFrame and hostFrame:GetLeft()) or 0)
        local x = math.max(6, math.min(uiW - width - 6, anchorLeft - PANEL_PAD))
        local hostBottom = (hostFrame and hostFrame:GetBottom()) or (anchorButton:GetBottom() or 200)
        local hostTop = (hostFrame and hostFrame:GetTop()) or (anchorButton:GetTop() or 200)
        if (hostBottom - height - 6) >= 6 then
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, hostBottom - 4)
        else
            frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, hostTop + 4)
        end
    else
        -- Full window or vertical mini-bar: dock outside the right (or left) edge at the button's vertical level.
        local hostRight = (hostFrame and hostFrame:GetRight()) or (anchorButton:GetRight() or 0)
        local _, anchorCenterY = anchorButton:GetCenter()
        local hostTopY = hostFrame and hostFrame:GetTop() or nil
        local yOff = 0
        if anchorCenterY and hostTopY then
            yOff = anchorCenterY - hostTopY + (height / 2)
        end
        if (hostRight + width + 10) <= uiW then
            frame:SetPoint("TOPLEFT", hostFrame or anchorButton, "TOPRIGHT", 4, yOff)
        else
            frame:SetPoint("TOPRIGHT", hostFrame or anchorButton, "TOPLEFT", -4, yOff)
        end
    end

    for i = 1, count do
        local btn = optionButtons[i]
        local col = (i - 1) % maxPerRow
        local row = math.floor((i - 1) / maxPerRow)
        local x = PANEL_PAD + col * (OPTION_BTN_SIZE + OPTION_GAP)
        local y = -(headerH + row * (OPTION_BTN_SIZE + OPTION_GAP))
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        btn:Show()
    end
end

local function LayoutExpand(hostFrame, count, title)
    local frame = menuFrame
    local maxPerRow = 6
    local cols = math.min(count, maxPerRow)
    local rows = math.ceil(count / maxPerRow)
    local headerH = 24

    local isMini, miniOrient = GetMiniLayout()
    local uiW = UIParent:GetWidth() or 1280
    local hostWidth = (hostFrame and hostFrame:GetWidth()) or 252
    local neededWidth = (PANEL_PAD * 2) + (cols * OPTION_BTN_SIZE) + ((cols - 1) * OPTION_GAP)
    local width = (isMini and miniOrient == "vertical")
        and math.max(118, neededWidth)
        or math.max(hostWidth, neededWidth)
    local height = headerH + PANEL_PAD + (rows * OPTION_BTN_SIZE) + ((rows - 1) * OPTION_GAP)

    frame:SetSize(width, height)
    titleText:SetText(title or "")
    titleText:Show()
    closeBtn:ClearAllPoints()
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)
    closeBtn:Show()

    frame:ClearAllPoints()
    if isMini and miniOrient == "vertical" then
        local hostRight = (hostFrame and hostFrame:GetRight()) or 0
        if (hostRight + width + 10) <= uiW then
            frame:SetPoint("TOPLEFT", hostFrame, "TOPRIGHT", 4, 0)
        else
            frame:SetPoint("TOPRIGHT", hostFrame, "TOPLEFT", -4, 0)
        end
    else
        local bottomEdge = (hostFrame and hostFrame:GetBottom()) or 200
        if (bottomEdge - height - 8) >= 8 then
            frame:SetPoint("TOPLEFT", hostFrame, "BOTTOMLEFT", 0, -4)
        else
            frame:SetPoint("BOTTOMLEFT", hostFrame, "TOPLEFT", 0, 4)
        end
    end

    for i = 1, count do
        local btn = optionButtons[i]
        local col = (i - 1) % maxPerRow
        local row = math.floor((i - 1) / maxPerRow)
        local x = PANEL_PAD + col * (OPTION_BTN_SIZE + OPTION_GAP)
        local y = -(headerH + row * (OPTION_BTN_SIZE + OPTION_GAP))
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        btn:Show()
    end
end

function FlyoutMenu.Toggle(anchorButton, hostFrame, menuKey, title, options, onSelect)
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

    EnsureMenuFrame()
    ApplyMenuTheme()

    for i = 1, #optionButtons do
        optionButtons[i]:Hide()
    end

    for i = 1, #options do
        local opt = options[i]
        local btn = EnsureOptionButton(i)
        local isSelectOnly = (opt.selectOnly == true)
        local isLearned = (opt.learned ~= false) and (opt.spellID ~= nil)
        local isActionable = isLearned or isSelectOnly
        btn:SetSpellAction(isLearned and opt.spellID or nil, opt.unit, opt.iconSpellID or opt.spellID)
        if isSelectOnly and opt.desaturate ~= true then
            btn.icon:SetDesaturated(false)
        end
        btn:SetTopBadge(opt.shortLabel or "")
        btn:SetBadge(opt.badge or "")
        btn:SetHasMenu(false)

        if not isActionable then
            btn:SetBorderState("disabled")
        elseif opt.selected then
            btn:SetBorderState("selected")
        else
            btn:SetBorderState("normal")
        end

        btn.onLeftPostClick = function()
            if not isActionable then
                return
            end
            if type(onSelect) == "function" then
                onSelect(opt, not isSelectOnly)
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(0.05, function()
                    FlyoutMenu.Hide()
                    ns.RequestRefresh("FLYOUT_CAST")
                end)
            else
                FlyoutMenu.Hide()
                ns.RequestRefresh("FLYOUT_CAST")
            end
        end

        btn.onRightClick = function()
            if not isActionable then
                return
            end
            if type(onSelect) == "function" then
                onSelect(opt, false)
            end
            FlyoutMenu.Hide()
            ns.RequestRefresh("FLYOUT_SELECT")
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
                tooltip:AddLine(L.TIP_FLYOUT_ACTIONS, 0.60, 0.90, 0.65)
            else
                tooltip:AddLine(L.LABEL_NOT_LEARNED, 0.90, 0.40, 0.40)
            end
        end
    end

    local style = GetMenuStyle()
    if style == "flyout" then
        LayoutFlyout(anchorButton, hostFrame, #options, title)
    elseif style == "expand" then
        LayoutExpand(hostFrame or anchorButton, #options, title)
    else
        LayoutRadial(anchorButton, hostFrame, #options)
    end

    activeKey = menuKey
    menuFrame:Show()
end

function FlyoutMenu.Init()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyMenuTheme)
    end
end
