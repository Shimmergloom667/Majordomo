local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Wardrobe UI: Bar Button, CharacterFrame Side-Drawer,
-- Visual Character Slot Overlays, Smart Generator UI & Bank Butler Button
-- =============================================================================

local WardrobeUI = {}
ns.WardrobeUI = WardrobeUI

local DRAWER_WIDTH = 312
local DRAWER_HEIGHT = 446
local DRAWER_MIN_W = 290
local DRAWER_MIN_H = 360
local DRAWER_MAX_W = 580
local DRAWER_MAX_H = 760
local DEFAULT_WARDROBE_ICON = 132738

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local SLOT_FRAME_MAP = {
    [1]  = "CharacterHeadSlot",
    [2]  = "CharacterNeckSlot",
    [3]  = "CharacterShoulderSlot",
    [4]  = "CharacterShirtSlot",
    [5]  = "CharacterChestSlot",
    [6]  = "CharacterWaistSlot",
    [7]  = "CharacterLegsSlot",
    [8]  = "CharacterFeetSlot",
    [9]  = "CharacterWristSlot",
    [10] = "CharacterHandsSlot",
    [11] = "CharacterFinger0Slot",
    [12] = "CharacterFinger1Slot",
    [13] = "CharacterTrinket0Slot",
    [14] = "CharacterTrinket1Slot",
    [15] = "CharacterBackSlot",
    [16] = "CharacterMainHandSlot",
    [17] = "CharacterSecondaryHandSlot",
    [18] = "CharacterRangedSlot",
    [19] = "CharacterTabardSlot",
}

local SPEC_CYCLE_BY_CLASS = {
    WARRIOR = { nil, "spec1", "spec2", "protection", "fury", "arms" },
    PALADIN = { nil, "spec1", "spec2", "holy", "protection", "retribution" },
    DRUID   = { nil, "spec1", "spec2", "restoration", "feral", "balance" },
    SHAMAN  = { nil, "spec1", "spec2", "restoration", "enhancement", "elemental" },
    PRIEST  = { nil, "spec1", "spec2", "holy", "discipline", "shadow" },
    MAGE    = { nil, "spec1", "spec2", "frost", "fire", "arcane" },
    WARLOCK = { nil, "spec1", "spec2", "affliction", "demonology", "destruction" },
    HUNTER  = { nil, "spec1", "spec2", "marksmanship", "beastmastery", "survival" },
    ROGUE   = { nil, "spec1", "spec2", "combat", "assassination", "subtlety" },
}

local function FormatSpecLinkLabel(specKey)
    if specKey == "spec1" then return L.WARDROBE_SPEC_PRI end
    if specKey == "spec2" then return L.WARDROBE_SPEC_SEC end
    if type(specKey) == "string" and specKey ~= "" then
        return string.upper(string.sub(specKey, 1, 4))
    end
    return L.WARDROBE_SPEC_NONE
end

local initialized = false
local charToggleBtn = nil
local drawerFrame = nil
local drawerResizeGrip = nil
local activeTab = "sets" -- "sets" | "assistant" | "slots"
local tabButtons = {}
local tabOrder = { "sets", "assistant", "slots" }
local tabPages = {}

-- Sets tab widgets
local newSetBtn = nil
local freezeBtn = nil
local bankDepositBtn = nil
local upgradeBanner = nil
local upgradeBannerFS = nil
local upgradeApplyBtn = nil
local setsScrollChild = nil
local setRowPool = {}

-- Assistant tab widgets
local selectedCriterion = nil
local currentProposal = nil
local lockedAssistName = nil
local lockedAssistIcon = nil
local chosenAssistIcon = nil
local chosenSlotIcon = DEFAULT_WARDROBE_ICON
local availableCriteria = {}
local critButtons = {}
local assistSummaryFS = nil
local assistWeightsBtn = nil
local assistTrinketBtn = nil
local argentTrinketSlot = 14 -- Default Trinket 2 (slot 14); user can toggle 13 <-> 14
local assistScrollChild = nil

-- Zone / Instance Picker Popup state (grouped in one table to stay lean on Lua 5.1 upvalues)
local ZP = {
    frame = nil,
    layerId = nil,
    rows = {},
    addCurBtn = nil,
    clearTrigBtn = nil,
}
local assistRowPool = {}
local assistIconBtn = nil
local assistNameEB = nil
local assistRestoreCheck = nil
local assistSaveBlizzBtn = nil
local assistSaveLayerBtn = nil

-- Icon Picker Popup
local iconPickerFrame = nil
local iconPickerButtons = {}
local iconPickerOnPick = nil

-- Standalone Weights Manager Window (3 columns, all 23 stats visible without scrolling)
local weightsWindow = nil
local weightsSpecId = nil
local weightsSpecBtns = {}
local weightsSourceFS = nil
local weightFieldRows = {}
local pawnImportEB = nil
local pawnImportBtn = nil
local weightsResetBtn = nil
local weightsPawnLbl = nil

-- Slot editor tab widgets
local editorSlots = {} -- [slot] = true (included) | false (ignored)
local slotOverlays = {} -- [slot] = Frame attached to Character*Slot
local slotIconBtn = nil
local slotNameEB = nil
local slotStatusFS = nil
local slotPresetBtns = {}
local slotSaveBlizzBtn = nil
local slotSaveLayerBtn = nil

-- BankFrame Butler button
local bankWardrobeBtn = nil

local function ResetEditorSlots(mode)
    for i = 1, #ns.Wardrobe.ALL_SLOTS do
        local s = ns.Wardrobe.ALL_SLOTS[i]
        if mode == "none" then
            editorSlots[s] = false
        elseif mode == "weapons" then
            editorSlots[s] = (s == 16 or s == 17 or s == 18)
        elseif mode == "armor" then
            editorSlots[s] = (s ~= 4 and s ~= 16 and s ~= 17 and s ~= 18 and s ~= 19)
        else
            editorSlots[s] = (s ~= 4 and s ~= 19)
        end
    end
end
ResetEditorSlots("all")

local function TriggerLabel(trigger, zones)
    if trigger == "mount" then return L.WARDROBE_TRIG_MOUNT end
    if trigger == "swim" then return L.WARDROBE_TRIG_SWIM end
    if trigger == "city" then return L.WARDROBE_TRIG_CITY end
    if trigger == "zone" then
        local cnt = (type(zones) == "table") and #zones or 0
        return string.format(L.WARDROBE_TRIG_ZONE_FMT, cnt)
    end
    return L.WARDROBE_TRIG_NONE
end

