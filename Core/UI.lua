local _, ns = ...
local L = ns.L

local UI = {}
ns.UI = UI

local FULL_WIDTH = 256
local MINI_BUTTON_SIZE_DEFAULT = 32
local MINI_BUTTON_SIZE_MIN = 24
local MINI_BUTTON_SIZE_MAX = 64
local MINI_PAD_DEFAULT = 7
local MINI_PAD_MIN = 0
local MINI_PAD_MAX = 16
local MINI_GAP_DEFAULT = 5
local MINI_GAP_MIN = 0
local MINI_GAP_MAX = 16
local FULL_SCALE_DEFAULT = 1.0
local FULL_SCALE_PCT_MIN = 70
local FULL_SCALE_PCT_MAX = 150
local OPACITY_MIN = 30
local OPACITY_MAX = 100
local OPACITY_DEFAULT = 100
local VALID_PARTY_DOTS = { off = true, all = true, missing = true }
local MINI_GRIP_THICKNESS = 14
local MINI_EXPAND_THICKNESS = 20
local MINI_MAX_PER_LINE_LIMIT = 12
local FULL_BUTTON_SIZE = 34
local HEADER_HEIGHT = 24
local FOOTER_HEIGHT = 20
local ANNOUNCE_COOLDOWN = 3

UI.LIMITS = {
    miniButtonSizeMin = MINI_BUTTON_SIZE_MIN,
    miniButtonSizeMax = MINI_BUTTON_SIZE_MAX,
    miniButtonSizeDefault = MINI_BUTTON_SIZE_DEFAULT,
    miniGapMin = MINI_GAP_MIN,
    miniGapMax = MINI_GAP_MAX,
    miniGapDefault = MINI_GAP_DEFAULT,
    miniPadMin = MINI_PAD_MIN,
    miniPadMax = MINI_PAD_MAX,
    miniPadDefault = MINI_PAD_DEFAULT,
    fullScalePctMin = FULL_SCALE_PCT_MIN,
    fullScalePctMax = FULL_SCALE_PCT_MAX,
    fullScalePctDefault = 100,
    miniMaxPerLineLimit = MINI_MAX_PER_LINE_LIMIT,
    opacityMin = OPACITY_MIN,
    opacityMax = OPACITY_MAX,
    opacityDefault = OPACITY_DEFAULT,
}

local mainFrame = nil
local contentLayer = nil
local headerBar = nil
local headerBg = nil
local headerSep = nil
local titleText = nil
local settingsBtn = nil
local listBtn = nil
local minBtn = nil
local lockBtn = nil
local closeBtn = nil
local fullContainer = nil
local miniDragHandle = nil
local miniGripBg = nil
local miniGripPips = {}
local miniExpandBtn = nil
local footerBar = nil
local footerBg = nil
local footerSep = nil
local footerText = nil
local footerTimer = nil -- { expirationTime = number, prefix = string|nil, lastBucket = number }
local groupHeaderFS = nil
local announceBtn = nil
local autoTradeCheck = nil

local actionButtons = {} -- list of { key, button, rowFrame, titleFS, statusFS, section }
local sectionHeaders = {}
local lastAnnounceTime = 0
local hoverCount = 0

local function UpdateItemDurationBar(item, now, enabled)
    if not (item and item.button and item.button.SetDurationBar) then
        return
    end
    local t = item.timer
    if (not enabled) or (not t) or type(t.duration) ~= "number" or t.duration <= 0 or type(t.expirationTime) ~= "number" or t.expirationTime <= 0 then
        item.button:SetDurationBar(nil)
        return
    end
    local rem = math.max(0, t.expirationTime - now)
    if rem <= 0 then
        item.button:SetDurationBar(nil)
        return
    end
    local frac = math.max(0, math.min(1, rem / t.duration))
    local c = item.barColor
    if not c then
        if item.borderState == "alert" then
            c = { 0.92, 0.28, 0.28 }
        elseif item.borderState == "warn" then
            c = { 0.95, 0.72, 0.18 }
        else
            c = { 0.24, 0.78, 0.44 }
        end
    end
    item.button:SetDurationBar(frac, c[1], c[2], c[3])
end

-- Maps a duration in seconds to a discrete bucket matching ns.FormatDuration output.
-- Allows UI.UpdateTimers() to skip string formatting and SetText when nothing changed.
local function GetDurationBucket(seconds)
    if seconds <= 0 then
        return 0
    elseif seconds >= 3600 then
        return 3600000 + math.floor(seconds / 3600)
    elseif seconds >= 60 then
        return 60000 + math.floor(seconds / 60)
    end
    return math.floor(seconds)
end

local function CreateTinyHeaderButton(parent, label, tooltipText, onClick)
    local btn = ns.Theme.CreateThemedButton(parent, 18, 18, label, onClick)
    btn:SetScript("OnEnter", function(self)
        if GameTooltip and tooltipText then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tooltipText)
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return btn
end

local function GetActivePosTable(isMinimized)
    if not (ns.db and ns.db.ui) then
        return nil
    end
    local mini = (isMinimized ~= nil) and (isMinimized and true or false) or (ns.db.ui.minimized and true or false)
    local key = mini and "miniPos" or "fullPos"
    if type(ns.db.ui[key]) ~= "table" then
        ns.db.ui[key] = {
            point = (type(ns.db.ui.point) == "string") and ns.db.ui.point or "CENTER",
            relativePoint = (type(ns.db.ui.relativePoint) == "string") and ns.db.ui.relativePoint or "CENTER",
            x = (type(ns.db.ui.x) == "number") and ns.db.ui.x or 0,
            y = (type(ns.db.ui.y) == "number") and ns.db.ui.y or 0,
        }
    end
    return ns.db.ui[key]
end

local function SaveFramePosition()
    if not (mainFrame and ns.db and ns.db.ui) then
        return
    end
    local pos = GetActivePosTable()
    if not pos then
        return
    end
    local point, _, relativePoint, x, y = mainFrame:GetPoint(1)
    if point then
        local scale = (mainFrame.GetScale and mainFrame:GetScale()) or 1
        pos.point = point
        pos.relativePoint = relativePoint or point
        pos.x = math.floor(((x or 0) * scale) + 0.5)
        pos.y = math.floor(((y or 0) * scale) + 0.5)
    end
    if ns.FlyoutMenu and ns.FlyoutMenu.RelayoutAll then
        ns.FlyoutMenu.RelayoutAll()
    end
end

local function RestoreFramePosition()
    if not (mainFrame and ns.db and ns.db.ui) then
        return
    end
    local pos = GetActivePosTable()
    if not pos then
        return
    end
    local scale = (mainFrame.GetScale and mainFrame:GetScale()) or 1
    if scale <= 0 then
        scale = 1
    end
    mainFrame:ClearAllPoints()
    mainFrame:SetPoint(
        pos.point or "CENTER",
        UIParent,
        pos.relativePoint or "CENTER",
        (pos.x or 0) / scale,
        (pos.y or 0) / scale
    )
end

local function UpdateLockVisual()
    if not (lockBtn and ns.db and ns.db.ui) then
        return
    end
    ns.Theme.PaintThemedButton(lockBtn, ns.db.ui.locked and true or false, false)
end

