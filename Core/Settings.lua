local _, ns = ...
local L = ns.L

local Settings = {}
ns.Settings = Settings

local PANEL_WIDTH = 340
local CONTENT_PAD = 14
local CONTENT_WIDTH = PANEL_WIDTH - (CONTENT_PAD * 2)

local settingsFrame = nil
local headerBar = nil
local headerBg = nil
local headerSep = nil
local titleFS = nil
local closeHeaderBtn = nil
local sectionLabels = {}
local themeButtons = {}
local menuButtons = {}
local menuDirContainer = nil
local menuDirMiniLbl = nil
local menuDirMiniBtnA = nil
local menuDirMiniBtnB = nil
local menuDirFullLbl = nil
local menuDirFullBtnL = nil
local menuDirFullBtnR = nil
local lowerSection = nil
local lowerSectionHeight = 0
local menuDirStartY = 0
local orientButtons = {}
local thresholdButtons = {}
local resetLayoutBtn = nil
local wrapSlider = nil
local sizeSlider = nil
local gapSlider = nil
local padSlider = nil
local scaleSlider = nil
local allSliders = {}
local minimapBtnChk = nil
local autoTradeChk = nil
local autoTradeNonGroupChk = nil
local threshLbl = nil
local resetBtn = nil
local closeFooterBtn = nil

local function ApplySettingsTheme()
    if not settingsFrame then
        return
    end
    local p = ns.Theme.GetPalette()
    ns.Theme.ApplyBackdrop(settingsFrame, {
        isPopup = true,
        blizzChrome = true,
        title = L.SETTINGS_TITLE,
        onClose = function()
            settingsFrame:Hide()
        end,
    })

    local useBlizzHeader = p.isBlizzard
    local inset = useBlizzHeader and 4 or (p.inset or 2)
    if headerBar then
        headerBar:ClearAllPoints()
        headerBar:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", inset, -inset)
        headerBar:SetPoint("TOPRIGHT", settingsFrame, "TOPRIGHT", -inset, -inset)
        if useBlizzHeader then
            headerBar:Hide()
        else
            headerBar:Show()
        end
    end
    if headerBg then
        headerBg:SetColorTexture(p.headerBg[1], p.headerBg[2], p.headerBg[3], p.headerBg[4])
    end
    if headerSep then
        headerSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], p.sep[4])
    end
    if titleFS then
        titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(titleFS, 12)
    end
    if closeHeaderBtn then
        ns.Theme.PaintThemedButton(closeHeaderBtn, false, false)
    end
    for i = 1, #sectionLabels do
        sectionLabels[i]:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        ns.Theme.ApplyFont(sectionLabels[i], 11)
    end
    if resetLayoutBtn then
        ns.Theme.PaintThemedButton(resetLayoutBtn, false, false)
    end
    if menuDirMiniLbl then
        menuDirMiniLbl:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(menuDirMiniLbl, 11)
    end
    if menuDirFullLbl then
        menuDirFullLbl:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(menuDirFullLbl, 11)
    end
    for i = 1, #allSliders do
        ns.Theme.PaintThemedSlider(allSliders[i])
    end
    if threshLbl then
        threshLbl:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(threshLbl, 11)
    end

    if minimapBtnChk then
        ns.Theme.PaintThemedCheckbox(minimapBtnChk)
    end
    if autoTradeChk then
        ns.Theme.PaintThemedCheckbox(autoTradeChk)
    end
    if autoTradeNonGroupChk then
        ns.Theme.PaintThemedCheckbox(autoTradeNonGroupChk)
    end
    ns.Theme.PaintThemedButton(resetBtn, false, false)
    ns.Theme.PaintThemedButton(closeFooterBtn, false, false)

    Settings.Refresh()
end

local function UpdateDynamicLayout(showMenuDirs)
    if not (settingsFrame and menuDirContainer and lowerSection) then
        return
    end
    if showMenuDirs then
        menuDirContainer:Show()
    else
        menuDirContainer:Hide()
    end
    local lowerY = showMenuDirs and (menuDirStartY - 54) or (menuDirStartY - 6)
    lowerSection:ClearAllPoints()
    lowerSection:SetPoint("TOPLEFT", lowerSection:GetParent(), "TOPLEFT", 0, lowerY)
    lowerSection:SetPoint("TOPRIGHT", lowerSection:GetParent(), "TOPRIGHT", 0, lowerY)
    settingsFrame:SetHeight(math.abs(lowerY) + lowerSectionHeight + 54)