local function NextTrigger(cur)
    local list = ns.Wardrobe.TRIGGERS
    for i = 1, #list do
        if list[i] == cur then
            return list[(i % #list) + 1]
        end
    end
    return list[1]
end

local function NextSpecForPlayer(curSpec)
    local classFile = nil
    if type(UnitClass) == "function" then
        local _, cf = UnitClass("player")
        classFile = cf
    end
    local cycle = (classFile and SPEC_CYCLE_BY_CLASS[classFile]) or { nil, "tank", "dps", "heal" }
    for i = 1, #cycle do
        if cycle[i] == curSpec then
            return cycle[(i % #cycle) + 1]
        end
    end
    return cycle[2]
end

-- =============================================================================
-- Visual Slot Overlays Directly on CharacterFrame PaperDoll Slots
-- =============================================================================

local function UpdateSlotOverlays()
    local show = drawerFrame and drawerFrame:IsShown() and (activeTab == "slots")
        and CharacterFrame and CharacterFrame.IsShown and CharacterFrame:IsShown()

    local includedCount = 0
    for slot, frameName in pairs(SLOT_FRAME_MAP) do
        local isInc = editorSlots[slot] and true or false
        if isInc then
            includedCount = includedCount + 1
        end
        local slotFrame = _G[frameName]
        if slotFrame then
            local ov = slotOverlays[slot]
            if (not ov) and show and type(CreateFrame) == "function" then
                ov = CreateFrame("Button", nil, slotFrame, "BackdropTemplate")
                ov:SetAllPoints(slotFrame)
                ov:SetFrameLevel((slotFrame:GetFrameLevel() or 1) + 8)
                ov:SetBackdrop({
                    edgeFile = "Interface\\Buttons\\WHITE8X8",
                    edgeSize = 2,
                })
                local badge = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                badge:SetPoint("TOPRIGHT", ov, "TOPRIGHT", -2, -2)
                ov.badge = badge

                local capturedSlot = slot
                ov:SetScript("OnClick", function()
                    editorSlots[capturedSlot] = not (editorSlots[capturedSlot] and true or false)
                    UpdateSlotOverlays()
                end)
                ov:SetScript("OnEnter", function(self)
                    if GameTooltip then
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetText(editorSlots[capturedSlot] and L.WARDROBE_SLOT_INCLUDED or L.WARDROBE_SLOT_IGNORED)
                        GameTooltip:AddLine(L.WARDROBE_SLOT_CLICK_TOGGLE, 0.65, 0.85, 1.0)
                        GameTooltip:Show()
                    end
                end)
                ov:SetScript("OnLeave", function()
                    if GameTooltip then GameTooltip:Hide() end
                end)
                slotOverlays[slot] = ov
            end
            if ov then
                if show then
                    ApplyFontSafe(ov.badge, 11)
                    if isInc then
                        ov:SetBackdropBorderColor(0.24, 0.84, 0.44, 0.95)
                        ov.badge:SetText("+")
                        ov.badge:SetTextColor(0.35, 0.95, 0.55)
                    else
                        ov:SetBackdropBorderColor(0.45, 0.48, 0.54, 0.65)
                        ov.badge:SetText("-")
                        ov.badge:SetTextColor(0.65, 0.68, 0.74)
                    end
                    ov:Show()
                else
                    ov:Hide()
                end
            end
        end
    end

    if slotStatusFS then
        slotStatusFS:SetText(string.format(L.WARDROBE_SLOT_COUNT, includedCount))
    end
end

-- =============================================================================
-- Majordomo Bar Action Descriptor (Left & Right Click open FlyoutMenu)
-- =============================================================================

local function OpenWardrobeFlyout(anchorBtn, hostFrame)
    if not (ns.FlyoutMenu and ns.FlyoutMenu.Toggle and ns.Wardrobe) then
        return
    end
    local opts = {}
    local sets = ns.Wardrobe.GetBaseSets()
    for i = 1, #sets do
        local s = sets[i]
        local extra = s.isEquipped and L.WARDROBE_EQUIPPED
            or ((s.numInBank > 0) and string.format(L.WARDROBE_IN_BANK_SHORT, s.numInBank) or nil)
        opts[#opts + 1] = {
            key = "wbase_" .. tostring(s.setID),
            iconTexture = s.icon,
            label = s.name,
            shortLabel = string.upper(string.sub(s.name, 1, 3)),
            extraLine = extra,
            selected = s.isEquipped,
            selectOnly = true,
            kind = "base",
            setID = s.setID,
        }
    end

    local layers = ns.Wardrobe.GetLayers()
    for i = 1, #layers do
        local l = layers[i]
        opts[#opts + 1] = {
            key = "wlayer_" .. l.id,
            iconTexture = l.icon,
            label = string.format("%s (%s)", l.name, TriggerLabel(l.trigger)),
            shortLabel = "L",
            badge = l.active and "ON" or "",
            selected = l.active,
            selectOnly = true,
            kind = "layer",
            layerId = l.id,
        }
    end

    opts[#opts + 1] = {
        key = "wopen_drawer",
        iconTexture = DEFAULT_WARDROBE_ICON,
        label = L.WARDROBE_OPEN_DRAWER,
        shortLabel = "UI",
        selectOnly = true,
        kind = "open",
    }

    ns.FlyoutMenu.Toggle(anchorBtn, hostFrame, "wardrobe", L.MENU_WARDROBE_TITLE, opts, function(opt)
        if opt.kind == "base" and type(opt.setID) == "number" then
            ns.Wardrobe.EquipBaseSet(opt.setID)
        elseif opt.kind == "layer" and opt.layerId then
            ns.Wardrobe.ToggleLayer(opt.layerId)
        elseif opt.kind == "open" then
            WardrobeUI.OpenDrawer()
        end
    end)
end

function WardrobeUI.GetActionDescriptor(core)
    core = core or ns
    if not (core.Wardrobe and core.Wardrobe.IsEnabled) then
        return nil
    end

    local enabled = core.Wardrobe.IsEnabled()
    local sets = core.Wardrobe.GetBaseSets()
    local layers = core.Wardrobe.GetLayers()
    local activeBase = core.Wardrobe.GetActiveBaseSet()
    local pendingID = core.Wardrobe.GetPendingBaseSetID()

    local activeLayer = nil
    for i = 1, #layers do
        if layers[i].active then
            activeLayer = layers[i]
        end
    end

    local C = (core.ActionUtil and core.ActionUtil.COLORS) or {
        ok = { 0.45, 0.90, 0.55 },
        warn = { 0.95, 0.78, 0.30 },
        normal = { 0.78, 0.86, 0.96 },
        muted = { 0.72, 0.76, 0.84 },
    }

    local icon = (activeLayer and activeLayer.icon) or (activeBase and activeBase.icon) or DEFAULT_WARDROBE_ICON
    local borderState = "normal"
    local statusText = L.WARDROBE_NO_SETS
    local statusColor = C.muted
    local topBadge = ""
    local badge = ""

    if pendingID ~= nil then
        local pName = tostring(pendingID)
        for i = 1, #sets do
            if sets[i].setID == pendingID then pName = sets[i].name; break end
        end
        borderState = "warn"
        statusColor = C.warn
        statusText = string.format(L.WARDROBE_QUEUED_SHORT, pName)
        badge = "Q"
    elseif activeLayer then
        borderState = "selected"
        statusColor = C.normal
        statusText = activeBase and (activeBase.name .. " + " .. activeLayer.name) or activeLayer.name
        topBadge = string.upper(string.sub(activeLayer.name, 1, 3))
        badge = "L"
    elseif activeBase then
        borderState = activeBase.isEquipped and "ok" or "normal"
        statusColor = activeBase.isEquipped and C.ok or C.normal
        statusText = activeBase.name
        topBadge = string.upper(string.sub(activeBase.name, 1, 3))
    end

    return {
        key = "wardrobe",
        globalName = "MajordomoBtnCoreWardrobe",
        section = "supplies",
        sectionTitle = L.SECTION_SUPPLIES,
        label = L.LABEL_WARDROBE,
        iconTexture = icon,
        keepIconColor = true,
        visible = enabled,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        topBadge = topBadge,
        badge = badge,
        hasMenu = true,
        onLeftPostClick = function(anchorBtn, hostFrame)
            OpenWardrobeFlyout(anchorBtn, hostFrame)
        end,
        onRightClick = function(anchorBtn, hostFrame)
            OpenWardrobeFlyout(anchorBtn, hostFrame)
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_WARDROBE, statusText), statusColor[1], statusColor[2], statusColor[3])
            if core.Wardrobe.IsFrozen() then
                tooltip:AddLine(L.WARDROBE_AUTO_PAUSED, 0.95, 0.78, 0.30)
            end
            tooltip:AddLine(L.TIP_WARDROBE_CLICK, 0.65, 0.78, 0.95)
        end,
    }
end

-- =============================================================================
-- CharacterFrame Side-Drawer (3 Tabs: Sets & Layers | Assistant | Slot Editor)
-- =============================================================================

local function StyleEditBox(eb, p)
    eb:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
    eb:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.90)
    eb:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
    if ns.Theme and ns.Theme.ApplyFont then
        ns.Theme.ApplyFont(eb, 11)
    end
end

local function ApplyFontSafe(fs, size)
    if fs and ns.Theme and ns.Theme.ApplyFont then
        ns.Theme.ApplyFont(fs, size or 11)
    end
end

local function GetDrawerWidth()
    if drawerFrame and drawerFrame.GetWidth then
        local w = drawerFrame:GetWidth()
        if type(w) == "number" and w >= DRAWER_MIN_W then
            return math.floor(w + 0.5)
        end
    end
    local wdb = ns.Wardrobe and ns.Wardrobe.GetDB and ns.Wardrobe.GetDB()
    if wdb and type(wdb.drawerW) == "number" then
        return math.max(DRAWER_MIN_W, math.min(DRAWER_MAX_W, math.floor(wdb.drawerW + 0.5)))
    end
    return DRAWER_WIDTH
end

local function GetDrawerHeight()
    local wdb = ns.Wardrobe and ns.Wardrobe.GetDB and ns.Wardrobe.GetDB()
    if wdb and type(wdb.drawerH) == "number" then
        return math.max(DRAWER_MIN_H, math.min(DRAWER_MAX_H, math.floor(wdb.drawerH + 0.5)))
    end
    return DRAWER_HEIGHT
end

local function LayoutDrawerContents(width)
    if not drawerFrame then return end
    local w = math.max(DRAWER_MIN_W, math.floor((width or GetDrawerWidth()) + 0.5))
    local innerW = w - 24
    local rowW = math.max(120, innerW - 22)

    -- 1. Top 3 tabs
    local tabW = math.floor((innerW - 8) / 3)
    for i = 1, #tabOrder do
        local tb = tabButtons[tabOrder[i]]
        if tb then
            tb:SetWidth(tabW)
            tb:ClearAllPoints()
            tb:SetPoint("TOPLEFT", drawerFrame, "TOPLEFT", 12 + (i - 1) * (tabW + 4), -34)
        end
    end

    -- 2. Sets tab rows & deposit button
    if setsScrollChild then
        setsScrollChild:SetWidth(rowW)
    end
    for i = 1, #setRowPool do
        setRowPool[i]:SetWidth(rowW)
    end
    if bankDepositBtn then
        bankDepositBtn:SetWidth(innerW)
    end

    -- 3. Assistant tab criteria grid, proposal rows & save buttons
    local cols = 3
    local cGap = 4
    local cW = math.floor((innerW - (cols - 1) * cGap) / cols)
    for i = 1, #availableCriteria do
        local c = availableCriteria[i]
        local cb = critButtons[c.id]
        if cb then
            local col = (i - 1) % cols
            local row = math.floor((i - 1) / cols)
            cb:SetWidth(cW)
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", tabPages.assistant, "TOPLEFT", col * (cW + cGap), -(row * 23))
        end
    end
    if assistScrollChild then
        assistScrollChild:SetWidth(rowW)
    end
    for i = 1, #assistRowPool do
        assistRowPool[i]:SetWidth(rowW)
    end
    local halfW = math.floor((innerW - 6) / 2)
    if assistSaveBlizzBtn then assistSaveBlizzBtn:SetWidth(halfW) end
    if assistSaveLayerBtn then assistSaveLayerBtn:SetWidth(halfW) end

    -- 4. Slot editor tab presets & save buttons
    for i = 1, #slotPresetBtns do
        local pb = slotPresetBtns[i]
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        pb:SetWidth(halfW)
        pb:ClearAllPoints()
        pb:SetPoint("TOPLEFT", tabPages.slots, "TOPLEFT", col * (halfW + 6), -82 - row * 26)
    end
    if slotSaveBlizzBtn then slotSaveBlizzBtn:SetWidth(halfW) end
    if slotSaveLayerBtn then slotSaveLayerBtn:SetWidth(halfW) end
end

local function PaintResizeGrip(p, hovered)
    if not (drawerResizeGrip and drawerResizeGrip.dots) then return end
    local col = hovered and p.accent or p.textMuted
    local alpha = hovered and 0.98 or 0.55
    for i = 1, #drawerResizeGrip.dots do
        drawerResizeGrip.dots[i]:SetColorTexture(col[1], col[2], col[3], alpha)
    end
end

local function ApplyWeightsWindowTheme()
    if not weightsWindow then return end
    local p = (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette() or {
        isBlizzard = false,
        bg = { 0.07, 0.09, 0.13, 0.95 },
        border = { 0.24, 0.34, 0.48, 0.95 },
        accent = { 0.42, 0.76, 1.00 },
        titleColor = { 0.94, 0.97, 1.00 },
        textMuted = { 0.74, 0.79, 0.88 },
    }
    if ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(weightsWindow, {
            isPopup = true,
            blizzChrome = true,
            title = L.WARDROBE_WEIGHTS_WIN_TITLE,
            titleAlign = "LEFT",
            onClose = function() weightsWindow:Hide() end,
        })
    end
    if weightsWindow.titleFS then
        if p.isBlizzard then
            weightsWindow.titleFS:Hide()
        else
            weightsWindow.titleFS:Show()
            weightsWindow.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            if ns.Theme and ns.Theme.ApplyFont then ns.Theme.ApplyFont(weightsWindow.titleFS, 13) end
        end
    end
    if weightsWindow.closeBtn then
        if p.isBlizzard then
            weightsWindow.closeBtn:Hide()
        else
            weightsWindow.closeBtn:Show()
            ns.Theme.PaintThemedButton(weightsWindow.closeBtn, false, false)
        end
    end
    for id, btn in pairs(weightsSpecBtns) do
        ns.Theme.PaintThemedButton(btn, weightsSpecId == id, false)
    end
    if weightsSourceFS then
        weightsSourceFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ApplyFontSafe(weightsSourceFS, 10)
    end
    if weightsPawnLbl then
        weightsPawnLbl:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ApplyFontSafe(weightsPawnLbl, 10)
    end
    local tc = p.titleColor or { 0.94, 0.97, 1.00 }
    for i = 1, #weightFieldRows do
        local wr = weightFieldRows[i]
        StyleEditBox(wr.eb, p)
        wr.lbl:SetTextColor(tc[1], tc[2], tc[3])
        ApplyFontSafe(wr.lbl, 11)
    end
    if pawnImportEB then StyleEditBox(pawnImportEB, p) end
    if pawnImportBtn then ns.Theme.PaintThemedButton(pawnImportBtn, true, false) end
    if weightsResetBtn then ns.Theme.PaintThemedButton(weightsResetBtn, false, false) end
end

local function ApplyDrawerTheme()
    if not drawerFrame then return end
    local p = (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette() or {
        isBlizzard = false,
        bg = { 0.07, 0.09, 0.13, 0.95 },
        border = { 0.24, 0.34, 0.48, 0.95 },
        accent = { 0.42, 0.76, 1.00 },
        titleColor = { 0.94, 0.97, 1.00 },
        textMuted = { 0.74, 0.79, 0.88 },
    }

    if ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(drawerFrame, {
            isPopup = true,
            blizzChrome = true,
            title = L.WARDROBE_DRAWER_TITLE,
            titleAlign = "LEFT",
            onClose = function() drawerFrame:Hide() end,
        })
    end
    if drawerFrame.titleFS then
        if p.isBlizzard then
            drawerFrame.titleFS:Hide()
        else
            drawerFrame.titleFS:Show()
            drawerFrame.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            if ns.Theme and ns.Theme.ApplyFont then ns.Theme.ApplyFont(drawerFrame.titleFS, 13) end
        end
    end
    if drawerFrame.closeBtn then
        if p.isBlizzard then
            drawerFrame.closeBtn:Hide()
        else
            drawerFrame.closeBtn:Show()
            ns.Theme.PaintThemedButton(drawerFrame.closeBtn, false, false)
        end
    end
    for id, btn in pairs(tabButtons) do
        ns.Theme.PaintThemedButton(btn, activeTab == id, false)
    end
    if newSetBtn then
        ns.Theme.PaintThemedButton(newSetBtn, true, false)
    end
    if freezeBtn then
        ns.Theme.PaintThemedButton(freezeBtn, ns.Wardrobe.IsFrozen(), false)
    end
    if tabPages.sets and tabPages.sets.refreshBtn then
        ns.Theme.PaintThemedButton(tabPages.sets.refreshBtn, false, false)
    end
    if bankDepositBtn then
        local bOpen = ns.ShoppingList and ns.ShoppingList.IsBankOpen and ns.ShoppingList.IsBankOpen()
        ns.Theme.PaintThemedButton(bankDepositBtn, bOpen, not bOpen)
    end
    if upgradeBanner then
        upgradeBanner:SetBackdropColor(0.26, 0.20, 0.06, 0.92)
        upgradeBanner:SetBackdropBorderColor(0.95, 0.78, 0.30, 0.85)
    end
    if upgradeBannerFS then
        upgradeBannerFS:SetTextColor(1.00, 0.92, 0.68)
        ApplyFontSafe(upgradeBannerFS, 10)
    end
    if upgradeApplyBtn then
        ns.Theme.PaintThemedButton(upgradeApplyBtn, true, false)
    end
    if assistSummaryFS then
        assistSummaryFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ApplyFontSafe(assistSummaryFS, 10)
    end
    if tabPages.slots and tabPages.slots.hintFS then
        tabPages.slots.hintFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ApplyFontSafe(tabPages.slots.hintFS, 10)
    end
    if slotStatusFS then
        slotStatusFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        ApplyFontSafe(slotStatusFS, 11)
    end
    for id, btn in pairs(critButtons) do
        ns.Theme.PaintThemedButton(btn, selectedCriterion == id, false)
    end
    if assistNameEB then StyleEditBox(assistNameEB, p) end
    if slotNameEB then StyleEditBox(slotNameEB, p) end
    if assistIconBtn then
        assistIconBtn:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
        assistIconBtn:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.90)
    end
    if slotIconBtn then
        slotIconBtn:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
        slotIconBtn:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.90)
    end
    if iconPickerFrame and iconPickerFrame:IsShown() and ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(iconPickerFrame, {
            isPopup = true,
            blizzChrome = true,
            title = L.WARDROBE_ICON_PICKER_TITLE,
            titleAlign = "LEFT",
            onClose = function() iconPickerFrame:Hide() end,
        })
        if iconPickerFrame.titleFS then
            if p.isBlizzard then iconPickerFrame.titleFS:Hide() else
                iconPickerFrame.titleFS:Show()
                iconPickerFrame.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
                ApplyFontSafe(iconPickerFrame.titleFS, 11)
            end
        end
        if iconPickerFrame.closeBtn then
            if p.isBlizzard then iconPickerFrame.closeBtn:Hide() else
                iconPickerFrame.closeBtn:Show()
                ns.Theme.PaintThemedButton(iconPickerFrame.closeBtn, false, false)
            end
        end
    end
    if assistWeightsBtn then
        local winOpen = (weightsWindow and weightsWindow:IsShown()) and true or false
        ns.Theme.PaintThemedButton(assistWeightsBtn, winOpen, false)
    end
    if assistTrinketBtn then
        ns.Theme.PaintThemedButton(assistTrinketBtn, false, false)
    end
    if ZP.frame and ZP.frame:IsShown() and ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(ZP.frame, {
            isPopup = true,
            blizzChrome = true,
            title = ZP.frame._titleText or L.WARDROBE_ZONE_PICKER_TITLE,
            titleAlign = "LEFT",
            onClose = function() ZP.frame:Hide() end,
        })
        if ZP.frame.titleFS then
            if p.isBlizzard then ZP.frame.titleFS:Hide() else
                ZP.frame.titleFS:Show()
                ZP.frame.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
                ApplyFontSafe(ZP.frame.titleFS, 11)
            end
        end
        if ZP.frame.closeBtn then
            if p.isBlizzard then ZP.frame.closeBtn:Hide() else
                ZP.frame.closeBtn:Show()
                ns.Theme.PaintThemedButton(ZP.frame.closeBtn, false, false)
            end
        end
        if ZP.addCurBtn then ns.Theme.PaintThemedButton(ZP.addCurBtn, true, false) end
        if ZP.clearTrigBtn then ns.Theme.PaintThemedButton(ZP.clearTrigBtn, false, false) end
        for i = 1, #ZP.rows do
            local zr = ZP.rows[i]
            if zr.chk then ns.Theme.PaintThemedCheckbox(zr.chk) end
        end
    end
    if assistRestoreCheck then ns.Theme.PaintThemedCheckbox(assistRestoreCheck) end
    if assistSaveBlizzBtn then ns.Theme.PaintThemedButton(assistSaveBlizzBtn, true, false) end
    if assistSaveLayerBtn then ns.Theme.PaintThemedButton(assistSaveLayerBtn, false, false) end
    if slotSaveBlizzBtn then ns.Theme.PaintThemedButton(slotSaveBlizzBtn, true, false) end
    if slotSaveLayerBtn then ns.Theme.PaintThemedButton(slotSaveLayerBtn, false, false) end
    for i = 1, #slotPresetBtns do
        ns.Theme.PaintThemedButton(slotPresetBtns[i], false, false)
    end
    if charToggleBtn then
        ns.Theme.PaintThemedButton(charToggleBtn, drawerFrame:IsShown(), false)
    end
    PaintResizeGrip(p, drawerResizeGrip and drawerResizeGrip._hovered)
    for i = 1, #setRowPool do
        local r = setRowPool[i]
        if r._isHeader then
            r:SetBackdropColor(0, 0, 0, 0)
            r:SetBackdropBorderColor(0, 0, 0, 0)
            r.headerFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
            ApplyFontSafe(r.headerFS, 11)
        else
            r:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.75)
            r:SetBackdropBorderColor(
                r._active and p.accent[1] or p.border[1],
                r._active and p.accent[2] or p.border[2],
                r._active and p.accent[3] or p.border[3],
                r._active and 0.90 or 0.55
            )
            r.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            ApplyFontSafe(r.titleFS, 11)
            r.subFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            ApplyFontSafe(r.subFS, 10)
            ns.Theme.PaintThemedButton(r.btnMain, r._active, false)
            ns.Theme.PaintThemedButton(r.btnAux, false, false)
            ns.Theme.PaintThemedButton(r.btnEdit, false, false)
            ns.Theme.PaintThemedButton(r.btnDel, false, false)
        end
    end
    for i = 1, #assistRowPool do
        local r = assistRowPool[i]
        if r._isHeader then
            r:SetBackdropColor(0, 0, 0, 0)
            r:SetBackdropBorderColor(0, 0, 0, 0)
            if r._headerTone == "ok" then
                r.headerFS:SetTextColor(0.45, 0.90, 0.55)
            elseif r._headerTone == "muted" then
                r.headerFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            else
                r.headerFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
            end
            ApplyFontSafe(r.headerFS, 11)
        elseif r._isSwap then
            r:SetBackdropColor(0.08, 0.17, 0.11, 0.85)
            r:SetBackdropBorderColor(0.32, 0.78, 0.44, 0.85)
            r.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            r.scoreFS:SetTextColor(0.45, 0.95, 0.55)
            ApplyFontSafe(r.titleFS, 11)
            ApplyFontSafe(r.scoreFS, 11)
        else
            r:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.55)
            r:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.42)
            r.titleFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            r.scoreFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            ApplyFontSafe(r.titleFS, 11)
            ApplyFontSafe(r.scoreFS, 11)
        end
        if r.chkBox and not r._isHeader then
            local inc = r._entry and r._entry.included
            r.chkBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.90)
            r.chkBox:SetBackdropBorderColor(
                inc and p.accent[1] or p.border[1],
                inc and p.accent[2] or p.border[2],
                inc and p.accent[3] or p.border[3],
                inc and 0.95 or 0.55
            )
            if inc then
                r.chkFill:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.95)
                r.chkFill:Show()
            else
                r.chkFill:Hide()
            end
        end
    end
    ApplyWeightsWindowTheme()
