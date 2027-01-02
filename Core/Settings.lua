local _, ns = ...
local L = ns.L

local Settings = {}
ns.Settings = Settings

local BASE_WIDTH = 696
local PREVIEW_WIDTH = 248
local WINDOW_HEIGHT = 516
local HEADER_HEIGHT = 28
local SIDEBAR_WIDTH = 172
local CARD_WIDTH = 468
local CARD_INNER_W = 444
local SCROLL_STEP = 36

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local FALLBACK_PREVIEW_ICONS = {
    135932, -- Arcane Intellect
    135843, -- Frost Armor
    132794, -- Conjure Water
    133952, -- Conjure Food
    135739, -- Teleport
}

local activeCategory = "general"
local previewOpen = true
local previewHoverMenuStyle = nil
local previewHoverTheme = nil
local themeUI = {
    hoverScheme = nil,
    themeCard = nil,
    viewCard = nil,
    schemeContainer = nil,
    schemeLbl = nil,
    schemeButtons = {},
}

local settingsFrame = nil
local headerBar = nil
local headerBg = nil
local headerSep = nil
local titleFS = nil
local previewToggleBtn = nil
local closeHeaderBtn = nil

-- Sidebar widgets
local sidebarFrame = nil
local sidebarBg = nil
local sidebarSep = nil
local brandIcon = nil
local brandTitleFS = nil
local brandSubFS = nil
local brandSep = nil
local navButtons = {}
local navOrder = {}
local quickSep = nil
local quickUnlockBtn = nil
local quickBindBtn = nil
local quickViewBtn = nil
local quickResetPageBtn = nil

-- Main scroll area
local scrollFrame = nil
local scrollChild = nil
local scrollTrack = nil
local scrollThumb = nil
local pages = {}
local pageHeights = {}
local sectionCards = {}
local allToggles = {}
local allSliders = {}

-- General page widgets
local showWindowToggle = nil
local lockWindowToggle = nil
local minimapToggle = nil
local resetPosBtn = nil
local openSetupBtn = nil
local showSoloToggle = nil
local showGroupToggle = nil
local hideInCombatToggle = nil
local thresholdButtons = {}
local threshLbl = nil
local threshHintFS = nil
local shortcutsFS = nil

-- Appearance page widgets
local themeSketchCards = {}
local viewSketchCards = {}
local menuSketchCards = {}
local menuCard = nil
local menuDirContainer = nil
local menuDirMiniLbl = nil
local menuDirMiniBtnA = nil
local menuDirMiniBtnB = nil
local menuDirFullLbl = nil
local menuDirFullBtnL = nil
local menuDirFullBtnR = nil
local menuOptsContainer = nil
local menuTriggerLbl = nil
local menuTriggerRightBtn = nil
local menuTriggerHoverBtn = nil
local hideAssignedToggle = nil
local layoutCard = nil
local resetLayoutBtn = nil
local orientButtons = {}
local wrapSlider = nil
local sizeSlider = nil
local gapSlider = nil
local padSlider = nil
local scaleSlider = nil
local miniFramelessToggle = nil
local opacitySlider = nil
local autoHighlightToggle = nil
local indicatorsCard = nil
local durationBarToggle = nil
local cooldownSweepToggle = nil
local partyDotsLbl = nil
local partyDotsButtons = {}
local pulseWarnToggle = nil

-- Reagents page widgets
local reagentToggles = {}
local shoppingToggles = {}
local wardrobeToggles = {}
local openWardrobeBtn = nil
local notifyScreenLbl = nil
local notifyScreenButtons = {}
local testToastBtn = nil
local resetToastBtn = nil
local openShopListBtn = nil
local dropZoneBtn = nil
local dropZoneFS = nil
local reagentItemsCard = nil
local reagentItemsContainer = nil
local reagentEmptyFS = nil
local reagentRows = {}

-- Class page widgets
local classControls = {} -- list of { spec, kind, widget, buttons, labelFS, infoFS }
local visibleActionPills = {} -- list of { key, button, icon, labelFS }
local visibleActionsHintFS = nil

-- Alerts & Ready Check page widgets
local dispelCapsFS = nil
local dispelEnabledToggle = nil
local dispelScopeLbl = nil
local dispelScopeButtons = {}
local dispelChannelLbl = nil
local dispelChannelButtons = {}
local dispelSoundToggle = nil
local dispelChatToggle = nil
local testDispelBtn = nil
local readyCheckEnabledToggle = nil
local readyCheckChannelLbl = nil
local readyCheckChannelButtons = {}
local readyCheckChatToggle = nil
local testReadyCheckBtn = nil
local dispelGridToggle = nil
local dispelGridSizeSlider = nil
local dispelGridOpacitySlider = nil
local dispelGridHintFS = nil

-- Profiles page widgets
local includePosToggle = nil
local profileExportBtn = nil
local profileImportBtn = nil
local profileClearBtn = nil
local profileEditBox = nil
local profileEditBg = nil
local profileStatusFS = nil
local profileHintFS = nil
local includeProfilePositions = false

-- Live Preview panel widgets
local previewPanel = nil
local previewBg = nil
local previewSep = nil
local previewTitleFS = nil
local previewSubFS = nil
local previewStage = nil
local previewMockBox = nil
local previewMockHeader = nil
local previewMockTitle = nil
local previewMockFooter = nil
local previewMockGrip = nil
local previewMockExpand = nil
local previewIcons = {}
local previewRows = {}
local previewMenuBox = nil
local previewMenuTitle = nil
local previewMenuDots = {}
local previewMetaFS = nil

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
    eb:SetBackdrop(FLAT_BACKDROP)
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
            local maxVal = (type(self._mdMax) == "number" and self._mdMax > 0) and self._mdMax or 999
            n = math.max(0, math.min(maxVal, math.floor(n + 0.5)))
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

local function AddSectionCard(parent, title)
    local card = ns.Theme.CreateSectionCard(parent, title, CARD_WIDTH)
    sectionCards[#sectionCards + 1] = card
    return card
end

local function AddToggle(parent, label, onToggle, tooltip)
    local t = ns.Theme.CreateThemedToggle(parent, label, CARD_INNER_W, onToggle)
    if tooltip then
        AttachTooltip(t, tooltip)
    end
    allToggles[#allToggles + 1] = t
    return t
end

-- Visual mini-sketch card rendered purely with CreateTexture() primitives (no external assets).
local function CreateSketchCard(parent, width, height, labelText, onClick, onHover)
    local card = CreateFrame("Button", nil, parent, "BackdropTemplate")
    card:SetSize(width, height)
    card:SetBackdrop(FLAT_BACKDROP)

    local hl = card:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.08)

    local canvas = CreateFrame("Frame", nil, card)
    canvas:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -7)
    canvas:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, 22)
    card.canvas = canvas

    local label = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 6, 5)
    label:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -6, 5)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    label:SetText(labelText or "")
    card.label = label

    local activeBar = card:CreateTexture(nil, "OVERLAY")
    activeBar:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 1, 1)
    activeBar:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -1, 1)
    activeBar:SetHeight(2)
    activeBar:Hide()
    card.activeBar = activeBar

    card._selected = false
    card._disabled = false

    card:SetScript("OnClick", function(self)
        if self._disabled then
            return
        end
        if type(onClick) == "function" then
            onClick(self)
        end
    end)

    card:SetScript("OnEnter", function(self)
        if type(onHover) == "function" then
            onHover(self, true)
        end
        if self._tooltip and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self._tooltip, nil, nil, nil, nil, true)
            GameTooltip:Show()
        end
    end)

    card:SetScript("OnLeave", function(self)
        if type(onHover) == "function" then
            onHover(self, false)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    return card
end

local function PaintSketchCard(card, isSelected, isDisabled)
    if not card then
        return
    end
    local p = ns.Theme.GetPalette()
    card._selected = isSelected and true or false
    card._disabled = isDisabled and true or false

    if isDisabled then
        card:SetBackdropColor(0.08, 0.09, 0.11, 0.55)
        card:SetBackdropBorderColor(0.22, 0.24, 0.28, 0.50)
        card.label:SetTextColor(0.46, 0.48, 0.54)
        card.activeBar:Hide()
    elseif isSelected then
        card:SetBackdropColor(p.btnActive[1] * 0.42, p.btnActive[2] * 0.42, p.btnActive[3] * 0.42, 0.90)
        card:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
        card.label:SetTextColor(1.0, 1.0, 1.0)
        card.activeBar:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
        card.activeBar:Show()
    else
        card:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.86)
        card:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.65)
        card.label:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        card.activeBar:Hide()
    end
    ns.Theme.ApplyFont(card.label, 11)
end

local function PaintModernThemeSketch(sketch, schemeId)
    if not sketch then
        return
    end
    local mp = (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette("modern", schemeId) or nil
    local bgCol = (mp and mp.bg) or { 0.10, 0.08, 0.06, 0.95 }
    local borderCol = (mp and mp.border) or { 0.62, 0.49, 0.24, 0.95 }
    local hdrCol = (mp and mp.headerBg) or { 0.18, 0.13, 0.08, 0.98 }
    local slotCol = (mp and mp.accent) or { 1.00, 0.82, 0.18 }
    sketch.frame:SetBackdropColor(bgCol[1], bgCol[2], bgCol[3], bgCol[4] or 0.96)
    sketch.frame:SetBackdropBorderColor(borderCol[1], borderCol[2], borderCol[3], borderCol[4] or 0.95)
    sketch.hdr:SetColorTexture(hdrCol[1], hdrCol[2], hdrCol[3], hdrCol[4] or 0.98)
    for i = 1, #sketch.boxes do
        sketch.boxes[i]:SetColorTexture(slotCol[1], slotCol[2], slotCol[3], (i == 2) and 0.95 or 0.55)
    end
end

local function DrawThemeSketch(canvas, themeId)
    local frame = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
    frame:SetPoint("CENTER", canvas, "CENTER", 0, 0)
    frame:SetSize(82, 42)
    frame:SetBackdrop(FLAT_BACKDROP)

    local hdr = frame:CreateTexture(nil, "ARTWORK")
    hdr:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    hdr:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    hdr:SetHeight(9)

    local boxes = {}
    for i = 1, 3 do
        local box = frame:CreateTexture(nil, "OVERLAY")
        box:SetSize(16, 16)
        box:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8 + (i - 1) * 24, 6)
        boxes[i] = box
    end

    local sketch = { frame = frame, hdr = hdr, boxes = boxes }
    if themeId == "modern" then
        PaintModernThemeSketch(sketch, nil)
        return sketch
    end

    local bgCol, borderCol, hdrCol, slotCol
    if themeId == "blizzard" then
        bgCol = { 0.12, 0.09, 0.06, 0.96 }
        borderCol = { 0.82, 0.66, 0.28, 1.0 }
        hdrCol = { 0.34, 0.16, 0.08, 0.95 }
        slotCol = { 0.92, 0.74, 0.25, 0.90 }
    else
        bgCol = { 0.06, 0.07, 0.09, 0.96 }
        borderCol = { 0.30, 0.80, 0.72, 0.95 }
        hdrCol = { 0.10, 0.14, 0.17, 0.96 }
        slotCol = { 0.30, 0.85, 0.76, 0.92 }
    end

    frame:SetBackdropColor(bgCol[1], bgCol[2], bgCol[3], bgCol[4])
    frame:SetBackdropBorderColor(borderCol[1], borderCol[2], borderCol[3], borderCol[4])
    hdr:SetColorTexture(hdrCol[1], hdrCol[2], hdrCol[3], hdrCol[4])
    for i = 1, #boxes do
        boxes[i]:SetColorTexture(slotCol[1], slotCol[2], slotCol[3], (i == 2) and 0.95 or 0.55)
    end
    return sketch
end

local function CreateSchemeSwatchButton(parent, width, height, schemeId, labelText, onClick, onHover)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop(FLAT_BACKDROP)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.12)
    hl:SetBlendMode("ADD")

    local rim = btn:CreateTexture(nil, "ARTWORK")
    rim:SetSize(12, 12)
    rim:SetPoint("LEFT", btn, "LEFT", 6, 0)
    rim:SetColorTexture(0, 0, 0, 0.75)

    local swatch = btn:CreateTexture(nil, "OVERLAY")
    swatch:SetSize(10, 10)
    swatch:SetPoint("CENTER", rim, "CENTER", 0, 0)
    btn.swatch = swatch

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", rim, "RIGHT", 6, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetText(labelText or schemeId)
    btn.label = fs
    btn._schemeId = schemeId

    btn:SetScript("OnClick", function(self)
        if type(onClick) == "function" then
            onClick(self, self._schemeId)
        end
    end)
    btn:SetScript("OnEnter", function(self)
        if type(onHover) == "function" then
            onHover(self, self._schemeId, true)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if type(onHover) == "function" then
            onHover(self, self._schemeId, false)
        end
    end)

    return btn
end

local function PaintSchemeSwatchButton(btn, isSelected)
    if not btn then
        return
    end
    local p = ns.Theme.GetPalette()
    if btn.swatch and ns.Theme and ns.Theme.GetModernSchemeSwatch then
        local sr, sg, sb = ns.Theme.GetModernSchemeSwatch(btn._schemeId)
        btn.swatch:SetColorTexture(sr, sg, sb, 1.0)
    end
    if isSelected then
        btn:SetBackdropColor(p.btnActive[1], p.btnActive[2], p.btnActive[3], p.btnActive[4])
        btn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
        btn.label:SetTextColor(1.0, 1.0, 1.0)
    else
        btn:SetBackdropColor(p.btnBg[1], p.btnBg[2], p.btnBg[3], p.btnBg[4])
        btn:SetBackdropBorderColor(p.btnBorder[1], p.btnBorder[2], p.btnBorder[3], 0.85)
        btn.label:SetTextColor(p.btnText[1], p.btnText[2], p.btnText[3])
    end
    ns.Theme.ApplyFont(btn.label, 11)
end

local function DrawViewSketch(canvas, isMini)
    if isMini then
        local bar = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
        bar:SetSize(128, 28)
        bar:SetPoint("CENTER", canvas, "CENTER", 0, 0)
        bar:SetBackdrop(FLAT_BACKDROP)
        bar:SetBackdropColor(0.09, 0.12, 0.17, 0.95)
        bar:SetBackdropBorderColor(0.38, 0.58, 0.84, 0.90)

        local grip = bar:CreateTexture(nil, "ARTWORK")
        grip:SetSize(5, 16)
        grip:SetPoint("LEFT", bar, "LEFT", 5, 0)
        grip:SetColorTexture(0.45, 0.76, 1.0, 0.65)

        for i = 1, 4 do
            local slot = bar:CreateTexture(nil, "OVERLAY")
            slot:SetSize(18, 18)
            slot:SetPoint("LEFT", bar, "LEFT", 15 + (i - 1) * 22, 0)
            if i == 2 then
                slot:SetColorTexture(0.92, 0.68, 0.18, 0.92)
            elseif i == 3 then
                slot:SetColorTexture(0.24, 0.74, 0.42, 0.92)
            else
                slot:SetColorTexture(0.36, 0.56, 0.82, 0.82)
            end
        end

        local plus = bar:CreateTexture(nil, "ARTWORK")
        plus:SetSize(12, 18)
        plus:SetPoint("RIGHT", bar, "RIGHT", -5, 0)
        plus:SetColorTexture(0.30, 0.38, 0.50, 0.85)
    else
        local win = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
        win:SetSize(102, 46)
        win:SetPoint("CENTER", canvas, "CENTER", 0, 0)
        win:SetBackdrop(FLAT_BACKDROP)
        win:SetBackdropColor(0.09, 0.12, 0.17, 0.95)
        win:SetBackdropBorderColor(0.38, 0.58, 0.84, 0.90)

        local hdr = win:CreateTexture(nil, "ARTWORK")
        hdr:SetPoint("TOPLEFT", win, "TOPLEFT", 2, -2)
        hdr:SetPoint("TOPRIGHT", win, "TOPRIGHT", -2, -2)
        hdr:SetHeight(8)
        hdr:SetColorTexture(0.16, 0.24, 0.36, 0.95)

        for row = 1, 3 do
            local ry = -13 - (row - 1) * 10
            local ico = win:CreateTexture(nil, "OVERLAY")
            ico:SetSize(7, 7)
            ico:SetPoint("TOPLEFT", win, "TOPLEFT", 6, ry)
            ico:SetColorTexture(0.42, 0.76, 1.0, (row == 1) and 0.95 or 0.70)

            local ln = win:CreateTexture(nil, "OVERLAY")
            ln:SetSize(row == 2 and 52 or 68, 4)
            ln:SetPoint("LEFT", ico, "RIGHT", 5, 0)
            ln:SetColorTexture(0.75, 0.80, 0.90, 0.55)
        end
    end
end

local function DrawMenuSketch(canvas, style)
    if style == "radial" then
        local center = canvas:CreateTexture(nil, "OVERLAY")
        center:SetSize(12, 12)
        center:SetPoint("CENTER", canvas, "CENTER", 0, 0)
        center:SetColorTexture(0.42, 0.76, 1.0, 1.0)

        local offsets = { { 0, 16 }, { 16, 0 }, { 0, -16 }, { -16, 0 } }
        for i = 1, #offsets do
            local sat = canvas:CreateTexture(nil, "ARTWORK")
            sat:SetSize(10, 10)
            sat:SetPoint("CENTER", canvas, "CENTER", offsets[i][1], offsets[i][2])
            sat:SetColorTexture(0.76, 0.84, 0.96, 0.78)
        end
    elseif style == "flyout" then
        local anchor = canvas:CreateTexture(nil, "OVERLAY")
        anchor:SetSize(13, 13)
        anchor:SetPoint("CENTER", canvas, "CENTER", -28, 0)
        anchor:SetColorTexture(0.42, 0.76, 1.0, 1.0)

        local strip = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
        strip:SetSize(56, 20)
        strip:SetPoint("LEFT", anchor, "RIGHT", 5, 0)
        strip:SetBackdrop(FLAT_BACKDROP)
        strip:SetBackdropColor(0.09, 0.12, 0.17, 0.95)
        strip:SetBackdropBorderColor(0.38, 0.58, 0.84, 0.90)

        for i = 1, 3 do
            local item = strip:CreateTexture(nil, "OVERLAY")
            item:SetSize(12, 12)
            item:SetPoint("LEFT", strip, "LEFT", 5 + (i - 1) * 17, 0)
            item:SetColorTexture(0.76, 0.84, 0.96, 0.82)
        end
    else
        local anchor = canvas:CreateTexture(nil, "OVERLAY")
        anchor:SetSize(13, 13)
        anchor:SetPoint("CENTER", canvas, "CENTER", -26, 0)
        anchor:SetColorTexture(0.42, 0.76, 1.0, 1.0)

        local grid = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
        grid:SetSize(46, 36)
        grid:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
        grid:SetBackdrop(FLAT_BACKDROP)
        grid:SetBackdropColor(0.09, 0.12, 0.17, 0.95)
        grid:SetBackdropBorderColor(0.38, 0.58, 0.84, 0.90)

        for r = 0, 1 do
            for c = 0, 1 do
                local cell = grid:CreateTexture(nil, "OVERLAY")
                cell:SetSize(14, 11)
                cell:SetPoint("TOPLEFT", grid, "TOPLEFT", 6 + c * 20, -5 - r * 15)
                cell:SetColorTexture(0.76, 0.84, 0.96, 0.82)
            end
        end
    end
