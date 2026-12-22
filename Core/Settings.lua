local _, ns = ...
local L = ns.L

local Settings = {}
ns.Settings = Settings

local PANEL_WIDTH = 364
local CONTENT_PAD = 14
local CONTENT_WIDTH = PANEL_WIDTH - (CONTENT_PAD * 2)
local TAB_CONTENT_TOP_Y = -66

local EDITBOX_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local activeTab = "general"

local settingsFrame = nil
local headerBar = nil
local headerBg = nil
local headerSep = nil
local titleFS = nil
local closeHeaderBtn = nil
local tabButtons = {}
local tabSep = nil
local generalTab = nil
local reagentsTab = nil

-- General tab widgets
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

-- Reagents tab widgets
local reagentCheckboxes = {}
local notifyScreenLbl = nil
local notifyScreenButtons = {}
local testToastBtn = nil
local resetToastBtn = nil
local reagentItemsContainer = nil
local reagentItemsStartY = 0
local reagentEmptyFS = nil
local reagentRows = {}

-- Footer widgets
local resetBtn = nil
local closeFooterBtn = nil

local function AttachTooltip(frame, text)
    if not (frame and text) then
        return
    end
    frame:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text, nil, nil, nil, nil, true)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

local function CreateNumericEditBox(parent, width, onCommit)
    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    eb:SetSize(width, 20)
    eb:SetBackdrop(EDITBOX_BACKDROP)
    eb:SetAutoFocus(false)
    eb:SetJustifyH("CENTER")
    eb:SetMaxLetters(4)
    eb:SetTextInsets(2, 2, 0, 0)
    eb:SetFontObject("GameFontHighlightSmall")
    eb._mdValue = 0

    local function Commit(self)
        local raw = strtrim and strtrim(self:GetText() or "") or (self:GetText() or "")
        local n = tonumber(raw)
        if n then
            n = math.max(0, math.min(999, math.floor(n + 0.5)))
            self._mdValue = n
            self:SetText(tostring(n))
            if type(onCommit) == "function" then
                onCommit(n)
            end
        else
            self:SetText(tostring(self._mdValue or 0))
        end
    end

    eb:SetScript("OnEnterPressed", function(self)
        Commit(self)
        self:ClearFocus()
    end)
    eb:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(self._mdValue or 0))
        self:ClearFocus()
    end)
    eb:SetScript("OnEditFocusLost", function(self)
        Commit(self)
    end)
    return eb
end

local function PaintNumericEditBox(eb)
    if not eb then
        return
    end
    local p = ns.Theme.GetPalette()
    eb:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
    eb:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.95)
    eb:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
    ns.Theme.ApplyFont(eb, 11)
end

local function EnsureReagentRow(index)
    if reagentRows[index] then
        return reagentRows[index]
    end
    local row = CreateFrame("Frame", nil, reagentItemsContainer, "BackdropTemplate")
    row:SetSize(CONTENT_WIDTH, 46)
    row:SetBackdrop(EDITBOX_BACKDROP)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -5)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameFS:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    nameFS:SetPoint("RIGHT", row, "TOPRIGHT", -102, -14)
    nameFS:SetJustifyH("LEFT")
    nameFS:SetWordWrap(false)
    row.nameFS = nameFS

    local btn2s = ns.Theme.CreateThemedButton(row, 28, 18, L.REAGENT_QUICK_2S, function()
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, nil, (row._mdStackSize or 20) * 2)
        end
    end)
    btn2s:SetPoint("TOPRIGHT", row, "TOPRIGHT", -5, -4)
    row.btn2s = btn2s

    local btn1s = ns.Theme.CreateThemedButton(row, 28, 18, L.REAGENT_QUICK_1S, function()
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, nil, row._mdStackSize or 20)
        end
    end)
    btn1s:SetPoint("RIGHT", btn2s, "LEFT", -3, 0)
    row.btn1s = btn1s

    local btnOff = ns.Theme.CreateThemedButton(row, 32, 18, L.REAGENT_QUICK_OFF, function()
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, nil, 0)
        end
    end)
    btnOff:SetPoint("RIGHT", btn1s, "LEFT", -3, 0)
    row.btnOff = btnOff

    local lowLbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lowLbl:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 6)
    lowLbl:SetText(L.REAGENT_COL_LOW)
    row.lowLbl = lowLbl

    local lowEB = CreateNumericEditBox(row, 44, function(val)
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, val, nil)
        end
    end)
    lowEB:SetPoint("LEFT", lowLbl, "RIGHT", 6, 0)
    row.lowEB = lowEB

    local targetEB = CreateNumericEditBox(row, 48, function(val)
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, nil, val)
        end
    end)
    targetEB:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 4)
    row.targetEB = targetEB

    local targetLbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    targetLbl:SetPoint("RIGHT", targetEB, "LEFT", -6, 0)
    targetLbl:SetText(L.REAGENT_COL_TARGET)
    row.targetLbl = targetLbl

    reagentRows[index] = row
    return row
