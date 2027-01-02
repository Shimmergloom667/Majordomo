local _, ns = ...
local L = ns.L

local Onboarding = {}
ns.Onboarding = Onboarding

local TOUR_VERSION = 3
Onboarding.TOUR_VERSION = TOUR_VERSION

local WIN_W = 768
local WIN_H = 446
local HEADER_H = 28
local LEFT_W = 172
local RIGHT_W = 228
local CENTER_INNER_W = WIN_W - LEFT_W - RIGHT_W - 36

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local STEP_IDS = { "look", "view", "supplies", "alerts", "wardrobe", "shopping", "done" }

local currentStep = 1
local autoCheckedThisSession = false
local wizardFrame = nil
local W = {
    stepButtons = {},
    stepContainers = {},
    themeButtons = {},
    schemeButtons = {},
    viewButtons = {},
    menuButtons = {},
    previewIcons = {},
    previewDots = {},
    allToggles = {},
}

function Onboarding.GetStepCount()
    return #STEP_IDS
end

function Onboarding.GetCurrentStep()
    return currentStep
end

function Onboarding.ShouldAutoOpen(db)
    db = db or ns.db
    if type(db) ~= "table" then
        return false
    end
    if ns.IsInCombat and ns.IsInCombat() then
        return false
    end
    local seen = type(db.lastSeenTourVersion) == "number" and db.lastSeenTourVersion or 0
    return seen < TOUR_VERSION
end

function Onboarding.GetAutoOpenStep(db)
    db = db or ns.db
    local seen = (type(db) == "table" and type(db.lastSeenTourVersion) == "number") and db.lastSeenTourVersion or 0
    if seen >= 2 and seen < TOUR_VERSION then
        return 6 -- v0.11.0 users jump straight to the new Shopping, Crafting & AH "What's New" step
    elseif seen == 1 then
        return 5 -- v0.9/0.10 users start at Wardrobe and step through Shopping
    end
    return 1
end

function Onboarding.MarkCompleted(db)
    db = db or ns.db
    if type(db) ~= "table" then
        return
    end
    db.lastSeenTourVersion = TOUR_VERSION
    db.onboardingCompleted = true
end

function Onboarding.IsShown()
    return (wizardFrame and wizardFrame:IsShown()) and true or false
end

local function GetStepMeta(idx)
    if idx == 1 then
        return L.TOUR_STEP1_NAME, L.TOUR_STEP1_TITLE, L.TOUR_STEP1_DESC
    elseif idx == 2 then
        return L.TOUR_STEP2_NAME, L.TOUR_STEP2_TITLE, L.TOUR_STEP2_DESC
    elseif idx == 3 then
        return L.TOUR_STEP3_NAME, L.TOUR_STEP3_TITLE, L.TOUR_STEP3_DESC
    elseif idx == 4 then
        return L.TOUR_STEP4_NAME, L.TOUR_STEP4_TITLE, L.TOUR_STEP4_DESC
    elseif idx == 5 then
        return L.TOUR_STEP_WARDROBE_NAME, L.TOUR_STEP_WARDROBE_TITLE, L.TOUR_STEP_WARDROBE_DESC
    elseif idx == 6 then
        return L.TOUR_STEP_SHOPPING_NAME, L.TOUR_STEP_SHOPPING_TITLE, L.TOUR_STEP_SHOPPING_DESC
    end
    return L.TOUR_STEP5_NAME, L.TOUR_STEP5_TITLE, L.TOUR_STEP5_DESC
end

