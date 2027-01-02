local _, ns = ...
local L = ns.L

local DispelGrid = {}
ns.DispelGrid = DispelGrid

local SIZE_MIN = 18
local SIZE_MAX = 36
local SIZE_DEFAULT = 24
local OPACITY_MIN = 15
local OPACITY_MAX = 100
local OPACITY_DEFAULT = 35
local GRID_GAP = 3
local GRID_COLS = 5
local MAX_UNITS = 40

DispelGrid.LIMITS = {
    sizeMin = SIZE_MIN,
    sizeMax = SIZE_MAX,
    sizeDefault = SIZE_DEFAULT,
    opacityMin = OPACITY_MIN,
    opacityMax = OPACITY_MAX,
    opacityDefault = OPACITY_DEFAULT,
}

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local DEBUFF_FILL_COLORS = {
    Poison = { 0.16, 0.72, 0.26, 0.96 },
    Disease = { 0.80, 0.58, 0.14, 0.96 },
    Curse = { 0.64, 0.28, 0.90, 0.96 },
    Magic = { 0.20, 0.60, 0.96, 0.96 },
    Dispellable = { 0.88, 0.24, 0.24, 0.96 },
}

local DEBUFF_BORDER_COLORS = {
    Poison = { 0.34, 1.00, 0.44, 1.00 },
    Disease = { 1.00, 0.82, 0.30, 1.00 },
    Curse = { 0.88, 0.54, 1.00, 1.00 },
    Magic = { 0.46, 0.84, 1.00, 1.00 },
    Dispellable = { 1.00, 0.42, 0.42, 1.00 },
}

local DEBUFF_FILL_RGB = {
    Poison = { r = 0.16, g = 0.72, b = 0.26 },
    Disease = { r = 0.80, g = 0.58, b = 0.14 },
    Curse = { r = 0.64, g = 0.28, b = 0.90 },
    Magic = { r = 0.20, g = 0.60, b = 0.96 },
    None = { r = 0.88, g = 0.24, b = 0.24 },
}

local DEBUFF_BORDER_RGB = {
    Poison = { r = 0.34, g = 1.00, b = 0.44 },
    Disease = { r = 1.00, g = 0.82, b = 0.30 },
    Curse = { r = 0.88, g = 0.54, b = 1.00 },
    Magic = { r = 0.46, g = 0.84, b = 1.00 },
    None = { r = 1.00, g = 0.42, b = 0.42 },
}

local FALLBACK_CLASS_COLORS = {
    WARRIOR = { 0.78, 0.61, 0.43 },
    PALADIN = { 0.96, 0.55, 0.73 },
    HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1.00, 0.96, 0.41 },
    PRIEST = { 1.00, 1.00, 1.00 },
    SHAMAN = { 0.00, 0.44, 0.87 },
    MAGE = { 0.25, 0.78, 0.92 },
    WARLOCK = { 0.53, 0.53, 0.93 },
    DRUID = { 1.00, 0.49, 0.04 },
}

local container = nil
local cells = {}        -- [1..40] = SecureActionButtonTemplate button
local cellByUnit = {}   -- [unit] = button
local activeUnits = {}  -- ordered list of unit tokens currently bound
local activePlan = nil
local pendingRebuild = false

local function ClampInt(val, minVal, maxVal, fallback)
    local n = tonumber(val)
    if not n then
        return fallback
    end
    n = math.floor(n + 0.5)
    if n < minVal then
        return minVal
    elseif n > maxVal then
        return maxVal
    end
    return n
end

local function GetAlertsDB()
    return ns.db and ns.db.alerts or nil
end

local function FirstKnown(knownFn, spellIds)
    for i = 1, #spellIds do
        if knownFn(spellIds[i]) then
            return spellIds[i]
        end
    end
    return nil
end