local function ApplyUITheme()
    if not mainFrame then
        return
    end
    local p = ns.Theme.GetPalette()
    local isMinimized = ns.db and ns.db.ui and ns.db.ui.minimized and true or false
    local winTitle = string.format("Majordomo - %s", tostring((ns.activeModule and ns.activeModule.displayName) or ""))

    ns.Theme.ApplyBackdrop(mainFrame, {
        isPopup = false,
        blizzChrome = not isMinimized,
        title = winTitle,
        titleAlign = "LEFT",
        onClose = function()
            UI.SetShown(false)
        end,
    })

    if isMinimized and UI.IsMiniFrameless() then
        if mainFrame._mdModernBg then mainFrame._mdModernBg:Hide() end
        if mainFrame._mdEuiBg then mainFrame._mdEuiBg:Hide() end
        if mainFrame._mdBlizzCompactBg then mainFrame._mdBlizzCompactBg:Hide() end
        if mainFrame._mdBlizzWindowBg then mainFrame._mdBlizzWindowBg:Hide() end
    end

    local useBlizzHeader = p.isBlizzard and (not isMinimized)
    local inset = useBlizzHeader and 4 or (p.inset or 1)

    if headerBar then
        headerBar:ClearAllPoints()
        headerBar:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", inset, -inset)
        headerBar:SetPoint("TOPRIGHT", mainFrame, "TOPRIGHT", -inset, -inset)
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
    if titleText then
        if useBlizzHeader then
            titleText:Hide()
        else
            titleText:Show()
            titleText:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            ns.Theme.ApplyFont(titleText, 12)
        end
    end

    if closeBtn and lockBtn then
        if useBlizzHeader then
            closeBtn:Hide()
            lockBtn:ClearAllPoints()
            lockBtn:SetPoint("RIGHT", headerBar, "RIGHT", -24, 2)
        else
            closeBtn:Show()
            lockBtn:ClearAllPoints()
            lockBtn:SetPoint("RIGHT", closeBtn, "LEFT", -3, 0)
        end
    end

    if footerBar then
        footerBar:ClearAllPoints()
        footerBar:SetPoint("BOTTOMLEFT", mainFrame, "BOTTOMLEFT", inset, inset)
        footerBar:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -inset, inset)
    end
    if footerBg then
        footerBg:SetColorTexture(p.footerBg[1], p.footerBg[2], p.footerBg[3], p.footerBg[4])
    end
    if footerSep then
        footerSep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], p.sep[4])
    end
    if footerText then
        ns.Theme.ApplyFont(footerText, 11)
    end

    local headerButtons = { listBtn, settingsBtn, minBtn, closeBtn, miniExpandBtn }
    for i = 1, #headerButtons do
        if headerButtons[i] then
            ns.Theme.PaintThemedButton(headerButtons[i], false, false)
        end
    end
    UpdateLockVisual()

    if miniGripBg then
        miniGripBg:SetColorTexture(p.gripBg[1], p.gripBg[2], p.gripBg[3], p.gripBg[4])
    end
    for i = 1, #miniGripPips do
        miniGripPips[i]:SetColorTexture(p.gripPip[1], p.gripPip[2], p.gripPip[3], p.gripPip[4])
    end

    for i = 1, #sectionHeaders do
        sectionHeaders[i]:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        ns.Theme.ApplyFont(sectionHeaders[i], 11)
    end

    for i = 1, #actionButtons do
        ns.Theme.ApplyFont(actionButtons[i].titleFS, 12)
        ns.Theme.ApplyFont(actionButtons[i].statusFS, 11)
        if actionButtons[i].button.ApplyTheme then
            actionButtons[i].button:ApplyTheme()
        end
        if actionButtons[i].button.menuPip and actionButtons[i].button.menuPip:IsShown() then
            actionButtons[i].button.menuPip:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.95)
        end
    end

    if autoTradeCheck then
        ns.Theme.PaintThemedCheckbox(autoTradeCheck)
    end
    if announceBtn then
        local inGroup = (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())
        ns.Theme.PaintThemedButton(announceBtn, false, not inGroup)
    end
end

local function DoAnnounce()
    if not (ns.activeModule and type(ns.activeModule.GetAnnounceMessage) == "function") then
        return
    end

    local channel = nil
    if IsInRaid and IsInRaid() then
        channel = "RAID"
    elseif IsInGroup and IsInGroup() then
        channel = "PARTY"
    end

    if not channel then
        ns.Print(L.ANNOUNCE_NEED_GROUP)
        return
    end

    local now = GetTime and GetTime() or 0
    if (now - lastAnnounceTime) < ANNOUNCE_COOLDOWN then
        return
    end
    lastAnnounceTime = now

    local msg = ns.activeModule.GetAnnounceMessage(ns)
    if type(msg) == "string" and msg ~= "" and SendChatMessage then
        pcall(SendChatMessage, msg, channel)
    end
end

local function ClampInt(val, minVal, maxVal, defaultVal)
    local n = tonumber(val)
    if not n then
        return defaultVal
    end
    n = math.floor(n + 0.5)
    if n < minVal then
        return minVal
    elseif n > maxVal then
        return maxVal
    end
    return n
end

function UI.GetMiniButtonSize()
    local val = ns.db and ns.db.ui and ns.db.ui.miniButtonSize
    return ClampInt(val, MINI_BUTTON_SIZE_MIN, MINI_BUTTON_SIZE_MAX, MINI_BUTTON_SIZE_DEFAULT)
end

function UI.GetMiniGap()
    local val = ns.db and ns.db.ui and ns.db.ui.miniGap
    return ClampInt(val, MINI_GAP_MIN, MINI_GAP_MAX, MINI_GAP_DEFAULT)
end

function UI.GetMiniPad()
    local val = ns.db and ns.db.ui and ns.db.ui.miniPad
    return ClampInt(val, MINI_PAD_MIN, MINI_PAD_MAX, MINI_PAD_DEFAULT)
end

function UI.GetFullScale()
    local val = ns.db and ns.db.ui and ns.db.ui.fullScale
    if type(val) ~= "number" then
        return FULL_SCALE_DEFAULT
    end
    local pct = ClampInt(val * 100, FULL_SCALE_PCT_MIN, FULL_SCALE_PCT_MAX, 100)
    return pct / 100
end

function UI.GetFullScalePercent()
    return math.floor((UI.GetFullScale() * 100) + 0.5)
end

function UI.IsMiniFrameless()
    return (ns.db and ns.db.ui and ns.db.ui.miniFrameless) and true or false
end

function UI.GetIdleOpacity()
    local val = ns.db and ns.db.ui and ns.db.ui.idleOpacity
    return ClampInt(val, OPACITY_MIN, OPACITY_MAX, OPACITY_DEFAULT)
end

function UI.IsAutoHighlightEnabled()
    if ns.db and ns.db.ui and ns.db.ui.autoHighlight == false then
        return false
    end
    return true
end

function UI.IsDurationBarEnabled()
    if ns.db and ns.db.ui and ns.db.ui.showDurationBar == false then
        return false
    end
    return true
end

function UI.IsCooldownSweepEnabled()
    if ns.db and ns.db.ui and ns.db.ui.showCooldownSweep == false then
        return false
    end
    return true
end

function UI.GetPartyDotsMode()
    local mode = ns.db and ns.db.ui and ns.db.ui.partyDotsMode
    if VALID_PARTY_DOTS[mode] then
        return mode
    end
    return "all"
end

function UI.IsPulseOnWarnEnabled()
    return (ns.db and ns.db.ui and ns.db.ui.pulseOnWarn) and true or false
end

function UI.IsShowSolo()
    if ns.db and ns.db.ui and ns.db.ui.showSolo == false then
        return false
    end
    return true
end

function UI.IsShowGroup()
    if ns.db and ns.db.ui and ns.db.ui.showGroup == false then
        return false
    end
    return true
end

function UI.IsHideInCombat()
    return (ns.db and ns.db.ui and ns.db.ui.hideInCombat) and true or false
end

function UI.IsActionHidden(moduleId, actionKey)
    if not (ns.db and type(ns.db.hiddenActions) == "table" and moduleId and actionKey) then
        return false
    end
    local modTbl = ns.db.hiddenActions[moduleId]
    return (type(modTbl) == "table" and modTbl[actionKey] == true) and true or false
end