end

local function UpdateScrollbar()
    if not (scrollFrame and scrollChild and scrollTrack and scrollThumb) then
        return
    end
    local viewH = scrollFrame:GetHeight() or 1
    local contentH = math.max(viewH, pageHeights[activeCategory] or viewH)
    scrollChild:SetHeight(contentH)

    local maxScroll = math.max(0, contentH - viewH)
    local cur = scrollFrame:GetVerticalScroll() or 0
    if cur > maxScroll then
        cur = maxScroll
        scrollFrame:SetVerticalScroll(cur)
    elseif cur < 0 then
        cur = 0
        scrollFrame:SetVerticalScroll(0)
    end

    if maxScroll <= 1 then
        scrollTrack:Hide()
        scrollThumb:Hide()
        return
    end
    scrollTrack:Show()
    scrollThumb:Show()
    local trackH = scrollTrack:GetHeight() or viewH
    local thumbH = math.max(28, math.floor((viewH / contentH) * trackH))
    local travel = math.max(1, trackH - thumbH)
    local frac = cur / maxScroll
    scrollThumb:SetHeight(thumbH)
    scrollThumb:ClearAllPoints()
    scrollThumb:SetPoint("TOP", scrollTrack, "TOP", 0, -math.floor(frac * travel))
end

local function CollectPreviewItems()
    local items = {}
    if ns.activeModule and type(ns.activeModule.GetActionDescriptors) == "function" then
        local ok, descs = pcall(ns.activeModule.GetActionDescriptors, ns)
        local modId = ns.activeModule.id
        if ok and type(descs) == "table" then
            for i = 1, #descs do
                local d = descs[i]
                local userHidden = (d and modId and ns.UI and ns.UI.IsActionHidden)
                    and ns.UI.IsActionHidden(modId, d.key) or false
                if d and d.visible ~= false and not userHidden then
                    local icon = d.iconTexture
                    if not icon and ns.SpellUtil and ns.SpellUtil.GetSpellMeta then
                        local meta = ns.SpellUtil.GetSpellMeta(d.spellID or d.iconSpellID)
                        icon = meta and meta.iconID
                    end
                    items[#items + 1] = {
                        label = d.label or d.key or "Action",
                        status = d.statusText or L.LABEL_READY,
                        icon = icon or FALLBACK_PREVIEW_ICONS[((#items) % #FALLBACK_PREVIEW_ICONS) + 1],
                        borderState = d.borderState or "normal",
                    }
                end
            end
        end
    end
    if #items == 0 then
        for i = 1, 4 do
            items[#items + 1] = {
                label = "Action " .. i,
                status = (i == 2) and L.LABEL_MISSING or L.LABEL_ACTIVE,
                icon = FALLBACK_PREVIEW_ICONS[i],
                borderState = (i == 2) and "alert" or "ok",
            }
        end
    end
    return items
end

local function GetPreviewPalette()
    local eff = previewHoverTheme or (ns.Theme and ns.Theme.GetEffectiveTheme and ns.Theme.GetEffectiveTheme()) or "blizzard"
    if eff == "blizzard" then
        return {
            id = "blizzard",
            bg = { 0.10, 0.08, 0.06, 0.96 },
            border = { 0.82, 0.68, 0.34, 1.0 },
            header = { 0.28, 0.14, 0.08, 0.95 },
            accent = { 1.00, 0.82, 0.00 },
            text = { 1.00, 0.94, 0.80 },
            muted = { 0.82, 0.76, 0.64 },
        }
    end
    if eff == "ellesmere" and ns.Theme and ns.Theme.GetPalette and ns.Theme.GetEffectiveTheme() == "ellesmere" then
        local ep = ns.Theme.GetPalette()
        return {
            id = "ellesmere",
            bg = ep.bg,
            border = ep.border,
            header = ep.headerBg,
            accent = ep.accent,
            text = ep.titleColor,
            muted = ep.textMuted,
        }
    end
    if eff == "ellesmere" then
        return {
            id = "ellesmere",
            bg = { 0.06, 0.08, 0.10, 0.94 },
            border = { 0.28, 0.78, 0.70, 0.95 },
            header = { 0.09, 0.12, 0.15, 0.96 },
            accent = { 0.30, 0.84, 0.76 },
            text = { 0.95, 0.98, 1.00 },
            muted = { 0.72, 0.80, 0.84 },
        }
    end
    local schemeId = themeUI.hoverScheme or (ns.Theme and ns.Theme.GetModernScheme and ns.Theme.GetModernScheme()) or "wow"
    local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette("modern", schemeId)
    return {
        id = "modern",
        scheme = schemeId,
        bg = (p and p.bg) or { 0.10, 0.08, 0.06, 0.95 },
        border = (p and p.border) or { 0.62, 0.49, 0.24, 0.95 },
        header = (p and p.headerBg) or { 0.18, 0.13, 0.08, 0.98 },
        accent = (p and p.accent) or { 1.00, 0.82, 0.18 },
        text = (p and p.titleColor) or { 1.00, 0.93, 0.76 },
        muted = (p and p.textMuted) or { 0.84, 0.77, 0.64 },
    }
end

local function BorderColorForState(state, accent)
    if state == "ok" then
        return 0.20, 0.72, 0.38, 1.0
    elseif state == "warn" then
        return 0.92, 0.68, 0.16, 1.0
    elseif state == "alert" then
        return 0.88, 0.24, 0.24, 1.0
    elseif state == "selected" and accent then
        return accent[1], accent[2], accent[3], 1.0
    end
    return 0.34, 0.40, 0.50, 0.95
end

local function RefreshLivePreview()
    if not (previewPanel and previewOpen and previewMockBox) then
        return
    end

    local pp = GetPreviewPalette()
    local isMini = (ns.UI and ns.UI.IsMinimized and ns.UI.IsMinimized()) or false
    local isLocked = (ns.db and ns.db.ui and ns.db.ui.locked) and true or false
    local isFrameless = (ns.UI and ns.UI.IsMiniFrameless and ns.UI.IsMiniFrameless()) or false
    local idleOpacity = (ns.UI and ns.UI.GetIdleOpacity and ns.UI.GetIdleOpacity()) or 100
    local showDurBar = (ns.UI and ns.UI.IsDurationBarEnabled and ns.UI.IsDurationBarEnabled()) ~= false
    local partyDotsMode = (ns.UI and ns.UI.GetPartyDotsMode and ns.UI.GetPartyDotsMode()) or "all"
    local orient = (ns.UI and ns.UI.GetMiniOrientation and ns.UI.GetMiniOrientation()) or "horizontal"
    local wrapVal = (ns.UI and ns.UI.GetMiniMaxPerLine and ns.UI.GetMiniMaxPerLine()) or 0
    local btnSize = (ns.UI and ns.UI.GetMiniButtonSize and ns.UI.GetMiniButtonSize()) or 32
    local gap = (ns.UI and ns.UI.GetMiniGap and ns.UI.GetMiniGap()) or 5
    local pad = (ns.UI and ns.UI.GetMiniPad and ns.UI.GetMiniPad()) or 7
    local scalePct = (ns.UI and ns.UI.GetFullScalePercent and ns.UI.GetFullScalePercent()) or 100
    local menuStyle = previewHoverMenuStyle
        or (ns.FlyoutMenu and ns.FlyoutMenu.GetStyle and ns.FlyoutMenu.GetStyle())
        or "radial"

    local themeLabel
    if pp.id == "blizzard" then
        themeLabel = L.THEME_BLIZZARD
    elseif pp.id == "ellesmere" then
        themeLabel = L.THEME_ELLESMERE
    else
        local schLbl = (ns.Theme and ns.Theme.GetModernSchemeLabel) and ns.Theme.GetModernSchemeLabel(pp.scheme) or ""
        themeLabel = (schLbl ~= "") and string.format("%s (%s)", L.THEME_MODERN, schLbl) or L.THEME_MODERN
    end
    local viewLabel = isMini and L.SETTINGS_VIEW_MINI or L.SETTINGS_VIEW_FULL
    previewSubFS:SetText(string.format("%s · %s", themeLabel, viewLabel))

    if isMini and isFrameless then
        previewMockBox:SetBackdropColor(0, 0, 0, 0)
        previewMockBox:SetBackdropBorderColor(0, 0, 0, 0)
    else
        previewMockBox:SetBackdropColor(pp.bg[1], pp.bg[2], pp.bg[3], pp.bg[4])
        previewMockBox:SetBackdropBorderColor(pp.border[1], pp.border[2], pp.border[3], pp.border[4])
    end
    previewMockBox:SetAlpha(math.max(0.30, math.min(1.0, idleOpacity / 100)))

    local items = CollectPreviewItems()

    for i = 1, #previewIcons do
        previewIcons[i]:Hide()
    end
    for i = 1, #previewRows do
        previewRows[i]:Hide()
    end

    if isMini then
        previewMockHeader:Hide()
        previewMockFooter:Hide()

        local count = math.min(#items, 8)
        local perLine = (wrapVal >= 2) and math.min(count, wrapVal) or count
        if perLine < 1 then
            perLine = 1
        end
        local cols = (orient == "vertical") and math.ceil(count / perLine) or perLine
        local rows = (orient == "vertical") and perLine or math.ceil(count / perLine)

        local hideChrome = isFrameless and isLocked
        local gripT = isLocked and 0 or 8
        local expT = hideChrome and 0 or 12
        local effPad = hideChrome and 0 or pad
        local rawW, rawH
        if orient == "vertical" then
            rawW = cols * btnSize + math.max(0, cols - 1) * gap + effPad * 2
            rawH = rows * btnSize + math.max(0, rows - 1) * gap + effPad * 2 + gripT + expT + (hideChrome and 0 or (isLocked and 4 or 8))
        else
            rawW = cols * btnSize + math.max(0, cols - 1) * gap + effPad * 2 + gripT + expT + (hideChrome and 0 or (isLocked and 4 or 8))
            rawH = rows * btnSize + math.max(0, rows - 1) * gap + effPad * 2
        end

        local maxStageW, maxStageH = 204, 210
        local ratio = math.min(1, maxStageW / math.max(1, rawW), maxStageH / math.max(1, rawH))
        local sBtn = math.max(14, math.floor(btnSize * ratio))
        local sGap = math.max(1, math.floor(gap * ratio))
        local sPad = hideChrome and 0 or math.max(2, math.floor(effPad * ratio))
        local sGrip = isLocked and 0 or math.max(5, math.floor(gripT * ratio))
        local sExp = hideChrome and 0 or math.max(8, math.floor(expT * ratio))

        local function DecoratePreviewIcon(slot, idx)
            if slot.durBar then
                if showDurBar and (idx == 1 or idx == 2) then
                    slot.durBar:SetWidth(math.max(2, math.floor((sBtn - 2) * (idx == 1 and 0.72 or 0.35))))
                    if idx == 1 then
                        slot.durBar:SetColorTexture(0.24, 0.78, 0.44, 0.95)
                    else
                        slot.durBar:SetColorTexture(0.95, 0.72, 0.18, 0.95)
                    end
                    slot.durBar:Show()
                else
                    slot.durBar:Hide()
                end
            end
            if slot.dots then
                local showDots = (partyDotsMode ~= "off") and (idx == 1)
                for d = 1, 4 do
                    if showDots and (partyDotsMode == "all" or d == 2) then
                        if d == 2 then
                            slot.dots[d]:SetColorTexture(0.95, 0.22, 0.22, 1.0)
                        elseif d == 1 then
                            slot.dots[d]:SetColorTexture(0.78, 0.61, 0.43, 1.0)
                        elseif d == 3 then
                            slot.dots[d]:SetColorTexture(0.25, 0.78, 0.92, 1.0)
                        else
                            slot.dots[d]:SetColorTexture(1.00, 0.49, 0.04, 1.0)
                        end
                        slot.dots[d]:Show()
                    else
                        slot.dots[d]:Hide()
                    end
                end
            end
        end

        local boxW, boxH
        if orient == "vertical" then
            local gW = cols * sBtn + math.max(0, cols - 1) * sGap
            local gH = rows * sBtn + math.max(0, rows - 1) * sGap
            local startY = sPad + (isLocked and 0 or (sGrip + sGap))
            boxW = gW + sPad * 2
            boxH = startY + gH + (hideChrome and 0 or (sGap + sExp)) + sPad

            if isLocked then
                previewMockGrip:Hide()
            else
                previewMockGrip:SetSize(gW, sGrip)
                previewMockGrip:ClearAllPoints()
                previewMockGrip:SetPoint("TOPLEFT", previewMockBox, "TOPLEFT", sPad, -sPad)
                previewMockGrip:SetColorTexture(pp.accent[1], pp.accent[2], pp.accent[3], 0.55)
                previewMockGrip:Show()
            end

            for i = 1, count do
                local slot = previewIcons[i]
                local r = (i - 1) % rows
                local c = math.floor((i - 1) / rows)
                slot:SetSize(sBtn, sBtn)
                slot:ClearAllPoints()
                slot:SetPoint("TOPLEFT", previewMockBox, "TOPLEFT", sPad + c * (sBtn + sGap), -(startY + r * (sBtn + sGap)))
                slot.tex:SetTexture(items[i].icon)
                local br, bg, bb, ba = BorderColorForState(items[i].borderState, pp.accent)
                slot:SetBackdropBorderColor(br, bg, bb, ba)
                DecoratePreviewIcon(slot, i)
                slot:Show()
            end

            if hideChrome then
                previewMockExpand:Hide()
            else
                previewMockExpand:SetSize(math.min(gW, sBtn), sExp)
                previewMockExpand:ClearAllPoints()
                previewMockExpand:SetPoint("BOTTOM", previewMockBox, "BOTTOM", 0, sPad)
                previewMockExpand:SetColorTexture(pp.accent[1], pp.accent[2], pp.accent[3], 0.35)
                previewMockExpand:Show()
            end
        else
            local gW = cols * sBtn + math.max(0, cols - 1) * sGap
            local gH = rows * sBtn + math.max(0, rows - 1) * sGap
            local startX = sPad + (isLocked and 0 or (sGrip + sGap))
            boxW = startX + gW + (hideChrome and 0 or (sGap + sExp)) + sPad
            boxH = gH + sPad * 2

            if isLocked then
                previewMockGrip:Hide()
            else
                previewMockGrip:SetSize(sGrip, gH)
                previewMockGrip:ClearAllPoints()
                previewMockGrip:SetPoint("TOPLEFT", previewMockBox, "TOPLEFT", sPad, -sPad)
                previewMockGrip:SetColorTexture(pp.accent[1], pp.accent[2], pp.accent[3], 0.55)
                previewMockGrip:Show()
            end

            for i = 1, count do
                local slot = previewIcons[i]
                local c = (i - 1) % cols
                local r = math.floor((i - 1) / cols)
                slot:SetSize(sBtn, sBtn)
                slot:ClearAllPoints()
                slot:SetPoint("TOPLEFT", previewMockBox, "TOPLEFT", startX + c * (sBtn + sGap), -(sPad + r * (sBtn + sGap)))
                slot.tex:SetTexture(items[i].icon)
                local br, bg, bb, ba = BorderColorForState(items[i].borderState, pp.accent)
                slot:SetBackdropBorderColor(br, bg, bb, ba)
                DecoratePreviewIcon(slot, i)
                slot:Show()
            end

            if hideChrome then
                previewMockExpand:Hide()
            else
                previewMockExpand:SetSize(sExp, math.min(gH, sBtn))
                previewMockExpand:ClearAllPoints()
                previewMockExpand:SetPoint("RIGHT", previewMockBox, "RIGHT", -sPad, 0)
                previewMockExpand:SetColorTexture(pp.accent[1], pp.accent[2], pp.accent[3], 0.35)
                previewMockExpand:Show()
            end
        end

        previewMockBox:SetSize(math.max(40, boxW), math.max(30, boxH))
        previewMetaFS:SetText(string.format(L.SETTINGS_PREVIEW_META_MINI, btnSize, gap, pad))
    else
        previewMockGrip:Hide()
        previewMockExpand:Hide()

        local scaleFactor = 0.78 + ((scalePct - 70) / 80) * 0.22
        local boxW = math.floor(204 * scaleFactor)
        local rowCount = math.min(#items, 5)
        local rowH = math.max(26, math.floor(31 * scaleFactor))
        local rowGap = 3
        local hdrH = 18
        local ftrH = 14
        local boxH = hdrH + ftrH + rowCount * rowH + math.max(0, rowCount - 1) * rowGap + 12

        local titleFontSz = (scalePct < 85) and 9 or 10
        local statusFontSz = (scalePct < 85) and 8 or 9
        local function ApplyPreviewRowFont(fs, sz)
            if not (fs and fs.GetFont and fs.SetFont) then
                return
            end
            local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
            local curPath, _, curFlags = fs:GetFont()
            local path = (p and p.id == "ellesmere" and p.fontPath) or curPath
            if path then
                pcall(fs.SetFont, fs, path, sz, curFlags or "")
            end
        end

        previewMockBox:SetSize(boxW, boxH)

        previewMockHeader:SetColorTexture(pp.header[1], pp.header[2], pp.header[3], pp.header[4])
        previewMockHeader:Show()
        previewMockTitle:SetText(string.format("Majordomo - %s", (ns.activeModule and ns.activeModule.displayName) or ""))
        previewMockTitle:SetTextColor(pp.text[1], pp.text[2], pp.text[3])
        ApplyPreviewRowFont(previewMockTitle, 10)
        previewMockFooter:SetColorTexture(pp.header[1] * 0.85, pp.header[2] * 0.85, pp.header[3] * 0.85, 0.95)
        previewMockFooter:Show()

        for i = 1, rowCount do
            local r = previewRows[i]
            local icoSz = math.max(18, rowH - 6)
            r:SetSize(boxW - 14, rowH)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", previewMockBox, "TOPLEFT", 7, -(hdrH + 6 + (i - 1) * (rowH + rowGap)))
            r.iconFrame:SetSize(icoSz, icoSz)
            r.iconTex:SetTexture(items[i].icon)
            local br, bg, bb, ba = BorderColorForState(items[i].borderState, pp.accent)
            r.iconFrame:SetBackdropBorderColor(br, bg, bb, ba)

            r.title:ClearAllPoints()
            r.title:SetPoint("TOPLEFT", r, "TOPLEFT", icoSz + 6, -1)
            r.title:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -1)
            ApplyPreviewRowFont(r.title, titleFontSz)
            r.title:SetText(items[i].label)
            r.title:SetTextColor(pp.text[1], pp.text[2], pp.text[3])

            r.status:ClearAllPoints()
            r.status:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -2)
            r.status:SetPoint("TOPRIGHT", r.title, "BOTTOMRIGHT", 0, -2)
            ApplyPreviewRowFont(r.status, statusFontSz)
            r.status:SetText(items[i].status)
            r.status:SetTextColor(pp.muted[1], pp.muted[2], pp.muted[3])
            r:Show()
        end

        previewMetaFS:SetText(string.format(L.SETTINGS_PREVIEW_META_FULL, scalePct))
    end

    -- Menu style mini-diagram inside preview panel
    local menuLabel = (menuStyle == "flyout" and L.MENU_STYLE_FLYOUT)
        or (menuStyle == "expand" and L.MENU_STYLE_EXPAND)
        or L.MENU_STYLE_RADIAL
    if menuStyle == "flyout" and ns.FlyoutMenu and ns.FlyoutMenu.GetDirection then
        local dir
        if isMini then
            dir = (orient == "vertical") and ns.FlyoutMenu.GetDirection("miniV") or ns.FlyoutMenu.GetDirection("miniH")
        else
            dir = ns.FlyoutMenu.GetDirection("full")
        end
        local dirTxt = (dir == "up" and L.DIR_UP)
            or (dir == "down" and L.DIR_DOWN)
            or (dir == "right" and L.DIR_RIGHT)
            or L.DIR_LEFT
        previewMenuTitle:SetText(string.format("%s (%s)", menuLabel, dirTxt))
    else
        previewMenuTitle:SetText(menuLabel)
    end
    previewMenuTitle:SetTextColor(pp.accent[1], pp.accent[2], pp.accent[3])
    previewMenuBox:SetBackdropColor(pp.bg[1], pp.bg[2], pp.bg[3], 0.72)
    previewMenuBox:SetBackdropBorderColor(pp.border[1], pp.border[2], pp.border[3], 0.65)

    for i = 1, #previewMenuDots do
        previewMenuDots[i]:Hide()
    end

    -- Dot 1 = anchor button, Dots 2..5 = option slots
    local anchorDot = previewMenuDots[1]
    anchorDot:SetSize(14, 14)
    anchorDot:SetColorTexture(pp.accent[1], pp.accent[2], pp.accent[3], 1.0)
    anchorDot:ClearAllPoints()

    if menuStyle == "radial" then
        anchorDot:SetPoint("CENTER", previewMenuBox, "CENTER", 0, -8)
        anchorDot:Show()
        local radialOff = { { 0, 20 }, { 20, 0 }, { 0, -20 }, { -20, 0 } }
        for i = 1, 4 do
            local d = previewMenuDots[i + 1]
            d:SetSize(12, 12)
            d:SetColorTexture(pp.text[1], pp.text[2], pp.text[3], 0.75)
            d:ClearAllPoints()
            d:SetPoint("CENTER", anchorDot, "CENTER", radialOff[i][1], radialOff[i][2])
            d:Show()
        end
    elseif menuStyle == "flyout" then
        local dir = "right"
        if ns.FlyoutMenu and ns.FlyoutMenu.GetDirection then
            if isMini then
                dir = (orient == "vertical") and ns.FlyoutMenu.GetDirection("miniV") or ns.FlyoutMenu.GetDirection("miniH")
            else
                dir = ns.FlyoutMenu.GetDirection("full")
            end
        end
        local dx, dy = 18, 0
        local ax, ay = -34, -6
        if dir == "left" then
            dx, dy = -18, 0
            ax, ay = 34, -6
        elseif dir == "up" then
            dx, dy = 0, 14
            ax, ay = 0, -24
        elseif dir == "down" then
            dx, dy = 0, -14
            ax, ay = 0, 14
        end
        anchorDot:SetPoint("CENTER", previewMenuBox, "CENTER", ax, ay)
        anchorDot:Show()
        local maxDots = (dir == "up" or dir == "down") and 3 or 4
        for i = 1, maxDots do
            local d = previewMenuDots[i + 1]
            d:SetSize(11, 11)
            d:SetColorTexture(pp.text[1], pp.text[2], pp.text[3], 0.75)
            d:ClearAllPoints()
            d:SetPoint("CENTER", anchorDot, "CENTER", dx * i, dy * i)
            d:Show()
        end
    else
        anchorDot:SetPoint("CENTER", previewMenuBox, "CENTER", -30, -6)
        anchorDot:Show()
        local gridOff = { { 22, 8 }, { 38, 8 }, { 22, -8 }, { 38, -8 } }
        for i = 1, 4 do
            local d = previewMenuDots[i + 1]
            d:SetSize(12, 12)
            d:SetColorTexture(pp.text[1], pp.text[2], pp.text[3], 0.75)
            d:ClearAllPoints()
            d:SetPoint("CENTER", anchorDot, "CENTER", gridOff[i][1], gridOff[i][2])
            d:Show()
        end
    end
end

local function UpdateWindowWidth()
    if not settingsFrame then
        return
    end
    local w = previewOpen and (BASE_WIDTH + PREVIEW_WIDTH) or BASE_WIDTH
    settingsFrame:SetWidth(w)
    if previewPanel then
        if previewOpen then
            previewPanel:Show()
        else
            previewPanel:Hide()
        end
    end
    if previewToggleBtn then
        ns.Theme.PaintThemedButton(previewToggleBtn, previewOpen, false)
    end
end

-- Reagent rows
local function EnsureReagentRow(index)
    if reagentRows[index] then
        return reagentRows[index]
    end
    local row = CreateFrame("Frame", nil, reagentItemsContainer, "BackdropTemplate")
    row:SetSize(CARD_INNER_W, 46)
    row:SetBackdrop(FLAT_BACKDROP)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -5)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameFS:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    nameFS:SetPoint("RIGHT", row, "TOPRIGHT", -108, -14)
    nameFS:SetJustifyH("LEFT")
    nameFS:SetWordWrap(false)
    row.nameFS = nameFS

    local btnRemove = ns.Theme.CreateThemedButton(row, 18, 18, "x", function()
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.RemoveCustomItem then
            ns.ReagentManager.RemoveCustomItem(row._mdItemID)
        end
    end)
    btnRemove:SetPoint("TOPRIGHT", row, "TOPRIGHT", -5, -4)
    btnRemove:Hide()
    row.btnRemove = btnRemove

    local btn2s = ns.Theme.CreateThemedButton(row, 30, 18, L.REAGENT_QUICK_2S, function()
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, nil, (row._mdStackSize or 20) * 2, row._mdMaxLimit)
        end
    end)
    btn2s:SetPoint("TOPRIGHT", row, "TOPRIGHT", -5, -4)
    row.btn2s = btn2s

    local btn1s = ns.Theme.CreateThemedButton(row, 30, 18, L.REAGENT_QUICK_1S, function()
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, nil, row._mdStackSize or 20, row._mdMaxLimit)
        end
    end)
    btn1s:SetPoint("RIGHT", btn2s, "LEFT", -3, 0)
    row.btn1s = btn1s

    local btnOff = ns.Theme.CreateThemedButton(row, 34, 18, L.REAGENT_QUICK_OFF, function()
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, nil, 0, row._mdMaxLimit)
        end
    end)
    btnOff:SetPoint("RIGHT", btn1s, "LEFT", -3, 0)
    row.btnOff = btnOff

    local lowLbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lowLbl:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 6)
    lowLbl:SetText(L.REAGENT_COL_LOW)
    row.lowLbl = lowLbl

    local lowEB = CreateNumericEditBox(row, 48, function(val)
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, val, nil, row._mdMaxLimit)
        end
    end)
    lowEB:SetPoint("LEFT", lowLbl, "RIGHT", 6, 0)
    row.lowEB = lowEB

    local targetEB = CreateNumericEditBox(row, 52, function(val)
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
            ns.ReagentManager.SetItemConfig(row._mdItemID, nil, val, row._mdMaxLimit)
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
    if dropZoneBtn then
        dropZoneBtn:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.55)
        dropZoneBtn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.55)
    end
    if dropZoneFS then
        dropZoneFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(dropZoneFS, 10)
    end
    if openShopListBtn then
        ns.Theme.PaintThemedButton(openShopListBtn, false, false)
    end
    if openWardrobeBtn then
        ns.Theme.PaintThemedButton(openWardrobeBtn, false, false)
    end
    for i = 1, #reagentRows do
        local row = reagentRows[i]
        row:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.72)
        row:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.55)
        ns.Theme.ApplyFont(row.nameFS, 11)
        row.lowLbl:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(row.lowLbl, 10)
        row.targetLbl:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(row.targetLbl, 10)
        PaintNumericEditBox(row.lowEB)
        PaintNumericEditBox(row.targetEB)
        if row.btnRemove then
            ns.Theme.PaintThemedButton(row.btnRemove, false, false)
        end
    end
