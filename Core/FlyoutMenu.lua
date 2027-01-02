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

local function LayoutRadial(anchorButton, _, count, btnSize)
    local frame = menuFrame
    titleText:Hide()

    local isMini, miniOrient, miniCols = GetMiniLayout()
    local useSideFan = (not isMini) or (miniOrient == "vertical" and miniCols <= 1)
    local uiW, uiH = GetScaledViewport(frame)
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

    local ax, ay = anchorButton:GetCenter()
    local a2m = GetScaleToMenu(anchorButton, frame)
    ax = ax and (ax * a2m) or nil
    ay = ay and (ay * a2m) or nil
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

local function LayoutFlyout(anchorButton, hostFrame, count, _, btnSize)
    local frame = menuFrame
    -- Compact linear flyout without title bar or close button (matches Blizzard ActionBar flyouts).
    titleText:Hide()
    closeBtn:Hide()

    local isMini, miniOrient = GetMiniLayout()
    local uiW, uiH = GetScaledViewport(frame)
    local a2m = GetScaleToMenu(anchorButton, frame)
    local h2m = GetScaleToMenu(hostFrame or anchorButton, frame)

    local gap = isMini and ((ns.UI and ns.UI.GetMiniGap and ns.UI.GetMiniGap()) or OPTION_GAP) or 4
    local pad = isMini and ((ns.UI and ns.UI.GetMiniPad and ns.UI.GetMiniPad()) or 4) or 4
    local edgeGap = 3

    local ax, ay = anchorButton:GetCenter()
    ax = ax and (ax * a2m) or (uiW / 2)
    ay = ay and (ay * a2m) or (uiH / 2)

    frame:ClearAllPoints()

    if isMini and miniOrient ~= "vertical" then
        -- Horizontal mini-bar: expand vertically (straight column) out of the clicked icon.
        local hostBottom = ((hostFrame and hostFrame:GetBottom()) or (anchorButton:GetBottom() or ay)) * h2m
        local hostTop = ((hostFrame and hostFrame:GetTop()) or (anchorButton:GetTop() or ay)) * h2m
        local spaceAbove = math.max(0, uiH - hostTop - edgeGap - 6)
        local spaceBelow = math.max(0, hostBottom - edgeGap - 6)
        local fullSpanH = (pad * 2) + (count * btnSize) + ((count - 1) * gap)

        -- Prefer configured direction (default: up), flipping if clipped by the screen edge.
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

        local x = math.max(6, math.min(uiW - width - 6, ax - (width / 2)))
        if openUp then
            frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, hostTop + edgeGap)
        else
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, hostBottom - edgeGap)
        end

        for i = 1, count do
            local btn = optionButtons[i]
            local row = (i - 1) % rows
            local col = math.floor((i - 1) / rows)
            local bx = pad + col * (btnSize + gap)
            btn:ClearAllPoints()
            if openUp then
                -- Option 1 sits closest to the anchor button at the bottom and grows upward.
                local by = pad + row * (btnSize + gap)
                btn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", bx, by)
            else
                -- Option 1 sits closest to the anchor button at the top and grows downward.
                local by = -(pad + row * (btnSize + gap))
                btn:SetPoint("TOPLEFT", frame, "TOPLEFT", bx, by)
            end
            btn:Show()
        end
    else
        -- Full window: dock directly against the clicked icon (default left; right may overlay window).
        -- Vertical mini-bar: dock outside hostFrame's left/right edge (default left).
        local edgeLeft, edgeRight, preferRight
        if not isMini then
            edgeLeft = (anchorButton:GetLeft() or (ax - (btnSize / 2))) * a2m
            edgeRight = (anchorButton:GetRight() or (ax + (btnSize / 2))) * a2m
            preferRight = (FlyoutMenu.GetDirection("full") == "right")
        else
            edgeLeft = ((hostFrame and hostFrame:GetLeft()) or (anchorButton:GetLeft() or ax)) * h2m
            edgeRight = ((hostFrame and hostFrame:GetRight()) or (anchorButton:GetRight() or ax)) * h2m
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

        local y = math.max(6, math.min(uiH - height - 6, ay - (height / 2)))
        if openRight then
            frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", edgeRight + edgeGap, y)
        else
            frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", edgeLeft - edgeGap, y)
        end

        for i = 1, count do
            local btn = optionButtons[i]
            local col = (i - 1) % cols
            local row = math.floor((i - 1) / cols)
            local by = -(pad + row * (btnSize + gap))
            btn:ClearAllPoints()
            if openRight then
                -- Option 1 sits closest to the anchor button on the left and grows rightward.
                local bx = pad + col * (btnSize + gap)
                btn:SetPoint("TOPLEFT", frame, "TOPLEFT", bx, by)
            else
                -- Option 1 sits closest to the anchor button on the right and grows leftward.
                local bx = -(pad + col * (btnSize + gap))
                btn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", bx, by)
            end
            btn:Show()
        end
    end