end

local function AttachTip(widget, titleKey, bodyKey)
    if not widget or not widget.SetScript then return end
    widget:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L[titleKey])
        GameTooltip:AddLine(L[bodyKey], 0.85, 0.90, 0.96, true)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

local function EnsureSetRow(idx)
    if setRowPool[idx] then return setRowPool[idx] end
    local r = CreateFrame("Frame", nil, setsScrollChild, "BackdropTemplate")
    r:SetSize(math.max(120, GetDrawerWidth() - 46), 42)
    r:SetBackdrop(FLAT_BACKDROP)

    local hdr = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdr:SetPoint("LEFT", r, "LEFT", 2, 0)
    hdr:Hide()
    r.headerFS = hdr

    local icon = r:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", r, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.icon = icon

    local titleFS = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    titleFS:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -1)
    titleFS:SetPoint("RIGHT", r, "RIGHT", -104, 0)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetWordWrap(false)
    r.titleFS = titleFS

    local subFS = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, 1)
    subFS:SetPoint("RIGHT", r, "RIGHT", -104, 0)
    subFS:SetJustifyH("LEFT")
    subFS:SetWordWrap(false)
    r.subFS = subFS

    local btnDel = ns.Theme.CreateThemedButton(r, 18, 20, "x", function()
        if r._onDel then r._onDel() end
    end)
    btnDel:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    btnDel:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if r._kind == "layer" then
            GameTooltip:SetText(L.WARDROBE_TIP_DEL_LAYER_TITLE)
            GameTooltip:AddLine(L.WARDROBE_TIP_DEL_LAYER_BODY, 0.95, 0.65, 0.65, true)
        else
            GameTooltip:SetText(L.WARDROBE_TIP_DEL_SET_TITLE)
            GameTooltip:AddLine(L.WARDROBE_TIP_DEL_SET_BODY, 0.95, 0.65, 0.65, true)
        end
        GameTooltip:Show()
    end)
    btnDel:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    btnDel:Hide()
    r.btnDel = btnDel

    local btnMain = ns.Theme.CreateThemedButton(r, 46, 20, L.WARDROBE_BTN_EQUIP, function()
        if r._onMain then r._onMain() end
    end)
    btnMain:SetPoint("RIGHT", r, "RIGHT", -5, 0)
    r.btnMain = btnMain

    local btnAux = ns.Theme.CreateThemedButton(r, 56, 20, "", function(_, mouseBtn)
        if r._onAux then r._onAux(mouseBtn) end
    end)
    if btnAux.RegisterForClicks then
        btnAux:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    btnAux:SetPoint("RIGHT", btnMain, "LEFT", -3, 0)
    btnAux:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if r._kind == "layer" then
            GameTooltip:SetText(L.WARDROBE_TIP_TRIG_TITLE)
            GameTooltip:AddLine(L.WARDROBE_TIP_TRIG_BODY, 0.85, 0.90, 0.96, true)
        else
            GameTooltip:SetText(L.WARDROBE_TIP_SPEC_TITLE)
            GameTooltip:AddLine(L.WARDROBE_TIP_SPEC_BODY, 0.85, 0.90, 0.96, true)
        end
        GameTooltip:Show()
    end)
    btnAux:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    r.btnAux = btnAux

    local btnEdit = ns.Theme.CreateThemedButton(r, 38, 20, L.WARDROBE_BTN_EDIT, function()
        if r._onEdit then r._onEdit() end
    end)
    btnEdit:SetPoint("RIGHT", btnAux, "LEFT", -3, 0)
    AttachTip(btnEdit, "WARDROBE_TIP_EDIT_TITLE", "WARDROBE_TIP_EDIT_BODY")
    r.btnEdit = btnEdit

    titleFS:ClearAllPoints()
    titleFS:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -1)
    titleFS:SetPoint("RIGHT", btnEdit, "LEFT", -6, 0)

    subFS:ClearAllPoints()
    subFS:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, 1)
    subFS:SetPoint("RIGHT", btnEdit, "LEFT", -6, 0)

    setRowPool[idx] = r
    return r
end

local SelectDrawerTab

local function GuessCriterionForSet(name, specKey, trigger)
    local crits = (#availableCriteria > 0) and availableCriteria or ns.Wardrobe.GetAvailableCriteria()
    local function FindByPattern(pat)
        for i = 1, #crits do
            local id = string.lower(crits[i].id or "")
            local lbl = string.lower(L[crits[i].labelKey] or "")
            if string.find(id, pat, 1, true) or string.find(lbl, pat, 1, true) then
                return crits[i].id
            end
        end
        return nil
    end

    if trigger == "mount" then return "riding" end
    if trigger == "swim" then return "swimming" end

    if type(specKey) == "string" and specKey ~= "" then
        local sk = string.lower(specKey)
        local m = FindByPattern(string.sub(sk, 1, 4))
        if m then return m end
    end

    if type(name) == "string" and name ~= "" then
        local n = string.lower(name)
        if string.find(n, "fire", 1, true) or string.find(n, "feuer", 1, true) then return "fire_res" end
        if string.find(n, "natur", 1, true) then return "nature_res" end
        if string.find(n, "frost", 1, true) then
            return FindByPattern("frost") or "frost_res"
        end
        if string.find(n, "shadow", 1, true) or string.find(n, "schatten", 1, true) then return "shadow_res" end
        if string.find(n, "rid", 1, true) or string.find(n, "reit", 1, true) or string.find(n, "mount", 1, true) then return "riding" end
        if string.find(n, "fish", 1, true) or string.find(n, "angel", 1, true) then return "fishing" end
        if string.find(n, "swim", 1, true) or string.find(n, "schwimm", 1, true) then return "swimming" end
        if string.find(n, "argent", 1, true) or string.find(n, "dawn", 1, true) or string.find(n, "strat", 1, true)
            or string.find(n, "scholo", 1, true) or string.find(n, "naxx", 1, true)
        then
            return "argent_dawn"
        end
        if string.find(n, "prot", 1, true) or string.find(n, "tank", 1, true) or string.find(n, "schutz", 1, true) then
            return FindByPattern("prot") or FindByPattern("bear")
        end
        if string.find(n, "fury", 1, true) or string.find(n, "furor", 1, true) then return FindByPattern("fury") end
        if string.find(n, "arms", 1, true) or string.find(n, "waffe", 1, true) then return FindByPattern("arms") end
        if string.find(n, "heal", 1, true) or string.find(n, "holy", 1, true) or string.find(n, "resto", 1, true) then
            return FindByPattern("holy") or FindByPattern("resto")
        end
        if string.find(n, "ret", 1, true) then return FindByPattern("ret") end
        if string.find(n, "enh", 1, true) then return FindByPattern("enh") end
        if string.find(n, "elem", 1, true) then return FindByPattern("elem") end
        if string.find(n, "bal", 1, true) or string.find(n, "boom", 1, true) then return FindByPattern("bal") end
        if string.find(n, "cat", 1, true) or string.find(n, "feral", 1, true) then return FindByPattern("feral") end
        if string.find(n, "arc", 1, true) then return FindByPattern("arcane") end
    end
    return crits[1] and crits[1].id or selectedCriterion
end

local function GetEffectiveAssistIcon()
    if chosenAssistIcon then
        return chosenAssistIcon
    end
    if lockedAssistIcon then
        return lockedAssistIcon
    end
    local meta = ns.Wardrobe.GetCriterionMeta(selectedCriterion)
    return (meta and meta.icon) or DEFAULT_WARDROBE_ICON
end

local function SyncIconButtonTextures()
    if assistIconBtn and assistIconBtn.tex then
        assistIconBtn.tex:SetTexture(GetEffectiveAssistIcon())
    end
    if slotIconBtn and slotIconBtn.tex then
        slotIconBtn.tex:SetTexture(chosenSlotIcon or DEFAULT_WARDROBE_ICON)
    end
end

local function EnsureIconPicker()
    if iconPickerFrame or type(CreateFrame) ~= "function" then
        return iconPickerFrame
    end
    local f = CreateFrame("Frame", "MajordomoWardrobeIconPicker", UIParent, "BackdropTemplate")
    f:SetSize(256, 232)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:Hide()
    if UISpecialFrames then
        table.insert(UISpecialFrames, "MajordomoWardrobeIconPicker")
    end

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -10)
    titleFS:SetText(L.WARDROBE_ICON_PICKER_TITLE)
    f.titleFS = titleFS

    local closeBtn = ns.Theme.CreateThemedButton(f, 18, 18, "x", function() f:Hide() end)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    f.closeBtn = closeBtn

    local sc = CreateFrame("ScrollFrame", "MajordomoWardrobeIconScroll", f, "UIPanelScrollFrameTemplate")
    sc:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -32)
    sc:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 10)

    local child = CreateFrame("Frame", nil, sc)
    child:SetSize(212, 200)
    sc:SetScrollChild(child)
    f.scrollChild = child

    iconPickerFrame = f
    return f