end

local function RefreshReagentsPage()
    if not pages.reagents then
        return
    end
    local rdb = ns.db and ns.db.reagents
    if rdb then
        if reagentToggles.autoBuy then
            reagentToggles.autoBuy:SetChecked(rdb.autoBuy and true or false)
        end
        if reagentToggles.showVendorButton then
            reagentToggles.showVendorButton:SetChecked(rdb.showVendorButton ~= false)
        end
        if reagentToggles.warnVisual then
            reagentToggles.warnVisual:SetChecked(rdb.warnVisual ~= false)
        end
        if reagentToggles.warnOnThresholdCross then
            reagentToggles.warnOnThresholdCross:SetChecked(rdb.warnOnThresholdCross ~= false)
        end
        if reagentToggles.warnOnCapitalEnter then
            reagentToggles.warnOnCapitalEnter:SetChecked(rdb.warnOnCapitalEnter ~= false)
        end
        if reagentToggles.warnOnLowCast then
            reagentToggles.warnOnLowCast:SetChecked(rdb.warnOnLowCast ~= false)
        end
        if reagentToggles.notifyChat then
            reagentToggles.notifyChat:SetChecked(rdb.notifyChat ~= false)
        end
        if reagentToggles.autoRepair then
            reagentToggles.autoRepair:SetChecked(rdb.autoRepair and true or false)
        end
        if reagentToggles.warnDurability then
            reagentToggles.warnDurability:SetChecked(rdb.warnDurability ~= false)
        end
        if reagentToggles.ammoEnabled then
            reagentToggles.ammoEnabled:SetChecked(rdb.ammoEnabled ~= false)
        end
        if reagentToggles.ammoTrackBoth then
            reagentToggles.ammoTrackBoth:SetChecked(rdb.ammoTrackBoth and true or false)
        end
        if reagentToggles.showFoodButton then
            reagentToggles.showFoodButton:SetChecked(rdb.showFoodButton ~= false)
        end
        if reagentToggles.showCampButton then
            reagentToggles.showCampButton:SetChecked(rdb.showCampButton ~= false)
        end
        local sdb = ns.db and ns.db.shopping
        if sdb then
            if shoppingToggles.autoOpenAtAH then shoppingToggles.autoOpenAtAH:SetChecked(sdb.autoOpenAtAH and true or false) end
            if shoppingToggles.autoOpenAtProf then shoppingToggles.autoOpenAtProf:SetChecked(sdb.autoOpenAtProf and true or false) end
            if shoppingToggles.autoOpenAtMerchant then shoppingToggles.autoOpenAtMerchant:SetChecked(sdb.autoOpenAtMerchant ~= false) end
        end
        local wdb = ns.db and ns.db.wardrobe
        if wdb then
            if wardrobeToggles.enabled then wardrobeToggles.enabled:SetChecked(wdb.enabled ~= false) end
            if wardrobeToggles.showTooltipTags then wardrobeToggles.showTooltipTags:SetChecked(wdb.showTooltipTags ~= false) end
            if wardrobeToggles.autoEnabled then wardrobeToggles.autoEnabled:SetChecked(wdb.autoEnabled ~= false) end
            if wardrobeToggles.disableAutoInInstance then wardrobeToggles.disableAutoInInstance:SetChecked(wdb.disableAutoInInstance ~= false) end
            if wardrobeToggles.protectOnUseTrinkets then wardrobeToggles.protectOnUseTrinkets:SetChecked(wdb.protectOnUseTrinkets ~= false) end
            if wardrobeToggles.autoSpecSwitch then wardrobeToggles.autoSpecSwitch:SetChecked(wdb.autoSpecSwitch and true or false) end
            if wardrobeToggles.warnReadyCheck then wardrobeToggles.warnReadyCheck:SetChecked(wdb.warnReadyCheck ~= false) end
        end
        if reagentToggles.showWeaponEnhButton then
            reagentToggles.showWeaponEnhButton:SetChecked(rdb.showWeaponEnhButton ~= false)
        end
        if reagentToggles.trackWeaponEnh then
            reagentToggles.trackWeaponEnh:SetChecked(rdb.trackWeaponEnh ~= false)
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

    local listH
    if #specs == 0 then
        if reagentEmptyFS then
            reagentEmptyFS:Show()
        end
        for i = 1, #reagentRows do
            reagentRows[i]:Hide()
        end
        listH = 24
    else
        if reagentEmptyFS then
            reagentEmptyFS:Hide()
        end
        local yOff = 0
        for i = 1, #specs do
            local ev = ns.ReagentManager.EvaluateSpec(specs[i])
            local row = EnsureReagentRow(i)
            local isCustom = (ev.spec and ev.spec.source == "custom") and true or false
            local maxLimit = (ev.spec and ev.spec.maxLimit) or ((ev.spec and ev.spec.source == "ammo") and 4000 or 999)
            row._mdItemID = ev.itemID
            row._mdStackSize = ev.stackSize
            row._mdMaxLimit = maxLimit
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", reagentItemsContainer, "TOPLEFT", 0, yOff)

            row.icon:SetTexture(ev.iconID)
            row.nameFS:SetText(string.format("%s (%d)", ev.name, ev.count))
            local col = C.ok
            if ev.state == "empty" then
                col = C.alert
            elseif ev.state == "low" then
                col = C.warn
            end
            row.nameFS:SetTextColor(col[1], col[2], col[3])

            if row.btnRemove then
                if isCustom then
                    row.btnRemove:Show()
                    row.btn2s:ClearAllPoints()
                    row.btn2s:SetPoint("RIGHT", row.btnRemove, "LEFT", -3, 0)
                else
                    row.btnRemove:Hide()
                    row.btn2s:ClearAllPoints()
                    row.btn2s:SetPoint("TOPRIGHT", row, "TOPRIGHT", -5, -4)
                end
            end

            row.lowEB._mdMax = maxLimit
            row.lowEB._mdValue = ev.low
            if not row.lowEB:HasFocus() then
                row.lowEB:SetText(tostring(ev.low))
            end
            row.targetEB._mdMax = maxLimit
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
        listH = math.abs(yOff)
    end

    PaintReagentRows()
    local dropOffset = dropZoneBtn and 38 or 0
    reagentItemsContainer:SetHeight(listH)
    reagentItemsCard:SetBodyHeight(dropOffset + listH)
    pageHeights.reagents = (reagentItemsCard._mdTopOffset or 360) + reagentItemsCard:GetHeight() + 16
end