function UI.SetActionHidden(moduleId, actionKey, hidden)
    if not (ns.db and moduleId and actionKey) then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    if type(ns.db.hiddenActions) ~= "table" then
        ns.db.hiddenActions = {}
    end
    if type(ns.db.hiddenActions[moduleId]) ~= "table" then
        ns.db.hiddenActions[moduleId] = {}
    end
    if hidden then
        ns.db.hiddenActions[moduleId][actionKey] = true
    else
        ns.db.hiddenActions[moduleId][actionKey] = nil
    end
    UI.Refresh()
    if ns.KeybindMode and ns.KeybindMode.ApplyAll then
        ns.KeybindMode.ApplyAll()
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.GetActionButtons()
    return actionButtons
end

function UI.GetFullDimensions()
    local scale = UI.GetFullScale()
    local h = (mainFrame and mainFrame.fullHeight) or 280
    return math.floor((FULL_WIDTH * scale) + 0.5), math.floor((h * scale) + 0.5)
end

function UI.GetMiniDimensions()
    local orient, cols, rows = UI.GetMiniGridInfo()
    local btnSize = UI.GetMiniButtonSize()
    local gap = UI.GetMiniGap()
    local locked = (ns.db and ns.db.ui and ns.db.ui.locked) and true or false
    local hideChrome = UI.IsMiniFrameless() and locked
    local pad = hideChrome and 0 or UI.GetMiniPad()
    local gripGap = math.max(2, gap)
    local expandGap = math.max(2, gap)

    if orient == "vertical" then
        local gridW = (cols > 0) and (cols * btnSize + (cols - 1) * gap) or btnSize
        local gridH = (rows > 0) and (rows * btnSize + (rows - 1) * gap) or 0
        local y = pad + (locked and 0 or (MINI_GRIP_THICKNESS + gripGap))
        local totalW = gridW + (pad * 2)
        local totalH = hideChrome and math.max(btnSize, y + gridH + pad)
            or (y + ((rows > 0) and (gridH + expandGap) or 0) + MINI_EXPAND_THICKNESS + pad)
        return totalW, totalH
    end
    local gridW = (cols > 0) and (cols * btnSize + (cols - 1) * gap) or 0
    local gridH = (rows > 0) and (rows * btnSize + (rows - 1) * gap) or btnSize
    local x = pad + (locked and 0 or (MINI_GRIP_THICKNESS + gripGap))
    local totalW = hideChrome and math.max(btnSize, x + gridW + pad)
        or (x + ((cols > 0) and (gridW + expandGap) or 0) + MINI_EXPAND_THICKNESS + pad)
    local totalH = gridH + (pad * 2)
    return totalW, totalH
end