end

local function PaintReagentRows()
    local p = ns.Theme.GetPalette()
    for i = 1, #reagentRows do
        local row = reagentRows[i]
        row:SetBackdropColor(p.headerBg[1], p.headerBg[2], p.headerBg[3], 0.55)
        row:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.55)
        ns.Theme.ApplyFont(row.nameFS, 11)
        row.lowLbl:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(row.lowLbl, 10)
        row.targetLbl:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(row.targetLbl, 10)
        PaintNumericEditBox(row.lowEB)
        PaintNumericEditBox(row.targetEB)
    end
end

local function RefreshReagentsTab()
    if not reagentsTab then
        return 0
    end
    local rdb = ns.db and ns.db.reagents
    if rdb then
        if reagentCheckboxes.autoBuy then
            reagentCheckboxes.autoBuy:SetChecked(rdb.autoBuy and true or false)
        end
        if reagentCheckboxes.showVendorButton then
            reagentCheckboxes.showVendorButton:SetChecked(rdb.showVendorButton ~= false)
        end
        if reagentCheckboxes.warnVisual then
            reagentCheckboxes.warnVisual:SetChecked(rdb.warnVisual ~= false)
        end
        if reagentCheckboxes.warnOnThresholdCross then
            reagentCheckboxes.warnOnThresholdCross:SetChecked(rdb.warnOnThresholdCross ~= false)
        end
        if reagentCheckboxes.warnOnCapitalEnter then
            reagentCheckboxes.warnOnCapitalEnter:SetChecked(rdb.warnOnCapitalEnter ~= false)
        end
        if reagentCheckboxes.warnOnLowCast then
            reagentCheckboxes.warnOnLowCast:SetChecked(rdb.warnOnLowCast ~= false)
        end
        if reagentCheckboxes.notifyChat then
            reagentCheckboxes.notifyChat:SetChecked(rdb.notifyChat ~= false)
        end
        local screenMode = rdb.notifyScreen or "toast"
        for id, btn in pairs(notifyScreenButtons) do
            ns.Theme.PaintThemedButton(btn, screenMode == id, false)
        end
    end

    local specs = (ns.ReagentManager and ns.ReagentManager.GetActiveSpecs)
        and ns.ReagentManager.GetActiveSpecs() or {}
    local C = ns.ActionUtil and ns.ActionUtil.COLORS or {
        ok = { 0.65, 0.90, 0.72 },
        warn = { 0.95, 0.78, 0.30 },
        alert = { 0.95, 0.42, 0.42 },
    }

    local listHeight = 0
    if #specs == 0 then
        if reagentEmptyFS then
            reagentEmptyFS:Show()
        end
        for i = 1, #reagentRows do
            reagentRows[i]:Hide()
        end
        listHeight = 24
    else
        if reagentEmptyFS then
            reagentEmptyFS:Hide()
        end
        local yOff = 0
        for i = 1, #specs do
            local ev = ns.ReagentManager.EvaluateSpec(specs[i])
            local row = EnsureReagentRow(i)
            row._mdItemID = ev.itemID
            row._mdStackSize = ev.stackSize
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", reagentItemsContainer, "TOPLEFT", CONTENT_PAD, yOff)

            row.icon:SetTexture(ev.iconID)
            row.nameFS:SetText(string.format("%s (%d)", ev.name, ev.count))
            local col = C.ok
            if ev.state == "empty" then
                col = C.alert
            elseif ev.state == "low" then
                col = C.warn
            end
            row.nameFS:SetTextColor(col[1], col[2], col[3])

            row.lowEB._mdValue = ev.low
            if not row.lowEB:HasFocus() then
                row.lowEB:SetText(tostring(ev.low))
            end
            row.targetEB._mdValue = ev.target
            if not row.targetEB:HasFocus() then
                row.targetEB:SetText(tostring(ev.target))
            end

            ns.Theme.PaintThemedButton(row.btnOff, ev.target == 0, false)
            ns.Theme.PaintThemedButton(row.btn1s, ev.target == ev.stackSize, false)
            ns.Theme.PaintThemedButton(row.btn2s, ev.target == (ev.stackSize * 2), false)

            row:Show()
            yOff = yOff - 50
        end
        for i = #specs + 1, #reagentRows do
            reagentRows[i]:Hide()
        end
        listHeight = math.abs(yOff)
    end

    PaintReagentRows()
    reagentItemsContainer:SetHeight(listHeight)
    return math.abs(reagentItemsStartY) + listHeight