-- Page builders
local function BuildGeneralPage(parent)
    local y = -12

    -- Card 1: Window & Access
    local winCard = AddSectionCard(parent, L.SETTINGS_CARD_WINDOW)
    winCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    local wy = 0

    showWindowToggle = AddToggle(winCard.body, L.CHK_SHOW_WINDOW, function(_, checked)
        if ns.UI and ns.UI.SetShown then
            ns.UI.SetShown(checked)
            Settings.Refresh()
        end
    end)
    showWindowToggle:SetPoint("TOPLEFT", winCard.body, "TOPLEFT", 0, wy)
    wy = wy - 28

    lockWindowToggle = AddToggle(winCard.body, L.CHK_LOCK_WINDOW, function(_, checked)
        if ns.db and ns.db.ui then
            if (ns.db.ui.locked and true or false) ~= (checked and true or false) then
                if ns.UI and ns.UI.ToggleLocked then
                    ns.UI.ToggleLocked()
                else
                    ns.db.ui.locked = checked and true or false
                end
            end
            Settings.Refresh()
        end
    end)
    lockWindowToggle:SetPoint("TOPLEFT", winCard.body, "TOPLEFT", 0, wy)
    wy = wy - 28

    minimapToggle = AddToggle(winCard.body, L.CHK_MINIMAP_BTN, function(_, checked)
        if ns.MinimapButton and ns.MinimapButton.SetShown then
            ns.MinimapButton.SetShown(checked, false)
        end
    end)
    minimapToggle:SetPoint("TOPLEFT", winCard.body, "TOPLEFT", 0, wy)
    wy = wy - 32

    resetPosBtn = ns.Theme.CreateThemedButton(winCard.body, 168, 22, L.BTN_RESET_POS, function()
        if ns.UI and ns.UI.ResetPosition then
            ns.UI.ResetPosition()
        end
    end)
    resetPosBtn:SetPoint("TOPLEFT", winCard.body, "TOPLEFT", 0, wy)

    openSetupBtn = ns.Theme.CreateThemedButton(winCard.body, 168, 22, L.BTN_OPEN_SETUP, function()
        if ns.Onboarding and ns.Onboarding.Open then
            if settingsFrame then
                settingsFrame:Hide()
            end
            ns.Onboarding.Open(1)
        end
    end)
    openSetupBtn:SetPoint("LEFT", resetPosBtn, "RIGHT", 10, 0)
    wy = wy - 24

    winCard:SetBodyHeight(math.abs(wy))
    y = y - winCard:GetHeight() - 12

    -- Card 2: Visibility Rules
    local visCard = AddSectionCard(parent, L.SETTINGS_CARD_VISIBILITY)
    visCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    local vy = 0

    showSoloToggle = AddToggle(visCard.body, L.CHK_SHOW_SOLO, function(_, checked)
        if ns.UI and ns.UI.SetShowSolo then
            ns.UI.SetShowSolo(checked)
        end
    end)
    showSoloToggle:SetPoint("TOPLEFT", visCard.body, "TOPLEFT", 0, vy)
    vy = vy - 28

    showGroupToggle = AddToggle(visCard.body, L.CHK_SHOW_GROUP, function(_, checked)
        if ns.UI and ns.UI.SetShowGroup then
            ns.UI.SetShowGroup(checked)
        end
    end)
    showGroupToggle:SetPoint("TOPLEFT", visCard.body, "TOPLEFT", 0, vy)
    vy = vy - 28

    hideInCombatToggle = AddToggle(visCard.body, L.CHK_HIDE_IN_COMBAT, function(_, checked)
        if ns.UI and ns.UI.SetHideInCombat then
            ns.UI.SetHideInCombat(checked)
        end
    end, L.TIP_HIDE_IN_COMBAT)
    hideInCombatToggle:SetPoint("TOPLEFT", visCard.body, "TOPLEFT", 0, vy)
    vy = vy - 26

    visCard:SetBodyHeight(math.abs(vy))
    y = y - visCard:GetHeight() - 12

    -- Card 3: Buff Monitoring
    local buffCard = AddSectionCard(parent, L.SETTINGS_CARD_BUFFS)
    buffCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    local by = 0

    threshLbl = buffCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    threshLbl:SetPoint("TOPLEFT", buffCard.body, "TOPLEFT", 0, by - 4)
    threshLbl:SetText(L.SETTINGS_BUFF_THRESHOLD)

    local thresholds = {
        { secs = 180, label = "3m" },
        { secs = 300, label = "5m" },
        { secs = 600, label = "10m" },
    }
    for i = 1, #thresholds do
        local t = thresholds[i]
        local b = ns.Theme.CreateThemedButton(buffCard.body, 48, 22, t.label, function()
            if ns.db then
                ns.db.buffRefreshThreshold = t.secs
                ns.RequestRefresh("THRESHOLD_CHANGE")
            end
        end)
        b:SetPoint("TOPRIGHT", buffCard.body, "TOPRIGHT", -((#thresholds - i) * 54), by)
        thresholdButtons[t.secs] = b
    end
    by = by - 30

    threshHintFS = buffCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    threshHintFS:SetPoint("TOPLEFT", buffCard.body, "TOPLEFT", 0, by)
    threshHintFS:SetPoint("TOPRIGHT", buffCard.body, "TOPRIGHT", 0, by)
    threshHintFS:SetJustifyH("LEFT")
    threshHintFS:SetWordWrap(true)
    threshHintFS:SetText(L.SETTINGS_BUFF_THRESHOLD_HINT)
    by = by - 30

    buffCard:SetBodyHeight(math.abs(by))
    y = y - buffCard:GetHeight() - 12

    -- Card 3: Slash shortcuts
    local cmdCard = AddSectionCard(parent, L.SETTINGS_CARD_SHORTCUTS)
    cmdCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    shortcutsFS = cmdCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    shortcutsFS:SetPoint("TOPLEFT", cmdCard.body, "TOPLEFT", 0, 0)
    shortcutsFS:SetPoint("TOPRIGHT", cmdCard.body, "TOPRIGHT", 0, 0)
    shortcutsFS:SetJustifyH("LEFT")
    shortcutsFS:SetWordWrap(true)
    shortcutsFS:SetText(L.SETTINGS_SHORTCUTS_TEXT)

    cmdCard:SetBodyHeight(54)
    y = y - cmdCard:GetHeight() - 16

    pageHeights.general = math.abs(y)
end

local function BuildAppearancePage(parent)
    local y = -12

    -- Card 1: Theme sketch cards + collapsible Modern color scheme swatches
    local themeCard = AddSectionCard(parent, L.SETTINGS_SECTION_THEME)
    themeCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    themeUI.themeCard = themeCard

    local cardW3 = 141
    local cardGap = 10
    local themeSpecs = {
        { id = "blizzard", label = L.THEME_BLIZZARD },
        { id = "modern", label = L.THEME_MODERN },
        { id = "ellesmere", label = L.THEME_ELLESMERE },
    }
    for i = 1, #themeSpecs do
        local spec = themeSpecs[i]
        local sc = CreateSketchCard(themeCard.body, cardW3, 78, spec.label, function()
            ns.Theme.SetTheme(spec.id, true)
        end, function(_, entered)
            if entered and (spec.id ~= "ellesmere" or ns.Theme.IsEllesmereAvailable()) then
                previewHoverTheme = spec.id
                themeUI.hoverScheme = nil
            else
                previewHoverTheme = nil
                themeUI.hoverScheme = nil
            end
            RefreshLivePreview()
        end)
        sc:SetPoint("TOPLEFT", themeCard.body, "TOPLEFT", (i - 1) * (cardW3 + cardGap), 0)
        sc._mdSketch = DrawThemeSketch(sc.canvas, spec.id)
        if spec.id == "ellesmere" and not ns.Theme.IsEllesmereAvailable() then
            sc._tooltip = L.THEME_ELLESMERE_MISSING
        end
        themeSketchCards[spec.id] = sc
    end

    local schemeContainer = CreateFrame("Frame", nil, themeCard.body)
    schemeContainer:SetPoint("TOPLEFT", themeCard.body, "TOPLEFT", 0, -86)
    schemeContainer:SetPoint("TOPRIGHT", themeCard.body, "TOPRIGHT", 0, -86)
    schemeContainer:SetHeight(100)
    themeUI.schemeContainer = schemeContainer

    local schemeLbl = schemeContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    schemeLbl:SetPoint("TOPLEFT", schemeContainer, "TOPLEFT", 0, -2)
    schemeLbl:SetText(L.SETTINGS_MODERN_SCHEME)
    themeUI.schemeLbl = schemeLbl

    local schemes = (ns.Theme and ns.Theme.GetModernSchemes) and ns.Theme.GetModernSchemes() or {}
    for i = 1, #schemes do
        local sp = schemes[i]
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local sb = CreateSchemeSwatchButton(schemeContainer, cardW3, 22, sp.id, sp.label, function(_, sid)
            if ns.Theme and ns.Theme.SetModernScheme then
                ns.Theme.SetModernScheme(sid, false, true)
            end
        end, function(_, sid, entered)
            if entered then
                previewHoverTheme = "modern"
                themeUI.hoverScheme = sid
            else
                previewHoverTheme = nil
                themeUI.hoverScheme = nil
            end
            RefreshLivePreview()
        end)
        sb:SetPoint("TOPLEFT", schemeContainer, "TOPLEFT", col * (cardW3 + cardGap), -(20 + row * 28))
        themeUI.schemeButtons[sp.id] = sb
    end

    themeCard:SetBodyHeight(82)
    y = y - themeCard:GetHeight() - 12

    -- Card 2: View Mode sketch cards (Full Window vs Mini-Bar)
    local viewCard = AddSectionCard(parent, L.SETTINGS_SECTION_VIEW)
    viewCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    themeUI.viewCard = viewCard

    local cardW2 = 217
    local viewSpecs = {
        { id = "full", label = L.SETTINGS_VIEW_FULL, minimized = false },
        { id = "mini", label = L.SETTINGS_VIEW_MINI, minimized = true },
    }
    for i = 1, #viewSpecs do
        local spec = viewSpecs[i]
        local sc = CreateSketchCard(viewCard.body, cardW2, 76, spec.label, function()
            if ns.UI and ns.UI.SetMinimized then
                ns.UI.SetMinimized(spec.minimized)
            end
        end)
        sc:SetPoint("TOPLEFT", viewCard.body, "TOPLEFT", (i - 1) * (cardW2 + cardGap), 0)
        DrawViewSketch(sc.canvas, spec.minimized)
        viewSketchCards[spec.id] = sc
    end
    viewCard:SetBodyHeight(80)
    y = y - viewCard:GetHeight() - 12

    -- Card 3: Selection Menu Style sketch cards + Flyout directions
    menuCard = AddSectionCard(parent, L.SETTINGS_SECTION_MENU)
    menuCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    local menuSpecs = {
        { id = "radial", label = L.MENU_STYLE_RADIAL },
        { id = "flyout", label = L.MENU_STYLE_FLYOUT },
        { id = "expand", label = L.MENU_STYLE_EXPAND },
    }
    for i = 1, #menuSpecs do
        local spec = menuSpecs[i]
        local sc = CreateSketchCard(menuCard.body, cardW3, 78, spec.label, function()
            if ns.FlyoutMenu and ns.FlyoutMenu.SetStyle then
                ns.FlyoutMenu.SetStyle(spec.id, true)
            end
        end, function(_, entered)
            previewHoverMenuStyle = entered and spec.id or nil
            RefreshLivePreview()
        end)
        sc:SetPoint("TOPLEFT", menuCard.body, "TOPLEFT", (i - 1) * (cardW3 + cardGap), 0)
        DrawMenuSketch(sc.canvas, spec.id)
        menuSketchCards[spec.id] = sc
    end

    menuDirContainer = CreateFrame("Frame", nil, menuCard.body)
    menuDirContainer:SetPoint("TOPLEFT", menuCard.body, "TOPLEFT", 0, -86)
    menuDirContainer:SetPoint("TOPRIGHT", menuCard.body, "TOPRIGHT", 0, -86)
    menuDirContainer:SetHeight(52)

    local dirBtnW = 86
    local dirGap = 6

    menuDirMiniLbl = menuDirContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    menuDirMiniLbl:SetPoint("TOPLEFT", menuDirContainer, "TOPLEFT", 0, -4)
    menuDirMiniLbl:SetText(L.SETTINGS_MENU_DIR_MINI)

    menuDirMiniBtnB = ns.Theme.CreateThemedButton(menuDirContainer, dirBtnW, 22, L.DIR_DOWN, function()
        local orient = (ns.UI and ns.UI.GetMiniOrientation and ns.UI.GetMiniOrientation()) or "horizontal"
        if ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            if orient == "vertical" then
                ns.FlyoutMenu.SetDirection("miniV", "right", false)
            else
                ns.FlyoutMenu.SetDirection("miniH", "down", false)
            end
        end
    end)
    menuDirMiniBtnB:SetPoint("TOPRIGHT", menuDirContainer, "TOPRIGHT", 0, 0)

    menuDirMiniBtnA = ns.Theme.CreateThemedButton(menuDirContainer, dirBtnW, 22, L.DIR_UP, function()
        local orient = (ns.UI and ns.UI.GetMiniOrientation and ns.UI.GetMiniOrientation()) or "horizontal"
        if ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            if orient == "vertical" then
                ns.FlyoutMenu.SetDirection("miniV", "left", false)
            else
                ns.FlyoutMenu.SetDirection("miniH", "up", false)
            end
        end
    end)
    menuDirMiniBtnA:SetPoint("RIGHT", menuDirMiniBtnB, "LEFT", -dirGap, 0)

    menuDirFullLbl = menuDirContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    menuDirFullLbl:SetPoint("TOPLEFT", menuDirContainer, "TOPLEFT", 0, -32)
    menuDirFullLbl:SetText(L.SETTINGS_MENU_DIR_FULL)

    menuDirFullBtnR = ns.Theme.CreateThemedButton(menuDirContainer, dirBtnW, 22, L.DIR_RIGHT, function()
        if ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            ns.FlyoutMenu.SetDirection("full", "right", false)
        end
    end)
    menuDirFullBtnR:SetPoint("TOPRIGHT", menuDirContainer, "TOPRIGHT", 0, -28)

    menuDirFullBtnL = ns.Theme.CreateThemedButton(menuDirContainer, dirBtnW, 22, L.DIR_LEFT, function()
        if ns.FlyoutMenu and ns.FlyoutMenu.SetDirection then
            ns.FlyoutMenu.SetDirection("full", "left", false)
        end
    end)
    menuDirFullBtnL:SetPoint("RIGHT", menuDirFullBtnR, "LEFT", -dirGap, 0)

    menuOptsContainer = CreateFrame("Frame", nil, menuCard.body)
    menuOptsContainer:SetPoint("TOPLEFT", menuCard.body, "TOPLEFT", 0, -144)
    menuOptsContainer:SetPoint("TOPRIGHT", menuCard.body, "TOPRIGHT", 0, -144)
    menuOptsContainer:SetHeight(56)

    menuTriggerLbl = menuOptsContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    menuTriggerLbl:SetPoint("TOPLEFT", menuOptsContainer, "TOPLEFT", 0, -4)
    menuTriggerLbl:SetText(L.SETTINGS_MENU_TRIGGER)

    local trigBtnW = 96
    menuTriggerHoverBtn = ns.Theme.CreateThemedButton(menuOptsContainer, trigBtnW, 22, L.MENU_TRIGGER_HOVER, function()
        if ns.FlyoutMenu and ns.FlyoutMenu.SetTrigger then
            ns.FlyoutMenu.SetTrigger("hover", false)
        end
    end)
    menuTriggerHoverBtn:SetPoint("TOPRIGHT", menuOptsContainer, "TOPRIGHT", 0, 0)
    AttachTooltip(menuTriggerHoverBtn, L.TIP_MENU_TRIGGER)

    menuTriggerRightBtn = ns.Theme.CreateThemedButton(menuOptsContainer, trigBtnW, 22, L.MENU_TRIGGER_RIGHTCLICK, function()
        if ns.FlyoutMenu and ns.FlyoutMenu.SetTrigger then
            ns.FlyoutMenu.SetTrigger("rightclick", false)
        end
    end)
    menuTriggerRightBtn:SetPoint("RIGHT", menuTriggerHoverBtn, "LEFT", -dirGap, 0)
    AttachTooltip(menuTriggerRightBtn, L.TIP_MENU_TRIGGER)

    hideAssignedToggle = AddToggle(menuOptsContainer, L.CHK_MENU_HIDE_ASSIGNED, function(_, checked)
        if ns.FlyoutMenu and ns.FlyoutMenu.SetHideAssigned then
            ns.FlyoutMenu.SetHideAssigned(checked, false)
        end
    end, L.TIP_MENU_HIDE_ASSIGNED)
    hideAssignedToggle:SetPoint("TOPLEFT", menuOptsContainer, "TOPLEFT", 0, -30)

    menuCard:SetBodyHeight(204)

    -- Card 4: Mini-Bar & Scaling
    layoutCard = AddSectionCard(parent, L.SETTINGS_SECTION_MINIBAR)
    resetLayoutBtn = ns.Theme.CreateThemedButton(layoutCard, 86, 18, L.BTN_RESET_LAYOUT, function()
        if ns.UI and ns.UI.ResetLayout then
            ns.UI.ResetLayout(true)
        end
    end)
    resetLayoutBtn:SetPoint("TOPRIGHT", layoutCard, "TOPRIGHT", -8, -4)
    AttachTooltip(resetLayoutBtn, L.TIP_RESET_LAYOUT)

    local ly = 0
    local orientSpecs = {
        { id = "horizontal", label = L.BAR_ORIENT_HORIZONTAL },
        { id = "vertical", label = L.BAR_ORIENT_VERTICAL },
    }
    local orientW = 217
    for i = 1, #orientSpecs do
        local spec = orientSpecs[i]
        local b = ns.Theme.CreateThemedButton(layoutCard.body, orientW, 24, spec.label, function()
            if ns.UI and ns.UI.SetMiniOrientation then
                ns.UI.SetMiniOrientation(spec.id, false)
            end
        end)
        b:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", (i - 1) * (orientW + 10), ly)
        orientButtons[spec.id] = b
    end
    ly = ly - 32

    local limits = (ns.UI and ns.UI.LIMITS) or {}

    wrapSlider = ns.Theme.CreateThemedSlider(layoutCard.body, {
        label = L.BAR_MAX_PER_ROW,
        min = 1,
        max = limits.miniMaxPerLineLimit or 12,
        step = 1,
        width = CARD_INNER_W,
        sliderWidth = 170,
        editWidth = 50,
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
    wrapSlider:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", 0, ly)
    allSliders[#allSliders + 1] = wrapSlider
    ly = ly - 28

    sizeSlider = ns.Theme.CreateThemedSlider(layoutCard.body, {
        label = L.SETTINGS_BAR_SIZE,
        min = limits.miniButtonSizeMin or 24,
        max = limits.miniButtonSizeMax or 64,
        step = 1,
        width = CARD_INNER_W,
        sliderWidth = 170,
        editWidth = 50,
        tooltip = L.TIP_BAR_SIZE,
        onChange = function(val)
            if ns.UI and ns.UI.SetMiniButtonSize then
                ns.UI.SetMiniButtonSize(val, false)
            end
        end,
    })
    sizeSlider:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", 0, ly)
    allSliders[#allSliders + 1] = sizeSlider
    ly = ly - 28

    gapSlider = ns.Theme.CreateThemedSlider(layoutCard.body, {
        label = L.SETTINGS_BAR_GAP,
        min = limits.miniGapMin or 0,
        max = limits.miniGapMax or 16,
        step = 1,
        width = CARD_INNER_W,
        sliderWidth = 170,
        editWidth = 50,
        tooltip = L.TIP_BAR_GAP,
        onChange = function(val)
            if ns.UI and ns.UI.SetMiniGap then
                ns.UI.SetMiniGap(val, false)
            end
        end,
    })
    gapSlider:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", 0, ly)
    allSliders[#allSliders + 1] = gapSlider
    ly = ly - 28

    padSlider = ns.Theme.CreateThemedSlider(layoutCard.body, {
        label = L.SETTINGS_BAR_PAD,
        min = limits.miniPadMin or 0,
        max = limits.miniPadMax or 16,
        step = 1,
        width = CARD_INNER_W,
        sliderWidth = 170,
        editWidth = 50,
        tooltip = L.TIP_BAR_PAD,
        onChange = function(val)
            if ns.UI and ns.UI.SetMiniPad then
                ns.UI.SetMiniPad(val, false)
            end
        end,
    })
    padSlider:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", 0, ly)
    allSliders[#allSliders + 1] = padSlider
    ly = ly - 28

    scaleSlider = ns.Theme.CreateThemedSlider(layoutCard.body, {
        label = L.SETTINGS_FULL_SCALE,
        min = limits.fullScalePctMin or 70,
        max = limits.fullScalePctMax or 150,
        step = 1,
        width = CARD_INNER_W,
        sliderWidth = 170,
        editWidth = 50,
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
    scaleSlider:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", 0, ly)
    allSliders[#allSliders + 1] = scaleSlider
    ly = ly - 30

    miniFramelessToggle = AddToggle(layoutCard.body, L.CHK_MINI_FRAMELESS, function(_, checked)
        if ns.UI and ns.UI.SetMiniFrameless then
            ns.UI.SetMiniFrameless(checked)
        end
    end, L.TIP_MINI_FRAMELESS)
    miniFramelessToggle:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", 0, ly)
    ly = ly - 28

    opacitySlider = ns.Theme.CreateThemedSlider(layoutCard.body, {
        label = L.SETTINGS_IDLE_OPACITY,
        min = limits.opacityMin or 30,
        max = limits.opacityMax or 100,
        step = 5,
        width = CARD_INNER_W,
        sliderWidth = 170,
        editWidth = 50,
        tooltip = L.TIP_IDLE_OPACITY,
        parseValue = function(raw)
            local cleaned = string.gsub(strtrim and strtrim(raw or "") or (raw or ""), "%%$", "")
            local n = tonumber(cleaned)
            if not n then
                return nil
            end
            return math.floor(n + 0.5)
        end,
        onChange = function(val)
            if ns.UI and ns.UI.SetIdleOpacity then
                ns.UI.SetIdleOpacity(val)
            end
        end,
    })
    opacitySlider:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", 0, ly)
    allSliders[#allSliders + 1] = opacitySlider
    ly = ly - 28

    autoHighlightToggle = AddToggle(layoutCard.body, L.CHK_AUTO_HIGHLIGHT, function(_, checked)
        if ns.UI and ns.UI.SetAutoHighlight then
            ns.UI.SetAutoHighlight(checked)
        end
    end)
    autoHighlightToggle:SetPoint("TOPLEFT", layoutCard.body, "TOPLEFT", 0, ly)
    ly = ly - 26

    layoutCard:SetBodyHeight(math.abs(ly))

    -- Card 5: Button Indicators & Effects
    indicatorsCard = AddSectionCard(parent, L.SETTINGS_CARD_INDICATORS)
    local iy = 0

    durationBarToggle = AddToggle(indicatorsCard.body, L.CHK_DURATION_BAR, function(_, checked)
        if ns.UI and ns.UI.SetDurationBar then
            ns.UI.SetDurationBar(checked)
        end
    end)
    durationBarToggle:SetPoint("TOPLEFT", indicatorsCard.body, "TOPLEFT", 0, iy)
    iy = iy - 28

    cooldownSweepToggle = AddToggle(indicatorsCard.body, L.CHK_COOLDOWN_SWEEP, function(_, checked)
        if ns.UI and ns.UI.SetCooldownSweep then
            ns.UI.SetCooldownSweep(checked)
        end
    end)
    cooldownSweepToggle:SetPoint("TOPLEFT", indicatorsCard.body, "TOPLEFT", 0, iy)
    iy = iy - 28

    partyDotsLbl = indicatorsCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    partyDotsLbl:SetPoint("TOPLEFT", indicatorsCard.body, "TOPLEFT", 0, iy - 3)
    partyDotsLbl:SetText(L.SETTINGS_PARTY_DOTS)
    iy = iy - 22

    local dotSpecs = {
        { id = "off", label = L.PARTY_DOTS_OFF },
        { id = "all", label = L.PARTY_DOTS_ALL },
        { id = "missing", label = L.PARTY_DOTS_MISSING },
    }
    local dBtnW = 141
    local dBtnGap = 10
    for i = 1, #dotSpecs do
        local spec = dotSpecs[i]
        local b = ns.Theme.CreateThemedButton(indicatorsCard.body, dBtnW, 22, spec.label, function()
            if ns.UI and ns.UI.SetPartyDotsMode then
                ns.UI.SetPartyDotsMode(spec.id)
            end
        end)
        b:SetPoint("TOPLEFT", indicatorsCard.body, "TOPLEFT", (i - 1) * (dBtnW + dBtnGap), iy)
        partyDotsButtons[spec.id] = b
    end
    iy = iy - 32

    pulseWarnToggle = AddToggle(indicatorsCard.body, L.CHK_PULSE_WARN, function(_, checked)
        if ns.UI and ns.UI.SetPulseOnWarn then
            ns.UI.SetPulseOnWarn(checked)
        end
    end)
    pulseWarnToggle:SetPoint("TOPLEFT", indicatorsCard.body, "TOPLEFT", 0, iy)
    iy = iy - 26

    indicatorsCard:SetBodyHeight(math.abs(iy))
end

local function UpdateAppearanceDynamicLayout(showModernSchemes, showMenuDirs)
    if not (themeUI.themeCard and themeUI.viewCard and menuCard and layoutCard and menuDirContainer) then
        return
    end
    if themeUI.schemeContainer then
        if showModernSchemes then
            themeUI.schemeContainer:Show()
            themeUI.themeCard:SetBodyHeight(188)
        else
            themeUI.schemeContainer:Hide()
            themeUI.themeCard:SetBodyHeight(82)
        end
    end

    local curY = -12 - themeUI.themeCard:GetHeight() - 12
    themeUI.viewCard:ClearAllPoints()
    themeUI.viewCard:SetPoint("TOPLEFT", pages.appearance, "TOPLEFT", 12, curY)
    curY = curY - themeUI.viewCard:GetHeight() - 12

    menuCard:ClearAllPoints()
    menuCard:SetPoint("TOPLEFT", pages.appearance, "TOPLEFT", 12, curY)

    if showMenuDirs then
        menuDirContainer:Show()
        if menuOptsContainer then
            menuOptsContainer:ClearAllPoints()
            menuOptsContainer:SetPoint("TOPLEFT", menuCard.body, "TOPLEFT", 0, -144)
            menuOptsContainer:SetPoint("TOPRIGHT", menuCard.body, "TOPRIGHT", 0, -144)
        end
        menuCard:SetBodyHeight(204)
    else
        menuDirContainer:Hide()
        if menuOptsContainer then
            menuOptsContainer:ClearAllPoints()
            menuOptsContainer:SetPoint("TOPLEFT", menuCard.body, "TOPLEFT", 0, -86)
            menuOptsContainer:SetPoint("TOPRIGHT", menuCard.body, "TOPRIGHT", 0, -86)
        end
        menuCard:SetBodyHeight(146)
    end
    local layoutTop = curY - menuCard:GetHeight() - 12
    layoutCard:ClearAllPoints()
    layoutCard:SetPoint("TOPLEFT", pages.appearance, "TOPLEFT", 12, layoutTop)
    local nextBottom = math.abs(layoutTop) + layoutCard:GetHeight()
    if indicatorsCard then
        local indTop = -(nextBottom + 12)
        indicatorsCard:ClearAllPoints()
        indicatorsCard:SetPoint("TOPLEFT", pages.appearance, "TOPLEFT", 12, indTop)
        nextBottom = math.abs(indTop) + indicatorsCard:GetHeight()
    end
    pageHeights.appearance = nextBottom + 16
end

local function BuildReagentsPage(parent)
    local y = -12

    local function AddReagentToggle(body, key, label, tooltip, yOff)
        local t = AddToggle(body, label, function(_, checked)
            if ns.db and ns.db.reagents then
                ns.db.reagents[key] = checked and true or false
                ns.RequestRefresh("REAGENT_CONFIG")
            end
        end, tooltip)
        t:SetPoint("TOPLEFT", body, "TOPLEFT", 0, yOff)
        reagentToggles[key] = t
        return yOff - 26
    end

    -- Card 1: Vendor Restock & Repair
    local vendorCard = AddSectionCard(parent, L.SETTINGS_SECTION_VENDOR)
    vendorCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    openShopListBtn = ns.Theme.CreateThemedButton(vendorCard, 112, 18, L.BTN_OPEN_SHOPPING_LIST, function()
        if ns.ShoppingList and ns.ShoppingList.Toggle then
            ns.ShoppingList.Toggle()
        end
    end)
    openShopListBtn:SetPoint("TOPRIGHT", vendorCard, "TOPRIGHT", -8, -4)

    local vy = 0
    vy = AddReagentToggle(vendorCard.body, "autoBuy", L.CHK_REAGENT_AUTOBUY, L.TIP_REAGENT_AUTOBUY, vy)
    vy = AddReagentToggle(vendorCard.body, "showVendorButton", L.CHK_REAGENT_VENDOR_BTN, nil, vy)
    vy = AddReagentToggle(vendorCard.body, "autoRepair", L.CHK_REPAIR_AUTO, L.TIP_REPAIR_AUTO, vy)
    vy = AddReagentToggle(vendorCard.body, "warnDurability", L.CHK_DURABILITY_WARN, nil, vy)

    local function AddShopToggle(key, label, tooltip, yOff)
        local t = AddToggle(vendorCard.body, label, function(_, checked)
            if ns.db and ns.db.shopping then
                ns.db.shopping[key] = checked and true or false
            end
        end, tooltip)
        t:SetPoint("TOPLEFT", vendorCard.body, "TOPLEFT", 0, yOff)
        shoppingToggles[key] = t
        return yOff - 26
    end
    vy = AddShopToggle("autoOpenAtAH", L.CHK_SHOP_AUTO_AH, L.TIP_SHOP_AUTO_AH, vy)
    vy = AddShopToggle("autoOpenAtProf", L.CHK_SHOP_AUTO_PROF, L.TIP_SHOP_AUTO_PROF, vy)
    vy = AddShopToggle("autoOpenAtMerchant", L.CHK_SHOP_AUTO_MERCHANT, L.TIP_SHOP_AUTO_MERCHANT, vy)
    vendorCard:SetBodyHeight(math.abs(vy))
    y = y - vendorCard:GetHeight() - 12

    -- Card 2: Smart Ammo, Weapon Enhancements & Buff Food Bar Buttons
    local supplyCard = AddSectionCard(parent, L.SETTINGS_SECTION_AMMO_FOOD)
    supplyCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    local sy = 0
    sy = AddReagentToggle(supplyCard.body, "ammoEnabled", L.CHK_AMMO_ENABLED, L.TIP_AMMO_ENABLED, sy)
    sy = AddReagentToggle(supplyCard.body, "ammoTrackBoth", L.CHK_AMMO_TRACK_BOTH, L.TIP_AMMO_TRACK_BOTH, sy)
    sy = AddReagentToggle(supplyCard.body, "showWeaponEnhButton", L.CHK_WEAPON_ENH_BUTTON, L.TIP_WEAPON_ENH_BUTTON, sy)
    sy = AddReagentToggle(supplyCard.body, "trackWeaponEnh", L.CHK_WEAPON_ENH_TRACK, nil, sy)
    sy = AddReagentToggle(supplyCard.body, "showFoodButton", L.CHK_FOOD_BUTTON, L.TIP_FOOD_BUTTON, sy)
    sy = AddReagentToggle(supplyCard.body, "showCampButton", L.CHK_CAMP_BUTTON, L.TIP_CAMP_BUTTON, sy)
    supplyCard:SetBodyHeight(math.abs(sy))
    y = y - supplyCard:GetHeight() - 12

    -- Card 2b: Wardrobe (Equipment Sets, Layers & Bank Butler)
    local wardCard = AddSectionCard(parent, L.SETTINGS_SECTION_WARDROBE)
    wardCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    openWardrobeBtn = ns.Theme.CreateThemedButton(wardCard, 112, 18, L.WARDROBE_OPEN_DRAWER, function()
        if ns.WardrobeUI and ns.WardrobeUI.OpenDrawer then
            ns.WardrobeUI.OpenDrawer()
        end
    end)
    openWardrobeBtn:SetPoint("TOPRIGHT", wardCard, "TOPRIGHT", -8, -4)

    local function AddWardToggle(key, label, tooltip, yOff)
        local t = AddToggle(wardCard.body, label, function(_, checked)
            if ns.db and ns.db.wardrobe then
                ns.db.wardrobe[key] = checked and true or false
                ns.RequestRefresh("WARDROBE_SETTINGS")
            end
        end, tooltip)
        t:SetPoint("TOPLEFT", wardCard.body, "TOPLEFT", 0, yOff)
        wardrobeToggles[key] = t
        return yOff - 26
    end

    local wdy = 0
    wdy = AddWardToggle("enabled", L.CHK_WARDROBE_ENABLED, L.TIP_WARDROBE_ENABLED, wdy)
    wdy = AddWardToggle("showTooltipTags", L.CHK_WARDROBE_TOOLTIPS, nil, wdy)
    wdy = AddWardToggle("autoEnabled", L.CHK_WARDROBE_AUTO, L.TIP_WARDROBE_AUTO, wdy)
    wdy = AddWardToggle("disableAutoInInstance", L.CHK_WARDROBE_NO_INST, nil, wdy)
    wdy = AddWardToggle("protectOnUseTrinkets", L.CHK_WARDROBE_PROTECT_ONUSE, L.TIP_WARDROBE_PROTECT_ONUSE, wdy)
    wdy = AddWardToggle("autoSpecSwitch", L.CHK_WARDROBE_SPEC_SWAP, nil, wdy)
    wdy = AddWardToggle("warnReadyCheck", L.CHK_WARDROBE_RC_GUARD, nil, wdy)
    wardCard:SetBodyHeight(math.abs(wdy))
    y = y - wardCard:GetHeight() - 12

    -- Card 2: Warnings & Channels
    local warnCard = AddSectionCard(parent, L.SETTINGS_SECTION_REAGENT_WARN)
    warnCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    resetToastBtn = ns.Theme.CreateThemedButton(warnCard, 78, 18, L.BTN_RESET_LAYOUT, function()
        if ns.ReagentManager and ns.ReagentManager.ResetToastPosition then
            ns.ReagentManager.ResetToastPosition()
        end
    end)
    resetToastBtn:SetPoint("TOPRIGHT", warnCard, "TOPRIGHT", -8, -4)

    testToastBtn = ns.Theme.CreateThemedButton(warnCard, 56, 18, L.BTN_TEST_TOAST, function()
        if ns.ReagentManager and ns.ReagentManager.ShowTestNotification then
            ns.ReagentManager.ShowTestNotification()
        end
    end)
    testToastBtn:SetPoint("RIGHT", resetToastBtn, "LEFT", -6, 0)
    AttachTooltip(testToastBtn, L.TIP_TEST_TOAST)

    local wy = 0
    wy = AddReagentToggle(warnCard.body, "warnVisual", L.CHK_REAGENT_WARN_VISUAL, nil, wy)
    wy = AddReagentToggle(warnCard.body, "warnOnThresholdCross", L.CHK_REAGENT_WARN_CROSS, nil, wy)
    wy = AddReagentToggle(warnCard.body, "warnOnCapitalEnter", L.CHK_REAGENT_WARN_CAPITAL, nil, wy)
    wy = AddReagentToggle(warnCard.body, "warnOnLowCast", L.CHK_REAGENT_WARN_CAST, nil, wy)
    wy = AddReagentToggle(warnCard.body, "notifyChat", L.CHK_REAGENT_NOTIFY_CHAT, nil, wy)
    wy = wy - 6

    notifyScreenLbl = warnCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    notifyScreenLbl:SetPoint("TOPLEFT", warnCard.body, "TOPLEFT", 0, wy)
    notifyScreenLbl:SetText(L.SETTINGS_REAGENT_NOTIFY_SCREEN)
    wy = wy - 20

    local screenSpecs = {
        { id = "off", label = L.NOTIFY_SCREEN_OFF },
        { id = "toast", label = L.NOTIFY_SCREEN_TOAST },
        { id = "banner", label = L.NOTIFY_SCREEN_BANNER },
        { id = "errors", label = L.NOTIFY_SCREEN_ERRORS },
    }
    local sBtnW = 105
    local sBtnGap = 8
    for i = 1, #screenSpecs do
        local spec = screenSpecs[i]
        local b = ns.Theme.CreateThemedButton(warnCard.body, sBtnW, 22, spec.label, function()
            if ns.db and ns.db.reagents then
                ns.db.reagents.notifyScreen = spec.id
                Settings.Refresh()
            end
        end)
        b:SetPoint("TOPLEFT", warnCard.body, "TOPLEFT", (i - 1) * (sBtnW + sBtnGap), wy)
        notifyScreenButtons[spec.id] = b
    end
    wy = wy - 26

    warnCard:SetBodyHeight(math.abs(wy))
    y = y - warnCard:GetHeight() - 12

    -- Card 4: Active Supplies, Ammo & Custom Consumables
    reagentItemsCard = AddSectionCard(parent, L.SETTINGS_SECTION_REAGENT_ITEMS)
    reagentItemsCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    reagentItemsCard._mdTopOffset = math.abs(y)

    dropZoneBtn = CreateFrame("Button", nil, reagentItemsCard.body, "BackdropTemplate")
    dropZoneBtn:SetSize(CARD_INNER_W, 30)
    dropZoneBtn:SetPoint("TOPLEFT", reagentItemsCard.body, "TOPLEFT", 0, 0)
    dropZoneBtn:SetBackdrop(FLAT_BACKDROP)
    dropZoneBtn:RegisterForDrag("LeftButton")
    local function TryAcceptDrop()
        if ns.ReagentManager and ns.ReagentManager.AddCursorItem then
            if ns.ReagentManager.AddCursorItem() then
                Settings.Refresh()
            end
        end
    end
    dropZoneBtn:SetScript("OnReceiveDrag", TryAcceptDrop)
    dropZoneBtn:SetScript("OnClick", TryAcceptDrop)

    dropZoneFS = dropZoneBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dropZoneFS:SetPoint("CENTER", dropZoneBtn, "CENTER", 0, 0)
    dropZoneFS:SetText(L.REAGENT_DROP_ZONE_TEXT)

    reagentItemsContainer = CreateFrame("Frame", nil, reagentItemsCard.body)
    reagentItemsContainer:SetPoint("TOPLEFT", reagentItemsCard.body, "TOPLEFT", 0, -38)
    reagentItemsContainer:SetPoint("TOPRIGHT", reagentItemsCard.body, "TOPRIGHT", 0, -38)
    reagentItemsContainer:SetHeight(24)

    reagentEmptyFS = reagentItemsContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    reagentEmptyFS:SetPoint("TOPLEFT", reagentItemsContainer, "TOPLEFT", 0, -2)
    reagentEmptyFS:SetText(L.REAGENT_NO_ACTIVE_ITEMS)
    reagentEmptyFS:Hide()

    reagentItemsCard:SetBodyHeight(62)
    pageHeights.reagents = math.abs(y) + reagentItemsCard:GetHeight() + 16
end

local function BuildAlertsPage(parent)
    local y = -12
    local screenSpecs = {
        { id = "off", label = L.NOTIFY_SCREEN_OFF },
        { id = "toast", label = L.NOTIFY_SCREEN_TOAST },
        { id = "banner", label = L.NOTIFY_SCREEN_BANNER },
        { id = "errors", label = L.NOTIFY_SCREEN_ERRORS },
    }
    local sBtnW = 105
    local sBtnGap = 8

    -- Card 1: Dispel & Cleansing Alerts
    local dispelCard = AddSectionCard(parent, L.SETTINGS_CARD_DISPEL)
    dispelCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    testDispelBtn = ns.Theme.CreateThemedButton(dispelCard, 56, 18, L.BTN_TEST_TOAST, function()
        if ns.DispelAlert and ns.DispelAlert.ShowTestAlert then
            ns.DispelAlert.ShowTestAlert()
        end
    end)
    testDispelBtn:SetPoint("TOPRIGHT", dispelCard, "TOPRIGHT", -8, -4)

    local dy = 0
    dispelCapsFS = dispelCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dispelCapsFS:SetPoint("TOPLEFT", dispelCard.body, "TOPLEFT", 0, dy)
    dispelCapsFS:SetPoint("TOPRIGHT", dispelCard.body, "TOPRIGHT", 0, dy)
    dispelCapsFS:SetJustifyH("LEFT")
    dispelCapsFS:SetText("")
    dy = dy - 22

    dispelEnabledToggle = AddToggle(dispelCard.body, L.CHK_DISPEL_ENABLED, function(_, checked)
        if ns.db and ns.db.alerts then
            ns.db.alerts.dispelEnabled = checked and true or false
            if ns.DispelAlert and ns.DispelAlert.RebuildCombatBanner then
                ns.DispelAlert.RebuildCombatBanner()
            end
            Settings.Refresh()
        end
    end)
    dispelEnabledToggle:SetPoint("TOPLEFT", dispelCard.body, "TOPLEFT", 0, dy)
    dy = dy - 28

    dispelScopeLbl = dispelCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dispelScopeLbl:SetPoint("TOPLEFT", dispelCard.body, "TOPLEFT", 0, dy - 3)
    dispelScopeLbl:SetText(L.SETTINGS_DISPEL_SCOPE)
    dy = dy - 22

    local scopeSpecs = {
        { id = "self", label = L.DISPEL_SCOPE_SELF },
        { id = "group", label = L.DISPEL_SCOPE_GROUP },
    }
    local scW = 217
    for i = 1, #scopeSpecs do
        local spec = scopeSpecs[i]
        local b = ns.Theme.CreateThemedButton(dispelCard.body, scW, 22, spec.label, function()
            if ns.db and ns.db.alerts then
                ns.db.alerts.dispelScope = spec.id
                if ns.DispelAlert and ns.DispelAlert.RebuildCombatBanner then
                    ns.DispelAlert.RebuildCombatBanner()
                end
                Settings.Refresh()
            end
        end)
        b:SetPoint("TOPLEFT", dispelCard.body, "TOPLEFT", (i - 1) * (scW + 10), dy)
        dispelScopeButtons[spec.id] = b
    end
    dy = dy - 32

    dispelChannelLbl = dispelCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dispelChannelLbl:SetPoint("TOPLEFT", dispelCard.body, "TOPLEFT", 0, dy - 3)
    dispelChannelLbl:SetText(L.SETTINGS_ALERT_CHANNEL)
    dy = dy - 22

    for i = 1, #screenSpecs do
        local spec = screenSpecs[i]
        local b = ns.Theme.CreateThemedButton(dispelCard.body, sBtnW, 22, spec.label, function()
            if ns.db and ns.db.alerts then
                ns.db.alerts.dispelChannel = spec.id
                if ns.DispelAlert and ns.DispelAlert.RebuildCombatBanner then
                    ns.DispelAlert.RebuildCombatBanner()
                end
                Settings.Refresh()
            end
        end)
        b:SetPoint("TOPLEFT", dispelCard.body, "TOPLEFT", (i - 1) * (sBtnW + sBtnGap), dy)
        dispelChannelButtons[spec.id] = b
    end
    dy = dy - 32

    dispelSoundToggle = AddToggle(dispelCard.body, L.CHK_DISPEL_SOUND, function(_, checked)
        if ns.db and ns.db.alerts then
            ns.db.alerts.dispelSound = checked and true or false
        end
    end)
    dispelSoundToggle:SetPoint("TOPLEFT", dispelCard.body, "TOPLEFT", 0, dy)
    dy = dy - 28

    dispelChatToggle = AddToggle(dispelCard.body, L.CHK_DISPEL_CHAT, function(_, checked)
        if ns.db and ns.db.alerts then
            ns.db.alerts.dispelChat = checked and true or false
        end
    end)
    dispelChatToggle:SetPoint("TOPLEFT", dispelCard.body, "TOPLEFT", 0, dy)
    dy = dy - 26

    dispelCard:SetBodyHeight(math.abs(dy))
    y = y - dispelCard:GetHeight() - 12

    -- Card 2: Cleansing Grid (clickable micro-squares)
    local gridCard = AddSectionCard(parent, L.SETTINGS_CARD_DISPEL_GRID)
    gridCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    local gy = 0
    dispelGridToggle = AddToggle(gridCard.body, L.CHK_DISPEL_GRID_ENABLED, function(_, checked)
        if ns.DispelGrid and ns.DispelGrid.SetEnabled then
            ns.DispelGrid.SetEnabled(checked)
        end
    end)
    dispelGridToggle:SetPoint("TOPLEFT", gridCard.body, "TOPLEFT", 0, gy)
    gy = gy - 28

    local gLimits = (ns.DispelGrid and ns.DispelGrid.LIMITS) or {}
    dispelGridSizeSlider = ns.Theme.CreateThemedSlider(gridCard.body, {
        label = L.SETTINGS_DISPEL_GRID_SIZE,
        min = gLimits.sizeMin or 18,
        max = gLimits.sizeMax or 36,
        step = 1,
        width = CARD_INNER_W,
        sliderWidth = 170,
        editWidth = 50,
        onChange = function(val)
            if ns.DispelGrid and ns.DispelGrid.SetCellSize then
                ns.DispelGrid.SetCellSize(val)
            end
        end,
    })
    dispelGridSizeSlider:SetPoint("TOPLEFT", gridCard.body, "TOPLEFT", 0, gy)
    allSliders[#allSliders + 1] = dispelGridSizeSlider
    gy = gy - 28

    dispelGridOpacitySlider = ns.Theme.CreateThemedSlider(gridCard.body, {
        label = L.SETTINGS_DISPEL_GRID_OPACITY,
        min = gLimits.opacityMin or 15,
        max = gLimits.opacityMax or 100,
        step = 5,
        width = CARD_INNER_W,
        sliderWidth = 170,
        editWidth = 50,
        parseValue = function(raw)
            local cleaned = string.gsub(strtrim and strtrim(raw or "") or (raw or ""), "%%$", "")
            local n = tonumber(cleaned)
            if not n then
                return nil
            end
            return math.floor(n + 0.5)
        end,
        onChange = function(val)
            if ns.DispelGrid and ns.DispelGrid.SetIdleOpacity then
                ns.DispelGrid.SetIdleOpacity(val)
            end
        end,
    })
    dispelGridOpacitySlider:SetPoint("TOPLEFT", gridCard.body, "TOPLEFT", 0, gy)
    allSliders[#allSliders + 1] = dispelGridOpacitySlider
    gy = gy - 28

    dispelGridHintFS = gridCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dispelGridHintFS:SetPoint("TOPLEFT", gridCard.body, "TOPLEFT", 0, gy)
    dispelGridHintFS:SetPoint("TOPRIGHT", gridCard.body, "TOPRIGHT", 0, gy)
    dispelGridHintFS:SetJustifyH("LEFT")
    dispelGridHintFS:SetWordWrap(true)
    dispelGridHintFS:SetText(L.SETTINGS_DISPEL_GRID_HINT)
    gy = gy - 32

    gridCard:SetBodyHeight(math.abs(gy))
    y = y - gridCard:GetHeight() - 12

    -- Card 3: Ready-Check Guard
    local rcCard = AddSectionCard(parent, L.SETTINGS_CARD_READYCHECK)
    rcCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    testReadyCheckBtn = ns.Theme.CreateThemedButton(rcCard, 56, 18, L.BTN_TEST_TOAST, function()
        if ns.ReadyCheck and ns.ReadyCheck.Run then
            ns.ReadyCheck.Run(true)
        end
    end)
    testReadyCheckBtn:SetPoint("TOPRIGHT", rcCard, "TOPRIGHT", -8, -4)

    local ry = 0
    readyCheckEnabledToggle = AddToggle(rcCard.body, L.CHK_READYCHECK_ENABLED, function(_, checked)
        if ns.db and ns.db.alerts then
            ns.db.alerts.readyCheckEnabled = checked and true or false
            Settings.Refresh()
        end
    end)
    readyCheckEnabledToggle:SetPoint("TOPLEFT", rcCard.body, "TOPLEFT", 0, ry)
    ry = ry - 28

    readyCheckChannelLbl = rcCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    readyCheckChannelLbl:SetPoint("TOPLEFT", rcCard.body, "TOPLEFT", 0, ry - 3)
    readyCheckChannelLbl:SetText(L.SETTINGS_ALERT_CHANNEL)
    ry = ry - 22

    for i = 1, #screenSpecs do
        local spec = screenSpecs[i]
        local b = ns.Theme.CreateThemedButton(rcCard.body, sBtnW, 22, spec.label, function()
            if ns.db and ns.db.alerts then
                ns.db.alerts.readyCheckChannel = spec.id
                Settings.Refresh()
            end
        end)
        b:SetPoint("TOPLEFT", rcCard.body, "TOPLEFT", (i - 1) * (sBtnW + sBtnGap), ry)
        readyCheckChannelButtons[spec.id] = b
    end
    ry = ry - 32

    readyCheckChatToggle = AddToggle(rcCard.body, L.CHK_READYCHECK_CHAT, function(_, checked)
        if ns.db and ns.db.alerts then
            ns.db.alerts.readyCheckChat = checked and true or false
        end
    end)
    readyCheckChatToggle:SetPoint("TOPLEFT", rcCard.body, "TOPLEFT", 0, ry)
    ry = ry - 26

    rcCard:SetBodyHeight(math.abs(ry))
    y = y - rcCard:GetHeight() - 16
    pageHeights.alerts = math.abs(y)
end

local function BuildClassPage(parent)
    if not ns.activeModule then
        pageHeights.class = 80
        return
    end
    local y = -12
    local modId = ns.activeModule.id

    -- Card 1: Generic Visible Actions Toggle-Grid (2-column icon pills)
    local descs = nil
    if ns.UI and type(ns.UI.GetAllActionDescriptors) == "function" then
        local okD, list = pcall(ns.UI.GetAllActionDescriptors)
        if okD and type(list) == "table" then
            descs = list
        end
    elseif type(ns.activeModule.GetActionDescriptors) == "function" then
        local okD, list = pcall(ns.activeModule.GetActionDescriptors, ns)
        if okD and type(list) == "table" then
            descs = list
        end
    end
    if type(descs) == "table" and #descs > 0 then
            local visCard = AddSectionCard(parent, L.SETTINGS_CARD_VISIBLE_ACTIONS)
            visCard:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

            local pillW = 217
            local pillH = 30
            local pillGapX = 10
            local pillGapY = 6
            for i = 1, #descs do
                local d = descs[i]
                local col = (i - 1) % 2
                local row = math.floor((i - 1) / 2)
                local pill = CreateFrame("Button", nil, visCard.body, "BackdropTemplate")
                pill:SetSize(pillW, pillH)
                pill:SetPoint("TOPLEFT", visCard.body, "TOPLEFT", col * (pillW + pillGapX), -(row * (pillH + pillGapY)))
                pill:SetBackdrop(FLAT_BACKDROP)

                local hl = pill:CreateTexture(nil, "HIGHLIGHT")
                hl:SetPoint("TOPLEFT", pill, "TOPLEFT", 1, -1)
                hl:SetPoint("BOTTOMRIGHT", pill, "BOTTOMRIGHT", -1, 1)
                hl:SetColorTexture(1, 1, 1, 0.08)

                local iconTex = pill:CreateTexture(nil, "ARTWORK")
                iconTex:SetSize(20, 20)
                iconTex:SetPoint("LEFT", pill, "LEFT", 6, 0)
                iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                local iconID = d.iconTexture
                if not iconID and ns.SpellUtil and ns.SpellUtil.GetSpellMeta then
                    local meta = ns.SpellUtil.GetSpellMeta(d.spellID or d.iconSpellID)
                    iconID = meta and meta.iconID
                end
                iconTex:SetTexture(iconID or 134400)

                local lbl = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                lbl:SetPoint("LEFT", iconTex, "RIGHT", 8, 0)
                lbl:SetPoint("RIGHT", pill, "RIGHT", -8, 0)
                lbl:SetJustifyH("LEFT")
                lbl:SetWordWrap(false)
                lbl:SetText(d.label or d.key)

                local actionKey = d.key
                pill:SetScript("OnClick", function()
                    if ns.UI and ns.UI.IsActionHidden and ns.UI.SetActionHidden then
                        local curHidden = ns.UI.IsActionHidden(modId, actionKey)
                        ns.UI.SetActionHidden(modId, actionKey, not curHidden)
                    end
                end)

                visibleActionPills[#visibleActionPills + 1] = {
                    key = actionKey,
                    button = pill,
                    icon = iconTex,
                    labelFS = lbl,
                }
            end

            local rowsUsed = math.ceil(#descs / 2)
            local gridH = rowsUsed * pillH + math.max(0, rowsUsed - 1) * pillGapY

            visibleActionsHintFS = visCard.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            visibleActionsHintFS:SetPoint("TOPLEFT", visCard.body, "TOPLEFT", 0, -(gridH + 8))
            visibleActionsHintFS:SetPoint("TOPRIGHT", visCard.body, "TOPRIGHT", 0, -(gridH + 8))
            visibleActionsHintFS:SetJustifyH("LEFT")
            visibleActionsHintFS:SetWordWrap(true)
            visibleActionsHintFS:SetText(L.SETTINGS_VISIBLE_ACTIONS_HINT)

            visCard:SetBodyHeight(gridH + 34)
            y = y - visCard:GetHeight() - 12
    end

    if type(ns.activeModule.GetSettingsControls) ~= "function" then
        pageHeights.class = math.abs(y) + 8
        return
    end
    local specs = ns.activeModule.GetSettingsControls(ns) or {}
    local groups = {}
    local groupByTitle = {}

    for i = 1, #specs do
        local sp = specs[i]
        local sec = sp.section or ns.activeModule.displayName or L.SETTINGS_TAB_GENERAL
        if not groupByTitle[sec] then
            groupByTitle[sec] = { title = sec, items = {} }
            groups[#groups + 1] = groupByTitle[sec]
        end
        groupByTitle[sec].items[#groupByTitle[sec].items + 1] = sp
    end

    for g = 1, #groups do
        local grp = groups[g]
        local card = AddSectionCard(parent, grp.title)
        card:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
        local cy = 0

        for i = 1, #grp.items do
            local sp = grp.items[i]
            if sp.type == "toggle" then
                local t = AddToggle(card.body, sp.label, function(_, checked)
                    if type(sp.set) == "function" then
                        sp.set(checked)
                    end
                    Settings.Refresh()
                end, sp.tooltip)
                t:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, cy)
                classControls[#classControls + 1] = { spec = sp, kind = "toggle", widget = t }
                cy = cy - 28
            elseif sp.type == "choice" and type(sp.options) == "table" and #sp.options > 0 then
                local lbl = card.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                lbl:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, cy)
                lbl:SetText(sp.label or "")
                cy = cy - 18

                local opts = sp.options
                local cols = (#opts <= 4) and #opts or 3
                local gap = 8
                local btnW = math.floor((CARD_INNER_W - (cols - 1) * gap) / cols)
                local btns = {}

                for idx = 1, #opts do
                    local opt = opts[idx]
                    local col = (idx - 1) % cols
                    local row = math.floor((idx - 1) / cols)
                    local b = ns.Theme.CreateThemedButton(card.body, btnW, 22, opt.label, function()
                        if type(sp.set) == "function" then
                            sp.set(opt.id)
                        end
                        Settings.Refresh()
                    end)
                    b:SetPoint("TOPLEFT", card.body, "TOPLEFT", col * (btnW + gap), cy - row * 28)
                    btns[opt.id] = b
                end

                local rowsUsed = math.ceil(#opts / cols)
                cy = cy - (rowsUsed * 28) - 4
                classControls[#classControls + 1] = { spec = sp, kind = "choice", buttons = btns, labelFS = lbl }
            elseif sp.type == "info" then
                local infoFS = card.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                infoFS:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, cy)
                infoFS:SetPoint("TOPRIGHT", card.body, "TOPRIGHT", 0, cy)
                infoFS:SetJustifyH("LEFT")
                infoFS:SetWordWrap(true)
                infoFS:SetText(sp.text or "")
                cy = cy - 34
                classControls[#classControls + 1] = { spec = sp, kind = "info", infoFS = infoFS }
            end
        end

        card:SetBodyHeight(math.abs(cy))
        y = y - card:GetHeight() - 12
    end

    pageHeights.class = math.abs(y) + 8
end

local function SetProfileStatus(text, isError)
    if not profileStatusFS then
        return
    end
    profileStatusFS:SetText(text or "")
    if isError then
        profileStatusFS:SetTextColor(0.95, 0.42, 0.42)
    else
        profileStatusFS:SetTextColor(0.55, 0.90, 0.68)
    end
end

local function BuildProfilesPage(parent)
    local y = -12
    local card = AddSectionCard(parent, L.SETTINGS_CARD_PROFILE_SHARE)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)

    local py = 0
    includePosToggle = AddToggle(card.body, L.CHK_PROFILE_INCLUDE_POS, function(_, checked)
        includeProfilePositions = checked and true or false
    end, L.TIP_PROFILE_INCLUDE_POS)
    includePosToggle:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, py)
    py = py - 30

    local btnW = 142
    local btnGap = 9
    profileExportBtn = ns.Theme.CreateThemedButton(card.body, btnW, 24, L.BTN_PROFILE_EXPORT, function()
        if not (ns.ProfileUtil and ns.ProfileUtil.Export) then
            SetProfileStatus(L.PROFILE_UNAVAILABLE, true)
            return
        end
        local str, err = ns.ProfileUtil.Export(ns.db, { includePositions = includeProfilePositions })
        if str then
            profileEditBox:SetText(str)
            profileEditBox:SetFocus()
            if profileEditBox.HighlightText then
                profileEditBox:HighlightText()
            end
            SetProfileStatus(L.PROFILE_EXPORT_OK, false)
        else
            SetProfileStatus((err == "UNAVAILABLE") and L.PROFILE_UNAVAILABLE or L.PROFILE_EXPORT_FAILED, true)
        end
    end)
    profileExportBtn:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, py)

    profileImportBtn = ns.Theme.CreateThemedButton(card.body, btnW, 24, L.BTN_PROFILE_IMPORT, function()
        if not (ns.ProfileUtil and ns.ProfileUtil.Import) then
            SetProfileStatus(L.PROFILE_UNAVAILABLE, true)
            return
        end
        local raw = profileEditBox:GetText() or ""
        local ok, err = ns.ProfileUtil.Import(raw, { applyPositions = includeProfilePositions })
        if ok then
            SetProfileStatus(L.PROFILE_IMPORT_OK, false)
        elseif err == "COMBAT" then
            SetProfileStatus(L.COMBAT_BLOCKED, true)
        elseif err == "UNAVAILABLE" then
            SetProfileStatus(L.PROFILE_UNAVAILABLE, true)
        else
            SetProfileStatus(L.PROFILE_IMPORT_INVALID, true)
        end
    end)
    profileImportBtn:SetPoint("LEFT", profileExportBtn, "RIGHT", btnGap, 0)

    profileClearBtn = ns.Theme.CreateThemedButton(card.body, btnW, 24, L.BTN_PROFILE_CLEAR, function()
        profileEditBox:SetText("")
        profileEditBox:ClearFocus()
        SetProfileStatus("", false)
    end)
    profileClearBtn:SetPoint("LEFT", profileImportBtn, "RIGHT", btnGap, 0)
    py = py - 34

    profileEditBg = CreateFrame("Frame", nil, card.body, "BackdropTemplate")
    profileEditBg:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, py)
    profileEditBg:SetSize(CARD_INNER_W, 132)
    profileEditBg:SetBackdrop(FLAT_BACKDROP)

    local editScroll = CreateFrame("ScrollFrame", nil, profileEditBg)
    editScroll:SetPoint("TOPLEFT", profileEditBg, "TOPLEFT", 6, -6)
    editScroll:SetPoint("BOTTOMRIGHT", profileEditBg, "BOTTOMRIGHT", -6, 6)

    profileEditBox = CreateFrame("EditBox", nil, editScroll)
    profileEditBox:SetMultiLine(true)
    profileEditBox:SetAutoFocus(false)
    profileEditBox:SetWidth(CARD_INNER_W - 16)
    profileEditBox:SetFontObject("GameFontHighlightSmall")
    profileEditBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    editScroll:SetScrollChild(profileEditBox)

    profileEditBg:EnableMouse(true)
    profileEditBg:SetScript("OnMouseDown", function()
        profileEditBox:SetFocus()
    end)
    py = py - 140

    profileStatusFS = card.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    profileStatusFS:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, py)
    profileStatusFS:SetPoint("TOPRIGHT", card.body, "TOPRIGHT", 0, py)
    profileStatusFS:SetJustifyH("LEFT")
    profileStatusFS:SetText("")
    py = py - 20

    profileHintFS = card.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    profileHintFS:SetPoint("TOPLEFT", card.body, "TOPLEFT", 0, py)
    profileHintFS:SetPoint("TOPRIGHT", card.body, "TOPRIGHT", 0, py)
    profileHintFS:SetJustifyH("LEFT")
    profileHintFS:SetWordWrap(true)
    profileHintFS:SetText(L.SETTINGS_PROFILE_HINT)
    py = py - 36

    card:SetBodyHeight(math.abs(py))
    pageHeights.profiles = math.abs(y) + card:GetHeight() + 16
end

local function BuildLivePreviewPanel(parent)
    previewPanel = CreateFrame("Frame", nil, parent)
    previewPanel:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -(HEADER_HEIGHT + 2))
    previewPanel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -2, 2)
    previewPanel:SetWidth(PREVIEW_WIDTH)

    previewBg = previewPanel:CreateTexture(nil, "BACKGROUND")
    previewBg:SetAllPoints()

    previewSep = previewPanel:CreateTexture(nil, "ARTWORK")
    previewSep:SetPoint("TOPLEFT", previewPanel, "TOPLEFT", 0, 0)
    previewSep:SetPoint("BOTTOMLEFT", previewPanel, "BOTTOMLEFT", 0, 0)
    previewSep:SetWidth(1)

    previewTitleFS = previewPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    previewTitleFS:SetPoint("TOPLEFT", previewPanel, "TOPLEFT", 12, -12)
    previewTitleFS:SetText(L.SETTINGS_PREVIEW_TITLE)

    previewSubFS = previewPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewSubFS:SetPoint("TOPLEFT", previewPanel, "TOPLEFT", 12, -28)
    previewSubFS:SetPoint("TOPRIGHT", previewPanel, "TOPRIGHT", -12, -28)
    previewSubFS:SetJustifyH("LEFT")
    previewSubFS:SetText("")

    previewStage = CreateFrame("Frame", nil, previewPanel, "BackdropTemplate")
    previewStage:SetPoint("TOPLEFT", previewPanel, "TOPLEFT", 12, -48)
    previewStage:SetPoint("TOPRIGHT", previewPanel, "TOPRIGHT", -12, -48)
    previewStage:SetHeight(236)
    previewStage:SetBackdrop(FLAT_BACKDROP)

    previewMockBox = CreateFrame("Frame", nil, previewStage, "BackdropTemplate")
    previewMockBox:SetPoint("CENTER", previewStage, "CENTER", 0, 0)
    previewMockBox:SetSize(160, 44)
    previewMockBox:SetBackdrop(FLAT_BACKDROP)

    previewMockHeader = previewMockBox:CreateTexture(nil, "ARTWORK")
    previewMockHeader:SetPoint("TOPLEFT", previewMockBox, "TOPLEFT", 1, -1)
    previewMockHeader:SetPoint("TOPRIGHT", previewMockBox, "TOPRIGHT", -1, -1)
    previewMockHeader:SetHeight(16)
    previewMockHeader:Hide()

    previewMockTitle = previewMockBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewMockTitle:SetPoint("LEFT", previewMockHeader, "LEFT", 6, 0)
    previewMockTitle:SetPoint("RIGHT", previewMockHeader, "RIGHT", -6, 0)
    previewMockTitle:SetJustifyH("LEFT")
    previewMockTitle:SetWordWrap(false)

    previewMockFooter = previewMockBox:CreateTexture(nil, "ARTWORK")
    previewMockFooter:SetPoint("BOTTOMLEFT", previewMockBox, "BOTTOMLEFT", 1, 1)
    previewMockFooter:SetPoint("BOTTOMRIGHT", previewMockBox, "BOTTOMRIGHT", -1, 1)
    previewMockFooter:SetHeight(14)
    previewMockFooter:Hide()

    previewMockGrip = previewMockBox:CreateTexture(nil, "ARTWORK")
    previewMockGrip:Hide()

    previewMockExpand = previewMockBox:CreateTexture(nil, "ARTWORK")
    previewMockExpand:Hide()

    for i = 1, 8 do
        local slot = CreateFrame("Frame", nil, previewMockBox, "BackdropTemplate")
        slot:SetSize(24, 24)
        slot:SetBackdrop(FLAT_BACKDROP)
        slot:SetBackdropColor(0.06, 0.07, 0.10, 0.95)
        local tex = slot:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
        tex:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        slot.tex = tex

        local durBar = slot:CreateTexture(nil, "OVERLAY")
        durBar:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 1, 1)
        durBar:SetHeight(2)
        durBar:SetWidth(10)
        durBar:Hide()
        slot.durBar = durBar

        local dotPts = {
            { "TOPLEFT", 2, -2 },
            { "TOPRIGHT", -2, -2 },
            { "BOTTOMLEFT", 2, 4 },
            { "BOTTOMRIGHT", -2, 4 },
        }
        slot.dots = {}
        for d = 1, 4 do
            local dot = slot:CreateTexture(nil, "OVERLAY")
            dot:SetSize(3, 3)
            dot:SetPoint(dotPts[d][1], slot, dotPts[d][1], dotPts[d][2], dotPts[d][3])
            dot:Hide()
            slot.dots[d] = dot
        end

        slot:Hide()
        previewIcons[i] = slot
    end

    for i = 1, 5 do
        local r = CreateFrame("Frame", nil, previewMockBox)
        r:SetSize(150, 22)
        local icoFrame = CreateFrame("Frame", nil, r, "BackdropTemplate")
        icoFrame:SetPoint("LEFT", r, "LEFT", 0, 0)
        icoFrame:SetSize(18, 18)
        icoFrame:SetBackdrop(FLAT_BACKDROP)
        icoFrame:SetBackdropColor(0.06, 0.07, 0.10, 0.95)
        local icoTex = icoFrame:CreateTexture(nil, "ARTWORK")
        icoTex:SetPoint("TOPLEFT", icoFrame, "TOPLEFT", 1, -1)
        icoTex:SetPoint("BOTTOMRIGHT", icoFrame, "BOTTOMRIGHT", -1, 1)
        icoTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.iconFrame = icoFrame
        r.iconTex = icoTex

        local tfs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tfs:SetPoint("TOPLEFT", r, "TOPLEFT", 24, -1)
        tfs:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -1)
        tfs:SetJustifyH("LEFT")
        tfs:SetWordWrap(false)
        if tfs.SetMaxLines then
            tfs:SetMaxLines(1)
        end
        r.title = tfs

        local sfs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sfs:SetPoint("TOPLEFT", tfs, "BOTTOMLEFT", 0, -2)
        sfs:SetPoint("TOPRIGHT", tfs, "BOTTOMRIGHT", 0, -2)
        sfs:SetJustifyH("LEFT")
        sfs:SetWordWrap(false)
        if sfs.SetMaxLines then
            sfs:SetMaxLines(1)
        end
        r.status = sfs

        r:Hide()
        previewRows[i] = r
    end

    -- Menu style mini-preview box
    previewMenuBox = CreateFrame("Frame", nil, previewPanel, "BackdropTemplate")
    previewMenuBox:SetPoint("TOPLEFT", previewStage, "BOTTOMLEFT", 0, -12)
    previewMenuBox:SetPoint("TOPRIGHT", previewStage, "BOTTOMRIGHT", 0, -12)
    previewMenuBox:SetHeight(98)
    previewMenuBox:SetBackdrop(FLAT_BACKDROP)

    previewMenuTitle = previewMenuBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewMenuTitle:SetPoint("TOPLEFT", previewMenuBox, "TOPLEFT", 8, -6)
    previewMenuTitle:SetPoint("TOPRIGHT", previewMenuBox, "TOPRIGHT", -8, -6)
    previewMenuTitle:SetJustifyH("CENTER")

    for i = 1, 5 do
        local dot = previewMenuBox:CreateTexture(nil, "OVERLAY")
        dot:SetSize(12, 12)
        dot:Hide()
        previewMenuDots[i] = dot
    end

    previewMetaFS = previewPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewMetaFS:SetPoint("BOTTOMLEFT", previewPanel, "BOTTOMLEFT", 12, 14)
    previewMetaFS:SetPoint("BOTTOMRIGHT", previewPanel, "BOTTOMRIGHT", -12, 14)
    previewMetaFS:SetJustifyH("CENTER")
    previewMetaFS:SetWordWrap(true)
    previewMetaFS:SetText("")
end

local function CreateNavButton(parent, id, labelText)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(SIDEBAR_WIDTH - 16, 28)
    btn:SetBackdrop(FLAT_BACKDROP)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.08)

    local bar = btn:CreateTexture(nil, "OVERLAY")
    bar:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -3)
    bar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 3)
    bar:SetWidth(3)
    bar:Hide()
    btn.accentBar = bar

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", btn, "LEFT", 12, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetText(labelText or id)
    btn.label = fs

    btn:SetScript("OnClick", function()
        Settings.SetTab(id)
    end)

    return btn
end

local function ResetCurrentPage()
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    if activeCategory == "general" then
        if ns.db then
            ns.db.buffRefreshThreshold = 300
            if ns.db.ui then
                ns.db.ui.showSolo = true
                ns.db.ui.showGroup = true
                ns.db.ui.hideInCombat = false
            end
        end
        if ns.MinimapButton and ns.MinimapButton.SetShown then
            ns.MinimapButton.SetShown(true, false)
        end
        if ns.UI and ns.UI.ResetPosition then
            ns.UI.ResetPosition()
        end
        ns.RequestRefresh("SETTINGS_PAGE_RESET")
        ns.Print(L.SETTINGS_PAGE_RESET_DONE)
    elseif activeCategory == "appearance" then
        if ns.UI and ns.UI.ResetLayout then
            ns.UI.ResetLayout(false)
        end
        if ns.FlyoutMenu and ns.FlyoutMenu.SetStyle then
            ns.FlyoutMenu.SetStyle("radial", false)
        end
        if ns.FlyoutMenu and ns.FlyoutMenu.SetTrigger then
            ns.FlyoutMenu.SetTrigger("rightclick", false)
        end
        if ns.FlyoutMenu and ns.FlyoutMenu.SetHideAssigned then
            ns.FlyoutMenu.SetHideAssigned(false, false)
        end
        ns.Print(L.LAYOUT_RESET)
    elseif activeCategory == "reagents" then
        if ns.db and ns.db.reagents then
            local rdb = ns.db.reagents
            rdb.autoBuy = false
            rdb.showVendorButton = true
            rdb.warnVisual = true
            rdb.warnOnThresholdCross = true
            rdb.warnOnCapitalEnter = true
            rdb.warnOnLowCast = true
            rdb.notifyChat = true
            rdb.notifyScreen = "toast"
            rdb.items = {}
        end
        if ns.ReagentManager and ns.ReagentManager.ResetToastPosition then
            ns.ReagentManager.ResetToastPosition()
        end
        ns.RequestRefresh("REAGENT_RESET")
        ns.Print(L.SETTINGS_PAGE_RESET_DONE)
    elseif activeCategory == "alerts" then
        if ns.db and ns.db.alerts then
            local adb = ns.db.alerts
            adb.dispelEnabled = true
            adb.dispelScope = "group"
            adb.dispelChannel = "toast"
            adb.dispelChat = false
            adb.dispelSound = true
            adb.readyCheckEnabled = true
            adb.readyCheckChannel = "toast"
            adb.readyCheckChat = false
            adb.dispelGridEnabled = true
            adb.dispelGridSize = 24
            adb.dispelGridIdleOpacity = 35
        end
        if ns.DispelGrid and ns.DispelGrid.ResetPosition then
            ns.DispelGrid.ResetPosition()
        end
        if ns.DispelGrid and ns.DispelGrid.RebuildRoster then
            ns.DispelGrid.RebuildRoster()
        end
        if ns.DispelAlert and ns.DispelAlert.RebuildCombatBanner then
            ns.DispelAlert.RebuildCombatBanner()
        end
        ns.Print(L.SETTINGS_PAGE_RESET_DONE)
    elseif activeCategory == "class" then
        if ns.db and type(ns.db.hiddenActions) == "table" and ns.activeModule and ns.activeModule.id then
            ns.db.hiddenActions[ns.activeModule.id] = {}
        end
        if ns.activeModule and type(ns.activeModule.ResetModuleSettings) == "function" then
            ns.activeModule.ResetModuleSettings(ns)
        elseif ns.RequestRefresh then
            ns.RequestRefresh("MODULE_SETTINGS_RESET")
        end
        ns.Print(L.SETTINGS_PAGE_RESET_DONE)
    elseif activeCategory == "profiles" then
        includeProfilePositions = false
        if profileEditBox then
            profileEditBox:SetText("")
        end
        SetProfileStatus("", false)
    end
    Settings.Refresh()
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
    end
    if headerBg then
        if useBlizzHeader then
            headerBg:Hide()
        else
            headerBg:Show()
            headerBg:SetColorTexture(p.headerBg[1], p.headerBg[2], p.headerBg[3], p.headerBg[4])
        end
    end
    if headerSep then
        if useBlizzHeader then
            headerSep:Hide()
        else
            headerSep:Show()
            headerSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], p.sep[4])
        end
    end
    if titleFS then
        if useBlizzHeader then
            titleFS:Hide()
        else
            titleFS:Show()
            titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            ns.Theme.ApplyFont(titleFS, 12)
        end
    end
    if closeHeaderBtn then
        if useBlizzHeader then
            closeHeaderBtn:Hide()
            previewToggleBtn:ClearAllPoints()
            previewToggleBtn:SetPoint("RIGHT", headerBar, "RIGHT", -28, 2)
        else
            closeHeaderBtn:Show()
            ns.Theme.PaintThemedButton(closeHeaderBtn, false, false)
            previewToggleBtn:ClearAllPoints()
            previewToggleBtn:SetPoint("RIGHT", closeHeaderBtn, "LEFT", -6, 0)
        end
    end

    if sidebarBg then
        sidebarBg:SetColorTexture(p.headerBg[1] * 0.72, p.headerBg[2] * 0.72, p.headerBg[3] * 0.72, p.isBlizzard and 0.45 or 0.78)
    end
    if sidebarSep then
        sidebarSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], 0.55)
    end
    if brandSep then
        brandSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], 0.40)
    end
    if quickSep then
        quickSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], 0.40)
    end
    if brandTitleFS then
        brandTitleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(brandTitleFS, 13)
    end
    if brandSubFS then
        brandSubFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(brandSubFS, 10)
    end

    if scrollTrack then
        scrollTrack:SetColorTexture(p.bg[1], p.bg[2], p.bg[3], 0.55)
    end
    if scrollThumb then
        scrollThumb:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.72)
    end

    for i = 1, #sectionCards do
        ns.Theme.PaintSectionCard(sectionCards[i])
    end
    for i = 1, #allToggles do
        ns.Theme.PaintThemedToggle(allToggles[i])
    end
    for i = 1, #allSliders do
        ns.Theme.PaintThemedSlider(allSliders[i])
    end

    local simpleBtns = {
        resetPosBtn,
        openSetupBtn,
        resetLayoutBtn,
        testToastBtn,
        resetToastBtn,
        testDispelBtn,
        testReadyCheckBtn,
        quickResetPageBtn,
        profileExportBtn,
        profileImportBtn,
        profileClearBtn,
    }
    for i = 1, #simpleBtns do
        if simpleBtns[i] then
            ns.Theme.PaintThemedButton(simpleBtns[i], false, false)
        end
    end

    local textLabels = { threshLbl, themeUI.schemeLbl, menuDirMiniLbl, menuDirFullLbl, menuTriggerLbl, notifyScreenLbl, partyDotsLbl, dispelScopeLbl, dispelChannelLbl, readyCheckChannelLbl }
    for i = 1, #textLabels do
        if textLabels[i] then
            textLabels[i]:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            ns.Theme.ApplyFont(textLabels[i], 11)
        end
    end

    local mutedLabels = { threshHintFS, shortcutsFS, reagentEmptyFS, profileHintFS, previewSubFS, previewMetaFS, visibleActionsHintFS, dispelCapsFS, dispelGridHintFS }
    for i = 1, #mutedLabels do
        if mutedLabels[i] then
            mutedLabels[i]:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            ns.Theme.ApplyFont(mutedLabels[i], 10)
        end
    end

    for i = 1, #classControls do
        local cc = classControls[i]
        if cc.labelFS then
            cc.labelFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            ns.Theme.ApplyFont(cc.labelFS, 11)
        end
        if cc.infoFS then
            cc.infoFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            ns.Theme.ApplyFont(cc.infoFS, 10)
        end
    end

    if profileEditBg then
        profileEditBg:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
        profileEditBg:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.85)
    end
    if profileEditBox then
        profileEditBox:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(profileEditBox, 11)
    end

    if previewBg then
        previewBg:SetColorTexture(p.headerBg[1] * 0.68, p.headerBg[2] * 0.68, p.headerBg[3] * 0.68, p.isBlizzard and 0.45 or 0.75)
    end
    if previewSep then
        previewSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], 0.55)
    end
    if previewTitleFS then
        previewTitleFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        ns.Theme.ApplyFont(previewTitleFS, 11)
    end
    if previewStage then
        previewStage:SetBackdropColor(0.04, 0.05, 0.07, 0.85)
        previewStage:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.50)
    end

    PaintReagentRows()
    Settings.Refresh()