end

local function LayoutExpand(hostFrame, count, title, btnSize)
    local frame = menuFrame
    local maxPerRow = 6
    local cols = math.min(count, maxPerRow)
    local rows = math.ceil(count / maxPerRow)
    local headerH = 24

    local isMini, miniOrient = GetMiniLayout()
    local uiW, uiH = GetScaledViewport(frame)
    local h2m = GetScaleToMenu(hostFrame, frame)
    local hostWidth = ((hostFrame and hostFrame:GetWidth()) or 252) * h2m
    local neededWidth = (PANEL_PAD * 2) + (cols * btnSize) + ((cols - 1) * OPTION_GAP)
    local width = (isMini and miniOrient == "vertical")
        and math.max(118, neededWidth)
        or math.max(hostWidth, neededWidth)
    local height = headerH + PANEL_PAD + (rows * btnSize) + ((rows - 1) * OPTION_GAP)

    frame:SetSize(width, height)
    titleText:SetText(title or "")
    titleText:Show()
    closeBtn:ClearAllPoints()
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)
    closeBtn:Show()

    frame:ClearAllPoints()
    if isMini and miniOrient == "vertical" then
        local hostLeft = ((hostFrame and hostFrame:GetLeft()) or 0) * h2m
        local hostRight = ((hostFrame and hostFrame:GetRight()) or 0) * h2m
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
        else
            frame:SetPoint("TOPRIGHT", hostFrame, "TOPLEFT", -4, 0)
        end
    else
        local bottomEdge = ((hostFrame and hostFrame:GetBottom()) or 200) * h2m
        local topEdge = ((hostFrame and hostFrame:GetTop()) or (bottomEdge + 50)) * h2m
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
        else
            frame:SetPoint("TOPLEFT", hostFrame, "BOTTOMLEFT", 0, -4)
        end
    end

    for i = 1, count do
        local btn = optionButtons[i]
        local col = (i - 1) % maxPerRow
        local row = math.floor((i - 1) / maxPerRow)
        local x = PANEL_PAD + col * (btnSize + OPTION_GAP)
        local y = -(headerH + row * (btnSize + OPTION_GAP))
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

    local btnSize, menuScale = GetMenuMetrics()
    if menuFrame.SetScale then
        menuFrame:SetScale(menuScale)
    end

    for i = 1, #optionButtons do
        optionButtons[i]:Hide()
    end

    for i = 1, #options do
        local opt = options[i]
        local btn = EnsureOptionButton(i)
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
        LayoutFlyout(anchorButton, hostFrame, #options, title, btnSize)
    elseif style == "expand" then
        LayoutExpand(hostFrame or anchorButton, #options, title, btnSize)
    else
        LayoutRadial(anchorButton, hostFrame, #options, btnSize)
    end

    activeKey = menuKey
    menuFrame:Show()
end

function FlyoutMenu.Init()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyMenuTheme)
    end
end
