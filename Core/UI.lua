local _, ns = ...
local L = ns.L

local UI = {}
ns.UI = UI

local FULL_WIDTH = 248
local MINI_BUTTON_SIZE = 32
local FULL_BUTTON_SIZE = 34
local HEADER_HEIGHT = 24
local FOOTER_HEIGHT = 20
local ANNOUNCE_COOLDOWN = 3

local mainFrame = nil
local headerBar = nil
local titleText = nil
local minBtn = nil
local lockBtn = nil
local closeBtn = nil
local fullContainer = nil
local miniDragHandle = nil
local miniExpandBtn = nil
local footerBar = nil
local footerText = nil
local announceBtn = nil
local autoTradeCheck = nil

local actionButtons = {} -- list of { key, button, rowFrame, titleFS, statusFS, section }
local sectionHeaders = {}
local lastAnnounceTime = 0

local BACKDROP_MAIN = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function CreateTinyHeaderButton(parent, label, tooltipText, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(18, 18)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.18, 0.21, 0.27, 0.9)
    btn.bg = bg

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.16)
    hl:SetBlendMode("ADD")

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(label)
    btn.label = fs

    btn:SetScript("OnClick", onClick)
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
    if ns.db.ui.locked then
        lockBtn.bg:SetColorTexture(0.65, 0.45, 0.12, 0.95)
        lockBtn.label:SetTextColor(1.0, 0.95, 0.80)
    else
        lockBtn.bg:SetColorTexture(0.18, 0.21, 0.27, 0.9)
        lockBtn.label:SetTextColor(0.85, 0.88, 0.95)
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