local function RefreshPreview()
    if not (wizardFrame and W.previewStage and W.previewBox) then
        return
    end
    local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette() or {
        bg = { 0.07, 0.09, 0.13, 0.94 },
        border = { 0.24, 0.34, 0.48, 0.95 },
        headerBg = { 0.10, 0.13, 0.20, 0.98 },
        accent = { 0.42, 0.76, 1.00 },
        titleColor = { 0.94, 0.97, 1.00 },
        textMuted = { 0.74, 0.79, 0.88 },
    }

    for i = 1, #W.previewIcons do
        W.previewIcons[i]:Hide()
    end
    for i = 1, #W.previewDots do
        W.previewDots[i]:Hide()
    end
    W.previewBoxHdr:Hide()
    W.previewBoxText:SetText("")

    local themeId = ns.Theme and ns.Theme.GetEffectiveTheme and ns.Theme.GetEffectiveTheme() or "blizzard"
    local schemeLbl = (themeId == "modern" and ns.Theme and ns.Theme.GetModernSchemeLabel)
        and ns.Theme.GetModernSchemeLabel() or nil
    local function FormatThemeDisplay()
        if themeId == "blizzard" then
            return L.THEME_BLIZZARD
        elseif themeId == "ellesmere" then
            return L.THEME_ELLESMERE
        end
        return (schemeLbl and schemeLbl ~= "")
            and string.format("%s (%s)", L.THEME_MODERN, schemeLbl)
            or L.THEME_MODERN
    end
    local isMini = (ns.UI and ns.UI.IsMinimized and ns.UI.IsMinimized()) or false
    local isFrameless = (ns.UI and ns.UI.IsMiniFrameless and ns.UI.IsMiniFrameless()) or false
    local menuStyle = (ns.FlyoutMenu and ns.FlyoutMenu.GetStyle and ns.FlyoutMenu.GetStyle()) or "radial"

    if currentStep == 1 or currentStep == 2 then
        if isMini then
            if isFrameless then
                W.previewBox:SetBackdropColor(0, 0, 0, 0)
                W.previewBox:SetBackdropBorderColor(0, 0, 0, 0)
            else
                W.previewBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], p.bg[4])
                W.previewBox:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], p.border[4])
            end
            W.previewBox:SetSize(148, 40)
            for i = 1, 4 do
                local ic = W.previewIcons[i]
                ic:SetSize(26, 26)
                ic:ClearAllPoints()
                ic:SetPoint("LEFT", W.previewBox, "LEFT", 14 + (i - 1) * 32, 0)
                if i == 2 then
                    ic:SetColorTexture(0.92, 0.68, 0.18, 0.92)
                elseif i == 3 then
                    ic:SetColorTexture(0.24, 0.76, 0.42, 0.92)
                else
                    ic:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.85)
                end
                ic:Show()
            end
        else
            W.previewBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], p.bg[4])
            W.previewBox:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], p.border[4])
            W.previewBox:SetSize(148, 114)
            W.previewBoxHdr:SetColorTexture(p.headerBg[1], p.headerBg[2], p.headerBg[3], p.headerBg[4])
            W.previewBoxHdr:Show()
            for i = 1, 3 do
                local ic = W.previewIcons[i]
                ic:SetSize(18, 18)
                ic:ClearAllPoints()
                ic:SetPoint("TOPLEFT", W.previewBox, "TOPLEFT", 10, -24 - (i - 1) * 28)
                ic:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], (i == 1) and 0.95 or 0.72)
                ic:Show()
            end
            W.previewBoxText:ClearAllPoints()
            W.previewBoxText:SetPoint("TOPLEFT", W.previewBox, "TOPLEFT", 36, -26)
            W.previewBoxText:SetPoint("BOTTOMRIGHT", W.previewBox, "BOTTOMRIGHT", -8, 8)
            W.previewBoxText:SetJustifyH("LEFT")
            W.previewBoxText:SetText("Majordomo\n\nBuffs & Totems\nStatus & Timers")
        end

        if currentStep == 2 then
            local anchor = W.previewDots[1]
            anchor:SetSize(14, 14)
            anchor:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
            anchor:ClearAllPoints()
            if menuStyle == "radial" then
                anchor:SetPoint("BOTTOM", W.previewStage, "BOTTOM", 0, 34)
                anchor:Show()
                local offs = { { 0, 18 }, { 18, 0 }, { 0, -18 }, { -18, 0 } }
                for i = 1, 4 do
                    local d = W.previewDots[i + 1]
                    d:SetSize(10, 10)
                    d:SetColorTexture(p.titleColor[1], p.titleColor[2], p.titleColor[3], 0.78)
                    d:ClearAllPoints()
                    d:SetPoint("CENTER", anchor, "CENTER", offs[i][1], offs[i][2])
                    d:Show()
                end
            elseif menuStyle == "flyout" then
                anchor:SetPoint("BOTTOM", W.previewStage, "BOTTOM", -32, 30)
                anchor:Show()
                for i = 1, 4 do
                    local d = W.previewDots[i + 1]
                    d:SetSize(10, 10)
                    d:SetColorTexture(p.titleColor[1], p.titleColor[2], p.titleColor[3], 0.78)
                    d:ClearAllPoints()
                    d:SetPoint("CENTER", anchor, "CENTER", i * 16, 0)
                    d:Show()
                end
            else
                anchor:SetPoint("BOTTOM", W.previewStage, "BOTTOM", -26, 30)
                anchor:Show()
                local offs = { { 20, 7 }, { 34, 7 }, { 20, -7 }, { 34, -7 } }
                for i = 1, 4 do
                    local d = W.previewDots[i + 1]
                    d:SetSize(10, 10)
                    d:SetColorTexture(p.titleColor[1], p.titleColor[2], p.titleColor[3], 0.78)
                    d:ClearAllPoints()
                    d:SetPoint("CENTER", anchor, "CENTER", offs[i][1], offs[i][2])
                    d:Show()
                end
            end
        end

        local themeLbl = FormatThemeDisplay()
        local viewLblTxt = isMini and L.SETTINGS_VIEW_MINI or L.SETTINGS_VIEW_FULL
        W.previewCaptionFS:SetText(string.format("%s · %s", themeLbl, viewLblTxt))
    elseif currentStep == 3 then
        W.previewBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.96)
        W.previewBox:SetBackdropBorderColor(0.95, 0.78, 0.30, 0.95)
        W.previewBox:SetSize(184, 58)
        local stripe = W.previewIcons[1]
        stripe:SetSize(4, 54)
        stripe:ClearAllPoints()
        stripe:SetPoint("LEFT", W.previewBox, "LEFT", 2, 0)
        stripe:SetColorTexture(0.95, 0.78, 0.30, 1.0)
        stripe:Show()

        W.previewBoxText:ClearAllPoints()
        W.previewBoxText:SetPoint("TOPLEFT", W.previewBox, "TOPLEFT", 14, -10)
        W.previewBoxText:SetPoint("BOTTOMRIGHT", W.previewBox, "BOTTOMRIGHT", -8, 6)
        W.previewBoxText:SetJustifyH("LEFT")
        W.previewBoxText:SetText(L.REAGENT_TOAST_TITLE_CAPITAL .. "\nAnkh (2/5)")

        local rdb = ns.db and ns.db.reagents
        local buyTxt = (rdb and rdb.autoBuy) and L.ON or L.OFF
        W.previewCaptionFS:SetText(string.format(L.TOUR_PREVIEW_SUPPLIES, buyTxt))
    elseif currentStep == 4 then
        W.previewBox:SetBackdropColor(0.16, 0.72, 0.26, 0.96)
        W.previewBox:SetBackdropBorderColor(0.34, 1.00, 0.44, 1.0)
        W.previewBox:SetSize(44, 44)
        W.previewBoxText:ClearAllPoints()
        W.previewBoxText:SetAllPoints(W.previewBox)
        W.previewBoxText:SetJustifyH("CENTER")
        W.previewBoxText:SetText("L")

        local adb = ns.db and ns.db.alerts
        local gridOn = (not adb) or (adb.dispelGridEnabled ~= false)
        W.previewCaptionFS:SetText(gridOn and L.TOUR_PREVIEW_CLEANSING_ON or L.TOUR_PREVIEW_CLEANSING_OFF)
    elseif currentStep == 5 then
        W.previewBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.96)
        W.previewBox:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.95)
        W.previewBox:SetSize(188, 114)
        local stripe = W.previewIcons[1]
        stripe:SetSize(4, 110)
        stripe:ClearAllPoints()
        stripe:SetPoint("LEFT", W.previewBox, "LEFT", 2, 0)
        stripe:SetColorTexture(0.36, 0.88, 0.52, 1.0)
        stripe:Show()

        W.previewBoxText:ClearAllPoints()
        W.previewBoxText:SetPoint("TOPLEFT", W.previewBox, "TOPLEFT", 14, -10)
        W.previewBoxText:SetPoint("BOTTOMRIGHT", W.previewBox, "BOTTOMRIGHT", -8, 8)
        W.previewBoxText:SetJustifyH("LEFT")
        W.previewBoxText:SetText(L.TOUR_PREVIEW_WARDROBE_BOX)

        local wdb = ns.db and ns.db.wardrobe
        local autoTxt = ((not wdb) or wdb.autoEnabled ~= false) and L.ON or L.OFF
        W.previewCaptionFS:SetText(string.format(L.TOUR_PREVIEW_WARDROBE_CAP, autoTxt))
    elseif currentStep == 6 then
        W.previewBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.96)
        W.previewBox:SetBackdropBorderColor(0.95, 0.78, 0.30, 0.95)
        W.previewBox:SetSize(188, 114)
        local stripe = W.previewIcons[1]
        stripe:SetSize(4, 110)
        stripe:ClearAllPoints()
        stripe:SetPoint("LEFT", W.previewBox, "LEFT", 2, 0)
        stripe:SetColorTexture(0.95, 0.78, 0.30, 1.0)
        stripe:Show()

        W.previewBoxText:ClearAllPoints()
        W.previewBoxText:SetPoint("TOPLEFT", W.previewBox, "TOPLEFT", 14, -10)
        W.previewBoxText:SetPoint("BOTTOMRIGHT", W.previewBox, "BOTTOMRIGHT", -8, 8)
        W.previewBoxText:SetJustifyH("LEFT")
        W.previewBoxText:SetText(L.TOUR_PREVIEW_SHOPPING_BOX)

        local hasAuct = (ns.ShoppingList and ns.ShoppingList.IsAuctionatorAvailable and ns.ShoppingList.IsAuctionatorAvailable()) and true or false
        W.previewCaptionFS:SetText(hasAuct and L.TOUR_PREVIEW_SHOPPING_AUCT_ON or L.TOUR_PREVIEW_SHOPPING_AUCT_OFF)
    else
        W.previewBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], p.bg[4])
        W.previewBox:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.90)
        W.previewBox:SetSize(180, 128)
        W.previewBoxText:ClearAllPoints()
        W.previewBoxText:SetPoint("TOPLEFT", W.previewBox, "TOPLEFT", 12, -12)
        W.previewBoxText:SetPoint("BOTTOMRIGHT", W.previewBox, "BOTTOMRIGHT", -12, 12)
        W.previewBoxText:SetJustifyH("LEFT")

        local themeLbl = FormatThemeDisplay()
        local viewLblTxt = isMini and L.SETTINGS_VIEW_MINI or L.SETTINGS_VIEW_FULL
        local menuLblTxt = (menuStyle == "flyout" and L.MENU_STYLE_FLYOUT)
            or (menuStyle == "expand" and L.MENU_STYLE_EXPAND)
            or L.MENU_STYLE_RADIAL
        local adb = ns.db and ns.db.alerts
        local gridTxt = ((not adb) or adb.dispelGridEnabled ~= false) and L.ON or L.OFF
        W.previewBoxText:SetText(string.format(L.TOUR_PREVIEW_SUMMARY, themeLbl, viewLblTxt, menuLblTxt, gridTxt))
        W.previewCaptionFS:SetText(L.TOUR_READY_CAPTION)
    end