end

local function UpdateDynamicLayout(showMenuDirs, reagentsContentHeight)
    if not settingsFrame then
        return
    end
    for id, btn in pairs(tabButtons) do
        ns.Theme.PaintThemedButton(btn, activeTab == id, false)
    end

    if activeTab == "reagents" then
        if generalTab then
            generalTab:Hide()
        end
        if reagentsTab then
            reagentsTab:Show()
        end
        local totalH = math.abs(TAB_CONTENT_TOP_Y) + (reagentsContentHeight or 260) + 52
        settingsFrame:SetHeight(totalH)
    else
        if reagentsTab then
            reagentsTab:Hide()
        end
        if generalTab then
            generalTab:Show()
        end
        if menuDirContainer and lowerSection then
            if showMenuDirs then
                menuDirContainer:Show()
            else
                menuDirContainer:Hide()
            end
            local lowerY = showMenuDirs and (menuDirStartY - 54) or (menuDirStartY - 6)
            lowerSection:ClearAllPoints()
            lowerSection:SetPoint("TOPLEFT", generalTab, "TOPLEFT", 0, lowerY)
            lowerSection:SetPoint("TOPRIGHT", generalTab, "TOPRIGHT", 0, lowerY)
            local generalH = math.abs(lowerY) + lowerSectionHeight
            settingsFrame:SetHeight(math.abs(TAB_CONTENT_TOP_Y) + generalH + 54)
        end
    end
end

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
    if tabSep then
        tabSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], p.sep[4])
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
    if notifyScreenLbl then
        notifyScreenLbl:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(notifyScreenLbl, 11)
    end
    if reagentEmptyFS then
        reagentEmptyFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(reagentEmptyFS, 11)
    end
    if testToastBtn then
        ns.Theme.PaintThemedButton(testToastBtn, false, false)
    end
    if resetToastBtn then
        ns.Theme.PaintThemedButton(resetToastBtn, false, false)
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
    for _, chk in pairs(reagentCheckboxes) do
        ns.Theme.PaintThemedCheckbox(chk)
    end
    PaintReagentRows()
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

    local reagentsH = RefreshReagentsTab()
    UpdateDynamicLayout(selectedMenu == "flyout", reagentsH)
end

function Settings.SetTab(tabId)
    if tabId ~= "general" and tabId ~= "reagents" then
        return
    end
    activeTab = tabId
    Settings.Refresh()
end

