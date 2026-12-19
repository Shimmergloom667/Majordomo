local _, ns = ...
local L = ns.L

local Settings = {}
ns.Settings = Settings

local PANEL_WIDTH = 310
local PANEL_HEIGHT_WITH_TRADE = 296
local PANEL_HEIGHT_NO_TRADE = 244

local settingsFrame = nil
local headerBar = nil
local headerBg = nil
local headerSep = nil
local titleFS = nil
local closeHeaderBtn = nil
local sectionLabels = {}
local themeButtons = {}
local menuButtons = {}
local thresholdButtons = {}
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
    if threshLbl then
        threshLbl:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(threshLbl, 11)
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
    frame:SetSize(PANEL_WIDTH, hasTrade and PANEL_HEIGHT_WITH_TRADE or PANEL_HEIGHT_NO_TRADE)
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
    local btnW = 88
    for i = 1, #themeSpecs do
        local spec = themeSpecs[i]
        local b = ns.Theme.CreateThemedButton(content, btnW, 24, spec.label, function()
            ns.Theme.SetTheme(spec.id, true)
        end)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", 14 + (i - 1) * (btnW + 8), y)
        themeButtons[spec.id] = b
    end
    y = y - 38

    -- Section 2: Menu style
    local menuLbl = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    menuLbl:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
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
        b:SetPoint("TOPLEFT", content, "TOPLEFT", 14 + (i - 1) * (btnW + 8), y)
        menuButtons[spec.id] = b
    end
    y = y - 38

    -- Section 3: Trade & Buffs (trade checkboxes shown only for modules that support trading)
    local tradeLbl = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tradeLbl:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
    tradeLbl:SetText(hasTrade and L.SETTINGS_SECTION_TRADE or L.SETTINGS_SECTION_BUFFS)
    sectionLabels[#sectionLabels + 1] = tradeLbl
    y = y - 20

    if hasTrade then
        autoTradeChk = ns.Theme.CreateThemedCheckbox(content, L.CHK_AUTOTRADE, function(_, checked)
            if ns.TradeManager and ns.TradeManager.SetAutoTradeEnabled then
                ns.TradeManager.SetAutoTradeEnabled(checked)
            end
        end)
        autoTradeChk:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
        y = y - 24

        autoTradeNonGroupChk = ns.Theme.CreateThemedCheckbox(content, L.CHK_AUTOTRADE_NONGROUP, function(_, checked)
            local cfg = ns.activeModule and ns.activeModule.GetTradeConfig and ns.activeModule.GetTradeConfig(ns)
            if cfg then
                cfg.allowNonGroupTrade = checked and true or false
            end
        end)
        autoTradeNonGroupChk:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
        y = y - 28
    end

    threshLbl = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    threshLbl:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y - 4)
    threshLbl:SetText(L.SETTINGS_BUFF_THRESHOLD)

    local thresholds = {
        { secs = 180, label = "3m" },
        { secs = 300, label = "5m" },
        { secs = 600, label = "10m" },
    }
    for i = 1, #thresholds do
        local t = thresholds[i]
        local b = ns.Theme.CreateThemedButton(content, 42, 20, t.label, function()
            if ns.db then
                ns.db.buffRefreshThreshold = t.secs
                ns.RequestRefresh("THRESHOLD_CHANGE")
            end
        end)
        b:SetPoint("TOPRIGHT", content, "TOPRIGHT", -14 - ((#thresholds - i) * 48), y)
        thresholdButtons[t.secs] = b
    end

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
