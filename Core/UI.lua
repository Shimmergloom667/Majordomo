local _, ns = ...
local L = ns.L

local UI = {}
ns.UI = UI

local FULL_WIDTH = 256
local MINI_BUTTON_SIZE = 32
local MINI_PAD = 7
local MINI_GAP = 5
local MINI_GRIP_THICKNESS = 14
local MINI_EXPAND_THICKNESS = 20
local MINI_MAX_PER_LINE_LIMIT = 12
local FULL_BUTTON_SIZE = 34
local HEADER_HEIGHT = 24
local FOOTER_HEIGHT = 20
local ANNOUNCE_COOLDOWN = 3

local mainFrame = nil
local contentLayer = nil
local headerBar = nil
local headerBg = nil
local headerSep = nil
local titleText = nil
local settingsBtn = nil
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
local announceBtn = nil
local autoTradeCheck = nil

local actionButtons = {} -- list of { key, button, rowFrame, titleFS, statusFS, section }
local sectionHeaders = {}
local lastAnnounceTime = 0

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

local function SaveFramePosition()
    if not (mainFrame and ns.db and ns.db.ui) then
        return
    end
    local point, _, relativePoint, x, y = mainFrame:GetPoint(1)
    if point then
        ns.db.ui.point = point
        ns.db.ui.relativePoint = relativePoint or point
        ns.db.ui.x = math.floor((x or 0) + 0.5)
        ns.db.ui.y = math.floor((y or 0) + 0.5)
    end
end