end

local function RefreshAppearancePage(isMini)
    local selectedTheme = ns.Theme.GetSelectedTheme()
    local selectedScheme = (ns.Theme.GetModernScheme and ns.Theme.GetModernScheme()) or "wow"
    local euiAvail = ns.Theme.IsEllesmereAvailable()
    for id, sc in pairs(themeSketchCards) do
        local disabled = (id == "ellesmere") and (not euiAvail)
        PaintSketchCard(sc, selectedTheme == id, disabled)
        if id == "modern" and sc._mdSketch then
            PaintModernThemeSketch(sc._mdSketch, selectedScheme)
        end
    end
    for sid, sb in pairs(themeUI.schemeButtons) do
        PaintSchemeSwatchButton(sb, selectedScheme == sid)
    end

    for id, sc in pairs(viewSketchCards) do
        local selected = (id == "mini" and isMini) or (id == "full" and not isMini)
        PaintSketchCard(sc, selected, false)
    end

    local selectedMenu = (ns.FlyoutMenu and ns.FlyoutMenu.GetStyle and ns.FlyoutMenu.GetStyle()) or "radial"
    for id, sc in pairs(menuSketchCards) do
        PaintSketchCard(sc, selectedMenu == id, false)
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
    if menuTriggerRightBtn and menuTriggerHoverBtn and ns.FlyoutMenu and ns.FlyoutMenu.GetTrigger then
        local trig = ns.FlyoutMenu.GetTrigger()
        ns.Theme.PaintThemedButton(menuTriggerRightBtn, trig == "rightclick", false)
        ns.Theme.PaintThemedButton(menuTriggerHoverBtn, trig == "hover", false)
    end
    if hideAssignedToggle and ns.FlyoutMenu and ns.FlyoutMenu.IsHideAssignedEnabled then
        hideAssignedToggle:SetChecked(ns.FlyoutMenu.IsHideAssignedEnabled())
    end

    UpdateAppearanceDynamicLayout(selectedTheme == "modern", selectedMenu == "flyout")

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
    if miniFramelessToggle and ns.UI and ns.UI.IsMiniFrameless then
        miniFramelessToggle:SetChecked(ns.UI.IsMiniFrameless())
    end
    if opacitySlider and ns.UI and ns.UI.GetIdleOpacity then
        opacitySlider:SetValue(ns.UI.GetIdleOpacity())
    end
    if autoHighlightToggle and ns.UI and ns.UI.IsAutoHighlightEnabled then
        autoHighlightToggle:SetChecked(ns.UI.IsAutoHighlightEnabled())
    end
    if durationBarToggle and ns.UI and ns.UI.IsDurationBarEnabled then
        durationBarToggle:SetChecked(ns.UI.IsDurationBarEnabled())
    end
    if cooldownSweepToggle and ns.UI and ns.UI.IsCooldownSweepEnabled then
        cooldownSweepToggle:SetChecked(ns.UI.IsCooldownSweepEnabled())
    end
    if ns.UI and ns.UI.GetPartyDotsMode then
        local mode = ns.UI.GetPartyDotsMode()
        for id, btn in pairs(partyDotsButtons) do
            ns.Theme.PaintThemedButton(btn, mode == id, false)
        end
    end
    if pulseWarnToggle and ns.UI and ns.UI.IsPulseOnWarnEnabled then
        pulseWarnToggle:SetChecked(ns.UI.IsPulseOnWarnEnabled())
    end
