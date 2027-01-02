local _, ns = ...
local L = ns.L

local LayoutMode = {}
ns.LayoutMode = LayoutMode

local SNAP_GRID_SIZE = 16
local GRID_STEP = 32
local TOAST_W = 310
local TOAST_H = 62

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local active = false
local controlBar = nil
local snapBtn = nil
local gridBtn = nil
local resetAllBtn = nil
local doneBtn = nil
local gridOverlay = nil
local anchorBoxes = {} -- { full = frame, mini = frame, toast = frame }

function LayoutMode.SnapValue(val, gridSize, enabled)
    if type(val) ~= "number" then
        return 0
    end
    local rounded = math.floor(val + 0.5)
    if not enabled then
        return rounded
    end
    local step = (type(gridSize) == "number" and gridSize > 1) and gridSize or SNAP_GRID_SIZE
    return math.floor((rounded / step) + 0.5) * step
end

function LayoutMode.IsSnapEnabled()
    if ns.db and ns.db.ui and ns.db.ui.snapToGrid == false then
        return false
    end
    return true
end

function LayoutMode.IsGridShown()
    return (ns.db and ns.db.ui and ns.db.ui.showGrid) and true or false
end

function LayoutMode.IsActive()
    return active
end

local function EnsureGridOverlay()
    if gridOverlay then
        return gridOverlay
    end
    local g = CreateFrame("Frame", "MajordomoLayoutGridOverlay", UIParent)
    g:SetAllPoints(UIParent)
    g:SetFrameStrata("BACKGROUND")
    g:SetFrameLevel(1)
    g:EnableMouse(false)

    local uiW = math.floor((UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1920)
    local uiH = math.floor((UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 1080)
    local cx = math.floor(uiW / 2)
    local cy = math.floor(uiH / 2)

    local function MakeLine(isVertical, offset, isCenter)
        local tex = g:CreateTexture(nil, "BACKGROUND")
        if isCenter then
            tex:SetColorTexture(0.35, 0.72, 1.0, 0.42)
        else
            tex:SetColorTexture(0.55, 0.70, 0.90, 0.14)
        end
        if isVertical then
            tex:SetWidth(1)
            tex:SetPoint("TOP", g, "TOP", offset, 0)
            tex:SetPoint("BOTTOM", g, "BOTTOM", offset, 0)
        else
            tex:SetHeight(1)
            tex:SetPoint("LEFT", g, "LEFT", 0, offset)
            tex:SetPoint("RIGHT", g, "RIGHT", 0, offset)
        end
    end

    MakeLine(true, 0, true)
    MakeLine(false, 0, true)

    local maxStepsX = math.min(36, math.floor(cx / GRID_STEP))
    for i = 1, maxStepsX do
        MakeLine(true, i * GRID_STEP, false)
        MakeLine(true, -i * GRID_STEP, false)
    end
    local maxStepsY = math.min(22, math.floor(cy / GRID_STEP))
    for i = 1, maxStepsY do
        MakeLine(false, i * GRID_STEP, false)
        MakeLine(false, -i * GRID_STEP, false)
    end

    g:Hide()
    gridOverlay = g
    return g
end

local function UpdateGridVisibility()
    if not active then
        if gridOverlay then
            gridOverlay:Hide()
        end
        return
    end
    local g = EnsureGridOverlay()
    if LayoutMode.IsGridShown() then
        g:Show()
    else
        g:Hide()
    end
end

local function GetAnchorSpecs()
    local fullW, fullH = 256, 280
    if ns.UI and ns.UI.GetFullDimensions then
        fullW, fullH = ns.UI.GetFullDimensions()
    end
    local miniW, miniH = 190, 46
    if ns.UI and ns.UI.GetMiniDimensions then
        miniW, miniH = ns.UI.GetMiniDimensions()
    end
    local gridW, gridH = 96, 36
    if ns.DispelGrid and ns.DispelGrid.GetDimensions then
        gridW, gridH = ns.DispelGrid.GetDimensions()
    end

    return {
        {
            id = "full",
            label = L.LAYOUT_ANCHOR_FULL,
            width = math.max(120, fullW),
            height = math.max(80, fullH),
            getPos = function()
                return ns.db and ns.db.ui and ns.db.ui.fullPos
                    or { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
            end,
            setPos = function(pos)
                if ns.db and ns.db.ui then
                    ns.db.ui.fullPos = pos
                    if ns.UI and ns.UI.ApplyImportedLayout then
                        ns.UI.ApplyImportedLayout()
                    end
                end
            end,
            defaultPos = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 },
        },
        {
            id = "mini",
            label = L.LAYOUT_ANCHOR_MINI,
            width = math.max(96, miniW),
            height = math.max(36, miniH),
            getPos = function()
                return ns.db and ns.db.ui and ns.db.ui.miniPos
                    or { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
            end,
            setPos = function(pos)
                if ns.db and ns.db.ui then
                    ns.db.ui.miniPos = pos
                    if ns.UI and ns.UI.ApplyImportedLayout then
                        ns.UI.ApplyImportedLayout()
                    end
                end
            end,
            defaultPos = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 },
        },
        {
            id = "toast",
            label = L.LAYOUT_ANCHOR_TOAST,
            width = TOAST_W,
            height = TOAST_H,
            getPos = function()
                return ns.db and ns.db.reagents and ns.db.reagents.toastPos
                    or { point = "TOP", relativePoint = "TOP", x = 0, y = -180 }
            end,
            setPos = function(pos)
                if ns.db and ns.db.reagents then
                    ns.db.reagents.toastPos = pos
                    if ns.ReagentManager and ns.ReagentManager.RestoreToastPosition then
                        ns.ReagentManager.RestoreToastPosition()
                    end
                end
            end,
            defaultPos = { point = "TOP", relativePoint = "TOP", x = 0, y = -180 },
        },
        {
            id = "dispelGrid",
            label = L.LAYOUT_ANCHOR_DISPEL_GRID,
            width = math.max(116, gridW),
            height = math.max(38, gridH),
            getPos = function()
                return ns.db and ns.db.alerts and ns.db.alerts.dispelGridPos
                    or { point = "CENTER", relativePoint = "CENTER", x = -220, y = -80 }
            end,
            setPos = function(pos)
                if ns.db and ns.db.alerts then
                    ns.db.alerts.dispelGridPos = pos
                    if ns.DispelGrid and ns.DispelGrid.RestorePosition then
                        ns.DispelGrid.RestorePosition()
                    end
                end
            end,
            defaultPos = { point = "CENTER", relativePoint = "CENTER", x = -220, y = -80 },
        },
    }
end

local function SyncBoxFromPos(box, spec)
    local pos = spec.getPos()
    box:SetSize(spec.width, spec.height)
    box:ClearAllPoints()
    box:SetPoint(pos.point or "CENTER", UIParent, pos.relativePoint or pos.point or "CENTER", pos.x or 0, pos.y or 0)
    box.coordsFS:SetText(string.format("%d, %d", pos.x or 0, pos.y or 0))
end

local function EnsureAnchorBox(spec)
    local existing = anchorBoxes[spec.id]
    if existing then
        existing._mdSpec = spec
        return existing
    end

    local box = CreateFrame("Frame", "MajordomoLayoutBox_" .. spec.id, UIParent, "BackdropTemplate")
    box:SetFrameStrata("DIALOG")
    box:SetFrameLevel(40)
    box:SetBackdrop(FLAT_BACKDROP)
    box:SetBackdropColor(0.14, 0.42, 0.78, 0.34)
    box:SetBackdropBorderColor(0.36, 0.76, 1.00, 0.96)
    box:SetMovable(true)
    box:EnableMouse(true)
    box:SetClampedToScreen(true)
    box:RegisterForDrag("LeftButton")
    box._mdSpec = spec

    local labelFS = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    labelFS:SetPoint("CENTER", box, "CENTER", 0, 6)
    labelFS:SetText(spec.label)
    box.labelFS = labelFS

    local coordsFS = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    coordsFS:SetPoint("TOP", labelFS, "BOTTOM", 0, -2)
    coordsFS:SetTextColor(0.82, 0.92, 1.0)
    box.coordsFS = coordsFS

    local resetBtn = ns.Theme.CreateThemedButton(box, 48, 18, L.BTN_RESET_LAYOUT, function()
        local curSpec = box._mdSpec
        local d = curSpec.defaultPos
        local copy = { point = d.point, relativePoint = d.relativePoint, x = d.x, y = d.y }
        curSpec.setPos(copy)
        SyncBoxFromPos(box, curSpec)
    end)
    resetBtn:SetPoint("TOPRIGHT", box, "TOPRIGHT", -4, -4)
    box.resetBtn = resetBtn

    box:SetScript("OnDragStart", function(self)
        if ns.IsInCombat and ns.IsInCombat() then
            return
        end
        self:StartMoving()
    end)

    box:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local curSpec = self._mdSpec
        local point, _, relPoint, x, y = self:GetPoint(1)
        if point then
            local snap = LayoutMode.IsSnapEnabled()
            local sx = LayoutMode.SnapValue(x or 0, SNAP_GRID_SIZE, snap)
            local sy = LayoutMode.SnapValue(y or 0, SNAP_GRID_SIZE, snap)
            local pos = {
                point = point,
                relativePoint = relPoint or point,
                x = sx,
                y = sy,
            }
            curSpec.setPos(pos)
            SyncBoxFromPos(self, curSpec)
        end
    end)

    box:Hide()
    anchorBoxes[spec.id] = box
    return box
end

local function RefreshControlBarButtons()
    if not controlBar then
        return
    end
    ns.Theme.PaintThemedButton(snapBtn, LayoutMode.IsSnapEnabled(), false)
    ns.Theme.PaintThemedButton(gridBtn, LayoutMode.IsGridShown(), false)
    ns.Theme.PaintThemedButton(resetAllBtn, false, false)
    ns.Theme.PaintThemedButton(doneBtn, true, false)
end

local function EnsureControlBar()
    if controlBar then
        return controlBar
    end
    local f = CreateFrame("Frame", "MajordomoLayoutControlBar", UIParent, "BackdropTemplate")
    f:SetSize(560, 44)
    f:SetPoint("TOP", UIParent, "TOP", 0, -24)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetFrameLevel(50)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:EnableKeyboard(false)
    f:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then
            LayoutMode.Exit()
        end
    end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("LEFT", f, "LEFT", 14, 0)
    title:SetText(L.LAYOUT_BAR_TITLE)
    f.titleFS = title

    doneBtn = ns.Theme.CreateThemedButton(f, 76, 24, L.BTN_DONE, function()
        LayoutMode.Exit()
    end)
    doneBtn:SetPoint("RIGHT", f, "RIGHT", -10, 0)

    resetAllBtn = ns.Theme.CreateThemedButton(f, 108, 24, L.BTN_LAYOUT_RESET_ALL, function()
        local specs = GetAnchorSpecs()
        for i = 1, #specs do
            local sp = specs[i]
            local d = sp.defaultPos
            sp.setPos({ point = d.point, relativePoint = d.relativePoint, x = d.x, y = d.y })
            if anchorBoxes[sp.id] then
                SyncBoxFromPos(anchorBoxes[sp.id], sp)
            end
        end
        ns.Print(L.LAYOUT_POSITIONS_RESET)
    end)
    resetAllBtn:SetPoint("RIGHT", doneBtn, "LEFT", -6, 0)

    gridBtn = ns.Theme.CreateThemedButton(f, 70, 24, L.BTN_LAYOUT_GRID, function()
        if ns.db and ns.db.ui then
            ns.db.ui.showGrid = not LayoutMode.IsGridShown()
        end
        UpdateGridVisibility()
        RefreshControlBarButtons()
    end)
    gridBtn:SetPoint("RIGHT", resetAllBtn, "LEFT", -6, 0)

    snapBtn = ns.Theme.CreateThemedButton(f, 80, 24, L.BTN_LAYOUT_SNAP, function()
        if ns.db and ns.db.ui then
            ns.db.ui.snapToGrid = not LayoutMode.IsSnapEnabled()
        end
        RefreshControlBarButtons()
    end)
    snapBtn:SetPoint("RIGHT", gridBtn, "LEFT", -6, 0)

    f:Hide()
    controlBar = f
    return f
end

local function ApplyControlBarTheme()
    if not controlBar then
        return
    end
    local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
    if ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(controlBar, { isPopup = true })
    end
    if p then
        controlBar.titleFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        ns.Theme.ApplyFont(controlBar.titleFS, 12)
    end
    RefreshControlBarButtons()
    for _, box in pairs(anchorBoxes) do
        if box.resetBtn then
            ns.Theme.PaintThemedButton(box.resetBtn, false, false)
        end
    end
end

function LayoutMode.Enter()
    if active then
        return
    end
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    if ns.KeybindMode and ns.KeybindMode.IsActive and ns.KeybindMode.IsActive() then
        ns.KeybindMode.Exit()
    end

    local bar = EnsureControlBar()
    active = true
    if ns.FlyoutMenu and ns.FlyoutMenu.SetPaused then
        ns.FlyoutMenu.SetPaused(true)
    end
    ApplyControlBarTheme()
    bar:Show()
    bar:EnableKeyboard(true)
    if bar.SetPropagateKeyboardInput then
        pcall(bar.SetPropagateKeyboardInput, bar, false)
    end

    UpdateGridVisibility()

    local specs = GetAnchorSpecs()
    for i = 1, #specs do
        local sp = specs[i]
        local box = EnsureAnchorBox(sp)
        SyncBoxFromPos(box, sp)
        box:Show()
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function LayoutMode.Exit()
    if not active then
        return
    end
    active = false
    if ns.FlyoutMenu and ns.FlyoutMenu.SetPaused then
        ns.FlyoutMenu.SetPaused(false)
    end
    if ns.FlyoutMenu and ns.FlyoutMenu.RelayoutAll then
        ns.FlyoutMenu.RelayoutAll()
    end
    if controlBar then
        controlBar:EnableKeyboard(false)
        controlBar:Hide()
    end
    if gridOverlay then
        gridOverlay:Hide()
    end
    for _, box in pairs(anchorBoxes) do
        box:Hide()
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function LayoutMode.Toggle()
    if active then
        LayoutMode.Exit()
    else
        LayoutMode.Enter()
    end
end

function LayoutMode.Init()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyControlBarTheme)
    end
end