local function RestoreFramePosition()
    if not (mainFrame and ns.db and ns.db.ui) then
        return
    end
    mainFrame:ClearAllPoints()
    mainFrame:SetPoint(
        ns.db.ui.point or "CENTER",
        UIParent,
        ns.db.ui.relativePoint or "CENTER",
        ns.db.ui.x or 0,
        ns.db.ui.y or 0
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

    local headerButtons = { settingsBtn, minBtn, closeBtn, miniExpandBtn }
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
        headerBar:Hide()
        fullContainer:Hide()
        footerBar:Hide()
        miniExpandBtn:Show()

        local orient, cols, rows = UI.GetMiniGridInfo()
        local count = #visibleButtons

        if orient == "vertical" then
            local gridW = (cols > 0) and (cols * MINI_BUTTON_SIZE + (cols - 1) * MINI_GAP) or MINI_BUTTON_SIZE
            local gridH = (rows > 0) and (rows * MINI_BUTTON_SIZE + (rows - 1) * MINI_GAP) or 0
            local y = MINI_PAD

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
                    miniDragHandle:SetPoint("TOPLEFT", contentLayer, "TOPLEFT", MINI_PAD, -y)
                    miniDragHandle:Show()
                    y = y + MINI_GRIP_THICKNESS + MINI_GAP
                end
            end

            local gridStartY = y
            for i = 1, count do
                local item = visibleButtons[i]
                local row = (i - 1) % rows
                local col = math.floor((i - 1) / rows)
                local bx = MINI_PAD + col * (MINI_BUTTON_SIZE + MINI_GAP)
                local by = -(gridStartY + row * (MINI_BUTTON_SIZE + MINI_GAP))
                item.button:SetParent(contentLayer)
                item.button:SetSize(MINI_BUTTON_SIZE, MINI_BUTTON_SIZE)
                item.button:ClearAllPoints()
                item.button:SetPoint("TOPLEFT", contentLayer, "TOPLEFT", bx, by)
                item.button:Show()
            end

            local expandY = gridStartY + ((rows > 0) and (gridH + MINI_GAP) or 0)
            miniExpandBtn:SetSize(MINI_BUTTON_SIZE, MINI_EXPAND_THICKNESS)
            miniExpandBtn:ClearAllPoints()
            miniExpandBtn:SetPoint("TOP", contentLayer, "TOP", 0, -expandY)

            local totalWidth = gridW + (MINI_PAD * 2)
            local totalHeight = expandY + MINI_EXPAND_THICKNESS + MINI_PAD
            mainFrame:SetSize(totalWidth, totalHeight)
        else
            local gridW = (cols > 0) and (cols * MINI_BUTTON_SIZE + (cols - 1) * MINI_GAP) or 0
            local gridH = (rows > 0) and (rows * MINI_BUTTON_SIZE + (rows - 1) * MINI_GAP) or MINI_BUTTON_SIZE
            local x = MINI_PAD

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
                    miniDragHandle:SetPoint("TOPLEFT", contentLayer, "TOPLEFT", x, -MINI_PAD)
                    miniDragHandle:Show()
                    x = x + MINI_GRIP_THICKNESS + MINI_GAP
                end
            end

            local gridStartX = x
            for i = 1, count do
                local item = visibleButtons[i]
                local col = (i - 1) % cols
                local row = math.floor((i - 1) / cols)
                local bx = gridStartX + col * (MINI_BUTTON_SIZE + MINI_GAP)
                local by = -(MINI_PAD + row * (MINI_BUTTON_SIZE + MINI_GAP))
                item.button:SetParent(contentLayer)
                item.button:SetSize(MINI_BUTTON_SIZE, MINI_BUTTON_SIZE)
                item.button:ClearAllPoints()
                item.button:SetPoint("TOPLEFT", contentLayer, "TOPLEFT", bx, by)
                item.button:Show()
            end

            local expandX = gridStartX + ((cols > 0) and (gridW + MINI_GAP) or 0)
            miniExpandBtn:SetSize(MINI_EXPAND_THICKNESS, MINI_BUTTON_SIZE)
            miniExpandBtn:ClearAllPoints()
            miniExpandBtn:SetPoint("LEFT", contentLayer, "LEFT", expandX, 0)

            local totalWidth = expandX + MINI_EXPAND_THICKNESS + MINI_PAD
            local totalHeight = gridH + (MINI_PAD * 2)
            mainFrame:SetSize(totalWidth, totalHeight)
        end
    else
        if miniDragHandle then
            miniDragHandle:Hide()
        end
        miniExpandBtn:Hide()
        headerBar:Show()
        fullContainer:Show()
        footerBar:Show()

        for i = 1, #actionButtons do
            local item = actionButtons[i]
            if item.visible ~= false then
                item.rowFrame:Show()
                item.button:SetParent(item.rowFrame)
                item.button:SetSize(FULL_BUTTON_SIZE, FULL_BUTTON_SIZE)
                item.button:ClearAllPoints()
                item.button:SetPoint("LEFT", item.rowFrame, "LEFT", 0, 0)
                item.button:Show()
            end
        end

        local fullHeight = mainFrame.fullHeight or 280
        if not autoTradeCheck and not announceBtn then
            for i = #actionButtons, 1, -1 do
                local item = actionButtons[i]
                if item.visible ~= false then break end
                fullHeight = fullHeight - (FULL_BUTTON_SIZE + 8)
                if item.sectionHeader and (i == 1 or actionButtons[i - 1].sectionHeader ~= item.sectionHeader) then
                    fullHeight = fullHeight - 16
                    if i > 1 then fullHeight = fullHeight - 6 end
                end
            end
        end
        mainFrame:SetSize(FULL_WIDTH, fullHeight)
    end

    ApplyUITheme()

    if ns.db.ui.shown then
        mainFrame:Show()
    else
        mainFrame:Hide()
    end
end

local function BuildModuleWidgets()
    if not (ns.activeModule and type(ns.activeModule.GetActionDescriptors) == "function") then
        return
    end

    local descriptors = ns.activeModule.GetActionDescriptors(ns) or {}
    local sectionTitles = {
        conjure = L.SECTION_CONJURE,
        buffs = L.SECTION_BUFFS,
        utility = L.SECTION_UTILITY,
        auras = L.SECTION_AURAS,
        blessings = L.SECTION_BLESSINGS,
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

    local descriptors = ns.activeModule.GetActionDescriptors and ns.activeModule.GetActionDescriptors(ns) or {}
    local byKey = {}
    for i = 1, #descriptors do
        byKey[descriptors[i].key] = descriptors[i]
    end

    local visibilityChanged = false
    for i = 1, #actionButtons do
        local item = actionButtons[i]
        local desc = byKey[item.key]
        if desc then
            local visible = desc.visible ~= false
            if item.visible ~= visible then
                if ns.IsInCombat() then
                    ns.pendingCombatRefresh = true
                else
                    item.visible = visible
                    visibilityChanged = true
                end
            end
            item.titleFS:SetText(desc.label or desc.key)
            item.statusFS:SetText(desc.statusText or "")
            if desc.statusColor then
                item.statusFS:SetTextColor(desc.statusColor[1], desc.statusColor[2], desc.statusColor[3])
            else
                item.statusFS:SetTextColor(0.75, 0.78, 0.85)
            end

            item.button:SetSpellAction(desc.spellID, desc.unit, desc.iconSpellID)
            item.button:SetBorderState(desc.borderState or "normal")
            if desc.badgeColor then
                item.button:SetBadge(desc.badge, desc.badgeColor[1], desc.badgeColor[2], desc.badgeColor[3])
            else
                item.button:SetBadge(desc.badge)
            end
            item.button:SetTopBadge(desc.topBadge)

            local hasOptions = type(desc.options) == "table" and #desc.options > 0
            item.button:SetHasMenu(hasOptions)
            if hasOptions then
                item.button.onRightClick = function(btn)
                    ns.FlyoutMenu.Toggle(btn, mainFrame, desc.key, desc.menuTitle or desc.label, desc.options, desc.onSelectOption)
                end
            else
                item.button.onRightClick = desc.onRightClick
            end

            item.button.tooltipBuilder = desc.tooltipBuilder
        end
    end
    if visibilityChanged then ApplyLayoutMode() end

    if autoTradeCheck and ns.TradeManager and ns.TradeManager.IsAutoTradeEnabled then
        autoTradeCheck:SetChecked(ns.TradeManager.IsAutoTradeEnabled())
    end

    if announceBtn then
        local inGroup = (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())
        announceBtn:SetEnabledState(inGroup)
    end

    if footerText then
        if ns.IsInCombat() then
            UI.UpdateCombatIndicator(true)
        elseif type(ns.activeModule.GetSummaryStatus) == "function" then
            local summary = ns.activeModule.GetSummaryStatus(ns)
            footerText:SetText(summary and summary.text or L.LABEL_READY)
            if summary and summary.color then
                footerText:SetTextColor(summary.color[1], summary.color[2], summary.color[3])
            else
                footerText:SetTextColor(0.55, 0.85, 0.65)
            end
        else
            footerText:SetText(L.LABEL_READY)
            footerText:SetTextColor(0.55, 0.85, 0.65)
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
end

function UI.ToggleShown()
    if not (ns.db and ns.db.ui) then
        return
    end
    UI.SetShown(not ns.db.ui.shown)
end

function UI.ToggleMinimized()
    if not (ns.db and ns.db.ui) then
        return
    end
    if ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    ns.db.ui.minimized = not ns.db.ui.minimized
    ApplyLayoutMode()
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
    if not (mainFrame and ns.db and ns.db.ui) then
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
    ns.db.ui.shown = true
    RestoreFramePosition()
    ApplyLayoutMode()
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
    miniDragHandle:SetSize(14, MINI_BUTTON_SIZE)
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
    miniExpandBtn:SetSize(20, MINI_BUTTON_SIZE)
    miniExpandBtn:Hide()

    mainFrame = frame
    BuildModuleWidgets()
    ApplyUITheme()
    RestoreFramePosition()
    ApplyLayoutMode()

    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyUITheme)
    end
end