end

function Settings.Refresh()
    if not settingsFrame then
        return
    end
    local p = ns.Theme.GetPalette()

    -- Sidebar nav highlight
    for i = 1, #navOrder do
        local id = navOrder[i]
        local btn = navButtons[id]
        if btn then
            local active = (id == activeCategory)
            if active then
                btn:SetBackdropColor(p.btnActive[1] * 0.55, p.btnActive[2] * 0.55, p.btnActive[3] * 0.55, 0.90)
                btn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.85)
                btn.label:SetTextColor(1.0, 1.0, 1.0)
                btn.accentBar:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
                btn.accentBar:Show()
            else
                btn:SetBackdropColor(0, 0, 0, 0)
                btn:SetBackdropBorderColor(0, 0, 0, 0)
                btn.label:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
                btn.accentBar:Hide()
            end
            ns.Theme.ApplyFont(btn.label, 11)
        end
    end

    -- Sidebar quick buttons
    local isLocked = (ns.db and ns.db.ui and ns.db.ui.locked) and true or false
    local isMini = (ns.UI and ns.UI.IsMinimized and ns.UI.IsMinimized()) or false
    local isLayoutActive = (ns.LayoutMode and ns.LayoutMode.IsActive and ns.LayoutMode.IsActive()) or false
    local isBindActive = (ns.KeybindMode and ns.KeybindMode.IsActive and ns.KeybindMode.IsActive()) or false
    if quickUnlockBtn then
        ns.Theme.PaintThemedButton(quickUnlockBtn, isLayoutActive, false)
    end
    if quickBindBtn then
        ns.Theme.PaintThemedButton(quickBindBtn, isBindActive, false)
    end
    if quickViewBtn then
        quickViewBtn:SetText(isMini and L.BTN_SWITCH_FULL or L.BTN_SWITCH_MINI)
        ns.Theme.PaintThemedButton(quickViewBtn, false, false)
    end

    -- Show only active page
    for id, pg in pairs(pages) do
        if id == activeCategory then
            pg:Show()
        else
            pg:Hide()
        end
    end

    -- General page state
    if showWindowToggle then
        showWindowToggle:SetChecked(ns.db and ns.db.ui and ns.db.ui.shown ~= false)
    end
    if lockWindowToggle then
        lockWindowToggle:SetChecked(isLocked)
    end
    if minimapToggle and ns.MinimapButton and ns.MinimapButton.IsShown then
        minimapToggle:SetChecked(ns.MinimapButton.IsShown())
    end
    if showSoloToggle and ns.UI and ns.UI.IsShowSolo then
        showSoloToggle:SetChecked(ns.UI.IsShowSolo())
    end
    if showGroupToggle and ns.UI and ns.UI.IsShowGroup then
        showGroupToggle:SetChecked(ns.UI.IsShowGroup())
    end
    if hideInCombatToggle and ns.UI and ns.UI.IsHideInCombat then
        hideInCombatToggle:SetChecked(ns.UI.IsHideInCombat())
    end
    local threshold = (ns.db and ns.db.buffRefreshThreshold) or 300
    for secs, btn in pairs(thresholdButtons) do
        ns.Theme.PaintThemedButton(btn, threshold == secs, false)
    end

    -- Appearance page state
    RefreshAppearancePage(isMini)

    -- Reagents page state
    RefreshReagentsPage()

    -- Alerts & Ready Check page state
    local adb = ns.db and ns.db.alerts
    if dispelCapsFS then
        local capSummary = (ns.DispelAlert and ns.DispelAlert.GetCapabilitiesSummary)
            and ns.DispelAlert.GetCapabilitiesSummary() or L.DISPEL_CAPS_NONE
        dispelCapsFS:SetText(string.format(L.DISPEL_CAPS_LABEL, capSummary))
    end
    if adb then
        if dispelEnabledToggle then
            dispelEnabledToggle:SetChecked(adb.dispelEnabled ~= false)
        end
        local dScope = adb.dispelScope or "group"
        for id, btn in pairs(dispelScopeButtons) do
            ns.Theme.PaintThemedButton(btn, dScope == id, false)
        end
        local dChan = adb.dispelChannel or "toast"
        for id, btn in pairs(dispelChannelButtons) do
            ns.Theme.PaintThemedButton(btn, dChan == id, false)
        end
        if dispelSoundToggle then
            dispelSoundToggle:SetChecked(adb.dispelSound ~= false)
        end
        if dispelChatToggle then
            dispelChatToggle:SetChecked(adb.dispelChat and true or false)
        end
        if readyCheckEnabledToggle then
            readyCheckEnabledToggle:SetChecked(adb.readyCheckEnabled ~= false)
        end
        local rcChan = adb.readyCheckChannel or "toast"
        for id, btn in pairs(readyCheckChannelButtons) do
            ns.Theme.PaintThemedButton(btn, rcChan == id, false)
        end
        if readyCheckChatToggle then
            readyCheckChatToggle:SetChecked(adb.readyCheckChat and true or false)
        end
        if dispelGridToggle and ns.DispelGrid and ns.DispelGrid.IsEnabled then
            dispelGridToggle:SetChecked(ns.DispelGrid.IsEnabled())
        end
        if dispelGridSizeSlider and ns.DispelGrid and ns.DispelGrid.GetCellSize then
            dispelGridSizeSlider:SetValue(ns.DispelGrid.GetCellSize())
        end
        if dispelGridOpacitySlider and ns.DispelGrid and ns.DispelGrid.GetIdleOpacity then
            dispelGridOpacitySlider:SetValue(ns.DispelGrid.GetIdleOpacity())
        end
    end

    -- Class page state
    local modId = ns.activeModule and ns.activeModule.id
    for i = 1, #visibleActionPills do
        local pill = visibleActionPills[i]
        local isHidden = (modId and ns.UI and ns.UI.IsActionHidden)
            and ns.UI.IsActionHidden(modId, pill.key) or false
        if isHidden then
            pill.button:SetBackdropColor(0.08, 0.09, 0.11, 0.55)
            pill.button:SetBackdropBorderColor(0.24, 0.26, 0.30, 0.55)
            pill.icon:SetDesaturated(true)
            pill.icon:SetAlpha(0.45)
            pill.labelFS:SetTextColor(0.48, 0.50, 0.56)
        else
            pill.button:SetBackdropColor(p.btnActive[1] * 0.38, p.btnActive[2] * 0.38, p.btnActive[3] * 0.38, 0.85)
            pill.button:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.92)
            pill.icon:SetDesaturated(false)
            pill.icon:SetAlpha(1.0)
            pill.labelFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        end
        ns.Theme.ApplyFont(pill.labelFS, 11)
    end
    for i = 1, #classControls do
        local cc = classControls[i]
        if cc.kind == "toggle" and cc.widget and type(cc.spec.get) == "function" then
            cc.widget:SetChecked(cc.spec.get())
        elseif cc.kind == "choice" and cc.buttons and type(cc.spec.get) == "function" then
            local cur = cc.spec.get()
            for optId, btn in pairs(cc.buttons) do
                ns.Theme.PaintThemedButton(btn, cur == optId, false)
            end
        end
    end

    -- Profiles page state
    if includePosToggle then
        includePosToggle:SetChecked(includeProfilePositions)
    end

    UpdateWindowWidth()
    UpdateScrollbar()
    RefreshLivePreview()