local function BuildGeneralTab(parent, hasTrade)
    local y = 0
    local btnW = 106
    local btnGap = 9

    -- Section 1: Theme
    local themeLbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    themeLbl:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD, y)
    themeLbl:SetText(L.SETTINGS_SECTION_THEME)
    sectionLabels[#sectionLabels + 1] = themeLbl
    y = y - 18

    local themeSpecs = {
        { id = "modern", label = L.THEME_MODERN },
        { id = "blizzard", label = L.THEME_BLIZZARD },
        { id = "ellesmere", label = L.THEME_ELLESMERE },
    }
    for i = 1, #themeSpecs do
        local spec = themeSpecs[i]
        local b = ns.Theme.CreateThemedButton(parent, btnW, 24, spec.label, function()
            ns.Theme.SetTheme(spec.id, true)
        end)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD + (i - 1) * (btnW + btnGap), y)
        themeButtons[spec.id] = b
    end
    y = y - 34

    -- Section 2: Menu style
    local menuLbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    menuLbl:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD, y)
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
        local b = ns.Theme.CreateThemedButton(parent, btnW, 24, spec.label, function()
            ns.FlyoutMenu.SetStyle(spec.id, true)
        end)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD + (i - 1) * (btnW + btnGap), y)
        menuButtons[spec.id] = b
    end
    y = y - 30
    menuDirStartY = y

    -- Flyout direction sub-panel (shown only when Flyout style is selected)
    menuDirContainer = CreateFrame("Frame", nil, parent)
    menuDirContainer:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, menuDirStartY)
    menuDirContainer:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, menuDirStartY)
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
    lowerSection = CreateFrame("Frame", nil, parent)
    lowerSection:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, menuDirStartY - 54)
    lowerSection:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, menuDirStartY - 54)

    local ly = 0

    -- Section 3: Mini-Bar & Scaling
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
    AttachTooltip(resetLayoutBtn, L.TIP_RESET_LAYOUT)
    ly = ly - 20

    local orientSpecs = {
        { id = "horizontal", label = L.BAR_ORIENT_HORIZONTAL },
        { id = "vertical", label = L.BAR_ORIENT_VERTICAL },
    }
    local orientBtnW = 164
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
        sliderWidth = 118,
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
        sliderWidth = 118,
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
        sliderWidth = 118,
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
        sliderWidth = 118,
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
        sliderWidth = 118,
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

    -- Section 4: Trade & Buffs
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
end

local function BuildReagentsTab(parent)
    local y = 0

    local function AddReagentCheckbox(key, label, tooltip)
        local chk = ns.Theme.CreateThemedCheckbox(parent, label, function(_, checked)
            if ns.db and ns.db.reagents then
                ns.db.reagents[key] = checked and true or false
                ns.RequestRefresh("REAGENT_CONFIG")
            end
        end)
        chk:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD, y)
        if tooltip then
            AttachTooltip(chk, tooltip)
        end
        reagentCheckboxes[key] = chk
        y = y - 24
    end

    -- Section 1: Vendor Restock
    local vendorLbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    vendorLbl:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD, y)
    vendorLbl:SetText(L.SETTINGS_SECTION_VENDOR)
    sectionLabels[#sectionLabels + 1] = vendorLbl
    y = y - 20

    AddReagentCheckbox("autoBuy", L.CHK_REAGENT_AUTOBUY, L.TIP_REAGENT_AUTOBUY)
    AddReagentCheckbox("showVendorButton", L.CHK_REAGENT_VENDOR_BTN)
    y = y - 6

    -- Section 2: Warnings & Channels
    local warnLbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    warnLbl:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD, y)
    warnLbl:SetText(L.SETTINGS_SECTION_REAGENT_WARN)
    sectionLabels[#sectionLabels + 1] = warnLbl
    y = y - 20

    AddReagentCheckbox("warnVisual", L.CHK_REAGENT_WARN_VISUAL)
    AddReagentCheckbox("warnOnThresholdCross", L.CHK_REAGENT_WARN_CROSS)
    AddReagentCheckbox("warnOnCapitalEnter", L.CHK_REAGENT_WARN_CAPITAL)
    AddReagentCheckbox("warnOnLowCast", L.CHK_REAGENT_WARN_CAST)
    AddReagentCheckbox("notifyChat", L.CHK_REAGENT_NOTIFY_CHAT)
    y = y - 4

    notifyScreenLbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    notifyScreenLbl:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD, y - 3)
    notifyScreenLbl:SetText(L.SETTINGS_REAGENT_NOTIFY_SCREEN)

    resetToastBtn = ns.Theme.CreateThemedButton(parent, 56, 18, L.BTN_RESET_LAYOUT, function()
        if ns.ReagentManager and ns.ReagentManager.ResetToastPosition then
            ns.ReagentManager.ResetToastPosition()
        end
    end)
    resetToastBtn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -CONTENT_PAD, y)

    testToastBtn = ns.Theme.CreateThemedButton(parent, 48, 18, L.BTN_TEST_TOAST, function()
        if ns.ReagentManager and ns.ReagentManager.ShowTestNotification then
            ns.ReagentManager.ShowTestNotification()
        end
    end)
    testToastBtn:SetPoint("RIGHT", resetToastBtn, "LEFT", -6, 0)
    AttachTooltip(testToastBtn, L.TIP_TEST_TOAST)
    y = y - 24

    local screenSpecs = {
        { id = "off", label = L.NOTIFY_SCREEN_OFF },
        { id = "toast", label = L.NOTIFY_SCREEN_TOAST },
        { id = "banner", label = L.NOTIFY_SCREEN_BANNER },
        { id = "errors", label = L.NOTIFY_SCREEN_ERRORS },
    }
    local sBtnW = 79
    local sBtnGap = 6
    for i = 1, #screenSpecs do
        local spec = screenSpecs[i]
        local b = ns.Theme.CreateThemedButton(parent, sBtnW, 22, spec.label, function()
            if ns.db and ns.db.reagents then
                ns.db.reagents.notifyScreen = spec.id
                Settings.Refresh()
            end
        end)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD + (i - 1) * (sBtnW + sBtnGap), y)
        notifyScreenButtons[spec.id] = b
    end
    y = y - 34

    -- Section 3: Active Class Reagents
    local itemsLbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    itemsLbl:SetPoint("TOPLEFT", parent, "TOPLEFT", CONTENT_PAD, y)
    itemsLbl:SetText(L.SETTINGS_SECTION_REAGENT_ITEMS)
    sectionLabels[#sectionLabels + 1] = itemsLbl
    y = y - 20

    reagentItemsStartY = y
    reagentItemsContainer = CreateFrame("Frame", nil, parent)
    reagentItemsContainer:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, reagentItemsStartY)
    reagentItemsContainer:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, reagentItemsStartY)
    reagentItemsContainer:SetHeight(24)

    reagentEmptyFS = reagentItemsContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    reagentEmptyFS:SetPoint("TOPLEFT", reagentItemsContainer, "TOPLEFT", CONTENT_PAD, -2)
    reagentEmptyFS:SetText(L.REAGENT_NO_ACTIVE_ITEMS)
    reagentEmptyFS:Hide()