-- Pure, headless-testable click-binding planner per class.
-- Returns: { left, leftTypes, right, rightTypes, ctrlLeft, ctrlLeftUnit, hasAny }
function DispelGrid.BuildClickPlan(classFile, knownFn)
    knownFn = knownFn or (ns.SpellUtil and ns.SpellUtil.IsSpellKnownSafe)
    local plan = {
        left = nil,
        leftTypes = {},
        right = nil,
        rightTypes = {},
        ctrlLeft = nil,
        ctrlLeftUnit = nil,
        hasAny = false,
    }
    if type(classFile) ~= "string" or type(knownFn) ~= "function" then
        return plan
    end

    if classFile == "SHAMAN" then
        plan.left = FirstKnown(knownFn, { 526 })      -- Cure Poison
        if plan.left then
            plan.leftTypes.Poison = true
        end
        plan.right = FirstKnown(knownFn, { 2870 })    -- Cure Disease
        if plan.right then
            plan.rightTypes.Disease = true
        end
        plan.ctrlLeft = FirstKnown(knownFn, { 8012, 370 }) -- Purge (Rank 2 / Rank 1)
        if plan.ctrlLeft then
            plan.ctrlLeftUnit = "target"
        end
    elseif classFile == "DRUID" then
        plan.left = FirstKnown(knownFn, { 2893, 8946 }) -- Abolish Poison / Cure Poison
        if plan.left then
            plan.leftTypes.Poison = true
        end
        plan.right = FirstKnown(knownFn, { 2782 })      -- Remove Curse
        if plan.right then
            plan.rightTypes.Curse = true
        end
    elseif classFile == "PALADIN" then
        local cleanse = FirstKnown(knownFn, { 4987 })   -- Cleanse (Poison, Disease, Magic)
        if cleanse then
            plan.left = cleanse
            plan.leftTypes.Poison = true
            plan.leftTypes.Disease = true
            plan.leftTypes.Magic = true
        else
            local purify = FirstKnown(knownFn, { 1152 }) -- Purify (Poison, Disease)
            if purify then
                plan.left = purify
                plan.leftTypes.Poison = true
                plan.leftTypes.Disease = true
            end
        end
    elseif classFile == "MAGE" then
        plan.left = FirstKnown(knownFn, { 475 })        -- Remove Lesser Curse
        if plan.left then
            plan.leftTypes.Curse = true
        end
    elseif classFile == "PRIEST" then
        plan.left = FirstKnown(knownFn, { 988, 527 })   -- Dispel Magic (R2 / R1)
        if plan.left then
            plan.leftTypes.Magic = true
            plan.ctrlLeft = plan.left                   -- Offensive Dispel Magic on target
            plan.ctrlLeftUnit = "target"
        end
        plan.right = FirstKnown(knownFn, { 552, 528 })  -- Abolish Disease / Cure Disease
        if plan.right then
            plan.rightTypes.Disease = true
        end
    end

    plan.hasAny = (plan.left ~= nil or plan.right ~= nil)
    return plan
end

function DispelGrid.IsEnabled()
    local adb = GetAlertsDB()
    if adb and adb.dispelGridEnabled == false then
        return false
    end
    return true
end

function DispelGrid.GetCellSize()
    local adb = GetAlertsDB()
    return ClampInt(adb and adb.dispelGridSize, SIZE_MIN, SIZE_MAX, SIZE_DEFAULT)
end

function DispelGrid.GetIdleOpacity()
    local adb = GetAlertsDB()
    return ClampInt(adb and adb.dispelGridIdleOpacity, OPACITY_MIN, OPACITY_MAX, OPACITY_DEFAULT)
end

function DispelGrid.HasPendingRebuild()
    return pendingRebuild
end