local function ApplyLayoutMode()
    if not mainFrame or not ns.db or not ns.db.ui then
        return
    end
    if ns.IsInCombat() then
        ns.pendingCombatRefresh = true
        return
    end

    local minimized = ns.db.ui.minimized and true or false

    if minimized then
        headerBar:Hide()
        fullContainer:Hide()
        footerBar:Hide()
        miniExpandBtn:Show()

        local padX = 5
        local gap = 5
        local x = padX

        if miniDragHandle then
            if ns.db.ui.locked then
                miniDragHandle:Hide()
            else
                miniDragHandle:ClearAllPoints()
                miniDragHandle:SetPoint("LEFT", mainFrame, "LEFT", x, 0)
                miniDragHandle:Show()
                x = x + miniDragHandle:GetWidth() + gap
            end
        end

        for i = 1, #actionButtons do
            local item = actionButtons[i]
            item.button:SetParent(mainFrame)
            item.button:SetSize(MINI_BUTTON_SIZE, MINI_BUTTON_SIZE)
            item.button:ClearAllPoints()
            item.button:SetPoint("LEFT", mainFrame, "LEFT", x, 0)
            item.button:Show()
            x = x + MINI_BUTTON_SIZE + gap
        end

        miniExpandBtn:ClearAllPoints()
        miniExpandBtn:SetPoint("LEFT", mainFrame, "LEFT", x, 0)
        local totalWidth = x + miniExpandBtn:GetWidth() + padX
        mainFrame:SetSize(totalWidth, MINI_BUTTON_SIZE + 10)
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
            item.button:SetParent(item.rowFrame)
            item.button:SetSize(FULL_BUTTON_SIZE, FULL_BUTTON_SIZE)
            item.button:ClearAllPoints()
            item.button:SetPoint("LEFT", item.rowFrame, "LEFT", 0, 0)
            item.button:Show()
        end

        mainFrame:SetSize(FULL_WIDTH, mainFrame.fullHeight or 260)
    end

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
    }

    local yOffset = -8
    local lastSection = nil

    for i = 1, #descriptors do
        local desc = descriptors[i]
        if desc.section and desc.section ~= lastSection then
            if lastSection ~= nil then
                yOffset = yOffset - 6
            end
            lastSection = desc.section

            local secHeader = fullContainer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            secHeader:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 10, yOffset)
            secHeader:SetTextColor(0.55, 0.78, 1.0)
            secHeader:SetText(sectionTitles[desc.section] or desc.section)
            sectionHeaders[#sectionHeaders + 1] = secHeader
            yOffset = yOffset - 16
        end

        local row = CreateFrame("Frame", nil, fullContainer)
        row:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 10, yOffset)
        row:SetPoint("TOPRIGHT", fullContainer, "TOPRIGHT", -10, yOffset)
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
        }

        yOffset = yOffset - (FULL_BUTTON_SIZE + 8)
    end

    -- Group & Trade section
    yOffset = yOffset - 6
    local groupHeader = fullContainer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    groupHeader:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 10, yOffset)
    groupHeader:SetTextColor(0.55, 0.78, 1.0)
    groupHeader:SetText(L.SECTION_GROUP)
    yOffset = yOffset - 18

    if ns.activeModule.GetTradeConfig then
        local chk = CreateFrame("CheckButton", "MajordomoAutoTradeCheck", fullContainer, "UICheckButtonTemplate")
        chk:SetSize(22, 22)
        chk:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 8, yOffset + 2)
        local chkLabel = fullContainer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        chkLabel:SetPoint("LEFT", chk, "RIGHT", 2, 0)
        chkLabel:SetText(L.CHK_AUTOTRADE)
        chk:SetScript("OnClick", function(self)
            if ns.TradeManager and ns.TradeManager.SetAutoTradeEnabled then
                ns.TradeManager.SetAutoTradeEnabled(self:GetChecked())
            end
        end)
        autoTradeCheck = chk
        yOffset = yOffset - 26
    end

    if ns.activeModule.GetAnnounceMessage then
        local btn = CreateFrame("Button", "MajordomoAnnounceButton", fullContainer, "UIPanelButtonTemplate")
        btn:SetHeight(22)
        btn:SetPoint("TOPLEFT", fullContainer, "TOPLEFT", 10, yOffset)
        btn:SetPoint("TOPRIGHT", fullContainer, "TOPRIGHT", -10, yOffset)
        btn:SetText(L.BTN_ANNOUNCE)
        btn:SetScript("OnClick", DoAnnounce)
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

    mainFrame.fullHeight = HEADER_HEIGHT + math.abs(yOffset) + FOOTER_HEIGHT + 6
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

    for i = 1, #actionButtons do
        local item = actionButtons[i]
        local desc = byKey[item.key]
        if desc then
            item.titleFS:SetText(desc.label or desc.key)
            item.statusFS:SetText(desc.statusText or "")
            if desc.statusColor then
                item.statusFS:SetTextColor(desc.statusColor[1], desc.statusColor[2], desc.statusColor[3])
            else
                item.statusFS:SetTextColor(0.75, 0.78, 0.85)
            end

            item.button:SetSpellAction(desc.spellID, desc.unit)
            item.button:SetBorderState(desc.borderState or "normal")
            if desc.badgeColor then
                item.button:SetBadge(desc.badge, desc.badgeColor[1], desc.badgeColor[2], desc.badgeColor[3])
            else
                item.button:SetBadge(desc.badge)
            end
            item.button:SetTopBadge(desc.topBadge)
            item.button.onRightClick = desc.onRightClick
            item.button.tooltipBuilder = desc.tooltipBuilder
        end
    end

    if autoTradeCheck and ns.TradeManager and ns.TradeManager.IsAutoTradeEnabled then
        autoTradeCheck:SetChecked(ns.TradeManager.IsAutoTradeEnabled())
    end

    if announceBtn then
        local inGroup = (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())
        if inGroup then
            announceBtn:Enable()
        else
            announceBtn:Disable()
        end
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

    local frame = CreateFrame("Frame", "MajordomoMainFrame", UIParent, "BackdropTemplate")
    frame:SetBackdrop(BACKDROP_MAIN)
    frame:SetBackdropColor(0.07, 0.08, 0.11, 0.92)
    frame:SetBackdropBorderColor(0.24, 0.28, 0.36, 0.95)
    frame:SetSize(FULL_WIDTH, 260)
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
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveFramePosition()
    end)

    -- Header bar (full mode)
    headerBar = CreateFrame("Frame", nil, frame)
    headerBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    headerBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    headerBar:SetHeight(HEADER_HEIGHT)

    local headerBg = headerBar:CreateTexture(nil, "BACKGROUND")
    headerBg:SetAllPoints()
    headerBg:SetColorTexture(0.11, 0.13, 0.18, 0.98)

    local headerSep = headerBar:CreateTexture(nil, "ARTWORK")
    headerSep:SetPoint("BOTTOMLEFT", headerBar, "BOTTOMLEFT", 0, 0)
    headerSep:SetPoint("BOTTOMRIGHT", headerBar, "BOTTOMRIGHT", 0, 0)
    headerSep:SetHeight(1)
    headerSep:SetColorTexture(0.24, 0.28, 0.36, 0.9)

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

    -- Full mode content container
    fullContainer = CreateFrame("Frame", nil, frame)
    fullContainer:SetPoint("TOPLEFT", headerBar, "BOTTOMLEFT", 0, 0)
    fullContainer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, FOOTER_HEIGHT + 1)

    -- Footer bar (full mode)
    footerBar = CreateFrame("Frame", nil, frame)
    footerBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    footerBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    footerBar:SetHeight(FOOTER_HEIGHT)

    local footerBg = footerBar:CreateTexture(nil, "BACKGROUND")
    footerBg:SetAllPoints()
    footerBg:SetColorTexture(0.09, 0.10, 0.14, 0.98)

    local footerSep = footerBar:CreateTexture(nil, "ARTWORK")
    footerSep:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, 0)
    footerSep:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, 0)
    footerSep:SetHeight(1)
    footerSep:SetColorTexture(0.20, 0.24, 0.30, 0.85)

    footerText = footerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerText:SetPoint("LEFT", footerBar, "LEFT", 8, 0)
    footerText:SetPoint("RIGHT", footerBar, "RIGHT", -8, 0)
    footerText:SetJustifyH("LEFT")
    footerText:SetText(L.LABEL_READY)

    -- Mini mode drag handle (left grip)
    miniDragHandle = CreateFrame("Frame", nil, frame)
    miniDragHandle:SetSize(14, MINI_BUTTON_SIZE)
    miniDragHandle:EnableMouse(true)
    miniDragHandle:RegisterForDrag("LeftButton")

    local gripBg = miniDragHandle:CreateTexture(nil, "BACKGROUND")
    gripBg:SetAllPoints()
    gripBg:SetColorTexture(0.14, 0.17, 0.22, 0.9)

    for dot = -1, 1 do
        local pip = miniDragHandle:CreateTexture(nil, "ARTWORK")
        pip:SetSize(3, 3)
        pip:SetPoint("CENTER", miniDragHandle, "CENTER", 0, dot * 6)
        pip:SetColorTexture(0.65, 0.72, 0.84, 0.9)
    end

    miniDragHandle:SetScript("OnDragStart", function()
        if ns.db and ns.db.ui and ns.db.ui.locked then
            return
        end
        if ns.IsInCombat() then
            return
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

    -- Mini mode expand button
    miniExpandBtn = CreateTinyHeaderButton(frame, "+", L.TIP_EXPAND, function()
        UI.ToggleMinimized()
    end)
    miniExpandBtn:SetSize(20, MINI_BUTTON_SIZE)
    miniExpandBtn:Hide()

    mainFrame = frame
    BuildModuleWidgets()
    UpdateLockVisual()
    RestoreFramePosition()
    ApplyLayoutMode()
end