end

local function OpenIconPicker(anchorBtn, slotItems, onPick)
    local f = EnsureIconPicker()
    if not f then return end
    if f:IsShown() and f._anchor == anchorBtn then
        f:Hide()
        return
    end
    f._anchor = anchorBtn
    iconPickerOnPick = onPick

    local icons = ns.Wardrobe.GetIconChoices(slotItems)
    for i = 1, #iconPickerButtons do iconPickerButtons[i]:Hide() end

    local cols = 6
    local sz = 30
    local gap = 5
    for i = 1, #icons do
        local iconId = icons[i]
        local btn = iconPickerButtons[i]
        if not btn then
            btn = CreateFrame("Button", nil, f.scrollChild, "BackdropTemplate")
            btn:SetSize(sz, sz)
            btn:SetBackdrop(FLAT_BACKDROP)
            local tex = btn:CreateTexture(nil, "ARTWORK")
            tex:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
            tex:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
            tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            btn.tex = tex
            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.22)
            btn:SetScript("OnClick", function(self)
                if iconPickerOnPick and self._iconId then
                    iconPickerOnPick(self._iconId)
                end
                f:Hide()
            end)
            iconPickerButtons[i] = btn
        end
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", f.scrollChild, "TOPLEFT", col * (sz + gap), -row * (sz + gap))
        btn:SetBackdropColor(0.06, 0.08, 0.12, 0.95)
        btn:SetBackdropBorderColor(0.32, 0.42, 0.56, 0.85)
        btn._iconId = iconId
        btn.tex:SetTexture(iconId)
        btn:Show()
    end
    f.scrollChild:SetHeight(math.max(40, math.ceil(#icons / cols) * (sz + gap) + 4))

    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", anchorBtn, "TOPLEFT", 0, 6)
    f:Show()
    ApplyDrawerTheme()
end

local function RefreshZonePicker()
    if not (ZP.frame and ZP.layerId) then return end
    local layers = ns.Wardrobe.GetLayers()
    local target = nil
    for i = 1, #layers do
        if layers[i].id == ZP.layerId then
            target = layers[i]
            break
        end
    end
    if not target then
        ZP.frame:Hide()
        return
    end

    local titleStr = string.format(L.WARDROBE_ZONE_PICKER_TITLE, target.name or "")
    ZP.frame._titleText = titleStr
    if ZP.frame.titleFS then ZP.frame.titleFS:SetText(titleStr) end

    local activeKeys = {}
    for i = 1, #(target.zones or {}) do
        local z = target.zones[i]
        activeKeys[z.kind .. ":" .. tostring(z.id)] = z
    end

    -- Build display list: all built-in presets + any custom saved Forever instances/maps
    local entries = {}
    local seen = {}
    for i = 1, #ns.Wardrobe.ZONE_PRESETS do
        local p = ns.Wardrobe.ZONE_PRESETS[i]
        local k = p.kind .. ":" .. tostring(p.id)
        seen[k] = true
        entries[#entries + 1] = { kind = p.kind, id = p.id, name = p.name, checked = (activeKeys[k] ~= nil) }
    end
    for i = 1, #(target.zones or {}) do
        local z = target.zones[i]
        local k = z.kind .. ":" .. tostring(z.id)
        if not seen[k] then
            seen[k] = true
            entries[#entries + 1] = { kind = z.kind, id = z.id, name = z.name, checked = true }
        end
    end

    for i = 1, #ZP.rows do ZP.rows[i]:Hide() end
    local yOff = 0
    for i = 1, #entries do
        local e = entries[i]
        local row = ZP.rows[i]
        if not row then
            row = CreateFrame("Frame", nil, ZP.frame.scrollChild)
            row:SetSize(230, 22)
            local chk = ns.Theme.CreateThemedCheckbox(row, "", function() end)
            chk:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.chk = chk
            ZP.rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", ZP.frame.scrollChild, "TOPLEFT", 0, -yOff)
        local tag = (e.kind == "instance") and "" or " (Map)"
        if row.chk.label then
            row.chk.label:SetText(e.name .. tag)
        end
        row.chk:SetChecked(e.checked)
        local ref = { kind = e.kind, id = e.id, name = e.name }
        row.chk:SetScript("OnClick", function()
            ns.Wardrobe.ToggleLayerZone(ZP.layerId, ref)
            RefreshZonePicker()
        end)
        row:Show()
        yOff = yOff + 23
    end
    ZP.frame.scrollChild:SetHeight(math.max(40, yOff + 4))
    ApplyDrawerTheme()
end

local function EnsureZonePicker()
    if ZP.frame or type(CreateFrame) ~= "function" then
        return ZP.frame
    end
    local f = CreateFrame("Frame", "MajordomoWardrobeZonePicker", UIParent, "BackdropTemplate")
    f:SetSize(288, 344)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:Hide()
    if UISpecialFrames then
        table.insert(UISpecialFrames, "MajordomoWardrobeZonePicker")
    end

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    titleFS:SetPoint("RIGHT", f, "RIGHT", -32, 0)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetWordWrap(false)
    f.titleFS = titleFS

    local closeBtn = ns.Theme.CreateThemedButton(f, 18, 18, "x", function() f:Hide() end)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    f.closeBtn = closeBtn

    ZP.addCurBtn = ns.Theme.CreateThemedButton(f, 174, 22, L.WARDROBE_BTN_ADD_CUR_ZONE, function()
        if not ZP.layerId then return end
        local cur = ns.Wardrobe.GetCurrentZoneRef()
        if cur then
            local added = ns.Wardrobe.ToggleLayerZone(ZP.layerId, cur)
            ns.Print(string.format(added and L.WARDROBE_ZONE_ADDED or L.WARDROBE_ZONE_REMOVED, cur.name))
            RefreshZonePicker()
        end
    end)
    ZP.addCurBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -32)
    AttachTip(ZP.addCurBtn, "WARDROBE_TIP_ADD_ZONE_TITLE", "WARDROBE_TIP_ADD_ZONE_BODY")

    ZP.clearTrigBtn = ns.Theme.CreateThemedButton(f, 84, 22, L.WARDROBE_TRIG_NONE, function()
        if ZP.layerId then
            ns.Wardrobe.SetLayerTrigger(ZP.layerId, "none")
        end
        f:Hide()
    end)
    ZP.clearTrigBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -32)

    local sc = CreateFrame("ScrollFrame", "MajordomoWardrobeZoneScroll", f, "UIPanelScrollFrameTemplate")
    sc:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -60)
    sc:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 12)

    local child = CreateFrame("Frame", nil, sc)
    child:SetSize(236, 300)
    sc:SetScrollChild(child)
    f.scrollChild = child

    ZP.frame = f
    return f
end

local function OpenZonePicker(layerId, anchorWidget)
    local f = EnsureZonePicker()
    if not f then return end
    if f:IsShown() and ZP.layerId == layerId then
        f:Hide()
        return
    end
    ZP.layerId = layerId
    f:ClearAllPoints()
    if anchorWidget then
        f:SetPoint("TOPLEFT", anchorWidget, "TOPRIGHT", 8, 24)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 120, 0)
    end
    f:Show()
    RefreshZonePicker()
end

local function ConfirmDeleteBaseSet(setObj)
    if not setObj then return end
    if _G.StaticPopupDialogs and type(StaticPopup_Show) == "function" then
        if not _G.StaticPopupDialogs["MAJORDOMO_WARDROBE_DELETE_SET"] then
            _G.StaticPopupDialogs["MAJORDOMO_WARDROBE_DELETE_SET"] = {
                text = L.WARDROBE_DEL_CONFIRM,
                button1 = DELETE or "Delete",
                button2 = CANCEL or "Cancel",
                OnAccept = function(_, data)
                    if type(data) == "number" then
                        ns.Wardrobe.DeleteBaseSet(data)
                    end
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
                preferredIndex = 3,
            }
        end
        StaticPopup_Show("MAJORDOMO_WARDROBE_DELETE_SET", setObj.name, nil, setObj.setID)
    else
        ns.Wardrobe.DeleteBaseSet(setObj.setID)
    end
end

local function UpdateSaveButtonState(nameEB, blizzBtn, layerBtn, isAssistant)
    if not nameEB then return end
    local name = strtrim and strtrim(nameEB:GetText() or "") or (nameEB:GetText() or "")
    local matchedBase = nil
    local existsLayer = false
    if name ~= "" then
        local lower = string.lower(name)
        local sets = ns.Wardrobe.GetBaseSets()
        for i = 1, #sets do
            if string.lower(sets[i].name or "") == lower then
                matchedBase = sets[i]
                break
            end
        end
        local layers = ns.Wardrobe.GetLayers()
        for i = 1, #layers do
            if string.lower(layers[i].name or "") == lower then
                existsLayer = true
                break
            end
        end
    end
    if blizzBtn then
        blizzBtn._isUpdate = (matchedBase ~= nil)
        blizzBtn._targetName = name
        blizzBtn:SetText(matchedBase and L.WARDROBE_BTN_UPDATE_BLIZZ or L.WARDROBE_BTN_SAVE_BLIZZ)
    end
    if layerBtn then
        layerBtn._isUpdate = existsLayer
        layerBtn._targetName = name
        layerBtn:SetText(existsLayer and L.WARDROBE_BTN_UPDATE_LAYER or L.WARDROBE_BTN_SAVE_LAYER)
    end
    if isAssistant and matchedBase and not chosenAssistIcon then
        lockedAssistIcon = matchedBase.icon
    elseif isAssistant and not matchedBase and not lockedAssistName then
        lockedAssistIcon = nil
    end
    SyncIconButtonTextures()
end

local function UpdateAssistSaveButtonLabels()
    UpdateSaveButtonState(assistNameEB, assistSaveBlizzBtn, assistSaveLayerBtn, true)
end

local function UpdateSlotSaveButtonLabels()
    UpdateSaveButtonState(slotNameEB, slotSaveBlizzBtn, slotSaveLayerBtn, false)
end

local function AttachDynamicSaveTip(btn, isBlizz)
    if not btn then return end
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local nm = (self._targetName and self._targetName ~= "") and self._targetName or "?"
        if isBlizz then
            if self._isUpdate then
                GameTooltip:SetText(string.format(L.WARDROBE_TIP_UPDATE_BLIZZ_TITLE, nm))
                GameTooltip:AddLine(string.format(L.WARDROBE_TIP_UPDATE_BLIZZ_BODY, nm), 0.85, 0.90, 0.96, true)
            else
                GameTooltip:SetText(L.WARDROBE_TIP_BLIZZ_TITLE)
                GameTooltip:AddLine(L.WARDROBE_TIP_BLIZZ_BODY, 0.85, 0.90, 0.96, true)
            end
        else
            if self._isUpdate then
                GameTooltip:SetText(string.format(L.WARDROBE_TIP_UPDATE_LAYER_TITLE, nm))
                GameTooltip:AddLine(string.format(L.WARDROBE_TIP_UPDATE_LAYER_BODY, nm), 0.85, 0.90, 0.96, true)
            else
                GameTooltip:SetText(L.WARDROBE_TIP_LAYER_TITLE)
                GameTooltip:AddLine(L.WARDROBE_TIP_LAYER_BODY, 0.85, 0.90, 0.96, true)
            end
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

local function OpenEditForSet(setObj)
    local guessed = GuessCriterionForSet(setObj.name, setObj.specKey, nil)
    if guessed then
        selectedCriterion = guessed
    end
    lockedAssistName = setObj.name
    lockedAssistIcon = setObj.icon
    chosenAssistIcon = nil
    if assistNameEB then
        assistNameEB:SetText(setObj.name or "")
    end
    if SelectDrawerTab then
        SelectDrawerTab("assistant")
    end
    UpdateAssistSaveButtonLabels()
end

local function OpenEditForLayer(layerObj)
    local guessed = GuessCriterionForSet(layerObj.name, nil, layerObj.trigger)
    if guessed then
        selectedCriterion = guessed
    end
    lockedAssistName = layerObj.name
    lockedAssistIcon = layerObj.icon
    chosenAssistIcon = nil
    if assistNameEB then
        assistNameEB:SetText(layerObj.name or "")
    end
    if SelectDrawerTab then
        SelectDrawerTab("assistant")
    end
    UpdateAssistSaveButtonLabels()
end