end

function Settings.SetTab(tabId)
    if not pages[tabId] then
        return
    end
    activeCategory = tabId
    if scrollFrame then
        scrollFrame:SetVerticalScroll(0)
    end
    Settings.Refresh()
end

local function EnsureSettingsFrame()
    if settingsFrame then
        return settingsFrame
    end

    local frame = CreateFrame("Frame", "MajordomoSettingsFrame", UIParent)
    frame:SetSize(BASE_WIDTH + PREVIEW_WIDTH, WINDOW_HEIGHT)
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

    -- Header bar
    headerBar = CreateFrame("Frame", nil, content)
    headerBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    headerBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    headerBar:SetHeight(HEADER_HEIGHT)

    headerBg = headerBar:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints()

    headerSep = headerBar:CreateTexture(nil, "ARTWORK")
    headerSep:SetPoint("BOTTOMLEFT", headerBar, "BOTTOMLEFT", 0, 0)
    headerSep:SetPoint("BOTTOMRIGHT", headerBar, "BOTTOMRIGHT", 0, 0)
    headerSep:SetHeight(1)

    titleFS = headerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    titleFS:SetPoint("LEFT", headerBar, "LEFT", 12, 0)
    titleFS:SetText(L.SETTINGS_TITLE)

    closeHeaderBtn = ns.Theme.CreateThemedButton(headerBar, 20, 20, "X", function()
        frame:Hide()
    end)
    closeHeaderBtn:SetPoint("RIGHT", headerBar, "RIGHT", -6, 0)

    previewToggleBtn = ns.Theme.CreateThemedButton(headerBar, 76, 20, L.BTN_PREVIEW_TOGGLE, function()
        previewOpen = not previewOpen
        UpdateWindowWidth()
        RefreshLivePreview()
    end)
    previewToggleBtn:SetPoint("RIGHT", closeHeaderBtn, "LEFT", -6, 0)

    -- Left Sidebar
    sidebarFrame = CreateFrame("Frame", nil, content)
    sidebarFrame:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -(HEADER_HEIGHT + 2))
    sidebarFrame:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 2, 2)
    sidebarFrame:SetWidth(SIDEBAR_WIDTH)

    sidebarBg = sidebarFrame:CreateTexture(nil, "BACKGROUND")
    sidebarBg:SetAllPoints()

    sidebarSep = sidebarFrame:CreateTexture(nil, "ARTWORK")
    sidebarSep:SetPoint("TOPRIGHT", sidebarFrame, "TOPRIGHT", 0, 0)
    sidebarSep:SetPoint("BOTTOMRIGHT", sidebarFrame, "BOTTOMRIGHT", 0, 0)
    sidebarSep:SetWidth(1)

    brandIcon = sidebarFrame:CreateTexture(nil, "ARTWORK")
    brandIcon:SetSize(30, 30)
    brandIcon:SetPoint("TOPLEFT", sidebarFrame, "TOPLEFT", 12, -12)
    brandIcon:SetTexture("Interface\\AddOns\\Majordomo\\Media\\Icon.tga")
    brandIcon:SetTexCoord(0.06, 0.94, 0.06, 0.94)

    brandTitleFS = sidebarFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    brandTitleFS:SetPoint("TOPLEFT", brandIcon, "TOPRIGHT", 8, -1)
    brandTitleFS:SetText("Majordomo")

    brandSubFS = sidebarFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    brandSubFS:SetPoint("TOPLEFT", brandTitleFS, "BOTTOMLEFT", 0, -2)
    local modLabel = (ns.activeModule and ns.activeModule.displayName) or ""
    local ver = ns.GetVersion and ns.GetVersion() or "0.0.0"
    brandSubFS:SetText(modLabel ~= "" and string.format("v%s · %s", ver, modLabel) or ("v" .. ver))

    brandSep = sidebarFrame:CreateTexture(nil, "ARTWORK")
    brandSep:SetPoint("TOPLEFT", sidebarFrame, "TOPLEFT", 10, -54)
    brandSep:SetPoint("TOPRIGHT", sidebarFrame, "TOPRIGHT", -10, -54)
    brandSep:SetHeight(1)

    -- Category list
    local navSpecs = {
        { id = "general", label = L.SETTINGS_NAV_GENERAL },
        { id = "appearance", label = L.SETTINGS_NAV_APPEARANCE },
        { id = "reagents", label = L.SETTINGS_NAV_REAGENTS },
        { id = "alerts", label = L.SETTINGS_NAV_ALERTS },
    }
    if ns.activeModule then
        navSpecs[#navSpecs + 1] = {
            id = "class",
            label = ns.activeModule.displayName or L.SETTINGS_NAV_CLASS,
        }
    end
    navSpecs[#navSpecs + 1] = { id = "profiles", label = L.SETTINGS_NAV_PROFILES }

    navOrder = {}
    for i = 1, #navSpecs do
        local sp = navSpecs[i]
        navOrder[#navOrder + 1] = sp.id
        local btn = CreateNavButton(sidebarFrame, sp.id, sp.label)
        btn:SetPoint("TOPLEFT", sidebarFrame, "TOPLEFT", 8, -64 - (i - 1) * 32)
        navButtons[sp.id] = btn
    end

    -- Sidebar bottom quick actions
    quickResetPageBtn = ns.Theme.CreateThemedButton(sidebarFrame, SIDEBAR_WIDTH - 16, 22, L.BTN_RESET_PAGE, ResetCurrentPage)
    quickResetPageBtn:SetPoint("BOTTOMLEFT", sidebarFrame, "BOTTOMLEFT", 8, 12)
    AttachTooltip(quickResetPageBtn, L.TIP_RESET_PAGE)

    quickViewBtn = ns.Theme.CreateThemedButton(sidebarFrame, SIDEBAR_WIDTH - 16, 22, L.BTN_SWITCH_MINI, function()
        if ns.UI and ns.UI.ToggleMinimized then
            ns.UI.ToggleMinimized()
        end
    end)
    quickViewBtn:SetPoint("BOTTOMLEFT", quickResetPageBtn, "TOPLEFT", 0, 6)

    quickBindBtn = ns.Theme.CreateThemedButton(sidebarFrame, SIDEBAR_WIDTH - 16, 22, L.BTN_KEYBIND_MODE, function()
        if ns.KeybindMode and ns.KeybindMode.Toggle then
            ns.KeybindMode.Toggle()
        end
    end)
    quickBindBtn:SetPoint("BOTTOMLEFT", quickViewBtn, "TOPLEFT", 0, 6)

    quickUnlockBtn = ns.Theme.CreateThemedButton(sidebarFrame, SIDEBAR_WIDTH - 16, 22, L.BTN_LAYOUT_UNLOCK, function()
        if ns.LayoutMode and ns.LayoutMode.Toggle then
            ns.LayoutMode.Toggle()
        end
    end)
    quickUnlockBtn:SetPoint("BOTTOMLEFT", quickBindBtn, "TOPLEFT", 0, 6)

    quickSep = sidebarFrame:CreateTexture(nil, "ARTWORK")
    quickSep:SetPoint("BOTTOMLEFT", quickUnlockBtn, "TOPLEFT", 2, 10)
    quickSep:SetPoint("BOTTOMRIGHT", quickUnlockBtn, "TOPRIGHT", -2, 10)
    quickSep:SetHeight(1)

    -- Center scrollable content viewport
    scrollFrame = CreateFrame("ScrollFrame", nil, content)
    scrollFrame:SetPoint("TOPLEFT", sidebarFrame, "TOPRIGHT", 6, -4)
    scrollFrame:SetPoint("BOTTOMLEFT", sidebarFrame, "BOTTOMRIGHT", 6, 8)
    scrollFrame:SetWidth(BASE_WIDTH - SIDEBAR_WIDTH - 24)
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local viewH = self:GetHeight() or 1
        local contentH = math.max(viewH, pageHeights[activeCategory] or viewH)
        local maxScroll = math.max(0, contentH - viewH)
        local nextScroll = (self:GetVerticalScroll() or 0) - (delta * SCROLL_STEP)
        if nextScroll < 0 then
            nextScroll = 0
        elseif nextScroll > maxScroll then
            nextScroll = maxScroll
        end
        self:SetVerticalScroll(nextScroll)
        UpdateScrollbar()
    end)

    scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetWidth(BASE_WIDTH - SIDEBAR_WIDTH - 36)
    scrollChild:SetHeight(460)
    scrollFrame:SetScrollChild(scrollChild)

    scrollTrack = content:CreateTexture(nil, "BACKGROUND")
    scrollTrack:SetPoint("TOPRIGHT", scrollFrame, "TOPRIGHT", -2, -4)
    scrollTrack:SetPoint("BOTTOMRIGHT", scrollFrame, "BOTTOMRIGHT", -2, 4)
    scrollTrack:SetWidth(4)
    scrollTrack:Hide()

    scrollThumb = content:CreateTexture(nil, "OVERLAY")
    scrollThumb:SetPoint("TOP", scrollTrack, "TOP", 0, 0)
    scrollThumb:SetWidth(4)
    scrollThumb:SetHeight(40)
    scrollThumb:Hide()

    -- Create page containers
    local pageIds = { "general", "appearance", "reagents", "alerts", "profiles" }
    if ns.activeModule then
        pageIds[#pageIds + 1] = "class"
    end
    for i = 1, #pageIds do
        local pid = pageIds[i]
        local pg = CreateFrame("Frame", nil, scrollChild)
        pg:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, 0)
        pg:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, 0)
        pg:SetHeight(800)
        pg:Hide()
        pages[pid] = pg
    end

    BuildGeneralPage(pages.general)
    BuildAppearancePage(pages.appearance)
    BuildReagentsPage(pages.reagents)
    BuildAlertsPage(pages.alerts)
    if pages.class then
        BuildClassPage(pages.class)
    end
    BuildProfilesPage(pages.profiles)

    -- Right collapsible Live Preview panel
    BuildLivePreviewPanel(content)

    settingsFrame = frame
    ApplySettingsTheme()
    return frame
end

function Settings.Toggle(initialTab)
    local frame = EnsureSettingsFrame()
    if initialTab and pages[initialTab] then
        activeCategory = initialTab
        if scrollFrame then
            scrollFrame:SetVerticalScroll(0)
        end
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

function Settings.OpenCategory(tab)
    Settings.Toggle(tab)
end

function Settings.Init()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplySettingsTheme)
    end
end