end

function Onboarding.Refresh()
    if not wizardFrame then
        return
    end
    local p = ns.Theme.GetPalette()

    for i = 1, #STEP_IDS do
        local btn = W.stepButtons[i]
        local name = GetStepMeta(i)
        local isCurrent = (i == currentStep)
        local isDone = (i < currentStep)
        local prefix = isDone and "|cff55dd88*|r " or string.format("%d. ", i)
        btn.label:SetText(prefix .. name)
        if isCurrent then
            btn:SetBackdropColor(p.btnActive[1] * 0.55, p.btnActive[2] * 0.55, p.btnActive[3] * 0.55, 0.92)
            btn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.95)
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

    local _, title, desc = GetStepMeta(currentStep)
    W.stepTitleFS:SetText(title)
    W.stepDescFS:SetText(desc)
    for i = 1, #STEP_IDS do
        if W.stepContainers[i] then
            if i == currentStep then
                W.stepContainers[i]:Show()
            else
                W.stepContainers[i]:Hide()
            end
        end
    end

    local selTheme = ns.Theme.GetSelectedTheme()
    local selScheme = (ns.Theme.GetModernScheme and ns.Theme.GetModernScheme()) or "wow"
    local euiAvail = ns.Theme.IsEllesmereAvailable()
    for id, btn in pairs(W.themeButtons) do
        ns.Theme.PaintThemedButton(btn, selTheme == id, (id == "ellesmere") and (not euiAvail))
    end
    if W.schemeContainer then
        if selTheme == "modern" then
            W.schemeContainer:Show()
        else
            W.schemeContainer:Hide()
        end
    end
    for sid, sb in pairs(W.schemeButtons) do
        if sb.swatch and ns.Theme and ns.Theme.GetModernSchemeSwatch then
            local sr, sg, sbCol = ns.Theme.GetModernSchemeSwatch(sid)
            sb.swatch:SetColorTexture(sr, sg, sbCol, 1.0)
        end
        if selScheme == sid then
            sb:SetBackdropColor(p.btnActive[1], p.btnActive[2], p.btnActive[3], p.btnActive[4])
            sb:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
            sb.label:SetTextColor(1.0, 1.0, 1.0)
        else
            sb:SetBackdropColor(p.btnBg[1], p.btnBg[2], p.btnBg[3], p.btnBg[4])
            sb:SetBackdropBorderColor(p.btnBorder[1], p.btnBorder[2], p.btnBorder[3], 0.85)
            sb.label:SetTextColor(p.btnText[1], p.btnText[2], p.btnText[3])
        end
        ns.Theme.ApplyFont(sb.label, 10)
    end

    local isMini = (ns.UI and ns.UI.IsMinimized and ns.UI.IsMinimized()) or false
    if W.viewButtons.full then
        ns.Theme.PaintThemedButton(W.viewButtons.full, not isMini, false)
    end
    if W.viewButtons.mini then
        ns.Theme.PaintThemedButton(W.viewButtons.mini, isMini, false)
    end
    local selMenu = (ns.FlyoutMenu and ns.FlyoutMenu.GetStyle and ns.FlyoutMenu.GetStyle()) or "radial"
    for id, btn in pairs(W.menuButtons) do
        ns.Theme.PaintThemedButton(btn, selMenu == id, false)
    end
    if W.framelessToggle and ns.UI and ns.UI.IsMiniFrameless then
        W.framelessToggle:SetChecked(ns.UI.IsMiniFrameless())
    end

    local rdb = ns.db and ns.db.reagents
    if rdb then
        if W.autoBuyToggle then W.autoBuyToggle:SetChecked(rdb.autoBuy and true or false) end
        if W.vendorBtnToggle then W.vendorBtnToggle:SetChecked(rdb.showVendorButton ~= false) end
        if W.capitalWarnToggle then W.capitalWarnToggle:SetChecked(rdb.warnOnCapitalEnter ~= false) end
    end

    local adb = ns.db and ns.db.alerts
    if adb then
        if W.dispelAlertToggle then W.dispelAlertToggle:SetChecked(adb.dispelEnabled ~= false) end
        if W.dispelGridToggle then W.dispelGridToggle:SetChecked(adb.dispelGridEnabled ~= false) end
        if W.readyCheckToggle then W.readyCheckToggle:SetChecked(adb.readyCheckEnabled ~= false) end
    end

    local wdb = ns.db and ns.db.wardrobe
    if wdb then
        if W.wardrobeEnabledToggle then W.wardrobeEnabledToggle:SetChecked(wdb.enabled ~= false) end
        if W.wardrobeAutoToggle then W.wardrobeAutoToggle:SetChecked(wdb.autoEnabled ~= false) end
        if W.wardrobeTooltipToggle then W.wardrobeTooltipToggle:SetChecked(wdb.showTooltipTags ~= false) end
    end

    local sdb = ns.db and ns.db.shopping
    if sdb then
        if W.shopAutoAHToggle then W.shopAutoAHToggle:SetChecked(sdb.autoOpenAtAH and true or false) end
        if W.shopAutoProfToggle then W.shopAutoProfToggle:SetChecked(sdb.autoOpenAtProf and true or false) end
    end

    if W.backBtn then
        W.backBtn:SetEnabledState(currentStep > 1)
    end
    if W.nextBtn then
        W.nextBtn:SetText((currentStep >= #STEP_IDS) and L.BTN_DONE or L.TOUR_BTN_NEXT)
        ns.Theme.PaintThemedButton(W.nextBtn, true, false)
    end

    RefreshPreview()
end

function Onboarding.SetStep(stepIndex)
    local n = tonumber(stepIndex) or 1
    if n < 1 then
        n = 1
    elseif n > #STEP_IDS then
        n = #STEP_IDS
    end
    currentStep = n
    Onboarding.Refresh()
end

local function ApplyWizardTheme()
    if not wizardFrame then
        return
    end
    local p = ns.Theme.GetPalette()
    ns.Theme.ApplyBackdrop(wizardFrame, {
        isPopup = true,
        blizzChrome = true,
        title = L.TOUR_WINDOW_TITLE,
        onClose = function()
            Onboarding.MarkCompleted()
            wizardFrame:Hide()
        end,
    })

    local useBlizzHeader = p.isBlizzard
    local inset = useBlizzHeader and 4 or (p.inset or 2)
    W.headerBar:ClearAllPoints()
    W.headerBar:SetPoint("TOPLEFT", wizardFrame, "TOPLEFT", inset, -inset)
    W.headerBar:SetPoint("TOPRIGHT", wizardFrame, "TOPRIGHT", -inset, -inset)
    if useBlizzHeader then
        W.headerBg:Hide()
        W.headerSep:Hide()
        W.titleFS:Hide()
        W.closeHeaderBtn:Hide()
    else
        W.headerBg:Show()
        W.headerBg:SetColorTexture(p.headerBg[1], p.headerBg[2], p.headerBg[3], p.headerBg[4])
        W.headerSep:Show()
        W.headerSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], p.sep[4])
        W.titleFS:Show()
        W.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(W.titleFS, 12)
        W.closeHeaderBtn:Show()
        ns.Theme.PaintThemedButton(W.closeHeaderBtn, false, false)
    end

    W.leftBg:SetColorTexture(p.headerBg[1] * 0.72, p.headerBg[2] * 0.72, p.headerBg[3] * 0.72, p.isBlizzard and 0.45 or 0.78)
    W.leftSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], 0.55)
    W.rightBg:SetColorTexture(p.headerBg[1] * 0.68, p.headerBg[2] * 0.68, p.headerBg[3] * 0.68, p.isBlizzard and 0.45 or 0.75)
    W.rightSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], 0.55)
    W.footerSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], 0.45)

    W.brandTitleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
    ns.Theme.ApplyFont(W.brandTitleFS, 13)
    W.brandSubFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
    ns.Theme.ApplyFont(W.brandSubFS, 10)

    W.stepTitleFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
    ns.Theme.ApplyFont(W.stepTitleFS, 14)
    W.stepDescFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
    ns.Theme.ApplyFont(W.stepDescFS, 11)
    W.stepNoteFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
    ns.Theme.ApplyFont(W.stepNoteFS, 10)

    if W.schemeLbl then
        W.schemeLbl:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(W.schemeLbl, 11)
    end
    if W.viewLbl then
        W.viewLbl:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(W.viewLbl, 11)
    end
    if W.menuLbl then
        W.menuLbl:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ns.Theme.ApplyFont(W.menuLbl, 11)
    end
    if W.summaryFS then
        W.summaryFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(W.summaryFS, 11)
    end
    if W.wardrobeExplainFS then
        W.wardrobeExplainFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(W.wardrobeExplainFS, 10)
    end
    if W.shoppingExplainFS then
        W.shoppingExplainFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ns.Theme.ApplyFont(W.shoppingExplainFS, 10)
    end

    W.previewTitleFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
    ns.Theme.ApplyFont(W.previewTitleFS, 11)
    W.previewStage:SetBackdropColor(0.04, 0.05, 0.07, 0.85)
    W.previewStage:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.50)
    W.previewBoxText:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
    ns.Theme.ApplyFont(W.previewBoxText, 11)
    W.previewCaptionFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
    ns.Theme.ApplyFont(W.previewCaptionFS, 10)

    for i = 1, #W.allToggles do
        ns.Theme.PaintThemedToggle(W.allToggles[i])
    end

    local simpleBtns = { W.skipBtn, W.openShopListBtn, W.openUnlockBtn, W.openBindBtn, W.openConfigBtn }
    for i = 1, #simpleBtns do
        if simpleBtns[i] then
            ns.Theme.PaintThemedButton(simpleBtns[i], false, false)
        end
    end

    Onboarding.Refresh()