local function RefreshSetsTab()
    if not setsScrollChild then return end
    local sets = ns.Wardrobe.GetBaseSets()
    local layers = ns.Wardrobe.GetLayers()
    local bOpen = ns.ShoppingList and ns.ShoppingList.IsBankOpen and ns.ShoppingList.IsBankOpen()

    if freezeBtn then
        freezeBtn:SetText(ns.Wardrobe.IsFrozen() and L.WARDROBE_FREEZE_ON or L.WARDROBE_FREEZE_OFF)
    end

    local diff = ns.Wardrobe.DetectUpgradeDiff()
    local scrollTop = -36
    if diff and upgradeBanner then
        upgradeBannerFS:SetText(string.format(L.WARDROBE_UPGRADE_BANNER, diff.setName, diff.changedCount))
        upgradeApplyBtn._targetSetID = diff.setID
        upgradeBanner:Show()
        scrollTop = -74
    elseif upgradeBanner then
        upgradeBanner:Hide()
    end
    if tabPages.sets.scroll then
        tabPages.sets.scroll:ClearAllPoints()
        tabPages.sets.scroll:SetPoint("TOPLEFT", tabPages.sets, "TOPLEFT", 0, scrollTop)
        tabPages.sets.scroll:SetPoint("BOTTOMRIGHT", tabPages.sets, "BOTTOMRIGHT", -22, 30)
    end

    local rows = {}
    rows[#rows + 1] = { isHeader = true, text = string.format(L.WARDROBE_SEC_BASE, #sets) }
    for i = 1, #sets do
        local s = sets[i]
        local sub = s.isEquipped and L.WARDROBE_EQUIPPED
            or ((s.numInBank > 0) and string.format(L.WARDROBE_STATUS_BANK, s.numInBags, s.numInBank)
            or string.format(L.WARDROBE_STATUS_BAGS, s.numInBags))
        local capturedSet = s
        rows[#rows + 1] = {
            kind = "base",
            icon = s.icon,
            title = s.name,
            sub = sub,
            active = s.isEquipped,
            mainText = (bOpen and s.numInBank > 0) and L.WARDROBE_BTN_BANK or L.WARDROBE_BTN_EQUIP,
            auxText = FormatSpecLinkLabel(s.specKey),
            showDel = true,
            onMain = function()
                if bOpen and capturedSet.numInBank > 0 then
                    ns.Wardrobe.WithdrawSetFromBank(capturedSet.setID)
                else
                    ns.Wardrobe.EquipBaseSet(capturedSet.setID)
                end
            end,
            onAux = function()
                local nextSpec = NextSpecForPlayer(capturedSet.specKey)
                ns.Wardrobe.SetBaseSetSpec(capturedSet.setID, nextSpec)
            end,
            onEdit = function()
                OpenEditForSet(capturedSet)
            end,
            onDel = function()
                ConfirmDeleteBaseSet(capturedSet)
            end,
        }
    end

    rows[#rows + 1] = { isHeader = true, text = string.format(L.WARDROBE_SEC_LAYERS, #layers) }
    for i = 1, #layers do
        local l = layers[i]
        local slotCnt = 0
        for _ in pairs(l.slots or {}) do slotCnt = slotCnt + 1 end
        local capturedLayer = l
        local inBank = l.numInBank or 0
        local layerSub = (inBank > 0)
            and string.format("%d Slots · %s · %s", slotCnt, TriggerLabel(l.trigger, l.zones), string.format(L.WARDROBE_IN_BANK_SHORT, inBank))
            or string.format("%d Slots · %s", slotCnt, TriggerLabel(l.trigger, l.zones))
        rows[#rows + 1] = {
            kind = "layer",
            icon = l.icon,
            title = l.name,
            sub = layerSub,
            active = l.active,
            mainText = (bOpen and inBank > 0) and L.WARDROBE_BTN_BANK or (l.active and L.ON or L.OFF),
            auxText = TriggerLabel(l.trigger, l.zones),
            showDel = true,
            onMain = function()
                if bOpen and (capturedLayer.numInBank or 0) > 0 then
                    ns.Wardrobe.WithdrawLayerFromBank(capturedLayer.id)
                else
                    ns.Wardrobe.ToggleLayer(capturedLayer.id)
                end
            end,
            onAux = function(mouseBtn)
                if capturedLayer.trigger == "zone" and mouseBtn ~= "RightButton" then
                    OpenZonePicker(capturedLayer.id, drawerFrame)
                else
                    local nxt = NextTrigger(capturedLayer.trigger)
                    ns.Wardrobe.SetLayerTrigger(capturedLayer.id, nxt)
                    if nxt == "zone" then
                        OpenZonePicker(capturedLayer.id, drawerFrame)
                    end
                end
            end,
            onEdit = function()
                OpenEditForLayer(capturedLayer)
            end,
            onDel = function()
                ns.Wardrobe.DeleteLayer(capturedLayer.id)
            end,
        }
    end

    for i = 1, #setRowPool do setRowPool[i]:Hide() end

    local yOff = 0
    for i = 1, #rows do
        local d = rows[i]
        local row = EnsureSetRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", setsScrollChild, "TOPLEFT", 0, -yOff)
        if d.isHeader then
            row._isHeader = true
            row._active = false
            row:SetHeight(18)
            row.icon:Hide()
            row.titleFS:Hide()
            row.subFS:Hide()
            row.btnMain:Hide()
            row.btnAux:Hide()
            row.btnEdit:Hide()
            row.btnDel:Hide()
            row.headerFS:SetText(d.text)
            row.headerFS:Show()
            yOff = yOff + 20
        else
            row._isHeader = false
            row._kind = d.kind
            row._active = d.active
            row._onMain = d.onMain
            row._onAux = d.onAux
            row._onEdit = d.onEdit
            row._onDel = d.onDel
            row:SetHeight(42)
            row.headerFS:Hide()
            row.icon:SetTexture(d.icon)
            row.icon:Show()
            row.titleFS:SetText(d.title)
            row.titleFS:Show()
            row.subFS:SetText(d.sub)
            row.subFS:Show()
            row.btnMain:SetText(d.mainText)
            row.btnMain:Show()
            row.btnAux:SetText(d.auxText)
            row.btnAux:Show()
            row.btnEdit:Show()
            if d.showDel then
                row.btnDel:Show()
                row.btnMain:ClearAllPoints()
                row.btnMain:SetPoint("RIGHT", row.btnDel, "LEFT", -3, 0)
            else
                row.btnDel:Hide()
                row.btnMain:ClearAllPoints()
                row.btnMain:SetPoint("RIGHT", row, "RIGHT", -5, 0)
            end
            yOff = yOff + 46
        end
        row:Show()
    end
    setsScrollChild:SetHeight(math.max(40, yOff + 8))
end

local function EnsureAssistRow(idx)
    if assistRowPool[idx] then return assistRowPool[idx] end
    local r = CreateFrame("Button", nil, assistScrollChild, "BackdropTemplate")
    r:SetSize(math.max(120, GetDrawerWidth() - 46), 26)
    r:SetBackdrop(FLAT_BACKDROP)

    local hdr = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdr:SetPoint("LEFT", r, "LEFT", 2, 0)
    hdr:Hide()
    r.headerFS = hdr

    local chkBox = CreateFrame("Frame", nil, r, "BackdropTemplate")
    chkBox:SetSize(11, 11)
    chkBox:SetPoint("LEFT", r, "LEFT", 5, 0)
    chkBox:SetBackdrop(FLAT_BACKDROP)
    local chkFill = chkBox:CreateTexture(nil, "ARTWORK")
    chkFill:SetPoint("TOPLEFT", chkBox, "TOPLEFT", 2, -2)
    chkFill:SetPoint("BOTTOMRIGHT", chkBox, "BOTTOMRIGHT", -2, 2)
    r.chkBox = chkBox
    r.chkFill = chkFill

    local icon = r:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", chkBox, "RIGHT", 5, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.icon = icon

    local scoreFS = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scoreFS:SetPoint("RIGHT", r, "RIGHT", -6, 0)
    scoreFS:SetJustifyH("RIGHT")
    r.scoreFS = scoreFS

    local titleFS = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    titleFS:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    titleFS:SetPoint("RIGHT", scoreFS, "LEFT", -8, 0)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetWordWrap(false)
    r.titleFS = titleFS

    r:SetScript("OnClick", function()
        if r._isHeader or not r._entry then return end
        r._entry.included = not r._entry.included
        r:SetAlpha(r._entry.included and (r._isSwap and 1.0 or 0.78) or 0.35)
        ApplyDrawerTheme()
    end)
    r:SetScript("OnEnter", function(self)
        if self._isHeader or not self._entry or not GameTooltip then return end
        local e = self._entry
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if type(e.link) == "string" and e.link ~= "" and GameTooltip.SetHyperlink then
            pcall(GameTooltip.SetHyperlink, GameTooltip, e.link)
        elseif e.itemID and GameTooltip.SetItemByID then
            pcall(GameTooltip.SetItemByID, GameTooltip, e.itemID)
        else
            GameTooltip:SetText(e.name or "")
        end
        GameTooltip:AddLine(" ")
        local sc = math.floor((e.score or 0) + 0.5)
        if e.isEquipped then
            GameTooltip:AddLine(string.format(L.WARDROBE_ASSIST_TIP_EQ, sc), 0.70, 0.82, 0.95)
        else
            local eqSc = math.floor((e.equippedScore or 0) + 0.5)
            local d = math.floor((e.delta or 0) + 0.5)
            local sign = (d >= 0) and ("+" .. tostring(d)) or tostring(d)
            GameTooltip:AddLine(string.format(L.WARDROBE_ASSIST_TIP_SWAP, sc, eqSc, sign), 0.45, 0.95, 0.55)
            if e.source == "equipped" and e.wornSlot and e.wornSlot ~= e.slot then
                local moveMsg = (e.wornSlot == 17 and e.slot == 16) and L.WARDROBE_ASSIST_TIP_MOVE_OH_MH
                    or (e.wornSlot == 16 and e.slot == 17) and L.WARDROBE_ASSIST_TIP_MOVE_MH_OH
                    or L.WARDROBE_ASSIST_TIP_MOVE_OTHER
                GameTooltip:AddLine(moveMsg, 0.95, 0.82, 0.45, true)
            end
        end
        GameTooltip:AddLine(L.WARDROBE_ASSIST_TIP_CLICK, 0.65, 0.70, 0.78)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    assistRowPool[idx] = r
    return r
end

local function FormatWeightNum(v)
    if type(v) ~= "number" or v == 0 then
        return "0"
    end
    local s = string.format("%.3f", v)
    s = string.gsub(s, "0+$", "")
    s = string.gsub(s, "%.$", "")
    return s
end

local function RefreshWeightsWindow()
    if not weightsWindow then return end
    local wInfo = ns.Wardrobe.GetEffectiveWeights(weightsSpecId)
    if not wInfo then return end
    if weightsSourceFS then
        weightsSourceFS:SetText(wInfo.isCustom and L.WARDROBE_WEIGHTS_SRC_CUSTOM or L.WARDROBE_WEIGHTS_SRC_DEFAULT)
    end
    for i = 1, #weightFieldRows do
        local wr = weightFieldRows[i]
        if not wr.eb:HasFocus() then
            wr.eb:SetText(FormatWeightNum(wInfo.weights[wr.key] or 0))
        end
    end
    ApplyWeightsWindowTheme()
end

local function EnsureWeightsWindow()
    if weightsWindow or type(CreateFrame) ~= "function" then
        return weightsWindow
    end

    local winW, winH = 556, 366
    local f = CreateFrame("Frame", "MajordomoWardrobeWeightsFrame", UIParent, "BackdropTemplate")
    f:SetSize(winW, winH)
    f:SetPoint("CENTER", UIParent, "CENTER", 140, 20)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetScript("OnHide", function()
        ApplyDrawerTheme()
    end)
    f:Hide()
    if UISpecialFrames then
        table.insert(UISpecialFrames, "MajordomoWardrobeWeightsFrame")
    end

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    titleFS:SetText(L.WARDROBE_WEIGHTS_WIN_TITLE)
    f.titleFS = titleFS

    local closeBtn = ns.Theme.CreateThemedButton(f, 20, 20, "x", function() f:Hide() end)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)
    f.closeBtn = closeBtn

    -- Spec selector row for current player class
    local crits = ns.Wardrobe.GetAvailableCriteria()
    local specList = {}
    for i = 1, #crits do
        if crits[i].isSpec then
            specList[#specList + 1] = crits[i]
        end
    end
    if not weightsSpecId and #specList > 0 then
        weightsSpecId = specList[1].id
    end
    local sCount = math.max(1, #specList)
    local sGap = 6
    local sW = math.floor((winW - 28 - (sCount - 1) * sGap) / sCount)
    for i = 1, #specList do
        local sp = specList[i]
        local sb = ns.Theme.CreateThemedButton(f, sW, 22, L[sp.labelKey], function()
            weightsSpecId = sp.id
            if selectedCriterion ~= sp.id then
                selectedCriterion = sp.id
                if drawerFrame and drawerFrame:IsShown() and activeTab == "assistant" then
                    WardrobeUI.RefreshDrawer()
                end
            end
            RefreshWeightsWindow()
        end)
        sb:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + (i - 1) * (sW + sGap), -38)
        weightsSpecBtns[sp.id] = sb
    end

    weightsSourceFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    weightsSourceFS:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -66)
    weightsSourceFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -66)
    weightsSourceFS:SetJustifyH("LEFT")

    -- 3-column grid: all 23 stat weight fields visible at once without scrolling!
    local fields = ns.Wardrobe.WEIGHT_FIELDS
    local numCols = 3
    local rowsPerCol = math.ceil(#fields / numCols)
    local colGap = 14
    local colW = math.floor((winW - 28 - (numCols - 1) * colGap) / numCols)
    local gridTop = -88

    for i = 1, #fields do
        local fd = fields[i]
        local col = math.floor((i - 1) / rowsPerCol)
        local row = (i - 1) % rowsPerCol
        local xOff = 14 + col * (colW + colGap)
        local yOff = gridTop - row * 24

        local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("TOPLEFT", f, "TOPLEFT", xOff, yOff - 4)
        lbl:SetWidth(colW - 60)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetText(L[fd.labelKey])

        local eb = CreateFrame("EditBox", nil, f, "BackdropTemplate")
        eb:SetSize(56, 20)
        eb:SetPoint("TOPLEFT", f, "TOPLEFT", xOff + colW - 56, yOff)
        eb:SetBackdrop(FLAT_BACKDROP)
        eb:SetAutoFocus(false)
        eb:SetJustifyH("RIGHT")
        eb:SetTextInsets(4, 5, 0, 0)
        eb:SetFontObject("GameFontHighlightSmall")
        local statKey = fd.key
        local function CommitField(self)
            local raw = string.gsub(self:GetText() or "", ",", ".")
            local num = tonumber(raw)
            if num and num >= 0 then
                ns.Wardrobe.SetCustomWeight(weightsSpecId, statKey, num)
                RefreshWeightsWindow()
            else
                RefreshWeightsWindow()
            end
        end
        eb:SetScript("OnEnterPressed", function(self) CommitField(self); self:ClearFocus() end)
        eb:SetScript("OnEditFocusLost", CommitField)
        eb:SetScript("OnEscapePressed", function(self) RefreshWeightsWindow(); self:ClearFocus() end)

        weightFieldRows[#weightFieldRows + 1] = { key = fd.key, lbl = lbl, eb = eb }
    end

    -- Bottom Pawn Import & Reset bar
    weightsPawnLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    weightsPawnLbl:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 42)
    weightsPawnLbl:SetText(L.WARDROBE_PAWN_HINT)

    weightsResetBtn = ns.Theme.CreateThemedButton(f, 82, 22, L.WARDROBE_BTN_RESET_WEIGHTS, function()
        ns.Wardrobe.ResetCustomWeights(weightsSpecId)
        RefreshWeightsWindow()
    end)
    weightsResetBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)

    pawnImportBtn = ns.Theme.CreateThemedButton(f, 70, 22, L.WARDROBE_BTN_PAWN_IMPORT, function()
        if not pawnImportEB then return end
        local txt = pawnImportEB:GetText() or ""
        local ok, cnt = ns.Wardrobe.ImportPawnString(weightsSpecId, txt)
        if ok then
            ns.Print(string.format(L.WARDROBE_PAWN_OK, cnt))
            pawnImportEB:SetText("")
            pawnImportEB:ClearFocus()
            RefreshWeightsWindow()
        else
            ns.Print(L.WARDROBE_PAWN_ERR)
        end
    end)
    pawnImportBtn:SetPoint("RIGHT", weightsResetBtn, "LEFT", -6, 0)

    pawnImportEB = CreateFrame("EditBox", nil, f, "BackdropTemplate")
    pawnImportEB:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
    pawnImportEB:SetPoint("RIGHT", pawnImportBtn, "LEFT", -6, 0)
    pawnImportEB:SetHeight(22)
    pawnImportEB:SetBackdrop(FLAT_BACKDROP)
    pawnImportEB:SetAutoFocus(false)
    pawnImportEB:SetTextInsets(6, 6, 0, 0)
    pawnImportEB:SetFontObject("GameFontHighlightSmall")
    pawnImportEB:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    pawnImportEB:SetScript("OnEnterPressed", function(self)
        if pawnImportBtn then pawnImportBtn:Click() end
        self:ClearFocus()
    end)

    weightsWindow = f
    ApplyWeightsWindowTheme()
    return f
end

function WardrobeUI.OpenWeightsWindow(specId)
    local w = EnsureWeightsWindow()
    if not w then return end
    if specId and ns.Wardrobe.GetEffectiveWeights(specId) then
        weightsSpecId = specId
    elseif selectedCriterion and ns.Wardrobe.GetEffectiveWeights(selectedCriterion) then
        weightsSpecId = selectedCriterion
    end
    RefreshWeightsWindow()
    w:Show()
    ApplyDrawerTheme()
end

local function RefreshAssistantTab(rebuild)
    if not assistScrollChild then return end
    if not selectedCriterion and #availableCriteria > 0 then
        selectedCriterion = availableCriteria[1].id
    end
    local meta = ns.Wardrobe.GetCriterionMeta(selectedCriterion)
    local hasWeights = (meta and meta.isSpec) and true or false
    local isArgent = (selectedCriterion == "argent_dawn")

    if assistWeightsBtn then
        if hasWeights then
            assistWeightsBtn:Show()
            assistWeightsBtn:SetText(L.WARDROBE_BTN_WEIGHTS)
        else
            assistWeightsBtn:Hide()
        end
    end
    if assistTrinketBtn then
        if isArgent then
            assistTrinketBtn:Show()
            assistTrinketBtn:SetText((argentTrinketSlot == 13) and L.WARDROBE_TRINKET_1 or L.WARDROBE_TRINKET_2)
        else
            assistTrinketBtn:Hide()
        end
    end

    if rebuild or (not currentProposal) or currentProposal.criterion ~= selectedCriterion then
        currentProposal = ns.Wardrobe.BuildProposal(selectedCriterion, { trinketSlot = argentTrinketSlot })
        if assistNameEB and not assistNameEB:HasFocus() then
            if lockedAssistName then
                assistNameEB:SetText(lockedAssistName)
            elseif meta and meta.labelKey then
                assistNameEB:SetText(L[meta.labelKey])
            end
        end
    end
    UpdateAssistSaveButtonLabels()

    if assistSummaryFS then
        local srcTag = ""
        if currentProposal and currentProposal.weightInfo then
            srcTag = " · " .. (currentProposal.weightInfo.isCustom and L.WARDROBE_ASSIST_SOURCE_CUSTOM or L.WARDROBE_ASSIST_SOURCE_DEFAULT)
        end
        assistSummaryFS:SetText(string.format(L.WARDROBE_ASSIST_SUMMARY, currentProposal.itemCount, currentProposal.swapCount or 0) .. srcTag)
    end

    for i = 1, #assistRowPool do assistRowPool[i]:Hide() end

    -- Split proposal into two clear groups: bag swaps first (highlighted with delta), then already equipped (dimmed).
    local swapEntries = {}
    local wornEntries = {}
    for i = 1, #ns.Wardrobe.ALL_SLOTS do
        local slot = ns.Wardrobe.ALL_SLOTS[i]
        local e = currentProposal.slots[slot]
        if e then
            if e.isEquipped then
                wornEntries[#wornEntries + 1] = e
            else
                swapEntries[#swapEntries + 1] = e
            end
        end
    end

    local displayRows = {}
    if #swapEntries > 0 then
        displayRows[#displayRows + 1] = {
            isHeader = true,
            tone = "accent",
            text = string.format(L.WARDROBE_ASSIST_SEC_SWAPS, #swapEntries),
        }
        for i = 1, #swapEntries do
            displayRows[#displayRows + 1] = { isHeader = false, isSwap = true, entry = swapEntries[i] }
        end
    elseif #wornEntries > 0 then
        displayRows[#displayRows + 1] = {
            isHeader = true,
            tone = "ok",
            text = L.WARDROBE_ASSIST_ALL_EQUIPPED,
        }
    end

    if #wornEntries > 0 then
        displayRows[#displayRows + 1] = {
            isHeader = true,
            tone = "muted",
            text = string.format(L.WARDROBE_ASSIST_SEC_EQUIPPED, #wornEntries),
        }
        for i = 1, #wornEntries do
            displayRows[#displayRows + 1] = { isHeader = false, isSwap = false, entry = wornEntries[i] }
        end
    end

    local yOff = 0
    for i = 1, #displayRows do
        local d = displayRows[i]
        local row = EnsureAssistRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", assistScrollChild, "TOPLEFT", 0, -yOff)
        if d.isHeader then
            row._isHeader = true
            row._headerTone = d.tone
            row._entry = nil
            row._isSwap = false
            row:SetHeight(18)
            row:SetAlpha(1.0)
            row.chkBox:Hide()
            row.icon:Hide()
            row.titleFS:Hide()
            row.scoreFS:Hide()
            row.headerFS:SetText(d.text)
            row.headerFS:Show()
            yOff = yOff + 20
        else
            local e = d.entry
            row._isHeader = false
            row._entry = e
            row._isSwap = d.isSwap
            row:SetHeight(26)
            row.headerFS:Hide()
            row.chkBox:Show()
            row.icon:SetTexture(e.icon)
            row.icon:Show()
            local slotPrefix = (e.slot == 16) and "[MH] " or (e.slot == 17) and "[OH] " or ""
            row.titleFS:SetText(slotPrefix .. (e.name or ""))
            row.titleFS:Show()
            if d.isSwap then
                local delta = math.floor((e.delta or e.score or 0) + 0.5)
                local dStr = (delta >= 0) and ("+" .. tostring(delta)) or tostring(delta)
                if e.source == "equipped" and e.wornSlot and e.wornSlot ~= e.slot then
                    local moveTag = (e.wornSlot == 17 and e.slot == 16) and "OH->MH "
                        or (e.wornSlot == 16 and e.slot == 17) and "MH->OH "
                        or ""
                    row.scoreFS:SetText(moveTag .. dStr)
                else
                    row.scoreFS:SetText(dStr)
                end
            else
                row.scoreFS:SetText(L.WARDROBE_ASSIST_TAG_EQ)
            end
            row.scoreFS:Show()
            row:SetAlpha(e.included and (d.isSwap and 1.0 or 0.78) or 0.35)
            yOff = yOff + 29
        end
        row:Show()
    end
    assistScrollChild:SetHeight(math.max(30, yOff + 6))
end

SelectDrawerTab = function(tabId)
    activeTab = tabId
    if iconPickerFrame and iconPickerFrame:IsShown() then
        iconPickerFrame:Hide()
    end
    if tabId ~= "assistant" then
        lockedAssistName = nil
        lockedAssistIcon = nil
        chosenAssistIcon = nil
    end
    for id, page in pairs(tabPages) do
        if id == tabId then page:Show() else page:Hide() end
    end
    if tabId == "sets" then
        RefreshSetsTab()
    elseif tabId == "assistant" then
        RefreshAssistantTab(true)
    elseif tabId == "slots" then
        UpdateSlotSaveButtonLabels()
    end
    SyncIconButtonTextures()
    UpdateSlotOverlays()
    ApplyDrawerTheme()
end

local function BuildSetsTab(pSets)
    newSetBtn = ns.Theme.CreateThemedButton(pSets, 94, 22, L.WARDROBE_BTN_NEW_SET, function()
        ResetEditorSlots("all")
        chosenSlotIcon = DEFAULT_WARDROBE_ICON
        SelectDrawerTab("slots")
        if slotNameEB then
            slotNameEB:SetText("")
            slotNameEB:SetFocus()
        end
        UpdateSlotSaveButtonLabels()
    end)
    newSetBtn:SetPoint("TOPLEFT", pSets, "TOPLEFT", 0, -4)
    AttachTip(newSetBtn, "WARDROBE_TIP_NEW_SET_TITLE", "WARDROBE_TIP_NEW_SET_BODY")

    freezeBtn = ns.Theme.CreateThemedButton(pSets, 96, 22, L.WARDROBE_FREEZE_OFF, function()
        ns.Wardrobe.SetFrozen(not ns.Wardrobe.IsFrozen())
    end)
    freezeBtn:SetPoint("LEFT", newSetBtn, "RIGHT", 4, 0)
    AttachTip(freezeBtn, "WARDROBE_TIP_FREEZE_TITLE", "WARDROBE_TIP_FREEZE_BODY")

    local refreshBtn = ns.Theme.CreateThemedButton(pSets, 66, 22, L.WARDROBE_BTN_REFRESH, function()
        WardrobeUI.RefreshDrawer()
    end)
    refreshBtn:SetPoint("TOPRIGHT", pSets, "TOPRIGHT", 0, -4)
    pSets.refreshBtn = refreshBtn

    upgradeBanner = CreateFrame("Frame", nil, pSets, "BackdropTemplate")
    upgradeBanner:SetPoint("TOPLEFT", pSets, "TOPLEFT", 0, -32)
    upgradeBanner:SetPoint("TOPRIGHT", pSets, "TOPRIGHT", 0, -32)
    upgradeBanner:SetHeight(34)
    upgradeBanner:SetBackdrop(FLAT_BACKDROP)
    upgradeBanner:Hide()

    upgradeBannerFS = upgradeBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    upgradeBannerFS:SetPoint("LEFT", upgradeBanner, "LEFT", 6, 0)
    upgradeBannerFS:SetPoint("RIGHT", upgradeBanner, "RIGHT", -84, 0)
    upgradeBannerFS:SetJustifyH("LEFT")

    upgradeApplyBtn = ns.Theme.CreateThemedButton(upgradeBanner, 76, 20, L.WARDROBE_BTN_UPDATE, function(self)
        if self._targetSetID ~= nil then
            ns.Wardrobe.AcceptUpgradeIntoBaseSet(self._targetSetID)
        end
    end)
    upgradeApplyBtn:SetPoint("RIGHT", upgradeBanner, "RIGHT", -4, 0)

    local sScroll = CreateFrame("ScrollFrame", "MajordomoWardrobeSetsScroll", pSets, "UIPanelScrollFrameTemplate")
    sScroll:SetPoint("TOPLEFT", pSets, "TOPLEFT", 0, -36)
    sScroll:SetPoint("BOTTOMRIGHT", pSets, "BOTTOMRIGHT", -22, 30)
    pSets.scroll = sScroll

    setsScrollChild = CreateFrame("Frame", nil, sScroll)
    setsScrollChild:SetSize(DRAWER_WIDTH - 46, 200)
    sScroll:SetScrollChild(setsScrollChild)

    bankDepositBtn = ns.Theme.CreateThemedButton(pSets, DRAWER_WIDTH - 24, 24, L.WARDROBE_BTN_BANK_DEPOSIT, function()
        ns.Wardrobe.DepositUnusedSetsToBank()
    end)
    bankDepositBtn:SetPoint("BOTTOMLEFT", pSets, "BOTTOMLEFT", 0, 0)
    AttachTip(bankDepositBtn, "WARDROBE_BANK_TIP_TITLE", "WARDROBE_BANK_TIP_BODY")
end

local function BuildAssistantTab(pAssist)
    availableCriteria = ns.Wardrobe.GetAvailableCriteria()
    if (not selectedCriterion) and #availableCriteria > 0 then
        selectedCriterion = availableCriteria[1].id
    end
    local cols = 3
    local cGap = 4
    local cW = math.floor((DRAWER_WIDTH - 24 - (cols - 1) * cGap) / cols)
    for i = 1, #availableCriteria do
        local c = availableCriteria[i]
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        local cb = ns.Theme.CreateThemedButton(pAssist, cW, 20, L[c.labelKey], function()
            selectedCriterion = c.id
            chosenAssistIcon = nil
            RefreshAssistantTab(true)
            ApplyDrawerTheme()
        end)
        cb:SetPoint("TOPLEFT", pAssist, "TOPLEFT", col * (cW + cGap), -(row * 23))
        critButtons[c.id] = cb
    end

    local gridBottom = -math.ceil(#availableCriteria / cols) * 23 - 4
    assistWeightsBtn = ns.Theme.CreateThemedButton(pAssist, 68, 19, L.WARDROBE_BTN_WEIGHTS, function()
        if weightsWindow and weightsWindow:IsShown() and weightsSpecId == selectedCriterion then
            weightsWindow:Hide()
        else
            WardrobeUI.OpenWeightsWindow(selectedCriterion)
        end
    end)
    assistWeightsBtn:SetPoint("TOPRIGHT", pAssist, "TOPRIGHT", 0, gridBottom + 2)
    AttachTip(assistWeightsBtn, "WARDROBE_TIP_WEIGHTS_TITLE", "WARDROBE_TIP_WEIGHTS_BODY")

    assistTrinketBtn = ns.Theme.CreateThemedButton(pAssist, 76, 19, L.WARDROBE_TRINKET_2, function()
        argentTrinketSlot = (argentTrinketSlot == 14) and 13 or 14
        RefreshAssistantTab(true)
        ApplyDrawerTheme()
    end)
    assistTrinketBtn:SetPoint("TOPRIGHT", pAssist, "TOPRIGHT", 0, gridBottom + 2)
    AttachTip(assistTrinketBtn, "WARDROBE_TIP_TRINKET_SLOT_TITLE", "WARDROBE_TIP_TRINKET_SLOT_BODY")
    assistTrinketBtn:Hide()

    assistSummaryFS = pAssist:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    assistSummaryFS:SetPoint("TOPLEFT", pAssist, "TOPLEFT", 2, gridBottom)
    assistSummaryFS:SetPoint("RIGHT", assistWeightsBtn, "LEFT", -6, 0)
    assistSummaryFS:SetJustifyH("LEFT")
    assistSummaryFS:SetWordWrap(false)

    local listTop = gridBottom - 20
    local aScroll = CreateFrame("ScrollFrame", "MajordomoWardrobeAssistScroll", pAssist, "UIPanelScrollFrameTemplate")
    aScroll:SetPoint("TOPLEFT", pAssist, "TOPLEFT", 0, listTop)
    aScroll:SetPoint("BOTTOMRIGHT", pAssist, "BOTTOMRIGHT", -22, 82)

    assistScrollChild = CreateFrame("Frame", nil, aScroll)
    assistScrollChild:SetSize(DRAWER_WIDTH - 46, 160)
    aScroll:SetScrollChild(assistScrollChild)

    local function GatherAssistantSlots(forBlizzardSet)
        local map = {}
        local meta = ns.Wardrobe.GetCriterionMeta(selectedCriterion)
        local critIcon = GetEffectiveAssistIcon()
        local defTrigger = (meta and meta.defaultTrigger) or "none"
        if currentProposal then
            for slot, e in pairs(currentProposal.slots) do
                if e.included then
                    map[slot] = e.itemID
                elseif forBlizzardSet and (not e.isEquipped) and e.equippedItemID then
                    -- Unchecking a proposed swap on a Blizzard Base Set keeps your currently equipped item!
                    map[slot] = e.equippedItemID
                end
            end
        end
        return map, critIcon, defTrigger
    end

    assistIconBtn = CreateFrame("Button", nil, pAssist, "BackdropTemplate")
    assistIconBtn:SetSize(22, 22)
    assistIconBtn:SetPoint("BOTTOMLEFT", pAssist, "BOTTOMLEFT", 0, 54)
    assistIconBtn:SetBackdrop(FLAT_BACKDROP)
    local aIconTex = assistIconBtn:CreateTexture(nil, "ARTWORK")
    aIconTex:SetPoint("TOPLEFT", assistIconBtn, "TOPLEFT", 2, -2)
    aIconTex:SetPoint("BOTTOMRIGHT", assistIconBtn, "BOTTOMRIGHT", -2, 2)
    aIconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    assistIconBtn.tex = aIconTex
    assistIconBtn:SetScript("OnClick", function(self)
        local map = GatherAssistantSlots()
        OpenIconPicker(self, map, function(pickedIcon)
            chosenAssistIcon = pickedIcon
            SyncIconButtonTextures()
        end)
    end)
    AttachTip(assistIconBtn, "WARDROBE_TIP_ICON_TITLE", "WARDROBE_TIP_ICON_BODY")

    assistNameEB = CreateFrame("EditBox", nil, pAssist, "BackdropTemplate")
    assistNameEB:SetPoint("LEFT", assistIconBtn, "RIGHT", 4, 0)
    assistNameEB:SetPoint("BOTTOMRIGHT", pAssist, "BOTTOMRIGHT", 0, 54)
    assistNameEB:SetHeight(22)
    assistNameEB:SetBackdrop(FLAT_BACKDROP)
    assistNameEB:SetAutoFocus(false)
    assistNameEB:SetTextInsets(6, 6, 0, 0)
    assistNameEB:SetFontObject("GameFontHighlightSmall")
    assistNameEB:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    assistNameEB:SetScript("OnTextChanged", function()
        UpdateAssistSaveButtonLabels()
    end)

    assistRestoreCheck = ns.Theme.CreateThemedCheckbox(pAssist, L.WARDROBE_CHK_RESTORE_PREV, function() end)
    assistRestoreCheck:SetPoint("BOTTOMLEFT", pAssist, "BOTTOMLEFT", 0, 28)
    assistRestoreCheck:SetChecked(true)
    AttachTip(assistRestoreCheck, "WARDROBE_TIP_RESTORE_TITLE", "WARDROBE_TIP_RESTORE_BODY")

    local halfW = math.floor((DRAWER_WIDTH - 24 - 6) / 2)

    assistSaveBlizzBtn = ns.Theme.CreateThemedButton(pAssist, halfW, 24, L.WARDROBE_BTN_SAVE_BLIZZ, function()
        local name = strtrim and strtrim(assistNameEB:GetText() or "") or (assistNameEB:GetText() or "")
        local map, icon = GatherAssistantSlots(true)
        if name == "" then return end
        ns.Wardrobe.SaveAsBlizzardSet(name, icon, map, assistRestoreCheck:GetChecked(), function()
            SelectDrawerTab("sets")
        end)
    end)
    assistSaveBlizzBtn:SetPoint("BOTTOMLEFT", pAssist, "BOTTOMLEFT", 0, 0)
    AttachDynamicSaveTip(assistSaveBlizzBtn, true)

    assistSaveLayerBtn = ns.Theme.CreateThemedButton(pAssist, halfW, 24, L.WARDROBE_BTN_SAVE_LAYER, function()
        local name = strtrim and strtrim(assistNameEB:GetText() or "") or (assistNameEB:GetText() or "")
        local map, icon, defTrigger = GatherAssistantSlots()
        if name == "" then return end
        local defZones = (selectedCriterion == "argent_dawn") and ns.Wardrobe.DEFAULT_ARGENT_ZONES or nil
        ns.Wardrobe.SaveLayer({ name = name, icon = icon, trigger = defTrigger, zones = defZones, slots = map })
        SelectDrawerTab("sets")
    end)
    assistSaveLayerBtn:SetPoint("BOTTOMRIGHT", pAssist, "BOTTOMRIGHT", 0, 0)
    AttachDynamicSaveTip(assistSaveLayerBtn, false)
end

local function BuildSlotsTab(pSlots)
    local slotHintFS = pSlots:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slotHintFS:SetPoint("TOPLEFT", pSlots, "TOPLEFT", 2, -4)
    slotHintFS:SetPoint("TOPRIGHT", pSlots, "TOPRIGHT", -2, -4)
    slotHintFS:SetJustifyH("LEFT")
    slotHintFS:SetWordWrap(true)
    slotHintFS:SetText(L.WARDROBE_SLOT_EDITOR_HINT)
    pSlots.hintFS = slotHintFS

    slotStatusFS = pSlots:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    slotStatusFS:SetPoint("TOPLEFT", pSlots, "TOPLEFT", 2, -56)

    local presetDefs = {
        { mode = "all",     label = L.WARDROBE_PRESET_ALL },
        { mode = "armor",   label = L.WARDROBE_PRESET_ARMOR },
        { mode = "weapons", label = L.WARDROBE_PRESET_WEAPONS },
        { mode = "none",    label = L.WARDROBE_PRESET_NONE },
    }
    local pW = math.floor((DRAWER_WIDTH - 24 - 6) / 2)
    for i = 1, #presetDefs do
        local pd = presetDefs[i]
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local pb = ns.Theme.CreateThemedButton(pSlots, pW, 22, pd.label, function()
            ResetEditorSlots(pd.mode)
            UpdateSlotOverlays()
        end)
        pb:SetPoint("TOPLEFT", pSlots, "TOPLEFT", col * (pW + 6), -82 - row * 26)
        slotPresetBtns[#slotPresetBtns + 1] = pb
    end

    local function GatherWornEditorSlots()
        local map = {}
        if type(GetInventoryItemID) == "function" then
            for _, s in ipairs(ns.Wardrobe.ALL_SLOTS) do
                if editorSlots[s] then
                    local id = GetInventoryItemID("player", s)
                    map[s] = id or ns.Wardrobe.EMPTY_TOKEN
                end
            end
        end
        return map
    end

    slotIconBtn = CreateFrame("Button", nil, pSlots, "BackdropTemplate")
    slotIconBtn:SetSize(22, 22)
    slotIconBtn:SetPoint("TOPLEFT", pSlots, "TOPLEFT", 0, -148)
    slotIconBtn:SetBackdrop(FLAT_BACKDROP)
    local sIconTex = slotIconBtn:CreateTexture(nil, "ARTWORK")
    sIconTex:SetPoint("TOPLEFT", slotIconBtn, "TOPLEFT", 2, -2)
    sIconTex:SetPoint("BOTTOMRIGHT", slotIconBtn, "BOTTOMRIGHT", -2, 2)
    sIconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    slotIconBtn.tex = sIconTex
    slotIconBtn:SetScript("OnClick", function(self)
        OpenIconPicker(self, GatherWornEditorSlots(), function(pickedIcon)
            chosenSlotIcon = pickedIcon
            SyncIconButtonTextures()
        end)
    end)
    AttachTip(slotIconBtn, "WARDROBE_TIP_ICON_TITLE", "WARDROBE_TIP_ICON_BODY")

    slotNameEB = CreateFrame("EditBox", nil, pSlots, "BackdropTemplate")
    slotNameEB:SetPoint("LEFT", slotIconBtn, "RIGHT", 4, 0)
    slotNameEB:SetPoint("TOPRIGHT", pSlots, "TOPRIGHT", 0, -148)
    slotNameEB:SetHeight(22)
    slotNameEB:SetBackdrop(FLAT_BACKDROP)
    slotNameEB:SetAutoFocus(false)
    slotNameEB:SetTextInsets(6, 6, 0, 0)
    slotNameEB:SetFontObject("GameFontHighlightSmall")
    slotNameEB:SetText("Custom Set")
    slotNameEB:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    slotNameEB:SetScript("OnTextChanged", function()
        UpdateSlotSaveButtonLabels()
    end)

    slotSaveBlizzBtn = ns.Theme.CreateThemedButton(pSlots, pW, 24, L.WARDROBE_BTN_SAVE_BLIZZ, function()
        local name = strtrim and strtrim(slotNameEB:GetText() or "") or (slotNameEB:GetText() or "")
        if name == "" then return end
        ns.Wardrobe.SaveAsBlizzardSet(name, chosenSlotIcon or DEFAULT_WARDROBE_ICON, GatherWornEditorSlots(), false, function()
            SelectDrawerTab("sets")
        end)
    end)
    slotSaveBlizzBtn:SetPoint("TOPLEFT", pSlots, "TOPLEFT", 0, -180)
    AttachDynamicSaveTip(slotSaveBlizzBtn, true)

    slotSaveLayerBtn = ns.Theme.CreateThemedButton(pSlots, pW, 24, L.WARDROBE_BTN_SAVE_LAYER, function()
        local name = strtrim and strtrim(slotNameEB:GetText() or "") or (slotNameEB:GetText() or "")
        if name == "" then return end
        ns.Wardrobe.SaveLayer({ name = name, icon = chosenSlotIcon or DEFAULT_WARDROBE_ICON, trigger = "none", slots = GatherWornEditorSlots() })
        SelectDrawerTab("sets")
    end)
    slotSaveLayerBtn:SetPoint("TOPRIGHT", pSlots, "TOPRIGHT", 0, -180)
    AttachDynamicSaveTip(slotSaveLayerBtn, false)
end

local function EnsureDrawer()
    if drawerFrame or not CharacterFrame or type(CreateFrame) ~= "function" then
        return drawerFrame
    end

    local f = CreateFrame("Frame", "MajordomoWardrobeDrawer", CharacterFrame, "BackdropTemplate")
    local initW, initH = GetDrawerWidth(), GetDrawerHeight()
    f:SetSize(initW, initH)
    f:SetPoint("TOPLEFT", CharacterFrame, "TOPRIGHT", 4, 0)
    f:SetFrameStrata("HIGH")
    f:SetResizable(true)
    f:SetClampedToScreen(true)
    if f.SetResizeBounds then
        pcall(f.SetResizeBounds, f, DRAWER_MIN_W, DRAWER_MIN_H, DRAWER_MAX_W, DRAWER_MAX_H)
    elseif f.SetMinResize and f.SetMaxResize then
        pcall(f.SetMinResize, f, DRAWER_MIN_W, DRAWER_MIN_H)
        pcall(f.SetMaxResize, f, DRAWER_MAX_W, DRAWER_MAX_H)
    end
    f:SetScript("OnSizeChanged", function(_, width)
        LayoutDrawerContents(width)
    end)
    f:Hide()
    f:SetScript("OnHide", function()
        UpdateSlotOverlays()
        if charToggleBtn then ns.Theme.PaintThemedButton(charToggleBtn, false, false) end
    end)

    -- Windows-style bottom-right resize grip (6-dot diagonal triangle, theme-aware)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
    if f.GetFrameLevel and grip.SetFrameLevel then
        grip:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
    end
    grip.dots = {}
    local dotCoords = {
        { -2,  2 }, { -6,  2 }, { -10, 2 },
        { -2,  6 }, { -6,  6 },
        { -2, 10 },
    }
    for i = 1, #dotCoords do
        local dot = grip:CreateTexture(nil, "OVERLAY")
        dot:SetSize(2, 2)
        dot:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", dotCoords[i][1], dotCoords[i][2])
        grip.dots[#grip.dots + 1] = dot
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and f.StartSizing then
            f:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function()
        if f.StopMovingOrSizing then
            f:StopMovingOrSizing()
        end
        local wdb = ns.Wardrobe and ns.Wardrobe.GetDB and ns.Wardrobe.GetDB()
        if wdb and f.GetWidth and f.GetHeight then
            wdb.drawerW = math.max(DRAWER_MIN_W, math.min(DRAWER_MAX_W, math.floor(f:GetWidth() + 0.5)))
            wdb.drawerH = math.max(DRAWER_MIN_H, math.min(DRAWER_MAX_H, math.floor(f:GetHeight() + 0.5)))
        end
        LayoutDrawerContents(f:GetWidth())
    end)
    grip:SetScript("OnEnter", function(self)
        self._hovered = true
        local p = (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette()
        if p then PaintResizeGrip(p, true) end
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.WARDROBE_RESIZE_TIP)
            GameTooltip:Show()
        end
    end)
    grip:SetScript("OnLeave", function(self)
        self._hovered = false
        local p = (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette()
        if p then PaintResizeGrip(p, false) end
        if GameTooltip then GameTooltip:Hide() end
    end)
    drawerResizeGrip = grip

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    titleFS:SetText(L.WARDROBE_DRAWER_TITLE)
    f.titleFS = titleFS

    local closeBtn = ns.Theme.CreateThemedButton(f, 20, 20, "x", function() f:Hide() end)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    f.closeBtn = closeBtn

    -- 3 Top Tabs
    local tabSpecs = {
        { id = "sets",      label = L.WARDROBE_TAB_SETS },
        { id = "assistant", label = L.WARDROBE_TAB_ASSIST },
        { id = "slots",     label = L.WARDROBE_TAB_SLOTS },
    }
    local tabW = math.floor((DRAWER_WIDTH - 24 - 8) / 3)
    for i = 1, #tabSpecs do
        local sp = tabSpecs[i]
        local tb = ns.Theme.CreateThemedButton(f, tabW, 22, sp.label, function()
            SelectDrawerTab(sp.id)
        end)
        tb:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * (tabW + 4), -34)
        tabButtons[sp.id] = tb

        local pg = CreateFrame("Frame", nil, f)
        pg:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -62)
        pg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 20)
        pg:Hide()
        tabPages[sp.id] = pg
    end

    BuildSetsTab(tabPages.sets)
    BuildAssistantTab(tabPages.assistant)
    BuildSlotsTab(tabPages.slots)

    drawerFrame = f
    LayoutDrawerContents(initW)
    SelectDrawerTab("sets")
    return f
end

local function RaiseCharToggleButton(btn)
    if not (btn and btn.SetFrameLevel and CharacterFrame) then
        return
    end
    local lvl = (CharacterFrame.GetFrameLevel and CharacterFrame:GetFrameLevel() or 1) + 12
    local candidates = {
        CharacterFrame.NineSlice,
        CharacterFrame.TitleContainer,
        CharacterFrame.CloseButton,
        _G.CharacterFrameCloseButton,
    }
    for i = 1, #candidates do
        local f = candidates[i]
        if f and type(f.GetFrameLevel) == "function" then
            local fl = f:GetFrameLevel()
            if type(fl) == "number" and (fl + 5) > lvl then
                lvl = fl + 5
            end
        end
    end
    btn:SetFrameLevel(lvl)
end

local function EnsureCharacterToggleButton()
    if charToggleBtn then
        RaiseCharToggleButton(charToggleBtn)
        ns.Theme.PaintThemedButton(charToggleBtn, (drawerFrame and drawerFrame:IsShown()) and true or false, false)
        return charToggleBtn
    end
    if not CharacterFrame or type(CreateFrame) ~= "function" then
        return nil
    end
    local btn
    btn = ns.Theme.CreateThemedButton(CharacterFrame, 84, 20, L.LABEL_WARDROBE, function()
        local d = EnsureDrawer()
        if not d then return end
        if d:IsShown() then
            d:Hide()
        else
            d:Show()
            WardrobeUI.RefreshDrawer()
        end
        ns.Theme.PaintThemedButton(btn, d:IsShown(), false)
    end)
    btn:SetPoint("TOPRIGHT", CharacterFrame, "TOPRIGHT", -30, -2)
    RaiseCharToggleButton(btn)
    ns.Theme.PaintThemedButton(btn, false, false)
    charToggleBtn = btn
    return btn
end

-- =============================================================================
-- BankFrame Butler Button (Deposit Unused Gear Sets)
-- =============================================================================

local function UpdateBankWardrobeButton()
    local bOpen = ns.ShoppingList and ns.ShoppingList.IsBankOpen and ns.ShoppingList.IsBankOpen()
    if not bOpen or not BankFrame or not ns.Wardrobe.IsEnabled() then
        if bankWardrobeBtn then bankWardrobeBtn:Hide() end
        return
    end
    if not bankWardrobeBtn and type(CreateFrame) == "function" then
        local btn = ns.Theme.CreateThemedButton(BankFrame, 142, 24, L.WARDROBE_BTN_BANK_SHORT, function()
            ns.Wardrobe.DepositUnusedSetsToBank()
        end)
        btn:SetPoint("TOPLEFT", BankFrame, "BOTTOMLEFT", 2, -2)
        if BankFrame.GetFrameLevel and btn.SetFrameLevel then
            btn:SetFrameLevel((BankFrame:GetFrameLevel() or 1) + 10)
        end
        btn:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L.WARDROBE_BANK_TIP_TITLE)
                GameTooltip:AddLine(L.WARDROBE_BANK_TIP_BODY, 0.85, 0.90, 0.96, true)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        bankWardrobeBtn = btn
    end
    if bankWardrobeBtn then
        ns.Theme.PaintThemedButton(bankWardrobeBtn, false, false)
        bankWardrobeBtn:Show()
    end
end

function WardrobeUI.RefreshDrawer()
    if not (drawerFrame and drawerFrame:IsShown()) then
        return
    end
    if activeTab == "sets" then
        RefreshSetsTab()
    elseif activeTab == "assistant" then
        RefreshAssistantTab(true)
    end
    UpdateSlotOverlays()
    ApplyDrawerTheme()
end

function WardrobeUI.OpenDrawer(tabId)
    if CharacterFrame and type(ToggleCharacter) == "function" and (not CharacterFrame:IsShown()) then
        pcall(ToggleCharacter, "PaperDollFrame")
    end
    local d = EnsureDrawer()
    if d then
        d:Show()
        if tabId then
            SelectDrawerTab(tabId)
        else
            WardrobeUI.RefreshDrawer()
        end
    end
end

function WardrobeUI.HandleSlashCommand(arg)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))
    if sub == "weights" or sub == "stats" then
        WardrobeUI.OpenWeightsWindow()
        return
    end
    if sub == "freeze" then
        ns.Wardrobe.SetFrozen(not ns.Wardrobe.IsFrozen())
        ns.Print(ns.Wardrobe.IsFrozen() and L.WARDROBE_AUTO_PAUSED or L.WARDROBE_AUTO_RESUMED)
        return
    end
    if sub == "deposit" then
        ns.Wardrobe.DepositUnusedSetsToBank()
        return
    end
    if sub == "toggle" then
        local nextState = not ns.Wardrobe.IsEnabled()
        ns.Wardrobe.SetEnabled(nextState)
        ns.Print(nextState and L.WARDROBE_BTN_ON or L.WARDROBE_BTN_OFF)
        return
    end
    if sub ~= "" then
        -- Try equipping a Blizzard set by name (case-insensitive)
        local sets = ns.Wardrobe.GetBaseSets()
        for i = 1, #sets do
            if string.lower(sets[i].name) == sub then
                ns.Wardrobe.EquipBaseSet(sets[i].setID)
                return
            end
        end
    end
    WardrobeUI.OpenDrawer()
end

function WardrobeUI.Init()
    if initialized then return end
    initialized = true

    EnsureCharacterToggleButton()
    if CharacterFrame and CharacterFrame.HookScript then
        CharacterFrame:HookScript("OnShow", function()
            EnsureCharacterToggleButton()
            if drawerFrame and drawerFrame:IsShown() then
                WardrobeUI.RefreshDrawer()
            end
        end)
        CharacterFrame:HookScript("OnHide", function()
            UpdateSlotOverlays()
        end)
    end

    if ns.Wardrobe and ns.Wardrobe.RegisterListener then
        ns.Wardrobe.RegisterListener(function()
            WardrobeUI.RefreshDrawer()
            if weightsWindow and weightsWindow:IsShown() then
                RefreshWeightsWindow()
            end
        end)
    end
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(function()
            if charToggleBtn then
                RaiseCharToggleButton(charToggleBtn)
                ns.Theme.PaintThemedButton(charToggleBtn, (drawerFrame and drawerFrame:IsShown()) and true or false, false)
            end
            ApplyDrawerTheme()
            ApplyWeightsWindowTheme()
            UpdateBankWardrobeButton()
        end)
    end

    local f = CreateFrame("Frame")
    f:RegisterEvent("BANKFRAME_OPENED")
    f:RegisterEvent("BANKFRAME_CLOSED")
    f:SetScript("OnEvent", function(_, event)
        if event == "BANKFRAME_OPENED" then
            if C_Timer and C_Timer.After then
                C_Timer.After(0.22, function()
                    UpdateBankWardrobeButton()
                    WardrobeUI.RefreshDrawer()
                end)
            else
                UpdateBankWardrobeButton()
                WardrobeUI.RefreshDrawer()
            end
        elseif event == "BANKFRAME_CLOSED" then
            if bankWardrobeBtn then bankWardrobeBtn:Hide() end
            WardrobeUI.RefreshDrawer()
        end
    end)
end