end

local function EnsureSettingsFrame()
    if settingsFrame then
        return settingsFrame
    end

    local hasTrade = ns.activeModule and type(ns.activeModule.GetTradeConfig) == "function"
    local frame = CreateFrame("Frame", "MajordomoSettingsFrame", UIParent)
    frame:SetSize(PANEL_WIDTH, 380)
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

    -- Top navigation tabs
    local tabSpecs = {
        { id = "general", label = L.SETTINGS_TAB_GENERAL },
        { id = "reagents", label = L.SETTINGS_TAB_REAGENTS },
    }
    local tabW = 164
    for i = 1, #tabSpecs do
        local spec = tabSpecs[i]
        local b = ns.Theme.CreateThemedButton(content, tabW, 22, spec.label, function()
            Settings.SetTab(spec.id)
        end)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", CONTENT_PAD + (i - 1) * (tabW + 8), -32)
        tabButtons[spec.id] = b
    end

    tabSep = content:CreateTexture(nil, "ARTWORK")
    tabSep:SetPoint("TOPLEFT", content, "TOPLEFT", CONTENT_PAD, -58)
    tabSep:SetPoint("TOPRIGHT", content, "TOPRIGHT", -CONTENT_PAD, -58)
    tabSep:SetHeight(1)

    -- Tab containers
    generalTab = CreateFrame("Frame", nil, content)
    generalTab:SetPoint("TOPLEFT", content, "TOPLEFT", 0, TAB_CONTENT_TOP_Y)
    generalTab:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, TAB_CONTENT_TOP_Y)
    generalTab:SetPoint("BOTTOM", content, "BOTTOM", 0, 44)
    BuildGeneralTab(generalTab, hasTrade)

    reagentsTab = CreateFrame("Frame", nil, content)
    reagentsTab:SetPoint("TOPLEFT", content, "TOPLEFT", 0, TAB_CONTENT_TOP_Y)
    reagentsTab:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, TAB_CONTENT_TOP_Y)
    reagentsTab:SetPoint("BOTTOM", content, "BOTTOM", 0, 44)
    reagentsTab:Hide()
    BuildReagentsTab(reagentsTab)

    -- Bottom action buttons
    resetBtn = ns.Theme.CreateThemedButton(content, 140, 22, L.BTN_RESET_POS, function()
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

function Settings.Toggle(initialTab)
    local frame = EnsureSettingsFrame()
    if initialTab == "general" or initialTab == "reagents" then
        activeTab = initialTab
        Settings.Refresh()
        frame:Show()
        return
    end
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