end

local function AddTourToggle(parent, label, yOff, onToggle)
    local t = ns.Theme.CreateThemedToggle(parent, label, CENTER_INNER_W, onToggle)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOff)
    W.allToggles[#W.allToggles + 1] = t
    return t
end

local function BuildStepContents(f)
    -- Step 1: Look (Blizzard default first, then Modern + color schemes, then EllesmereUI)
    local s1 = W.stepContainers[1]
    local themeSpecs = {
        { id = "blizzard", label = L.THEME_BLIZZARD },
        { id = "modern", label = L.THEME_MODERN },
        { id = "ellesmere", label = L.THEME_ELLESMERE },
    }
    for i = 1, #themeSpecs do
        local sp = themeSpecs[i]
        local b = ns.Theme.CreateThemedButton(s1, CENTER_INNER_W, 28, sp.label, function()
            ns.Theme.SetTheme(sp.id, false)
            Onboarding.Refresh()
        end)
        b:SetPoint("TOPLEFT", s1, "TOPLEFT", 0, -(i - 1) * 34)
        W.themeButtons[sp.id] = b
    end

    W.schemeContainer = CreateFrame("Frame", nil, s1)
    W.schemeContainer:SetPoint("TOPLEFT", s1, "TOPLEFT", 0, -108)
    W.schemeContainer:SetPoint("TOPRIGHT", s1, "TOPRIGHT", 0, -108)
    W.schemeContainer:SetHeight(110)

    W.schemeLbl = W.schemeContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.schemeLbl:SetPoint("TOPLEFT", W.schemeContainer, "TOPLEFT", 0, 0)
    W.schemeLbl:SetText(L.SETTINGS_MODERN_SCHEME)

    local schW = math.floor((CENTER_INNER_W - 12) / 3)
    local schemes = (ns.Theme and ns.Theme.GetModernSchemes) and ns.Theme.GetModernSchemes() or {}
    for i = 1, #schemes do
        local sp = schemes[i]
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local sb = CreateFrame("Button", nil, W.schemeContainer, "BackdropTemplate")
        sb:SetSize(schW, 24)
        sb:SetPoint("TOPLEFT", W.schemeContainer, "TOPLEFT", col * (schW + 6), -(20 + row * 30))
        sb:SetBackdrop(FLAT_BACKDROP)

        local hl = sb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", sb, "TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(1, 1, 1, 0.12)
        hl:SetBlendMode("ADD")

        local rim = sb:CreateTexture(nil, "ARTWORK")
        rim:SetSize(11, 11)
        rim:SetPoint("LEFT", sb, "LEFT", 6, 0)
        rim:SetColorTexture(0, 0, 0, 0.75)

        local swatch = sb:CreateTexture(nil, "OVERLAY")
        swatch:SetSize(9, 9)
        swatch:SetPoint("CENTER", rim, "CENTER", 0, 0)
        sb.swatch = swatch

        local fs = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", rim, "RIGHT", 5, 0)
        fs:SetPoint("RIGHT", sb, "RIGHT", -5, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        fs:SetText(sp.label)
        sb.label = fs

        local capturedId = sp.id
        sb:SetScript("OnClick", function()
            if ns.Theme and ns.Theme.SetModernScheme then
                ns.Theme.SetModernScheme(capturedId, false, true)
            end
            Onboarding.Refresh()
        end)
        W.schemeButtons[sp.id] = sb
    end

    -- Step 2: View & Menu Style
    local s2 = W.stepContainers[2]
    W.viewLbl = s2:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.viewLbl:SetPoint("TOPLEFT", s2, "TOPLEFT", 0, 0)
    W.viewLbl:SetText(L.SETTINGS_SECTION_VIEW)

    local halfW = math.floor((CENTER_INNER_W - 8) / 2)
    W.viewButtons.full = ns.Theme.CreateThemedButton(s2, halfW, 28, L.SETTINGS_VIEW_FULL, function()
        if ns.UI and ns.UI.SetMinimized then
            ns.UI.SetMinimized(false)
        end
        Onboarding.Refresh()
    end)
    W.viewButtons.full:SetPoint("TOPLEFT", s2, "TOPLEFT", 0, -20)

    W.viewButtons.mini = ns.Theme.CreateThemedButton(s2, halfW, 28, L.SETTINGS_VIEW_MINI, function()
        if ns.UI and ns.UI.SetMinimized then
            ns.UI.SetMinimized(true)
        end
        Onboarding.Refresh()
    end)
    W.viewButtons.mini:SetPoint("LEFT", W.viewButtons.full, "RIGHT", 8, 0)

    W.framelessToggle = AddTourToggle(s2, L.CHK_MINI_FRAMELESS, -58, function(_, checked)
        if ns.UI and ns.UI.SetMiniFrameless then
            ns.UI.SetMiniFrameless(checked)
        end
        Onboarding.Refresh()
    end)

    W.menuLbl = s2:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.menuLbl:SetPoint("TOPLEFT", s2, "TOPLEFT", 0, -98)
    W.menuLbl:SetText(L.SETTINGS_SECTION_MENU)

    local thirdW = math.floor((CENTER_INNER_W - 16) / 3)
    local menuSpecs = {
        { id = "radial", label = L.MENU_STYLE_RADIAL },
        { id = "flyout", label = L.MENU_STYLE_FLYOUT },
        { id = "expand", label = L.MENU_STYLE_EXPAND },
    }
    for i = 1, #menuSpecs do
        local sp = menuSpecs[i]
        local b = ns.Theme.CreateThemedButton(s2, thirdW, 28, sp.label, function()
            if ns.FlyoutMenu and ns.FlyoutMenu.SetStyle then
                ns.FlyoutMenu.SetStyle(sp.id, false)
            end
            Onboarding.Refresh()
        end)
        b:SetPoint("TOPLEFT", s2, "TOPLEFT", (i - 1) * (thirdW + 8), -118)
        W.menuButtons[sp.id] = b
    end

    -- Step 3: Supplies & Vendor
    local s3 = W.stepContainers[3]
    W.autoBuyToggle = AddTourToggle(s3, L.CHK_REAGENT_AUTOBUY, 0, function(_, checked)
        if ns.db and ns.db.reagents then
            ns.db.reagents.autoBuy = checked and true or false
            Onboarding.Refresh()
        end
    end)
    W.vendorBtnToggle = AddTourToggle(s3, L.CHK_REAGENT_VENDOR_BTN, -34, function(_, checked)
        if ns.db and ns.db.reagents then
            ns.db.reagents.showVendorButton = checked and true or false
        end
    end)
    W.capitalWarnToggle = AddTourToggle(s3, L.CHK_REAGENT_WARN_CAPITAL, -68, function(_, checked)
        if ns.db and ns.db.reagents then
            ns.db.reagents.warnOnCapitalEnter = checked and true or false
        end
    end)

    -- Step 4: Alerts & Cleansing
    local s4 = W.stepContainers[4]
    W.dispelAlertToggle = AddTourToggle(s4, L.CHK_DISPEL_ENABLED, 0, function(_, checked)
        if ns.db and ns.db.alerts then
            ns.db.alerts.dispelEnabled = checked and true or false
            if ns.DispelAlert and ns.DispelAlert.RebuildCombatBanner then
                ns.DispelAlert.RebuildCombatBanner()
            end
        end
    end)
    W.dispelGridToggle = AddTourToggle(s4, L.CHK_DISPEL_GRID_ENABLED, -34, function(_, checked)
        if ns.DispelGrid and ns.DispelGrid.SetEnabled then
            ns.DispelGrid.SetEnabled(checked)
        end
        Onboarding.Refresh()
    end)
    W.readyCheckToggle = AddTourToggle(s4, L.CHK_READYCHECK_ENABLED, -68, function(_, checked)
        if ns.db and ns.db.alerts then
            ns.db.alerts.readyCheckEnabled = checked and true or false
        end
    end)

    -- Step 5: Wardrobe (What's New in 0.11.0)
    local s5 = W.stepContainers[5]
    W.wardrobeExplainFS = s5:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.wardrobeExplainFS:SetPoint("TOPLEFT", s5, "TOPLEFT", 0, 0)
    W.wardrobeExplainFS:SetPoint("TOPRIGHT", s5, "TOPRIGHT", 0, 0)
    W.wardrobeExplainFS:SetJustifyH("LEFT")
    W.wardrobeExplainFS:SetWordWrap(true)
    W.wardrobeExplainFS:SetText(L.TOUR_WARDROBE_EXPLAIN)

    W.wardrobeEnabledToggle = AddTourToggle(s5, L.CHK_WARDROBE_ENABLED, -84, function(_, checked)
        if ns.Wardrobe and ns.Wardrobe.SetEnabled then
            ns.Wardrobe.SetEnabled(checked)
        elseif ns.db and ns.db.wardrobe then
            ns.db.wardrobe.enabled = checked and true or false
        end
        Onboarding.Refresh()
    end)
    W.wardrobeAutoToggle = AddTourToggle(s5, L.CHK_WARDROBE_AUTO, -118, function(_, checked)
        if ns.db and ns.db.wardrobe then
            ns.db.wardrobe.autoEnabled = checked and true or false
        end
        Onboarding.Refresh()
    end)
    W.wardrobeTooltipToggle = AddTourToggle(s5, L.CHK_WARDROBE_TOOLTIPS, -152, function(_, checked)
        if ns.db and ns.db.wardrobe then
            ns.db.wardrobe.showTooltipTags = checked and true or false
        end
    end)

    -- Step 6: Shopping, Crafting & AH (What's New in 0.12.0)
    local s6 = W.stepContainers[6]
    W.shoppingExplainFS = s6:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.shoppingExplainFS:SetPoint("TOPLEFT", s6, "TOPLEFT", 0, 0)
    W.shoppingExplainFS:SetPoint("TOPRIGHT", s6, "TOPRIGHT", 0, 0)
    W.shoppingExplainFS:SetJustifyH("LEFT")
    W.shoppingExplainFS:SetWordWrap(true)
    W.shoppingExplainFS:SetText(L.TOUR_SHOPPING_EXPLAIN)

    W.shopAutoAHToggle = AddTourToggle(s6, L.CHK_SHOP_AUTO_AH, -84, function(_, checked)
        if ns.db and ns.db.shopping then
            ns.db.shopping.autoOpenAtAH = checked and true or false
        end
    end)
    W.shopAutoProfToggle = AddTourToggle(s6, L.CHK_SHOP_AUTO_PROF, -118, function(_, checked)
        if ns.db and ns.db.shopping then
            ns.db.shopping.autoOpenAtProf = checked and true or false
        end
    end)

    W.openShopListBtn = ns.Theme.CreateThemedButton(s6, CENTER_INNER_W, 26, L.BTN_OPEN_SHOPPING_LIST .. " (/md list)", function()
        if ns.ShoppingList and ns.ShoppingList.Open then
            ns.ShoppingList.Open()
        end
    end)
    W.openShopListBtn:SetPoint("TOPLEFT", s6, "TOPLEFT", 0, -154)

    -- Step 7: Done
    local s7 = W.stepContainers[7]
    W.summaryFS = s7:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.summaryFS:SetPoint("TOPLEFT", s7, "TOPLEFT", 0, 0)
    W.summaryFS:SetPoint("TOPRIGHT", s7, "TOPRIGHT", 0, 0)
    W.summaryFS:SetJustifyH("LEFT")
    W.summaryFS:SetWordWrap(true)
    W.summaryFS:SetText(L.TOUR_DONE_BODY)

    W.openUnlockBtn = ns.Theme.CreateThemedButton(s7, CENTER_INNER_W, 26, L.BTN_LAYOUT_UNLOCK .. " (/md unlock)", function()
        Onboarding.MarkCompleted()
        f:Hide()
        if ns.LayoutMode and ns.LayoutMode.Enter then
            ns.LayoutMode.Enter()
        end
    end)
    W.openUnlockBtn:SetPoint("TOPLEFT", s7, "TOPLEFT", 0, -78)

    W.openBindBtn = ns.Theme.CreateThemedButton(s7, CENTER_INNER_W, 26, L.BTN_KEYBIND_MODE .. " (/md bind)", function()
        Onboarding.MarkCompleted()
        f:Hide()
        if ns.KeybindMode and ns.KeybindMode.Enter then
            ns.KeybindMode.Enter()
        end
    end)
    W.openBindBtn:SetPoint("TOPLEFT", s7, "TOPLEFT", 0, -110)

    W.openConfigBtn = ns.Theme.CreateThemedButton(s7, CENTER_INNER_W, 26, L.SETTINGS_TITLE .. " (/md config)", function()
        Onboarding.MarkCompleted()
        f:Hide()
        if ns.Settings and ns.Settings.Toggle then
            ns.Settings.Toggle()
        end
    end)
    W.openConfigBtn:SetPoint("TOPLEFT", s7, "TOPLEFT", 0, -142)
end

local function EnsureWizardFrame()
    if wizardFrame then
        return wizardFrame
    end

    local f = CreateFrame("Frame", "MajordomoOnboardingFrame", UIParent)
    f:SetSize(WIN_W, WIN_H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(30)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "MajordomoOnboardingFrame")
    end

    local content = CreateFrame("Frame", nil, f)
    content:SetAllPoints(f)
    content:SetFrameLevel(f:GetFrameLevel() + 5)

    -- Header
    W.headerBar = CreateFrame("Frame", nil, content)
    W.headerBar:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    W.headerBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    W.headerBar:SetHeight(HEADER_H)

    W.headerBg = W.headerBar:CreateTexture(nil, "BACKGROUND")
    W.headerBg:SetAllPoints()

    W.headerSep = W.headerBar:CreateTexture(nil, "ARTWORK")
    W.headerSep:SetPoint("BOTTOMLEFT", W.headerBar, "BOTTOMLEFT", 0, 0)
    W.headerSep:SetPoint("BOTTOMRIGHT", W.headerBar, "BOTTOMRIGHT", 0, 0)
    W.headerSep:SetHeight(1)

    W.titleFS = W.headerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    W.titleFS:SetPoint("LEFT", W.headerBar, "LEFT", 12, 0)
    W.titleFS:SetText(L.TOUR_WINDOW_TITLE)

    W.closeHeaderBtn = ns.Theme.CreateThemedButton(W.headerBar, 20, 20, "X", function()
        Onboarding.MarkCompleted()
        f:Hide()
    end)
    W.closeHeaderBtn:SetPoint("RIGHT", W.headerBar, "RIGHT", -6, 0)

    -- Left column
    W.leftPane = CreateFrame("Frame", nil, content)
    W.leftPane:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -(HEADER_H + 2))
    W.leftPane:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 2, 2)
    W.leftPane:SetWidth(LEFT_W)

    W.leftBg = W.leftPane:CreateTexture(nil, "BACKGROUND")
    W.leftBg:SetAllPoints()

    W.leftSep = W.leftPane:CreateTexture(nil, "ARTWORK")
    W.leftSep:SetPoint("TOPRIGHT", W.leftPane, "TOPRIGHT", 0, 0)
    W.leftSep:SetPoint("BOTTOMRIGHT", W.leftPane, "BOTTOMRIGHT", 0, 0)
    W.leftSep:SetWidth(1)

    W.brandIcon = W.leftPane:CreateTexture(nil, "ARTWORK")
    W.brandIcon:SetSize(28, 28)
    W.brandIcon:SetPoint("TOPLEFT", W.leftPane, "TOPLEFT", 12, -14)
    W.brandIcon:SetTexture("Interface\\AddOns\\Majordomo\\Media\\Icon.tga")
    W.brandIcon:SetTexCoord(0.06, 0.94, 0.06, 0.94)

    W.brandTitleFS = W.leftPane:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    W.brandTitleFS:SetPoint("TOPLEFT", W.brandIcon, "TOPRIGHT", 8, -1)
    W.brandTitleFS:SetText("Majordomo")

    W.brandSubFS = W.leftPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.brandSubFS:SetPoint("TOPLEFT", W.brandTitleFS, "BOTTOMLEFT", 0, -2)
    local ver = ns.GetVersion and ns.GetVersion() or "0.0.0"
    local modName = (ns.activeModule and ns.activeModule.displayName) or ""
    W.brandSubFS:SetText(modName ~= "" and string.format("v%s · %s", ver, modName) or ("v" .. ver))

    for i = 1, #STEP_IDS do
        local sb = CreateFrame("Button", nil, W.leftPane, "BackdropTemplate")
        sb:SetSize(LEFT_W - 16, 28)
        sb:SetPoint("TOPLEFT", W.leftPane, "TOPLEFT", 8, -62 - (i - 1) * 34)
        sb:SetBackdrop(FLAT_BACKDROP)

        local hl = sb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.07)

        local bar = sb:CreateTexture(nil, "OVERLAY")
        bar:SetPoint("TOPLEFT", sb, "TOPLEFT", 1, -3)
        bar:SetPoint("BOTTOMLEFT", sb, "BOTTOMLEFT", 1, 3)
        bar:SetWidth(3)
        bar:Hide()
        sb.accentBar = bar

        local fs = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", sb, "LEFT", 10, 0)
        fs:SetPoint("RIGHT", sb, "RIGHT", -8, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        sb.label = fs

        local stepIdx = i
        sb:SetScript("OnClick", function()
            Onboarding.SetStep(stepIdx)
        end)
        W.stepButtons[i] = sb
    end

    -- Right column (Live Preview)
    W.rightPane = CreateFrame("Frame", nil, content)
    W.rightPane:SetPoint("TOPRIGHT", content, "TOPRIGHT", -2, -(HEADER_H + 2))
    W.rightPane:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -2, 2)
    W.rightPane:SetWidth(RIGHT_W)

    W.rightBg = W.rightPane:CreateTexture(nil, "BACKGROUND")
    W.rightBg:SetAllPoints()

    W.rightSep = W.rightPane:CreateTexture(nil, "ARTWORK")
    W.rightSep:SetPoint("TOPLEFT", W.rightPane, "TOPLEFT", 0, 0)
    W.rightSep:SetPoint("BOTTOMLEFT", W.rightPane, "BOTTOMLEFT", 0, 0)
    W.rightSep:SetWidth(1)

    W.previewTitleFS = W.rightPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    W.previewTitleFS:SetPoint("TOPLEFT", W.rightPane, "TOPLEFT", 12, -14)
    W.previewTitleFS:SetText(L.SETTINGS_PREVIEW_TITLE)

    W.previewStage = CreateFrame("Frame", nil, W.rightPane, "BackdropTemplate")
    W.previewStage:SetPoint("TOPLEFT", W.rightPane, "TOPLEFT", 12, -34)
    W.previewStage:SetPoint("TOPRIGHT", W.rightPane, "TOPRIGHT", -12, -34)
    W.previewStage:SetHeight(326)
    W.previewStage:SetBackdrop(FLAT_BACKDROP)

    W.previewBox = CreateFrame("Frame", nil, W.previewStage, "BackdropTemplate")
    W.previewBox:SetPoint("CENTER", W.previewStage, "CENTER", 0, 20)
    W.previewBox:SetSize(148, 40)
    W.previewBox:SetBackdrop(FLAT_BACKDROP)

    W.previewBoxHdr = W.previewBox:CreateTexture(nil, "ARTWORK")
    W.previewBoxHdr:SetPoint("TOPLEFT", W.previewBox, "TOPLEFT", 1, -1)
    W.previewBoxHdr:SetPoint("TOPRIGHT", W.previewBox, "TOPRIGHT", -1, -1)
    W.previewBoxHdr:SetHeight(16)
    W.previewBoxHdr:Hide()

    W.previewBoxText = W.previewBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.previewBoxText:SetWordWrap(true)

    for i = 1, 4 do
        local ic = W.previewBox:CreateTexture(nil, "OVERLAY")
        ic:SetSize(24, 24)
        ic:Hide()
        W.previewIcons[i] = ic
    end
    for i = 1, 5 do
        local d = W.previewStage:CreateTexture(nil, "OVERLAY")
        d:SetSize(10, 10)
        d:Hide()
        W.previewDots[i] = d
    end

    W.previewCaptionFS = W.rightPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.previewCaptionFS:SetPoint("BOTTOMLEFT", W.rightPane, "BOTTOMLEFT", 12, 16)
    W.previewCaptionFS:SetPoint("BOTTOMRIGHT", W.rightPane, "BOTTOMRIGHT", -12, 16)
    W.previewCaptionFS:SetJustifyH("CENTER")
    W.previewCaptionFS:SetWordWrap(true)

    -- Center column
    W.centerPane = CreateFrame("Frame", nil, content)
    W.centerPane:SetPoint("TOPLEFT", W.leftPane, "TOPRIGHT", 16, -14)
    W.centerPane:SetPoint("BOTTOMRIGHT", W.rightPane, "BOTTOMLEFT", -16, 12)

    W.stepTitleFS = W.centerPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    W.stepTitleFS:SetPoint("TOPLEFT", W.centerPane, "TOPLEFT", 0, 0)
    W.stepTitleFS:SetPoint("TOPRIGHT", W.centerPane, "TOPRIGHT", 0, 0)
    W.stepTitleFS:SetJustifyH("LEFT")

    W.stepDescFS = W.centerPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.stepDescFS:SetPoint("TOPLEFT", W.stepTitleFS, "BOTTOMLEFT", 0, -6)
    W.stepDescFS:SetPoint("TOPRIGHT", W.centerPane, "TOPRIGHT", 0, -24)
    W.stepDescFS:SetJustifyH("LEFT")
    W.stepDescFS:SetWordWrap(true)

    W.stepNoteFS = W.centerPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    W.stepNoteFS:SetPoint("BOTTOMLEFT", W.centerPane, "BOTTOMLEFT", 0, 42)
    W.stepNoteFS:SetPoint("BOTTOMRIGHT", W.centerPane, "BOTTOMRIGHT", 0, 42)
    W.stepNoteFS:SetJustifyH("LEFT")
    W.stepNoteFS:SetWordWrap(true)
    W.stepNoteFS:SetText(L.TOUR_OPTIN_NOTE)

    for i = 1, #STEP_IDS do
        local sc = CreateFrame("Frame", nil, W.centerPane)
        sc:SetPoint("TOPLEFT", W.centerPane, "TOPLEFT", 0, -74)
        sc:SetPoint("BOTTOMRIGHT", W.centerPane, "BOTTOMRIGHT", 0, 62)
        sc:Hide()
        W.stepContainers[i] = sc
    end

    BuildStepContents(f)

    -- Footer navigation
    W.footerSep = W.centerPane:CreateTexture(nil, "ARTWORK")
    W.footerSep:SetPoint("BOTTOMLEFT", W.centerPane, "BOTTOMLEFT", 0, 32)
    W.footerSep:SetPoint("BOTTOMRIGHT", W.centerPane, "BOTTOMRIGHT", 0, 32)
    W.footerSep:SetHeight(1)

    W.skipBtn = ns.Theme.CreateThemedButton(W.centerPane, 96, 24, L.TOUR_BTN_SKIP, function()
        Onboarding.MarkCompleted()
        f:Hide()
    end)
    W.skipBtn:SetPoint("BOTTOMLEFT", W.centerPane, "BOTTOMLEFT", 0, 0)

    W.nextBtn = ns.Theme.CreateThemedButton(W.centerPane, 92, 24, L.TOUR_BTN_NEXT, function()
        if currentStep >= #STEP_IDS then
            Onboarding.MarkCompleted()
            f:Hide()
        else
            Onboarding.SetStep(currentStep + 1)
        end
    end)
    W.nextBtn:SetPoint("BOTTOMRIGHT", W.centerPane, "BOTTOMRIGHT", 0, 0)

    W.backBtn = ns.Theme.CreateThemedButton(W.centerPane, 82, 24, L.TOUR_BTN_BACK, function()
        Onboarding.SetStep(currentStep - 1)
    end)
    W.backBtn:SetPoint("RIGHT", W.nextBtn, "LEFT", -8, 0)

    wizardFrame = f
    ApplyWizardTheme()
    return f
end

function Onboarding.Open(stepIndex)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    local f = EnsureWizardFrame()
    currentStep = stepIndex or 1
    Onboarding.Refresh()
    f:Show()
    return true
end

function Onboarding.CloseForCombat()
    if wizardFrame and wizardFrame:IsShown() then
        wizardFrame:Hide()
    end
end

function Onboarding.TryAutoOpen()
    if autoCheckedThisSession then
        return false
    end
    autoCheckedThisSession = true
    if not Onboarding.ShouldAutoOpen(ns.db) then
        return false
    end
    local targetStep = Onboarding.GetAutoOpenStep(ns.db)
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(1.8, function()
            if Onboarding.ShouldAutoOpen(ns.db) then
                Onboarding.Open(targetStep)
            end
        end)
    else
        Onboarding.Open(targetStep)
    end
    return true
end

function Onboarding.Init()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyWizardTheme)
    end
end