-- Computes the combat-safe SecureStateDriver visibility conditional.
-- Returns nil (always shown), "hide" (always hidden), or a macro conditional string.
function UI.BuildVisibilityDriver()
    if not (ns.db and ns.db.ui and ns.db.ui.shown) then
        return "hide"
    end
    local showSolo = UI.IsShowSolo()
    local showGroup = UI.IsShowGroup()
    local hideInCombat = UI.IsHideInCombat()

    if (not showSolo) and (not showGroup) then
        return "hide"
    end
    if showSolo and showGroup and (not hideInCombat) then
        return nil
    end

    local clauses = {}
    if hideInCombat then
        clauses[#clauses + 1] = "[combat] hide"
    end
    if showGroup and (not showSolo) then
        clauses[#clauses + 1] = "[group] show"
        clauses[#clauses + 1] = "hide"
    elseif showSolo and (not showGroup) then
        clauses[#clauses + 1] = "[group] hide"
        clauses[#clauses + 1] = "show"
    else
        clauses[#clauses + 1] = "show"
    end
    return table.concat(clauses, "; ")
end

local function ApplyVisibility()
    if not mainFrame then
        return
    end
    if ns.IsInCombat() then
        ns.pendingCombatRefresh = true
        return
    end
    local driver = UI.BuildVisibilityDriver()
    if type(RegisterStateDriver) == "function" and type(UnregisterStateDriver) == "function" then
        if driver == nil then
            pcall(UnregisterStateDriver, mainFrame, "visibility")
            mainFrame:Show()
        elseif driver == "hide" then
            pcall(UnregisterStateDriver, mainFrame, "visibility")
            mainFrame:Hide()
        else
            pcall(RegisterStateDriver, mainFrame, "visibility", driver)
        end
        return
    end

    -- Fallback when SecureStateDriver is unavailable (e.g., headless tests).
    if driver == "hide" then
        mainFrame:Hide()
    elseif driver == nil then
        mainFrame:Show()
    else
        local inGroup = (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) or false
        local shouldShow = inGroup and UI.IsShowGroup() or ((not inGroup) and UI.IsShowSolo())
        if UI.IsHideInCombat() and ns.IsInCombat() then
            shouldShow = false
        end
        if shouldShow then
            mainFrame:Show()
        else
            mainFrame:Hide()
        end
    end
end

function UI.UpdateOpacity()
    if not (mainFrame and mainFrame.SetAlpha) then
        return
    end
    local idle = UI.GetIdleOpacity()
    if idle >= 100 or hoverCount > 0 then
        mainFrame:SetAlpha(1.0)
        return
    end
    if UI.IsAutoHighlightEnabled() then
        local now = GetTime and GetTime() or 0
        for i = 1, #actionButtons do
            local item = actionButtons[i]
            if item.visible ~= false then
                if item.borderState == "warn" or item.borderState == "alert" then
                    mainFrame:SetAlpha(1.0)
                    return
                end
                local t = item.timer
                if t and type(t.expirationTime) == "number" and t.expirationTime > now
                    and type(t.duration) == "number" and t.duration > 0 and t.duration <= 300
                then
                    mainFrame:SetAlpha(1.0)
                    return
                end
            end
        end
    end
    mainFrame:SetAlpha(idle / 100)
end

function UI.UpdateCooldowns()
    if not mainFrame then
        return
    end
    local enabled = UI.IsCooldownSweepEnabled()
    for i = 1, #actionButtons do
        local item = actionButtons[i]
        if item.visible ~= false and item.button and item.button.UpdateCooldown then
            item.button:UpdateCooldown(enabled)
        end
    end
end

function UI.GetMiniOrientation()
    if ns.db and ns.db.ui and ns.db.ui.miniOrientation == "vertical" then
        return "vertical"
    end
    return "horizontal"
end

function UI.GetMiniMaxPerLine()
    local val = ns.db and ns.db.ui and ns.db.ui.miniMaxPerLine
    if type(val) == "number" then
        local n = math.floor(val)
        if n >= 2 and n <= MINI_MAX_PER_LINE_LIMIT then
            return n
        end
    end
    return 0
end

function UI.GetMiniGridInfo()
    local orient = UI.GetMiniOrientation()
    local count = 0
    for i = 1, #actionButtons do
        if actionButtons[i].visible ~= false then count = count + 1 end
    end
    if count == 0 then
        return orient, 0, 0
    end
    local maxPerLine = UI.GetMiniMaxPerLine()
    local perLine = (maxPerLine >= 2) and math.min(count, maxPerLine) or count
    if orient == "vertical" then
        return orient, math.ceil(count / perLine), perLine
    end
    return orient, perLine, math.ceil(count / perLine)
end

local function ApplyLayoutMode()
    if not mainFrame or not ns.db or not ns.db.ui then
        return
    end
    if ns.IsInCombat() then
        ns.pendingCombatRefresh = true
        return
    end

    if ns.FlyoutMenu and ns.FlyoutMenu.Hide then
        ns.FlyoutMenu.Hide()
    end

    local minimized = ns.db.ui.minimized and true or false
    local newMode = minimized and "mini" or "full"
    local modeChanged = (mainFrame._mdLayoutMode ~= newMode)
    mainFrame._mdLayoutMode = newMode

    local visibleButtons = {}
    for i = 1, #actionButtons do
        local item = actionButtons[i]
        if item.visible ~= false then
            visibleButtons[#visibleButtons + 1] = item
        else
            item.button:Hide()
            item.rowFrame:Hide()
        end
    end
    for i = 1, #sectionHeaders do
        local header = sectionHeaders[i]
        if header.actionSection then
            local hasVisible = false
            for j = 1, #visibleButtons do
                if visibleButtons[j].sectionHeader == header then hasVisible = true; break end
            end
            if hasVisible then header:Show() else header:Hide() end
        end
    end

    if minimized then
        local scaleChanged = false
        if mainFrame.SetScale and math.abs(((mainFrame.GetScale and mainFrame:GetScale()) or 1) - 1) > 0.0001 then
            mainFrame:SetScale(1)
            scaleChanged = true
        end
        if modeChanged or scaleChanged then
            RestoreFramePosition()
        end

        headerBar:Hide()
        fullContainer:Hide()
        footerBar:Hide()

        local orient, cols, rows = UI.GetMiniGridInfo()
        local count = #visibleButtons
        local btnSize = UI.GetMiniButtonSize()
        local gap = UI.GetMiniGap()
        local hideChrome = UI.IsMiniFrameless() and (ns.db.ui.locked and true or false)
        local pad = hideChrome and 0 or UI.GetMiniPad()
        local gripGap = math.max(2, gap)
        local expandGap = math.max(2, gap)

        if hideChrome then
            miniExpandBtn:Hide()
        else
            miniExpandBtn:Show()
        end

        if orient == "vertical" then
            local gridW = (cols > 0) and (cols * btnSize + (cols - 1) * gap) or btnSize
            local gridH = (rows > 0) and (rows * btnSize + (rows - 1) * gap) or 0
            local y = pad

            if miniDragHandle then
                if ns.db.ui.locked then
                    miniDragHandle:Hide()
                else
                    miniDragHandle:SetSize(gridW, MINI_GRIP_THICKNESS)
                    for idx = 1, #miniGripPips do
                        miniGripPips[idx]:ClearAllPoints()
                        miniGripPips[idx]:SetPoint("CENTER", miniDragHandle, "CENTER", (idx - 2) * 6, 0)
                    end
                    miniDragHandle:ClearAllPoints()
                    miniDragHandle:SetPoint("TOPLEFT", contentLayer, "TOPLEFT", pad, -y)
                    miniDragHandle:Show()
                    y = y + MINI_GRIP_THICKNESS + gripGap
                end
            end

            local gridStartY = y
            for i = 1, count do
                local item = visibleButtons[i]
                local row = (i - 1) % rows
                local col = math.floor((i - 1) / rows)
                local bx = pad + col * (btnSize + gap)
                local by = -(gridStartY + row * (btnSize + gap))
                item.button:SetParent(contentLayer)
                if item.button.SetButtonSize then
                    item.button:SetButtonSize(btnSize)
                else
                    item.button:SetSize(btnSize, btnSize)
                end
                item.button:ClearAllPoints()
                item.button:SetPoint("TOPLEFT", contentLayer, "TOPLEFT", bx, by)
                item.button:Show()
            end

            local totalWidth = gridW + (pad * 2)
            local totalHeight
            if hideChrome then
                totalHeight = math.max(btnSize, gridStartY + gridH + pad)
            else
                local expandY = gridStartY + ((rows > 0) and (gridH + expandGap) or 0)
                miniExpandBtn:SetSize(btnSize, MINI_EXPAND_THICKNESS)
                miniExpandBtn:ClearAllPoints()
                miniExpandBtn:SetPoint("TOP", contentLayer, "TOP", 0, -expandY)
                totalHeight = expandY + MINI_EXPAND_THICKNESS + pad
            end
            mainFrame:SetSize(totalWidth, totalHeight)
        else
            local gridW = (cols > 0) and (cols * btnSize + (cols - 1) * gap) or 0
            local gridH = (rows > 0) and (rows * btnSize + (rows - 1) * gap) or btnSize
            local x = pad

            if miniDragHandle then
                if ns.db.ui.locked then
                    miniDragHandle:Hide()
                else
                    miniDragHandle:SetSize(MINI_GRIP_THICKNESS, gridH)
                    for idx = 1, #miniGripPips do
                        miniGripPips[idx]:ClearAllPoints()
                        miniGripPips[idx]:SetPoint("CENTER", miniDragHandle, "CENTER", 0, (idx - 2) * 6)
                    end
                    miniDragHandle:ClearAllPoints()
                    miniDragHandle:SetPoint("TOPLEFT", contentLayer, "TOPLEFT", x, -pad)
                    miniDragHandle:Show()
                    x = x + MINI_GRIP_THICKNESS + gripGap
                end
            end

            local gridStartX = x
            for i = 1, count do
                local item = visibleButtons[i]
                local col = (i - 1) % cols
                local row = math.floor((i - 1) / cols)
                local bx = gridStartX + col * (btnSize + gap)
                local by = -(pad + row * (btnSize + gap))
                item.button:SetParent(contentLayer)
                if item.button.SetButtonSize then
                    item.button:SetButtonSize(btnSize)
                else
                    item.button:SetSize(btnSize, btnSize)
                end
                item.button:ClearAllPoints()
                item.button:SetPoint("TOPLEFT", contentLayer, "TOPLEFT", bx, by)
                item.button:Show()
            end

            local totalWidth
            if hideChrome then
                totalWidth = math.max(btnSize, gridStartX + gridW + pad)
            else
                local expandX = gridStartX + ((cols > 0) and (gridW + expandGap) or 0)
                miniExpandBtn:SetSize(MINI_EXPAND_THICKNESS, btnSize)
                miniExpandBtn:ClearAllPoints()
                miniExpandBtn:SetPoint("LEFT", contentLayer, "LEFT", expandX, 0)
                totalWidth = expandX + MINI_EXPAND_THICKNESS + pad
            end
            local totalHeight = gridH + (pad * 2)
            mainFrame:SetSize(totalWidth, totalHeight)
        end
    else
        local fullScale = UI.GetFullScale()
        local scaleChanged = false
        if mainFrame.SetScale and math.abs(((mainFrame.GetScale and mainFrame:GetScale()) or 1) - fullScale) > 0.0001 then
            mainFrame:SetScale(fullScale)
            scaleChanged = true
        end
        if modeChanged or scaleChanged then
            RestoreFramePosition()
        end

        if miniDragHandle then
            miniDragHandle:Hide()
        end
        miniExpandBtn:Hide()
        headerBar:Show()
        fullContainer:Show()
        footerBar:Show()

        -- Hide all action section headers first; re-show and reflow only visible rows & their headers.
        for i = 1, #sectionHeaders do
            if sectionHeaders[i].actionSection then
                sectionHeaders[i]:Hide()
            end
        end

        local yOffset = -8
        local shownSectionHeader = nil
        local hasShownAction = false

        for i = 1, #actionButtons do
            local item = actionButtons[i]
            if item.visible ~= false then
                if item.sectionHeader and item.sectionHeader ~= shownSectionHeader then
                    if hasShownAction then
                        yOffset = yOffset - 6
                    end
                    shownSectionHeader = item.sectionHeader
                    if shownSectionHeader.ClearAllPoints then
                        shownSectionHeader:ClearAllPoints()
                    end
                    shownSectionHeader:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
                    shownSectionHeader:Show()
                    yOffset = yOffset - 16
                end
                hasShownAction = true

                item.rowFrame:ClearAllPoints()
                item.rowFrame:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
                item.rowFrame:SetPoint("TOPRIGHT", fullContainer, "TOPRIGHT", -12, yOffset)
                item.rowFrame:Show()

                item.button:SetParent(item.rowFrame)
                if item.button.SetButtonSize then
                    item.button:SetButtonSize(FULL_BUTTON_SIZE)
                else
                    item.button:SetSize(FULL_BUTTON_SIZE, FULL_BUTTON_SIZE)
                end
                item.button:ClearAllPoints()
                item.button:SetPoint("LEFT", item.rowFrame, "LEFT", 0, 0)
                item.button:Show()

                yOffset = yOffset - (FULL_BUTTON_SIZE + 8)
            else
                item.rowFrame:Hide()
                item.button:Hide()
            end
        end

        if groupHeaderFS then
            yOffset = yOffset - 6
            if groupHeaderFS.ClearAllPoints then
                groupHeaderFS:ClearAllPoints()
            end
            groupHeaderFS:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
            groupHeaderFS:Show()
            yOffset = yOffset - 20
        end
        if autoTradeCheck then
            autoTradeCheck:ClearAllPoints()
            autoTradeCheck:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
            yOffset = yOffset - 26
        end
        if announceBtn then
            announceBtn:ClearAllPoints()
            announceBtn:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
            announceBtn:SetPoint("TOPRIGHT", fullContainer, "TOPRIGHT", -12, yOffset)
            yOffset = yOffset - 28
        end

        local fullHeight = HEADER_HEIGHT + math.abs(yOffset) + FOOTER_HEIGHT + 12
        mainFrame.fullHeight = fullHeight
        mainFrame:SetSize(FULL_WIDTH, fullHeight)
    end

    ApplyUITheme()
    UI.UpdateOpacity()
    ApplyVisibility()
    if ns.FlyoutMenu and ns.FlyoutMenu.RelayoutAll then
        ns.FlyoutMenu.RelayoutAll()
    end
end

function UI.GetAllActionDescriptors()
    local list = {}
    if ns.activeModule and type(ns.activeModule.GetActionDescriptors) == "function" then
        local modDescs = ns.activeModule.GetActionDescriptors(ns) or {}
        for i = 1, #modDescs do
            list[#list + 1] = modDescs[i]
        end
    end
    if ns.WeaponEnhancement and type(ns.WeaponEnhancement.GetActionDescriptor) == "function" then
        local enhDesc = ns.WeaponEnhancement.GetActionDescriptor(ns)
        if type(enhDesc) == "table" then
            list[#list + 1] = enhDesc
        end
    end
    if ns.BuffFood and type(ns.BuffFood.GetActionDescriptor) == "function" then
        local foodDesc = ns.BuffFood.GetActionDescriptor(ns)
        if type(foodDesc) == "table" then
            list[#list + 1] = foodDesc
        end
    end
    if ns.CampConsumables and type(ns.CampConsumables.GetActionDescriptor) == "function" then
        local campDesc = ns.CampConsumables.GetActionDescriptor(ns)
        if type(campDesc) == "table" then
            list[#list + 1] = campDesc
        end
    end
    if ns.WardrobeUI and type(ns.WardrobeUI.GetActionDescriptor) == "function" then
        local wardDesc = ns.WardrobeUI.GetActionDescriptor(ns)
        if type(wardDesc) == "table" then
            list[#list + 1] = wardDesc
        end
    end
    return list
end

local function BuildModuleWidgets()
    if not (ns.activeModule and type(ns.activeModule.GetActionDescriptors) == "function") then
        return
    end

    local descriptors = UI.GetAllActionDescriptors()
    local sectionTitles = {
        conjure = L.SECTION_CONJURE,
        buffs = L.SECTION_BUFFS,
        utility = L.SECTION_UTILITY,
        auras = L.SECTION_AURAS,
        blessings = L.SECTION_BLESSINGS,
        totems = L.SECTION_TOTEMS,
        combat = L.SECTION_COMBAT,
        supplies = L.SECTION_SUPPLIES,
    }

    local yOffset = -8
    local lastSection = nil
    local currentSectionHeader = nil

    for i = 1, #descriptors do
        local desc = descriptors[i]
        if desc.section and desc.section ~= lastSection then
            if lastSection ~= nil then
                yOffset = yOffset - 6
            end
            lastSection = desc.section

            local secHeader = fullContainer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            secHeader.actionSection = true
            currentSectionHeader = secHeader
            secHeader:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
            secHeader:SetText(desc.sectionTitle or sectionTitles[desc.section] or desc.section)
            sectionHeaders[#sectionHeaders + 1] = secHeader
            yOffset = yOffset - 16
        end

        local row = CreateFrame("Frame", nil, fullContainer)
        row:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
        row:SetPoint("TOPRIGHT", fullContainer, "TOPRIGHT", -12, yOffset)
        row:SetHeight(FULL_BUTTON_SIZE + 4)

        local btn = ns.SecureButtons.CreateActionButton(row, desc.globalName, FULL_BUTTON_SIZE)
        btn:SetPoint("LEFT", row, "LEFT", 0, 0)
        btn.dragTarget = mainFrame
        btn.onDragStop = SaveFramePosition
        btn.onHoverChange = function(entered)
            hoverCount = math.max(0, hoverCount + (entered and 1 or -1))
            UI.UpdateOpacity()
        end

        local titleFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        titleFS:SetPoint("TOPLEFT", row, "TOPLEFT", FULL_BUTTON_SIZE + 8, -3)
        titleFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -3)
        titleFS:SetJustifyH("LEFT")
        titleFS:SetText(desc.label or desc.key)

        local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusFS:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", FULL_BUTTON_SIZE + 8, 4)
        statusFS:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 4)
        statusFS:SetJustifyH("LEFT")
        statusFS:SetTextColor(0.75, 0.78, 0.85)

        actionButtons[#actionButtons + 1] = {
            key = desc.key,
            globalName = desc.globalName,
            button = btn,
            rowFrame = row,
            titleFS = titleFS,
            statusFS = statusFS,
            section = desc.section,
            sectionHeader = currentSectionHeader,
            visible = desc.visible ~= false,
        }

        yOffset = yOffset - (FULL_BUTTON_SIZE + 8)
    end

    -- Group & Trade section (only shown when the active module provides trade or announce)
    local hasTrade = type(ns.activeModule.GetTradeConfig) == "function"
    local hasAnnounce = type(ns.activeModule.GetAnnounceMessage) == "function"
    if hasTrade or hasAnnounce then
        yOffset = yOffset - 6
        local groupHeader = fullContainer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        groupHeader:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
        groupHeader:SetText(hasTrade and L.SECTION_GROUP or L.SECTION_GROUP_ONLY)
        groupHeaderFS = groupHeader
        sectionHeaders[#sectionHeaders + 1] = groupHeader
        yOffset = yOffset - 20

        if hasTrade then
            local chk = ns.Theme.CreateThemedCheckbox(fullContainer, L.CHK_AUTOTRADE, function(_, checked)
                if ns.TradeManager and ns.TradeManager.SetAutoTradeEnabled then
                    ns.TradeManager.SetAutoTradeEnabled(checked)
                end
            end)
            chk:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
            autoTradeCheck = chk
            yOffset = yOffset - 26
        end

        if hasAnnounce then
            local btn = ns.Theme.CreateThemedButton(fullContainer, nil, 22, L.BTN_ANNOUNCE, DoAnnounce)
            btn:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 12, yOffset)
            btn:SetPoint("TOPRIGHT", fullContainer, "TOPRIGHT", -12, yOffset)
            btn:SetScript("OnEnter", function(self)
                if not GameTooltip then
                    return
                end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local inGroup = (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())
                GameTooltip:SetText(inGroup and L.TIP_ANNOUNCE or L.TIP_ANNOUNCE_SOLO)
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function()
                if GameTooltip then
                    GameTooltip:Hide()
                end
            end)
            announceBtn = btn
            yOffset = yOffset - 28
        end
    end

    mainFrame.fullHeight = HEADER_HEIGHT + math.abs(yOffset) + FOOTER_HEIGHT + 12
end

function UI.UpdateCombatIndicator(inCombat)
    if not footerText then
        return
    end
    if inCombat then
        footerText:SetText(L.LABEL_COMBAT_PAUSED)
        footerText:SetTextColor(0.95, 0.72, 0.22)
    end
end

function UI.Refresh()
    if not mainFrame or not ns.activeModule then
        return
    end

    local descriptors = UI.GetAllActionDescriptors()
    local byKey = {}
    for i = 1, #descriptors do
        byKey[descriptors[i].key] = descriptors[i]
    end

    local now = GetTime and GetTime() or 0
    local visibilityChanged = false
    local durBarEnabled = UI.IsDurationBarEnabled()
    local cdSweepEnabled = UI.IsCooldownSweepEnabled()
    local partyDotsMode = UI.GetPartyDotsMode()
    local pulseEnabled = UI.IsPulseOnWarnEnabled()

    local modId = ns.activeModule and ns.activeModule.id
    for i = 1, #actionButtons do
        local item = actionButtons[i]
        local desc = byKey[item.key]
        if desc then
            local userHidden = modId and UI.IsActionHidden(modId, item.key) or false
            local visible = (desc.visible ~= false) and (not userHidden)
            if item.visible ~= visible then
                if ns.IsInCombat() then
                    ns.pendingCombatRefresh = true
                else
                    item.visible = visible
                    visibilityChanged = true
                end
            end
            item.borderState = desc.borderState or "normal"
            item.barColor = desc.barColor
            item.titleFS:SetText(desc.label or desc.key)
            item.statusFS:SetText(desc.statusText or "")
            if desc.statusColor then
                item.statusFS:SetTextColor(desc.statusColor[1], desc.statusColor[2], desc.statusColor[3])
            else
                item.statusFS:SetTextColor(0.75, 0.78, 0.85)
            end

            item.button.trackCooldown = desc.trackCooldown and true or false
            if desc.actionType == "macro" and item.button.SetMacroAction then
                item.button:SetMacroAction(desc.macrotext, desc.iconTexture, desc.iconSpellID, desc.itemID)
            elseif desc.actionType == "item" and item.button.SetItemAction then
                item.button:SetItemAction(desc.itemID, desc.targetSlot, desc.iconTexture)
            else
                item.button:SetSpellAction(desc.spellID, desc.unit, desc.iconSpellID, desc.iconTexture)
            end
            if desc.keepIconColor and item.button.icon and item.button.icon.SetDesaturated then
                item.button.icon:SetDesaturated(false)
            end
            item.button:SetBorderState(item.borderState)
            if desc.badgeColor then
                item.button:SetBadge(desc.badge, desc.badgeColor[1], desc.badgeColor[2], desc.badgeColor[3])
            else
                item.button:SetBadge(desc.badge)
            end
            item.button:SetTopBadge(desc.topBadge)

            if type(desc.timer) == "table" and type(desc.timer.expirationTime) == "number" and desc.timer.expirationTime > 0 then
                item.timer = desc.timer
                item.timerBadgeColor = desc.badgeColor
                item.lastTimerBucket = GetDurationBucket(math.max(0, desc.timer.expirationTime - now))
            else
                item.timer = nil
                item.timerBadgeColor = nil
                item.lastTimerBucket = nil
            end

            UpdateItemDurationBar(item, now, durBarEnabled)
            if item.button.UpdateCooldown then
                item.button:UpdateCooldown(cdSweepEnabled)
            end
            if item.button.SetPartyDots then
                item.button:SetPartyDots(desc.partyStates, partyDotsMode)
            end
            if item.button.SetPulse then
                item.button:SetPulse(pulseEnabled, item.borderState)
            end

            local hasOptions = type(desc.options) == "table" and #desc.options > 0
            local hasSecureFlyout = false
            if hasOptions then
                if ns.FlyoutMenu and ns.FlyoutMenu.SyncButton then
                    hasSecureFlyout = ns.FlyoutMenu.SyncButton(
                        item.button,
                        mainFrame,
                        desc.key,
                        desc.menuTitle or desc.label,
                        desc.options,
                        desc.onSelectOption,
                        desc.spellID
                    )
                end
                if type(SecureHandlerWrapScript) == "function" then
                    -- SecureHandler OnClick wrapper handles right-click toggling (including in combat).
                    item.button.onRightClick = nil
                else
                    item.button.onRightClick = function(btn)
                        ns.FlyoutMenu.Toggle(btn, mainFrame, desc.key, desc.menuTitle or desc.label, desc.options, desc.onSelectOption, desc.spellID)
                    end
                end
            else
                if ns.FlyoutMenu and ns.FlyoutMenu.UnbindButton then
                    ns.FlyoutMenu.UnbindButton(item.button, desc.key)
                end
                if type(desc.onRightClick) == "function" then
                    item.button.onRightClick = function(btn)
                        desc.onRightClick(btn, mainFrame)
                    end
                else
                    item.button.onRightClick = nil
                end
            end
            item.button:SetHasMenu((hasOptions and hasSecureFlyout) or (desc.hasMenu == true))

            if type(desc.onLeftPostClick) == "function" then
                item.button.onLeftPostClick = function(btn)
                    desc.onLeftPostClick(btn, mainFrame)
                end
            else
                item.button.onLeftPostClick = nil
            end

            item.button.tooltipBuilder = desc.tooltipBuilder
        else
            item.timer = nil
            item.timerBadgeColor = nil
            item.lastTimerBucket = nil
            UpdateItemDurationBar(item, now, false)
            if item.button.SetPartyDots then
                item.button:SetPartyDots(nil, "off")
            end
            if item.button.SetPulse then
                item.button:SetPulse(false, "normal")
            end
        end
    end
    if visibilityChanged then ApplyLayoutMode() end
    UI.UpdateOpacity()

    if autoTradeCheck and ns.TradeManager and ns.TradeManager.IsAutoTradeEnabled then
        autoTradeCheck:SetChecked(ns.TradeManager.IsAutoTradeEnabled())
    end

    if announceBtn then
        local inGroup = (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())
        announceBtn:SetEnabledState(inGroup)
    end

    if footerText then
        if ns.IsInCombat() then
            footerTimer = nil
            UI.UpdateCombatIndicator(true)
        elseif type(ns.activeModule.GetSummaryStatus) == "function" then
            local summary = ns.activeModule.GetSummaryStatus(ns)
            footerText:SetText(summary and summary.text or L.LABEL_READY)
            if summary and summary.color then
                footerText:SetTextColor(summary.color[1], summary.color[2], summary.color[3])
            else
                footerText:SetTextColor(0.55, 0.85, 0.65)
            end
            if summary and type(summary.timer) == "table" and type(summary.timer.expirationTime) == "number" and summary.timer.expirationTime > 0 then
                footerTimer = {
                    expirationTime = summary.timer.expirationTime,
                    prefix = summary.timer.prefix,
                    lastBucket = GetDurationBucket(math.max(0, summary.timer.expirationTime - now)),
                }
            else
                footerTimer = nil
            end
        else
            footerTimer = nil
            footerText:SetText(L.LABEL_READY)
            footerText:SetTextColor(0.55, 0.85, 0.65)
        end
    end
end

-- Lightweight display-only countdown update using cached expirationTime timestamps.
-- Performs zero aura/bag/spellbook API calls and is safe during InCombatLockdown().
function UI.UpdateTimers()
    if not mainFrame or not (ns.db and ns.db.ui and ns.db.ui.shown) then
        return
    end
    local now = GetTime and GetTime() or 0
    local durBarEnabled = UI.IsDurationBarEnabled()
    for i = 1, #actionButtons do
        local item = actionButtons[i]
        local t = item.timer
        if t and item.visible ~= false then
            local rem = t.expirationTime - now
            if rem < 0 then
                rem = 0
            end
            UpdateItemDurationBar(item, now, durBarEnabled)
            local bucket = GetDurationBucket(rem)
            if bucket ~= item.lastTimerBucket then
                item.lastTimerBucket = bucket
                local dur = ns.FormatDuration(rem)
                if not t.keepBadge then
                    local bc = item.timerBadgeColor
                    if bc then
                        item.button:SetBadge(dur, bc[1], bc[2], bc[3])
                    else
                        item.button:SetBadge(dur)
                    end
                end
                if item.statusFS and t.statusBase then
                    item.statusFS:SetText(string.format("%s (%s)", t.statusBase, dur))
                end
            end
        end
    end
    UI.UpdateOpacity()

    if footerText and footerTimer and (not ns.IsInCombat()) then
        local rem = footerTimer.expirationTime - now
        if rem < 0 then
            rem = 0
        end
        local bucket = GetDurationBucket(rem)
        if bucket ~= footerTimer.lastBucket then
            footerTimer.lastBucket = bucket
            local dur = ns.FormatDuration(rem)
            if footerTimer.prefix then
                footerText:SetText(string.format("%s: %s", footerTimer.prefix, dur))
            else
                footerText:SetText(dur)
            end
        end
    end
end

function UI.SetShown(shown)
    if not mainFrame or not ns.db or not ns.db.ui then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    ns.db.ui.shown = shown and true or false
    ApplyLayoutMode()
    if ns.db.ui.shown then
        UI.UpdateTimers()
    end
end

function UI.ToggleShown()
    if not (ns.db and ns.db.ui) then
        return
    end
    UI.SetShown(not ns.db.ui.shown)
end

function UI.IsMinimized()
    return (ns.db and ns.db.ui and ns.db.ui.minimized) and true or false
end

function UI.SetMinimized(minimized)
    if not (ns.db and ns.db.ui) then
        return
    end
    local target = minimized and true or false
    if (ns.db.ui.minimized and true or false) == target then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.minimized = target
    ApplyLayoutMode()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.ToggleMinimized()
    if not (ns.db and ns.db.ui) then
        return
    end
    UI.SetMinimized(not ns.db.ui.minimized)
end

function UI.ApplyImportedLayout()
    if not (mainFrame and ns.db and ns.db.ui) then
        return
    end
    if ns.IsInCombat() then
        ns.pendingCombatRefresh = true
        return
    end
    RestoreFramePosition()
    ApplyLayoutMode()
    if ns.db.ui.shown then
        UI.UpdateTimers()
    end
end

function UI.SetMiniOrientation(orientation, announce)
    if orientation ~= "horizontal" and orientation ~= "vertical" then
        return
    end
    if not (ns.db and ns.db.ui) then
        return
    end
    if ns.db.ui.minimized and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    ns.db.ui.miniOrientation = orientation
    if ns.db.ui.minimized then
        ApplyLayoutMode()
    end
    if announce then
        local label = (orientation == "vertical") and L.BAR_ORIENT_VERTICAL or L.BAR_ORIENT_HORIZONTAL
        ns.Print(string.format(L.BAR_ORIENT_CHANGED, label))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetMiniMaxPerLine(maxPerLine, announce)
    if not (ns.db and ns.db.ui) then
        return
    end
    local val = tonumber(maxPerLine)
    if not val then
        return
    end
    val = math.floor(val)
    if val < 2 or val > MINI_MAX_PER_LINE_LIMIT then
        val = 0
    end
    if ns.db.ui.minimized and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.miniMaxPerLine = val
    if ns.db.ui.minimized then
        ApplyLayoutMode()
    end
    if announce then
        local label = (val >= 2) and tostring(val) or L.BAR_WRAP_AUTO
        ns.Print(string.format(L.BAR_WRAP_CHANGED, label))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetMiniButtonSize(size, announce)
    if not (ns.db and ns.db.ui) then
        return
    end
    local n = tonumber(size)
    if not n then
        return
    end
    local clamped = ClampInt(n, MINI_BUTTON_SIZE_MIN, MINI_BUTTON_SIZE_MAX, MINI_BUTTON_SIZE_DEFAULT)
    if ns.db.ui.minimized and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.miniButtonSize = clamped
    if ns.db.ui.minimized then
        ApplyLayoutMode()
    end
    if announce then
        ns.Print(string.format(L.BAR_SIZE_CHANGED, clamped))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetMiniGap(gap, announce)
    if not (ns.db and ns.db.ui) then
        return
    end
    local n = tonumber(gap)
    if not n then
        return
    end
    local clamped = ClampInt(n, MINI_GAP_MIN, MINI_GAP_MAX, MINI_GAP_DEFAULT)
    if ns.db.ui.minimized and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.miniGap = clamped
    if ns.db.ui.minimized then
        ApplyLayoutMode()
    end
    if announce then
        ns.Print(string.format(L.BAR_GAP_CHANGED, clamped))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetMiniPad(pad, announce)
    if not (ns.db and ns.db.ui) then
        return
    end
    local n = tonumber(pad)
    if not n then
        return
    end
    local clamped = ClampInt(n, MINI_PAD_MIN, MINI_PAD_MAX, MINI_PAD_DEFAULT)
    if ns.db.ui.minimized and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.miniPad = clamped
    if ns.db.ui.minimized then
        ApplyLayoutMode()
    end
    if announce then
        ns.Print(string.format(L.BAR_PAD_CHANGED, clamped))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetFullScalePercent(pct, announce)
    if not (ns.db and ns.db.ui) then
        return
    end
    local n = tonumber(pct)
    if not n then
        return
    end
    local clamped = ClampInt(n, FULL_SCALE_PCT_MIN, FULL_SCALE_PCT_MAX, 100)
    if (not ns.db.ui.minimized) and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.fullScale = clamped / 100
    if not ns.db.ui.minimized then
        ApplyLayoutMode()
    end
    if announce then
        ns.Print(string.format(L.FULL_SCALE_CHANGED, clamped))
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetMiniFrameless(enabled)
    if not (ns.db and ns.db.ui) then
        return
    end
    if ns.db.ui.minimized and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.miniFrameless = enabled and true or false
    if ns.db.ui.minimized then
        ApplyLayoutMode()
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetIdleOpacity(pct)
    if not (ns.db and ns.db.ui) then
        return
    end
    local n = tonumber(pct)
    if not n then
        return
    end
    ns.db.ui.idleOpacity = ClampInt(n, OPACITY_MIN, OPACITY_MAX, OPACITY_DEFAULT)
    UI.UpdateOpacity()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetAutoHighlight(enabled)
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.autoHighlight = enabled and true or false
    UI.UpdateOpacity()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetDurationBar(enabled)
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.showDurationBar = enabled and true or false
    UI.Refresh()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetCooldownSweep(enabled)
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.showCooldownSweep = enabled and true or false
    UI.UpdateCooldowns()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetPartyDotsMode(mode)
    if not (ns.db and ns.db.ui) or not VALID_PARTY_DOTS[mode] then
        return
    end
    ns.db.ui.partyDotsMode = mode
    UI.Refresh()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetPulseOnWarn(enabled)
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.pulseOnWarn = enabled and true or false
    UI.Refresh()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetShowSolo(enabled)
    if not (ns.db and ns.db.ui) then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.showSolo = enabled and true or false
    ApplyVisibility()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetShowGroup(enabled)
    if not (ns.db and ns.db.ui) then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.showGroup = enabled and true or false
    ApplyVisibility()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.SetHideInCombat(enabled)
    if not (ns.db and ns.db.ui) then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.hideInCombat = enabled and true or false
    ApplyVisibility()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.ResetLayout(announce)
    if not (ns.db and ns.db.ui) then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    ns.db.ui.miniOrientation = "horizontal"
    ns.db.ui.miniMaxPerLine = 0
    ns.db.ui.miniButtonSize = MINI_BUTTON_SIZE_DEFAULT
    ns.db.ui.miniGap = MINI_GAP_DEFAULT
    ns.db.ui.miniPad = MINI_PAD_DEFAULT
    ns.db.ui.fullScale = FULL_SCALE_DEFAULT
    ns.db.ui.miniFrameless = false
    ns.db.ui.idleOpacity = OPACITY_DEFAULT
    ns.db.ui.autoHighlight = true
    ns.db.ui.showDurationBar = true
    ns.db.ui.showCooldownSweep = true
    ns.db.ui.partyDotsMode = "all"
    ns.db.ui.pulseOnWarn = false
    if ns.FlyoutMenu and ns.FlyoutMenu.ResetDirections then
        ns.FlyoutMenu.ResetDirections()
    else
        ns.db.ui.menuDirFull = "left"
        ns.db.ui.menuDirMiniH = "up"
        ns.db.ui.menuDirMiniV = "left"
    end
    ApplyLayoutMode()
    if announce then
        ns.Print(L.LAYOUT_RESET)
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function UI.ToggleLocked()
    if not (ns.db and ns.db.ui) then
        return
    end
    ns.db.ui.locked = not ns.db.ui.locked
    UpdateLockVisual()
    if ns.db.ui.minimized and not ns.IsInCombat() then
        ApplyLayoutMode()
    end
    ns.Print(ns.db.ui.locked and L.WINDOW_LOCKED or L.WINDOW_UNLOCKED)
end

function UI.ResetPosition()
    if not (ns.db and ns.db.ui) then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    ns.db.ui.point = "CENTER"
    ns.db.ui.relativePoint = "CENTER"
    ns.db.ui.x = 0
    ns.db.ui.y = 0
    ns.db.ui.fullPos = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
    ns.db.ui.miniPos = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
    ns.db.ui.shown = true
    if mainFrame then
        RestoreFramePosition()
        ApplyLayoutMode()
    end
    ns.Print(L.WINDOW_RESET)
end

function UI.Init()
    if mainFrame or not ns.activeModule then
        return
    end

    local frame = CreateFrame("Frame", "MajordomoMainFrame", UIParent)
    frame:SetSize(FULL_WIDTH, 280)
    frame:SetFrameLevel(10)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if ns.db and ns.db.ui and ns.db.ui.locked then
            return
        end
        if ns.IsInCombat() then
            return
        end
        if ns.FlyoutMenu and ns.FlyoutMenu.Hide then
            ns.FlyoutMenu.Hide()
        end
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveFramePosition()
    end)
    frame:SetScript("OnEnter", function()
        hoverCount = hoverCount + 1
        UI.UpdateOpacity()
    end)
    frame:SetScript("OnLeave", function()
        hoverCount = math.max(0, hoverCount - 1)
        UI.UpdateOpacity()
    end)

    -- Content layer always sits above the dual theme backdrops.
    contentLayer = CreateFrame("Frame", nil, frame)
    contentLayer:SetAllPoints(frame)
    contentLayer:SetFrameLevel(frame:GetFrameLevel() + 5)

    -- Header bar (full mode)
    headerBar = CreateFrame("Frame", nil, contentLayer)
    headerBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    headerBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    headerBar:SetHeight(HEADER_HEIGHT)

    headerBg = headerBar:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints()

    headerSep = headerBar:CreateTexture(nil, "ARTWORK")
    headerSep:SetPoint("BOTTOMLEFT", headerBar, "BOTTOMLEFT", 0, 0)
    headerSep:SetPoint("BOTTOMRIGHT", headerBar, "BOTTOMRIGHT", 0, 0)
    headerSep:SetHeight(1)

    titleText = headerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    titleText:SetPoint("LEFT", headerBar, "LEFT", 8, 0)
    titleText:SetText(string.format("Majordomo - %s", tostring(ns.activeModule.displayName or "")))

    closeBtn = CreateTinyHeaderButton(headerBar, "X", L.TIP_CLOSE, function()
        UI.SetShown(false)
    end)
    closeBtn:SetPoint("RIGHT", headerBar, "RIGHT", -4, 0)

    lockBtn = CreateTinyHeaderButton(headerBar, "L", L.TIP_LOCK, function()
        UI.ToggleLocked()
    end)
    lockBtn:SetPoint("RIGHT", closeBtn, "LEFT", -3, 0)

    minBtn = CreateTinyHeaderButton(headerBar, "-", L.TIP_MINIMIZE, function()
        UI.ToggleMinimized()
    end)
    minBtn:SetPoint("RIGHT", lockBtn, "LEFT", -3, 0)

    settingsBtn = CreateTinyHeaderButton(headerBar, "S", L.TIP_SETTINGS, function()
        if ns.Settings and ns.Settings.Toggle then
            ns.Settings.Toggle()
        end
    end)
    settingsBtn:SetPoint("RIGHT", minBtn, "LEFT", -3, 0)

    listBtn = CreateTinyHeaderButton(headerBar, "$", L.TIP_SHOPPING_LIST, function()
        if ns.ShoppingList and ns.ShoppingList.Toggle then
            ns.ShoppingList.Toggle()
        end
    end)
    listBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -3, 0)

    -- Full mode content container
    fullContainer = CreateFrame("Frame", nil, contentLayer)
    fullContainer:SetPoint("TOPLEFT", headerBar, "BOTTOMLEFT", 0, 0)
    fullContainer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, FOOTER_HEIGHT + 1)

    -- Footer bar (full mode)
    footerBar = CreateFrame("Frame", nil, contentLayer)
    footerBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    footerBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    footerBar:SetHeight(FOOTER_HEIGHT)

    footerBg = footerBar:CreateTexture(nil, "BACKGROUND")
    footerBg:SetAllPoints()

    footerSep = footerBar:CreateTexture(nil, "ARTWORK")
    footerSep:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, 0)
    footerSep:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, 0)
    footerSep:SetHeight(1)

    footerText = footerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerText:SetPoint("LEFT", footerBar, "LEFT", 8, 0)
    footerText:SetPoint("RIGHT", footerBar, "RIGHT", -8, 0)
    footerText:SetJustifyH("LEFT")
    footerText:SetText(L.LABEL_READY)

    -- Mini mode drag handle (left grip)
    miniDragHandle = CreateFrame("Frame", nil, contentLayer)
    miniDragHandle:SetSize(14, MINI_BUTTON_SIZE_DEFAULT)
    miniDragHandle:EnableMouse(true)
    miniDragHandle:RegisterForDrag("LeftButton")

    miniGripBg = miniDragHandle:CreateTexture(nil, "BACKGROUND")
    miniGripBg:SetAllPoints()

    for dot = -1, 1 do
        local pip = miniDragHandle:CreateTexture(nil, "ARTWORK")
        pip:SetSize(3, 3)
        pip:SetPoint("CENTER", miniDragHandle, "CENTER", 0, dot * 6)
        miniGripPips[#miniGripPips + 1] = pip
    end

    miniDragHandle:SetScript("OnDragStart", function()
        if ns.db and ns.db.ui and ns.db.ui.locked then
            return
        end
        if ns.IsInCombat() then
            return
        end
        if ns.FlyoutMenu and ns.FlyoutMenu.Hide then
            ns.FlyoutMenu.Hide()
        end
        frame:StartMoving()
    end)
    miniDragHandle:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        SaveFramePosition()
    end)
    miniDragHandle:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L.TIP_DRAG_HANDLE)
            GameTooltip:Show()
        end
    end)
    miniDragHandle:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    miniDragHandle:Hide()

    -- Mini mode expand button: Left=expand, Right=lock/unlock, Shift+Right=settings
    miniExpandBtn = CreateTinyHeaderButton(contentLayer, "+", L.TIP_EXPAND, function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then
                if ns.Settings and ns.Settings.Toggle then
                    ns.Settings.Toggle()
                end
            else
                UI.ToggleLocked()
            end
        else
            UI.ToggleMinimized()
        end
    end)
    miniExpandBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    miniExpandBtn:SetSize(20, MINI_BUTTON_SIZE_DEFAULT)
    miniExpandBtn:Hide()

    mainFrame = frame
    BuildModuleWidgets()
    ApplyUITheme()
    ApplyLayoutMode()
    RestoreFramePosition()

    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyUITheme)
    end
end