end

function Settings.Refresh()
    if not settingsFrame then
        return
    end
    local selectedTheme = ns.Theme.GetSelectedTheme()
    local euiAvail = ns.Theme.IsEllesmereAvailable()

    for id, btn in pairs(themeButtons) do
        local disabled = (id == "ellesmere") and (not euiAvail)
        ns.Theme.PaintThemedButton(btn, selectedTheme == id, disabled)
    end

    local selectedMenu = ns.FlyoutMenu and ns.FlyoutMenu.GetStyle and ns.FlyoutMenu.GetStyle() or "radial"
    for id, btn in pairs(menuButtons) do
        ns.Theme.PaintThemedButton(btn, selectedMenu == id, false)
    end
    UpdateDynamicLayout(selectedMenu == "flyout")

    local selectedOrient = (ns.UI and ns.UI.GetMiniOrientation and ns.UI.GetMiniOrientation()) or "horizontal"
    for id, btn in pairs(orientButtons) do
        ns.Theme.PaintThemedButton(btn, selectedOrient == id, false)
    end

    if menuDirMiniBtnA and menuDirMiniBtnB and ns.FlyoutMenu and ns.FlyoutMenu.GetDirection then
        if selectedOrient == "vertical" then
            local dirV = ns.FlyoutMenu.GetDirection("miniV")
            menuDirMiniBtnA:SetText(L.DIR_LEFT)
            menuDirMiniBtnB:SetText(L.DIR_RIGHT)
            ns.Theme.PaintThemedButton(menuDirMiniBtnA, dirV == "left", false)
            ns.Theme.PaintThemedButton(menuDirMiniBtnB, dirV == "right", false)
        else
            local dirH = ns.FlyoutMenu.GetDirection("miniH")
            menuDirMiniBtnA:SetText(L.DIR_UP)
            menuDirMiniBtnB:SetText(L.DIR_DOWN)
            ns.Theme.PaintThemedButton(menuDirMiniBtnA, dirH == "up", false)
            ns.Theme.PaintThemedButton(menuDirMiniBtnB, dirH == "down", false)
        end
    end
    if menuDirFullBtnL and menuDirFullBtnR and ns.FlyoutMenu and ns.FlyoutMenu.GetDirection then
        local dirF = ns.FlyoutMenu.GetDirection("full")
        ns.Theme.PaintThemedButton(menuDirFullBtnL, dirF == "left", false)
        ns.Theme.PaintThemedButton(menuDirFullBtnR, dirF == "right", false)
    end

    local wrapVal = (ns.UI and ns.UI.GetMiniMaxPerLine and ns.UI.GetMiniMaxPerLine()) or 0
    if wrapSlider then
        wrapSlider:SetLabel((selectedOrient == "vertical") and L.BAR_MAX_PER_COL or L.BAR_MAX_PER_ROW)
        wrapSlider:SetValue(wrapVal)
    end
    if sizeSlider and ns.UI and ns.UI.GetMiniButtonSize then
        sizeSlider:SetValue(ns.UI.GetMiniButtonSize())
    end
    if gapSlider and ns.UI and ns.UI.GetMiniGap then
        gapSlider:SetValue(ns.UI.GetMiniGap())
    end
    if padSlider and ns.UI and ns.UI.GetMiniPad then
        padSlider:SetValue(ns.UI.GetMiniPad())
    end
    if scaleSlider and ns.UI and ns.UI.GetFullScalePercent then
        scaleSlider:SetValue(ns.UI.GetFullScalePercent())
    end
    if minimapBtnChk and ns.MinimapButton and ns.MinimapButton.IsShown then
        minimapBtnChk:SetChecked(ns.MinimapButton.IsShown())
    end

    local threshold = (ns.db and ns.db.buffRefreshThreshold) or 300
    for secs, btn in pairs(thresholdButtons) do
        ns.Theme.PaintThemedButton(btn, threshold == secs, false)
    end

    local cfg = ns.activeModule and ns.activeModule.GetTradeConfig and ns.activeModule.GetTradeConfig(ns)
    if autoTradeChk then
        autoTradeChk:SetChecked(cfg and cfg.autoTradeEnabled and true or false)
    end
    if autoTradeNonGroupChk then
        autoTradeNonGroupChk:SetChecked(cfg and cfg.allowNonGroupTrade and true or false)
    end