local function CollectRosterUnits()
    local units = {}
    if IsInRaid and IsInRaid() then
        local count = math.min(MAX_UNITS, (GetNumGroupMembers and GetNumGroupMembers()) or 0)
        for i = 1, count do
            units[#units + 1] = "raid" .. i
        end
    elseif IsInGroup and IsInGroup() then
        units[#units + 1] = "player"
        local count = math.min(4, (GetNumSubgroupMembers and GetNumSubgroupMembers()) or 0)
        for i = 1, count do
            units[#units + 1] = "party" .. i
        end
    else
        units[#units + 1] = "player"
    end
    return units
end

function DispelGrid.GetDimensions()
    local sz = DispelGrid.GetCellSize()
    local count = math.max(1, #activeUnits)
    local cols = math.min(GRID_COLS, count)
    local rows = math.ceil(count / GRID_COLS)
    local w = cols * sz + math.max(0, cols - 1) * GRID_GAP + 6
    local h = rows * sz + math.max(0, rows - 1) * GRID_GAP + 6
    return w, h
end

local function GetPosDB()
    local adb = GetAlertsDB()
    if not adb then
        return { point = "CENTER", relativePoint = "CENTER", x = -220, y = -80 }
    end
    if type(adb.dispelGridPos) ~= "table" then
        adb.dispelGridPos = { point = "CENTER", relativePoint = "CENTER", x = -220, y = -80 }
    end
    return adb.dispelGridPos
end

local function SaveGridPosition()
    if not container then
        return
    end
    local pos = GetPosDB()
    local point, _, relPoint, x, y = container:GetPoint(1)
    if point then
        pos.point = point
        pos.relativePoint = relPoint or point
        pos.x = math.floor((x or 0) + 0.5)
        pos.y = math.floor((y or 0) + 0.5)
    end
end

function DispelGrid.RestorePosition()
    if not container then
        return
    end
    if ns.IsInCombat and ns.IsInCombat() then
        pendingRebuild = true
        return
    end
    local pos = GetPosDB()
    container:ClearAllPoints()
    container:SetPoint(pos.point or "CENTER", UIParent, pos.relativePoint or pos.point or "CENTER", pos.x or -220, pos.y or -80)
end

function DispelGrid.ResetPosition()
    local adb = GetAlertsDB()
    if adb then
        adb.dispelGridPos = { point = "CENTER", relativePoint = "CENTER", x = -220, y = -80 }
    end
    DispelGrid.RestorePosition()
end

local function SafeSpellName(spellID)
    if not spellID then
        return ""
    end
    if ns.SpellUtil and ns.SpellUtil.GetSpellMeta then
        local meta = ns.SpellUtil.GetSpellMeta(spellID)
        if meta and type(meta.name) == "string" and meta.name ~= "" then
            return meta.name
        end
    end
    return tostring(spellID)
end

local function SafeClassColor(unit)
    local classFile = nil
    if UnitClass then
        local _, cf = UnitClass(unit)
        classFile = cf
    end
    if classFile and not (ns.IsSecret and ns.IsSecret(classFile)) then
        if type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[classFile] then
            local c = RAID_CLASS_COLORS[classFile]
            return c.r or 0.85, c.g or 0.90, c.b or 1.0
        end
        local fb = FALLBACK_CLASS_COLORS[classFile]
        if fb then
            return fb[1], fb[2], fb[3]
        end
    end
    return 0.85, 0.90, 1.0
end

local function SafeUnitDisplayName(unit)
    if not UnitName then
        return unit
    end
    local ok, name = pcall(UnitName, unit)
    if ok and type(name) == "string" and name ~= "" and not (ns.IsSecret and ns.IsSecret(name)) then
        return name
    end
    return unit
end

local function HasNativeAuraContainer()
    return (type(CreateFrame) == "function"
        and C_AuraContainerUtil ~= nil
        and Enum ~= nil
        and Enum.CustomAuraButtonDispelTypeTextureStyle ~= nil) and true or false
end

local function BuildPlanDispelMaps(plan)
    local includeTypes = {}
    local clickHints = { None = "!" }
    if plan then
        if type(plan.leftTypes) == "table" then
            for dtype, ok in pairs(plan.leftTypes) do
                if ok then
                    includeTypes[dtype] = true
                    clickHints[dtype] = "L"
                end
            end
        end
        if type(plan.rightTypes) == "table" then
            for dtype, ok in pairs(plan.rightTypes) do
                if ok then
                    includeTypes[dtype] = true
                    if not clickHints[dtype] then
                        clickHints[dtype] = "R"
                    end
                end
            end
        end
    end
    return includeTypes, clickHints
end

function DispelGrid.IsUsingNativeAuraContainer()
    return HasNativeAuraContainer()
end

local function BuildCellTooltip(cell)
    if not (GameTooltip and cell and cell._mdUnit) then
        return
    end
    local unit = cell._mdUnit
    local r, g, b = SafeClassColor(unit)
    local uName = SafeUnitDisplayName(unit)

    GameTooltip:SetOwner(cell, "ANCHOR_TOP")
    GameTooltip:AddDoubleLine(uName, "(" .. unit .. ")", r, g, b, 0.55, 0.58, 0.65)

    local debuff = cell._mdActiveDebuff
    if debuff then
        local dc = DEBUFF_BORDER_COLORS[debuff.dispelType] or DEBUFF_BORDER_COLORS.Dispellable
        local typeLbl = ns.DispelAlert and ns.DispelAlert.GetTypeLabel and ns.DispelAlert.GetTypeLabel(debuff.dispelType) or debuff.dispelType
        GameTooltip:AddLine(string.format("%s (%s)", debuff.name, typeLbl), dc[1], dc[2], dc[3])
    else
        GameTooltip:AddLine(L.DISPEL_GRID_STATUS_NORMAL, 0.95, 0.82, 0.25)
    end

    if activePlan then
        GameTooltip:AddLine(" ")
        if activePlan.left then
            GameTooltip:AddDoubleLine(L.DISPEL_CLICK_LEFT, SafeSpellName(activePlan.left), 0.96, 0.30, 0.30, 1.0, 1.0, 1.0)
        end
        if activePlan.right then
            GameTooltip:AddDoubleLine(L.DISPEL_CLICK_RIGHT, SafeSpellName(activePlan.right), 0.42, 0.56, 1.00, 1.0, 1.0, 1.0)
        end
        if activePlan.ctrlLeft then
            GameTooltip:AddDoubleLine(L.DISPEL_CLICK_CTRL_LEFT, SafeSpellName(activePlan.ctrlLeft), 0.95, 0.66, 0.24, 1.0, 1.0, 1.0)
        end
        GameTooltip:AddDoubleLine(L.DISPEL_CLICK_MIDDLE, L.DISPEL_ACTION_TARGET, 0.92, 0.94, 0.98, 0.92, 0.94, 0.98)
        GameTooltip:AddDoubleLine(L.DISPEL_CLICK_CTRL_MIDDLE, L.DISPEL_ACTION_FOCUS, 0.92, 0.94, 0.98, 0.92, 0.94, 0.98)
    end

    GameTooltip:AddLine(L.TIP_DRAG_HANDLE, 0.62, 0.68, 0.76, true)
    GameTooltip:Show()
end

local function ApplyCellVisual(cell)
    if not cell then
        return
    end
    local hovered = cell._mdHovered and true or false
    local idleAlpha = DispelGrid.GetIdleOpacity() / 100
    local idleFrame = cell.idleBg or cell

    -- When Blizzard's native CustomAuraContainerTemplate is attached, it renders the
    -- live combat-safe debuff overlay at full 1.0 alpha directly above cell.idleBg.
    -- Only manage the subtle idle backdrop/hover layer here so combat auras stay bright.
    if cell._mdAuraContainer then
        cell:SetAlpha(1.0)
        idleFrame:SetBackdropColor(0.14, 0.24, 0.22, 0.88)
        if hovered then
            local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
            if p and p.accent then
                idleFrame:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
            else
                idleFrame:SetBackdropBorderColor(0.42, 0.76, 1.00, 1.0)
            end
            idleFrame:SetAlpha(1.0)
        else
            idleFrame:SetBackdropBorderColor(0.26, 0.44, 0.62, 0.90)
            idleFrame:SetAlpha(idleAlpha)
        end
        if cell.hintFS then
            cell.hintFS:Hide()
        end
        if cell.pulseGlow then
            if cell.pulseAnim and cell.pulseAnim.IsPlaying and cell.pulseAnim:IsPlaying() then
                cell.pulseAnim:Stop()
            end
            cell.pulseGlow:Hide()
        end
        return
    end

    local debuff = cell._mdActiveDebuff
    if debuff then
        local fill = DEBUFF_FILL_COLORS[debuff.dispelType] or DEBUFF_FILL_COLORS.Dispellable
        local border = DEBUFF_BORDER_COLORS[debuff.dispelType] or DEBUFF_BORDER_COLORS.Dispellable
        idleFrame:SetBackdropColor(fill[1], fill[2], fill[3], fill[4])
        idleFrame:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
        idleFrame:SetAlpha(1.0)
        cell:SetAlpha(1.0)

        local hint = "!"
        if activePlan then
            if activePlan.leftTypes and activePlan.leftTypes[debuff.dispelType] then
                hint = "L"
            elseif activePlan.rightTypes and activePlan.rightTypes[debuff.dispelType] then
                hint = "R"
            end
        end
        cell.hintFS:SetText(hint)
        cell.hintFS:Show()

        if cell.pulseGlow then
            cell.pulseGlow:SetColorTexture(border[1], border[2], border[3], 0.55)
            cell.pulseGlow:Show()
            if cell.pulseAnim and cell.pulseAnim.IsPlaying and not cell.pulseAnim:IsPlaying() then
                cell.pulseAnim:Play()
            end
        end
    else
        idleFrame:SetBackdropColor(0.14, 0.24, 0.22, 0.88)
        if hovered then
            local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
            if p and p.accent then
                idleFrame:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
            else
                idleFrame:SetBackdropBorderColor(0.42, 0.76, 1.00, 1.0)
            end
            idleFrame:SetAlpha(1.0)
        else
            idleFrame:SetBackdropBorderColor(0.26, 0.44, 0.62, 0.90)
            idleFrame:SetAlpha(idleAlpha)
        end
        cell.hintFS:SetText("")
        cell.hintFS:Hide()
        if cell.pulseGlow then
            if cell.pulseAnim and cell.pulseAnim.IsPlaying and cell.pulseAnim:IsPlaying() then
                cell.pulseAnim:Stop()
            end
            cell.pulseGlow:Hide()
        end
    end
end

local function EnsureNativeAuraOverlay(cell, unit, plan)
    if not (cell and HasNativeAuraContainer()) then
        return false
    end
    local includeTypes, clickHints = BuildPlanDispelMaps(plan)

    if not cell._mdAuraContainer then
        local ok, ac = pcall(CreateFrame, "AuraContainer", nil, cell, "CustomAuraContainerTemplate")
        if (not ok) or (not ac) or type(ac.AddAuraSlot) ~= "function" then
            return false
        end
        ac:SetAllPoints(cell)
        ac:SetFrameLevel(cell:GetFrameLevel() + 2)
        ac:EnableMouse(false)
        if type(ac.SetEditModePreviewEnabled) == "function" then
            pcall(ac.SetEditModePreviewEnabled, ac, false)
        end

        local preserveStyle = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset
        local okSlot, auraBtn = pcall(ac.AddAuraSlot, ac, "MD_DISPEL", "HARMFUL", {
            candidateFilters = { includeDispelTypes = includeTypes },
            initializeFrame = function(ab)
                ab:SetAllPoints(ac)
                ab:SetFrameLevel(ac:GetFrameLevel() + 1)
                ab:EnableMouse(false)

                local fillTex = ab:CreateTexture(nil, "BACKGROUND")
                fillTex:SetPoint("TOPLEFT", ab, "TOPLEFT", 1, -1)
                fillTex:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -1, 1)
                fillTex:SetTexture("Interface\\Buttons\\WHITE8X8")
                ab:AddDispelTypeTexture(fillTex, {
                    showWhenHarmful = true,
                    showWithoutDispelType = false,
                    style = preserveStyle,
                    customDispelColorMap = DEBUFF_FILL_RGB,
                })

                local function MakeBorderEdge()
                    local edge = ab:CreateTexture(nil, "ARTWORK")
                    edge:SetTexture("Interface\\Buttons\\WHITE8X8")
                    ab:AddDispelTypeTexture(edge, {
                        showWhenHarmful = true,
                        showWithoutDispelType = false,
                        style = preserveStyle,
                        customDispelColorMap = DEBUFF_BORDER_RGB,
                    })
                    return edge
                end

                local eTop = MakeBorderEdge()
                eTop:SetPoint("TOPLEFT", ab, "TOPLEFT", 0, 0)
                eTop:SetPoint("TOPRIGHT", ab, "TOPRIGHT", 0, 0)
                eTop:SetHeight(1.5)

                local eBot = MakeBorderEdge()
                eBot:SetPoint("BOTTOMLEFT", ab, "BOTTOMLEFT", 0, 0)
                eBot:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", 0, 0)
                eBot:SetHeight(1.5)

                local eLeft = MakeBorderEdge()
                eLeft:SetPoint("TOPLEFT", ab, "TOPLEFT", 0, 0)
                eLeft:SetPoint("BOTTOMLEFT", ab, "BOTTOMLEFT", 0, 0)
                eLeft:SetWidth(1.5)

                local eRight = MakeBorderEdge()
                eRight:SetPoint("TOPRIGHT", ab, "TOPRIGHT", 0, 0)
                eRight:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", 0, 0)
                eRight:SetWidth(1.5)

                local pulseTex = ab:CreateTexture(nil, "OVERLAY")
                pulseTex:SetPoint("TOPLEFT", ab, "TOPLEFT", 1, -1)
                pulseTex:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -1, 1)
                pulseTex:SetTexture("Interface\\Buttons\\WHITE8X8")
                pulseTex:SetBlendMode("ADD")
                ab:AddDispelTypeTexture(pulseTex, {
                    showWhenHarmful = true,
                    showWithoutDispelType = false,
                    style = preserveStyle,
                    customDispelColorMap = DEBUFF_BORDER_RGB,
                })

                if pulseTex.CreateAnimationGroup and type(ab.AddAuraShownAnimation) == "function" then
                    local okAg, ag = pcall(pulseTex.CreateAnimationGroup, pulseTex)
                    if okAg and ag then
                        ag:SetLooping("REPEAT")
                        local a1 = ag:CreateAnimation("Alpha")
                        a1:SetFromAlpha(0.08)
                        a1:SetToAlpha(0.50)
                        a1:SetDuration(0.55)
                        a1:SetOrder(1)
                        local a2 = ag:CreateAnimation("Alpha")
                        a2:SetFromAlpha(0.50)
                        a2:SetToAlpha(0.08)
                        a2:SetDuration(0.55)
                        a2:SetOrder(2)
                        pcall(ab.AddAuraShownAnimation, ab, ag)
                    end
                end

                if type(ab.SetDurationBar) == "function" then
                    local durBar = CreateFrame("StatusBar", nil, ab)
                    durBar:SetPoint("BOTTOMLEFT", ab, "BOTTOMLEFT", 2, 2)
                    durBar:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -2, 2)
                    durBar:SetHeight(3)
                    durBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
                    durBar:SetStatusBarColor(1.0, 1.0, 1.0, 0.85)
                    durBar:EnableMouse(false)
                    pcall(ab.SetDurationBar, ab, durBar)
                end

                local hintFS = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                hintFS:SetPoint("CENTER", ab, "CENTER", 0, 1)
                hintFS:SetTextColor(1, 1, 1)
                ab._mdHintFS = hintFS
                if type(ab.SetDispelTypeText) == "function" then
                    pcall(ab.SetDispelTypeText, ab, hintFS, {
                        showWhenHarmful = true,
                        showWithoutDispelType = false,
                        customDispelTextMap = clickHints,
                    })
                end
            end,
        })

        if not okSlot then
            ac:Hide()
            return false
        end

        cell._mdAuraContainer = ac
        cell._mdAuraButton = auraBtn
    else
        local ac = cell._mdAuraContainer
        if type(ac.SetAuraSlotCandidateFilters) == "function" then
            pcall(ac.SetAuraSlotCandidateFilters, ac, "MD_DISPEL", { includeDispelTypes = includeTypes })
        end
        local ab = cell._mdAuraButton
        if ab and ab._mdHintFS and type(ab.SetDispelTypeText) == "function" then
            pcall(ab.SetDispelTypeText, ab, ab._mdHintFS, {
                showWhenHarmful = true,
                showWithoutDispelType = false,
                customDispelTextMap = clickHints,
            })
        end
    end

    local ac = cell._mdAuraContainer
    if unit then
        if type(ac.SetUnit) == "function" then
            pcall(ac.SetUnit, ac, unit)
        end
        if type(ac.SetEnabled) == "function" then
            pcall(ac.SetEnabled, ac, true)
        end
        ac:Show()
    else
        if type(ac.SetEnabled) == "function" then
            pcall(ac.SetEnabled, ac, false)
        end
        ac:Hide()
    end
    return true
end

local function EnsureContainer()
    if container then
        return container
    end
    if type(CreateFrame) ~= "function" or not UIParent then
        return nil
    end

    local f = CreateFrame("Frame", "MajordomoDispelGridFrame", UIParent)
    f:SetSize(30, 30)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(15)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:Hide()
    container = f
    DispelGrid.RestorePosition()
    return f
end

local function EnsureCell(index)
    if cells[index] then
        return cells[index]
    end
    local parent = EnsureContainer()
    if not parent then
        return nil
    end

    local btn = CreateFrame("Button", "MajordomoDispelCell" .. index, parent, "SecureActionButtonTemplate")
    btn:SetSize(SIZE_DEFAULT, SIZE_DEFAULT)
    btn:RegisterForClicks("AnyDown", "AnyUp")
    btn:RegisterForDrag("LeftButton")

    -- Separate idle backdrop layer so dimming idle cells never dims the combat-safe
    -- Blizzard CustomAuraContainer overlay rendered on top at full 1.0 alpha.
    local idleBg = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    idleBg:SetAllPoints(btn)
    idleBg:SetFrameLevel(btn:GetFrameLevel())
    idleBg:SetBackdrop(FLAT_BACKDROP)
    idleBg:EnableMouse(false)
    btn.idleBg = idleBg

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.18)
    hl:SetBlendMode("ADD")

    local pulseGlow = btn:CreateTexture(nil, "OVERLAY")
    pulseGlow:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    pulseGlow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    pulseGlow:SetBlendMode("ADD")
    pulseGlow:Hide()
    btn.pulseGlow = pulseGlow

    if pulseGlow.CreateAnimationGroup then
        local okAg, ag = pcall(pulseGlow.CreateAnimationGroup, pulseGlow)
        if okAg and ag then
            ag:SetLooping("REPEAT")
            local a1 = ag:CreateAnimation("Alpha")
            a1:SetFromAlpha(0.10)
            a1:SetToAlpha(0.65)
            a1:SetDuration(0.55)
            a1:SetOrder(1)
            local a2 = ag:CreateAnimation("Alpha")
            a2:SetFromAlpha(0.65)
            a2:SetToAlpha(0.10)
            a2:SetDuration(0.55)
            a2:SetOrder(2)
            btn.pulseAnim = ag
        end
    end

    local hintFS = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hintFS:SetPoint("CENTER", btn, "CENTER", 0, 0)
    hintFS:SetTextColor(1, 1, 1)
    hintFS:Hide()
    btn.hintFS = hintFS

    btn:SetScript("OnDragStart", function(self)
        if not (IsAltKeyDown and IsAltKeyDown()) then
            return
        end
        if ns.db and ns.db.ui and ns.db.ui.locked then
            return
        end
        if ns.IsInCombat and ns.IsInCombat() then
            return
        end
        if container then
            container:StartMoving()
            self._mdDragging = true
        end
    end)
    btn:SetScript("OnDragStop", function(self)
        if self._mdDragging and container then
            container:StopMovingOrSizing()
            self._mdDragging = false
            SaveGridPosition()
        end
    end)

    btn:SetScript("OnEnter", function(self)
        self._mdHovered = true
        ApplyCellVisual(self)
        BuildCellTooltip(self)
    end)
    btn:SetScript("OnLeave", function(self)
        self._mdHovered = false
        ApplyCellVisual(self)
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    btn:Hide()
    cells[index] = btn
    return btn
end

-- Combat-safe: updates tooltip cache (out-of-combat) and fallback visuals for a unit square.
-- When Blizzard's native CustomAuraContainerTemplate is active, combat glow/color/hint
-- updates automatically inside the client without reading secret aura values in Lua.
function DispelGrid.UpdateUnit(unit)
    if not (unit and cellByUnit[unit]) then
        return
    end
    local cell = cellByUnit[unit]
    if cell._mdAuraContainer then
        if not (ns.IsInCombat and ns.IsInCombat()) then
            local debuffs = (ns.DispelAlert and ns.DispelAlert.ScanUnit) and ns.DispelAlert.ScanUnit(unit) or {}
            cell._mdActiveDebuff = debuffs[1] or nil
        else
            cell._mdActiveDebuff = nil
        end
        ApplyCellVisual(cell)
        if cell._mdHovered then
            BuildCellTooltip(cell)
        end
        return
    end
    local debuffs = (ns.DispelAlert and ns.DispelAlert.ScanUnit) and ns.DispelAlert.ScanUnit(unit) or {}
    cell._mdActiveDebuff = debuffs[1] or nil
    ApplyCellVisual(cell)
    if cell._mdHovered then
        BuildCellTooltip(cell)
    end
end

function DispelGrid.UpdateAllVisuals()
    for i = 1, #activeUnits do
        DispelGrid.UpdateUnit(activeUnits[i])
    end
end

-- Out-of-combat only: binds SecureActionButtonTemplate attributes and sizes/positions the grid.
function DispelGrid.RebuildRoster()
    if ns.IsInCombat and ns.IsInCombat() then
        pendingRebuild = true
        return false
    end
    pendingRebuild = false

    local playerClass = nil
    if UnitClass then
        local _, cf = UnitClass("player")
        playerClass = cf
    end
    activePlan = DispelGrid.BuildClickPlan(playerClass)

    local parent = EnsureContainer()
    if not parent then
        return false
    end

    if (not DispelGrid.IsEnabled()) or (not activePlan.hasAny) then
        cellByUnit = {}
        activeUnits = {}
        for i = 1, #cells do
            if cells[i]._mdAuraContainer then
                if type(cells[i]._mdAuraContainer.SetEnabled) == "function" then
                    pcall(cells[i]._mdAuraContainer.SetEnabled, cells[i]._mdAuraContainer, false)
                end
                cells[i]._mdAuraContainer:Hide()
            end
            cells[i]:Hide()
        end
        parent:Hide()
        return true
    end

    local units = CollectRosterUnits()
    local sz = DispelGrid.GetCellSize()
    activeUnits = units
    cellByUnit = {}

    for i = 1, #units do
        local unit = units[i]
        local cell = EnsureCell(i)
        if cell then
            local col = (i - 1) % GRID_COLS
            local row = math.floor((i - 1) / GRID_COLS)
            cell._mdUnit = unit
            cell:SetSize(sz, sz)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", parent, "TOPLEFT", 3 + col * (sz + GRID_GAP), -(3 + row * (sz + GRID_GAP)))

            cell:SetAttribute("unit", unit)
            if activePlan.left then
                cell:SetAttribute("type1", "spell")
                cell:SetAttribute("spell1", activePlan.left)
            else
                cell:SetAttribute("type1", nil)
                cell:SetAttribute("spell1", nil)
            end
            if activePlan.right then
                cell:SetAttribute("type2", "spell")
                cell:SetAttribute("spell2", activePlan.right)
            else
                cell:SetAttribute("type2", nil)
                cell:SetAttribute("spell2", nil)
            end
            if activePlan.ctrlLeft then
                cell:SetAttribute("ctrl-type1", "spell")
                cell:SetAttribute("ctrl-spell1", activePlan.ctrlLeft)
                cell:SetAttribute("ctrl-unit1", activePlan.ctrlLeftUnit or unit)
            else
                cell:SetAttribute("ctrl-type1", nil)
                cell:SetAttribute("ctrl-spell1", nil)
                cell:SetAttribute("ctrl-unit1", nil)
            end
            cell:SetAttribute("type3", "target")
            cell:SetAttribute("ctrl-type3", "focus")
            cell:SetAttribute("alt-type1", "none")

            EnsureNativeAuraOverlay(cell, unit, activePlan)

            cellByUnit[unit] = cell
            cell:Show()
        end
    end

    for i = #units + 1, #cells do
        cells[i]._mdUnit = nil
        cells[i]._mdActiveDebuff = nil
        if cells[i]._mdAuraContainer then
            if type(cells[i]._mdAuraContainer.SetEnabled) == "function" then
                pcall(cells[i]._mdAuraContainer.SetEnabled, cells[i]._mdAuraContainer, false)
            end
            cells[i]._mdAuraContainer:Hide()
        end
        cells[i]:Hide()
    end

    local w, h = DispelGrid.GetDimensions()
    parent:SetSize(w, h)
    DispelGrid.RestorePosition()
    parent:Show()
    DispelGrid.UpdateAllVisuals()
    return true
end

function DispelGrid.SetEnabled(enabled)
    local adb = GetAlertsDB()
    if not adb then
        return
    end
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    adb.dispelGridEnabled = enabled and true or false
    DispelGrid.RebuildRoster()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function DispelGrid.SetCellSize(size)
    local adb = GetAlertsDB()
    if not adb then
        return
    end
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    adb.dispelGridSize = ClampInt(size, SIZE_MIN, SIZE_MAX, SIZE_DEFAULT)
    DispelGrid.RebuildRoster()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function DispelGrid.SetIdleOpacity(pct)
    local adb = GetAlertsDB()
    if not adb then
        return
    end
    adb.dispelGridIdleOpacity = ClampInt(pct, OPACITY_MIN, OPACITY_MAX, OPACITY_DEFAULT)
    DispelGrid.UpdateAllVisuals()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function DispelGrid.Init()
    EnsureContainer()
    DispelGrid.RebuildRoster()
end