end

local function EnsureSettingsFrame()
    if settingsFrame then
        return settingsFrame
    end

    local hasTrade = ns.activeModule and type(ns.activeModule.GetTradeConfig) == "function"
    local frame = CreateFrame("Frame", "MajordomoSettingsFrame", UIParent)
    frame:SetSize(PANEL_WIDTH, 320)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(20)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "MajordomoSettingsFrame")
    end

    -- Content container sits above dual background layers.
    local content = CreateFrame("Frame", nil, frame)
    content:SetAllPoints(frame)
    content:SetFrameLevel(frame:GetFrameLevel() + 5)

    -- Header
    headerBar = CreateFrame("Frame", nil, content)
    headerBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    headerBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    headerBar:SetHeight(24)

    headerBg = headerBar:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints()

    headerSep = headerBar:CreateTexture(nil, "ARTWORK")
    headerSep:SetPoint("BOTTOMLEFT", headerBar, "BOTTOMLEFT", 0, 0)
    headerSep:SetPoint("BOTTOMRIGHT", headerBar, "BOTTOMRIGHT", 0, 0)
    headerSep:SetHeight(1)

    titleFS = headerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    titleFS:SetPoint("LEFT", headerBar, "LEFT", 10, 0)
    titleFS:SetText(L.SETTINGS_TITLE)

    closeHeaderBtn = ns.Theme.CreateThemedButton(headerBar, 18, 18, "X", function()
        frame:Hide()
    end)
    closeHeaderBtn:SetPoint("RIGHT", headerBar, "RIGHT", -5, 0)

    local y = -38

    -- Section 1: Theme
    local themeLbl = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    themeLbl:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
    themeLbl:SetText(L.SETTINGS_SECTION_THEME)
    sectionLabels[#sectionLabels + 1] = themeLbl
    y = y - 18

    local themeSpecs = {
        { id = "modern", label = L.THEME_MODERN },
        { id = "blizzard", label = L.THEME_BLIZZARD },
        { id = "ellesmere", label = L.THEME_ELLESMERE },
    }
    local btnW = 98
    local btnGap = 9
    for i = 1, #themeSpecs do
        local spec = themeSpecs[i]
        local b = ns.Theme.CreateThemedButton(content, btnW, 24, spec.label, function()
            ns.Theme.SetTheme(spec.id, true)
        end)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", CONTENT_PAD + (i - 1) * (btnW + btnGap), y)
        themeButtons[spec.id] = b
    end
    y = y - 36

    -- Section 2: Menu style
    local menuLbl = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    menuLbl:SetPoint("TOPLEFT", content, "TOPLEFT", CONTENT_PAD, y)
    menuLbl:SetText(L.SETTINGS_SECTION_MENU)
    sectionLabels[#sectionLabels + 1] = menuLbl
    y = y - 18

    local menuSpecs = {
        { id = "radial", label = L.MENU_STYLE_RADIAL },
        { id = "flyout", label = L.MENU_STYLE_FLYOUT },
        { id = "expand", label = L.MENU_STYLE_EXPAND },
    }
    for i = 1, #menuSpecs do
        local spec = menuSpecs[i]
        local b = ns.Theme.CreateThemedButton(content, btnW, 24, spec.label, function()
            ns.FlyoutMenu.SetStyle(spec.id, true)
        end)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", CONTENT_PAD + (i - 1) * (btnW + btnGap), y)
        menuButtons[spec.id] = b
    end
    y = y - 30
    menuDirStartY = y

    -- Flyout direction sub-panel (dynamically shown only when Flyout style is selected)
    menuDirContainer = CreateFrame("Frame", nil, content)
    menuDirContainer:SetPoint("TOPLEFT", content, "TOPLEFT", 0, menuDirStartY)
    menuDirContainer:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, menuDirStartY)
    menuDirContainer:SetHeight(48)

    local dirBtnW = 76
    local dirBtnGap = 6

    menuDirMiniLbl = menuDirContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    menuDirMiniLbl:SetPoint("TOPLEFT", menuDirContainer, "TOPLEFT", CONTENT_PAD, -4)
    menuDirMiniLbl:SetText(L.SETTINGS_MENU_DIR_MINI)

    menuDirMiniBtnB = ns.Theme.CreateThemedButton(menuDirContainer, dirBtnW, 20, L.DIR_DOWN, function()
        local orient = (ns.UI and ns.UI.GetMiniOrientation and ns.UI.GetMiniOrientation()) or "horizontal"
        if ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            if orient == "vertical" then
                ns.FlyoutMenu.SetDirection("miniV", "right", false)
            else
                ns.FlyoutMenu.SetDirection("miniH", "down", false)
            end
        end
    end)
    menuDirMiniBtnB:SetPoint("TOPRIGHT", menuDirContainer, "TOPRIGHT", -CONTENT_PAD, 0)

    menuDirMiniBtnA = ns.Theme.CreateThemedButton(menuDirContainer, dirBtnW, 20, L.DIR_UP, function()
        local orient = (ns.UI and ns.UI.GetMiniOrientation and ns.UI.GetMiniOrientation()) or "horizontal"
        if ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            if orient == "vertical" then
                ns.FlyoutMenu.SetDirection("miniV", "left", false)
            else
                ns.FlyoutMenu.SetDirection("miniH", "up", false)
            end
        end
    end)
    menuDirMiniBtnA:SetPoint("RIGHT", menuDirMiniBtnB, "LEFT", -dirBtnGap, 0)

    menuDirFullLbl = menuDirContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    menuDirFullLbl:SetPoint("TOPLEFT", menuDirContainer, "TOPLEFT", CONTENT_PAD, -28)
    menuDirFullLbl:SetText(L.SETTINGS_MENU_DIR_FULL)

    menuDirFullBtnR = ns.Theme.CreateThemedButton(menuDirContainer, dirBtnW, 20, L.DIR_RIGHT, function()
        if ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            ns.FlyoutMenu.SetDirection("full", "right", false)
        end
    end)
    menuDirFullBtnR:SetPoint("TOPRIGHT", menuDirContainer, "TOPRIGHT", -CONTENT_PAD, -24)

    menuDirFullBtnL = ns.Theme.CreateThemedButton(menuDirContainer, dirBtnW, 20, L.DIR_LEFT, function()
        if ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            ns.FlyoutMenu.SetDirection("full", "left", false)
        end
    end)
    menuDirFullBtnL:SetPoint("RIGHT", menuDirFullBtnR, "LEFT", -dirBtnGap, 0)

    -- Lower container shifts smoothly when Flyout direction options are shown/hidden
    lowerSection = CreateFrame("Frame", nil, content)
    lowerSection:SetPoint("TOPLEFT", content, "TOPLEFT", 0, menuDirStartY - 54)
    lowerSection:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, menuDirStartY - 54)

    local ly = 0

    -- Section 3: Mini-Bar & Scaling (orientation + Ellesmere-style sliders + Reset button)
    local barLbl = lowerSection:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    barLbl:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
    barLbl:SetText(L.SETTINGS_SECTION_MINIBAR)
    sectionLabels[#sectionLabels + 1] = barLbl

    resetLayoutBtn = ns.Theme.CreateThemedButton(lowerSection, 88, 18, L.BTN_RESET_LAYOUT, function()
        if ns.UI and ns.UI.ResetLayout then
            ns.UI.ResetLayout(true)
        end
    end)
    resetLayoutBtn:SetPoint("TOPRIGHT", lowerSection, "TOPRIGHT", -CONTENT_PAD, ly + 3)
    resetLayoutBtn:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L.TIP_RESET_LAYOUT, nil, nil, nil, nil, true)
            GameTooltip:Show()
        end
    end)
    resetLayoutBtn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    ly = ly - 20

    local orientSpecs = {
        { id = "horizontal", label = L.BAR_ORIENT_HORIZONTAL },
        { id = "vertical", label = L.BAR_ORIENT_VERTICAL },
    }
    local orientBtnW = 152
    for i = 1, #orientSpecs do
        local spec = orientSpecs[i]
        local b = ns.Theme.CreateThemedButton(lowerSection, orientBtnW, 24, spec.label, function()
            if ns.UI and ns.UI.SetMiniOrientation then
                ns.UI.SetMiniOrientation(spec.id, false)
            end
        end)
        b:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD + (i - 1) * (orientBtnW + 8), ly)
        orientButtons[spec.id] = b
    end
    ly = ly - 30

    local limits = (ns.UI and ns.UI.LIMITS) or {}

    wrapSlider = ns.Theme.CreateThemedSlider(lowerSection, {
        label = L.BAR_MAX_PER_ROW,
        min = 1,
        max = limits.miniMaxPerLineLimit or 12,
        step = 1,
        width = CONTENT_WIDTH,
        sliderWidth = 108,
        editWidth = 46,
        tooltip = L.TIP_BAR_WRAP,
        toSlider = function(val)
            return (type(val) == "number" and val >= 2) and val or 1
        end,
        fromSlider = function(sv)
            return (type(sv) == "number" and sv >= 2) and sv or 0
        end,
        formatValue = function(val)
            return (type(val) == "number" and val >= 2) and tostring(val) or L.BAR_WRAP_AUTO
        end,
        parseValue = function(raw)
            local trimmed = string.lower(strtrim and strtrim(raw or "") or (raw or ""))
            if trimmed == "" then
                return nil
            end
            if trimmed == "auto" or trimmed == string.lower(L.BAR_WRAP_AUTO) then
                return 0
            end
            local n = tonumber(trimmed)
            if not n then
                return nil
            end
            n = math.floor(n + 0.5)
            return (n >= 2) and n or 0
        end,
        onChange = function(val)
            if ns.UI and ns.UI.SetMiniMaxPerLine then
                ns.UI.SetMiniMaxPerLine(val, false)
            end
        end,
    })
    wrapSlider:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
    allSliders[#allSliders + 1] = wrapSlider
    ly = ly - 28

    sizeSlider = ns.Theme.CreateThemedSlider(lowerSection, {
        label = L.SETTINGS_BAR_SIZE,
        min = limits.miniButtonSizeMin or 24,
        max = limits.miniButtonSizeMax or 64,
        step = 1,
        width = CONTENT_WIDTH,
        sliderWidth = 108,
        editWidth = 46,
        tooltip = L.TIP_BAR_SIZE,
        onChange = function(val)
            if ns.UI and ns.UI.SetMiniButtonSize then
                ns.UI.SetMiniButtonSize(val, false)
            end
        end,
    })
    sizeSlider:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
    allSliders[#allSliders + 1] = sizeSlider
    ly = ly - 28

    gapSlider = ns.Theme.CreateThemedSlider(lowerSection, {
        label = L.SETTINGS_BAR_GAP,
        min = limits.miniGapMin or 0,
        max = limits.miniGapMax or 16,
        step = 1,
        width = CONTENT_WIDTH,
        sliderWidth = 108,
        editWidth = 46,
        tooltip = L.TIP_BAR_GAP,
        onChange = function(val)
            if ns.UI and ns.UI.SetMiniGap then
                ns.UI.SetMiniGap(val, false)
            end
        end,
    })
    gapSlider:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
    allSliders[#allSliders + 1] = gapSlider
    ly = ly - 28

    padSlider = ns.Theme.CreateThemedSlider(lowerSection, {
        label = L.SETTINGS_BAR_PAD,
        min = limits.miniPadMin or 0,
        max = limits.miniPadMax or 16,
        step = 1,
        width = CONTENT_WIDTH,
        sliderWidth = 108,
        editWidth = 46,
        tooltip = L.TIP_BAR_PAD,
        onChange = function(val)
            if ns.UI and ns.UI.SetMiniPad then
                ns.UI.SetMiniPad(val, false)
            end
        end,
    })
    padSlider:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
    allSliders[#allSliders + 1] = padSlider
    ly = ly - 28

    scaleSlider = ns.Theme.CreateThemedSlider(lowerSection, {
        label = L.SETTINGS_FULL_SCALE,
        min = limits.fullScalePctMin or 70,
        max = limits.fullScalePctMax or 150,
        step = 1,
        width = CONTENT_WIDTH,
        sliderWidth = 108,
        editWidth = 46,
        tooltip = L.TIP_FULL_SCALE,
        parseValue = function(raw)
            local cleaned = string.gsub(strtrim and strtrim(raw or "") or (raw or ""), "%%$", "")
            local n = tonumber(cleaned)
            if not n then
                return nil
            end
            return math.floor(n + 0.5)
        end,
        onChange = function(val)
            if ns.UI and ns.UI.SetFullScalePercent then
                ns.UI.SetFullScalePercent(val, false)
            end
        end,
    })
    scaleSlider:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
    allSliders[#allSliders + 1] = scaleSlider
    ly = ly - 28

    minimapBtnChk = ns.Theme.CreateThemedCheckbox(lowerSection, L.CHK_MINIMAP_BTN, function(_, checked)
        if ns.MinimapButton and ns.MinimapButton.SetShown then
            ns.MinimapButton.SetShown(checked, false)
        end
    end)
    minimapBtnChk:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
    ly = ly - 28

    -- Section 4: Trade & Buffs (trade checkboxes shown only for modules that support trading)
    local tradeLbl = lowerSection:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tradeLbl:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
    tradeLbl:SetText(hasTrade and L.SETTINGS_SECTION_TRADE or L.SETTINGS_SECTION_BUFFS)
    sectionLabels[#sectionLabels + 1] = tradeLbl
    ly = ly - 20

    if hasTrade then
        autoTradeChk = ns.Theme.CreateThemedCheckbox(lowerSection, L.CHK_AUTOTRADE, function(_, checked)
            if ns.TradeManager and ns.TradeManager.SetAutoTradeEnabled then
                ns.TradeManager.SetAutoTradeEnabled(checked)
            end
        end)
        autoTradeChk:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
        ly = ly - 24

        autoTradeNonGroupChk = ns.Theme.CreateThemedCheckbox(lowerSection, L.CHK_AUTOTRADE_NONGROUP, function(_, checked)
            local cfg = ns.activeModule and ns.activeModule.GetTradeConfig and ns.activeModule.GetTradeConfig(ns)
            if cfg then
                cfg.allowNonGroupTrade = checked and true or false
            end
        end)
        autoTradeNonGroupChk:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly)
        ly = ly - 28
    end

    threshLbl = lowerSection:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    threshLbl:SetPoint("TOPLEFT", lowerSection, "TOPLEFT", CONTENT_PAD, ly - 4)
    threshLbl:SetText(L.SETTINGS_BUFF_THRESHOLD)

    local thresholds = {
        { secs = 180, label = "3m" },
        { secs = 300, label = "5m" },
        { secs = 600, label = "10m" },
    }
    for i = 1, #thresholds do
        local t = thresholds[i]
        local b = ns.Theme.CreateThemedButton(lowerSection, 42, 20, t.label, function()
            if ns.db then
                ns.db.buffRefreshThreshold = t.secs
                ns.RequestRefresh("THRESHOLD_CHANGE")
            end
        end)
        b:SetPoint("TOPRIGHT", lowerSection, "TOPRIGHT", -CONTENT_PAD - ((#thresholds - i) * 48), ly)
        thresholdButtons[t.secs] = b
    end
    ly = ly - 20

    lowerSectionHeight = math.abs(ly)
    lowerSection:SetHeight(lowerSectionHeight)
    frame:SetHeight(math.abs(menuDirStartY - 54) + lowerSectionHeight + 54)

    -- Bottom action buttons
    resetBtn = ns.Theme.CreateThemedButton(content, 130, 22, L.BTN_RESET_POS, function()
        if ns.UI and ns.UI.ResetPosition then
            ns.UI.ResetPosition()
        end
    end)
    resetBtn:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 14, 14)

    closeFooterBtn = ns.Theme.CreateThemedButton(content, 96, 22, L.BTN_CLOSE, function()
        frame:Hide()
    end)
    closeFooterBtn:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -14, 14)

    settingsFrame = frame
    ApplySettingsTheme()
    return frame
end

function Settings.Toggle()
    local frame = EnsureSettingsFrame()
    if frame:IsShown() then
        frame:Hide()
    else
        Settings.Refresh()
        frame:Show()
    end
end

function Settings.Init()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplySettingsTheme)
    end
end
