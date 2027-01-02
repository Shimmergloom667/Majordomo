local _, ns = ...
local L = ns.L

local DispelAlert = {}
ns.DispelAlert = DispelAlert

-- Verified WoW Classic / Forever dispelling spell IDs per debuff type.
local DISPEL_SPELLS = {
    Poison = {
        526,  -- Shaman: Cure Poison
        8166, -- Shaman: Poison Cleansing Totem
        8946, -- Druid: Cure Poison
        2893, -- Druid: Abolish Poison
        1152, -- Paladin: Purify
        4987, -- Paladin: Cleanse
    },
    Disease = {
        2870, -- Shaman: Cure Disease
        8170, -- Shaman: Disease Cleansing Totem
        1152, -- Paladin: Purify
        4987, -- Paladin: Cleanse
        528,  -- Priest: Cure Disease
        552,  -- Priest: Abolish Disease
    },
    Curse = {
        475,  -- Mage: Remove Lesser Curse
        2782, -- Druid: Remove Curse
    },
    Magic = {
        4987, -- Paladin: Cleanse
        527,  -- Priest: Dispel Magic (Rank 1)
        988,  -- Priest: Dispel Magic (Rank 2)
    },
}

local TYPE_ORDER = { "Poison", "Disease", "Curse", "Magic" }
local SEVERITY_BY_TYPE = {
    Poison = "poison",
    Disease = "disease",
    Curse = "curse",
    Magic = "magic",
}

local DEFAULT_ICON_BY_TYPE = {
    Poison = 136067,
    Disease = 135935,
    Curse = 136082,
    Magic = 135894,
}

local BANNER_WIDTH = 310
local BANNER_ROW_HEIGHT = 48
local BANNER_ROW_GAP = 4
local BANNER_MAX_SLOTS = 5

local DISPEL_ACCENT_RGB = {
    Poison = { r = 0.28, g = 0.88, b = 0.36 },
    Disease = { r = 0.90, g = 0.70, b = 0.22 },
    Curse = { r = 0.76, g = 0.40, b = 0.98 },
    Magic = { r = 0.32, g = 0.74, b = 1.00 },
    None = { r = 0.95, g = 0.38, b = 0.38 },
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

local COOLDOWN_PER_KEY = 1.5
local activeByUnit = {} -- [unit] = { [key] = true }
local lastAlertAt = {}  -- [key] = timestamp
local combatBannerAnchor = nil
local combatBannerSlots = {} -- [1..5] = { container, auraBtn, bgTex, unitFS, typeFS, nameFS }
local pendingBannerRebuild = false

local function HasNativeAuraContainer()
    return (type(CreateFrame) == "function"
        and C_AuraContainerUtil ~= nil
        and Enum ~= nil
        and Enum.CustomAuraButtonDispelTypeTextureStyle ~= nil) and true or false
end

function DispelAlert.IsUsingNativeCombatBanner()
    return HasNativeAuraContainer()
end

function DispelAlert.HasPendingBannerRebuild()
    return pendingBannerRebuild
end

local function GetAlertsDB()
    return ns.db and ns.db.alerts or nil
end

local function IsSecret(val)
    if type(ns.IsSecret) == "function" then
        return ns.IsSecret(val)
    end
    if type(issecretvalue) == "function" then
        local ok, sec = pcall(issecretvalue, val)
        return (not ok) or (sec and true or false)
    end
    return false
end

function DispelAlert.GetTypeLabel(dispelType)
    if dispelType == "Poison" then
        return L.DISPEL_TYPE_POISON
    elseif dispelType == "Disease" then
        return L.DISPEL_TYPE_DISEASE
    elseif dispelType == "Curse" then
        return L.DISPEL_TYPE_CURSE
    elseif dispelType == "Magic" then
        return L.DISPEL_TYPE_MAGIC
    end
    return L.DISPEL_TYPE_GENERIC
end

function DispelAlert.GetCapabilities()
    local caps = {}
    local count = 0
    local knownFn = ns.SpellUtil and ns.SpellUtil.IsSpellKnownSafe
    if type(knownFn) ~= "function" then
        return caps, 0
    end
    for i = 1, #TYPE_ORDER do
        local dtype = TYPE_ORDER[i]
        local list = DISPEL_SPELLS[dtype]
        for s = 1, #list do
            local sid = list[s]
            if knownFn(sid) then
                caps[dtype] = sid
                count = count + 1
                break
            end
        end
    end
    return caps, count
end

function DispelAlert.GetCapabilitiesSummary()
    local caps = DispelAlert.GetCapabilities()
    local names = {}
    for i = 1, #TYPE_ORDER do
        local dtype = TYPE_ORDER[i]
        if caps[dtype] then
            names[#names + 1] = DispelAlert.GetTypeLabel(dtype)
        end
    end
    if #names == 0 then
        return L.DISPEL_CAPS_NONE
    end
    return table.concat(names, ", ")
end

local function ReadPlainField(tbl, key, expectedType)
    local ok, val = pcall(function() return tbl[key] end)
    if not ok or val == nil or IsSecret(val) then
        return nil
    end
    if expectedType and type(val) ~= expectedType then
        return nil
    end
    return val
end

local function ExtractDebuffEntry(unit, idx, auraData, caps, requireCapMatch)
    if not auraData or IsSecret(auraData) then
        return nil
    end
    local dispelType = ReadPlainField(auraData, "dispelName", "string")
    if requireCapMatch then
        if (not dispelType) or (not caps[dispelType]) then
            return nil
        end
    else
        -- From HARMFUL|RAID_PLAYER_DISPELLABLE: if plain dispelName is present and we have caps,
        -- keep it; if dispelName is secret in a dungeon encounter, still emit a safe generic alert.
        if dispelType and caps and next(caps) ~= nil and not caps[dispelType] then
            return nil
        end
    end

    local debuffName = ReadPlainField(auraData, "name", "string")
    local iconID = ReadPlainField(auraData, "icon", "number")
    local instanceID = ReadPlainField(auraData, "auraInstanceID", "number")
    local spellID = ReadPlainField(auraData, "spellId", "number")

    if not iconID then
        local capSpell = dispelType and caps and caps[dispelType]
        if capSpell and ns.SpellUtil and ns.SpellUtil.GetSpellMeta then
            local meta = ns.SpellUtil.GetSpellMeta(capSpell)
            iconID = meta and meta.iconID
        end
        iconID = iconID or (dispelType and DEFAULT_ICON_BY_TYPE[dispelType]) or 134400
    end

    local key
    if instanceID then
        key = unit .. ":inst:" .. tostring(instanceID)
    elseif spellID then
        key = unit .. ":spell:" .. tostring(spellID)
    elseif debuffName then
        key = unit .. ":name:" .. tostring(dispelType or "any") .. ":" .. debuffName
    else
        key = unit .. ":slot:" .. tostring(idx)
    end

    return {
        unit = unit,
        dispelType = dispelType or "Dispellable",
        name = debuffName or DispelAlert.GetTypeLabel(dispelType),
        iconID = iconID,
        severity = (dispelType and SEVERITY_BY_TYPE[dispelType]) or "alert",
        key = key,
    }
end

-- Scans a single unit for dispellable debuffs safely (works in & out of combat).
function DispelAlert.ScanUnit(unit, caps)
    if type(unit) ~= "string" or not UnitExists or not UnitExists(unit) then
        return {}
    end
    if (UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)) or (UnitIsConnected and not UnitIsConnected(unit)) then
        return {}
    end
    if not (C_UnitAuras and type(C_UnitAuras.GetDebuffDataByIndex) == "function") then
        return {}
    end

    caps = caps or DispelAlert.GetCapabilities()
    local results = {}
    local seen = {}

    -- Pass 1: Official Blizzard filter (combat-safe in Forever / Midnight).
    for idx = 1, 20 do
        local ok, auraData = pcall(C_UnitAuras.GetDebuffDataByIndex, unit, idx, "HARMFUL|RAID_PLAYER_DISPELLABLE")
        if not ok or not auraData then
            break
        end
        local entry = ExtractDebuffEntry(unit, idx, auraData, caps, false)
        if entry and not seen[entry.key] then
            seen[entry.key] = true
            results[#results + 1] = entry
        end
    end

    -- Pass 2: Fallback scan on plain HARMFUL debuffs (covers totem cleanses / custom debuffs).
    if #results == 0 and next(caps) ~= nil then
        for idx = 1, 40 do
            local ok, auraData = pcall(C_UnitAuras.GetDebuffDataByIndex, unit, idx, "HARMFUL")
            if not ok or not auraData then
                break
            end
            local entry = ExtractDebuffEntry(unit, idx, auraData, caps, true)
            if entry and not seen[entry.key] then
                seen[entry.key] = true
                results[#results + 1] = entry
            end
        end
    end

    return results
end

local function IsUnitInScope(unit, scope)
    if unit == "player" then
        return true
    end
    if scope ~= "group" or type(unit) ~= "string" then
        return false
    end
    return string.sub(unit, 1, 5) == "party" or string.sub(unit, 1, 4) == "raid"
end

local function SafeUnitName(unit)
    if not UnitName then
        return unit
    end
    local ok, name = pcall(UnitName, unit)
    if ok and type(name) == "string" and name ~= "" and not IsSecret(name) then
        return name
    end
    return unit
end

function DispelAlert.HandleUnitAura(unit)
    local adb = GetAlertsDB()
    if adb and adb.dispelEnabled == false then
        return false
    end
    local scope = (adb and adb.dispelScope) or "group"
    if not IsUnitInScope(unit, scope) then
        return false
    end

    local caps, capCount = DispelAlert.GetCapabilities()
    if capCount == 0 then
        return false
    end

    local debuffs = DispelAlert.ScanUnit(unit, caps)
    local prev = activeByUnit[unit] or {}
    local current = {}
    local now = GetTime and GetTime() or 0
    local fired = false

    for i = 1, #debuffs do
        local d = debuffs[i]
        current[d.key] = true
        if (not prev[d.key]) and ((now - (lastAlertAt[d.key] or -999)) >= COOLDOWN_PER_KEY) then
            lastAlertAt[d.key] = now
            fired = true

            local isSelf = (unit == "player") or (UnitIsUnit and UnitIsUnit(unit, "player"))
            local typeLabel = DispelAlert.GetTypeLabel(d.dispelType)
            local title, msg
            if isSelf then
                title = string.format(L.DISPEL_TOAST_TITLE_SELF, typeLabel)
                msg = d.name
            else
                local who = SafeUnitName(unit)
                title = string.format(L.DISPEL_TOAST_TITLE_OTHER, typeLabel, who)
                msg = string.format("%s (%s)", d.name, who)
            end

            local channel = (adb and adb.dispelChannel) or "toast"
            -- When Blizzard's native CustomAuraContainer combat banner is active for toast mode,
            -- it already displays the live debuff card (in & out of combat), so avoid a duplicate toast.
            local useNativeToast = HasNativeAuraContainer() and (channel == "toast") and (combatBannerAnchor ~= nil)
            if ns.Toast and ns.Toast.Emit then
                ns.Toast.Emit({
                    title = title,
                    message = msg,
                    iconID = d.iconID,
                    severity = d.severity,
                    holdSeconds = 4.5,
                    channel = useNativeToast and "off" or channel,
                    chat = (adb and adb.dispelChat) and true or false,
                })
            end

            if (not adb or adb.dispelSound ~= false) and type(PlaySound) == "function" then
                local kit = (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081
                pcall(PlaySound, kit)
            end
        end
    end

    activeByUnit[unit] = current
    return fired
end

function DispelAlert.ResetTracking()
    activeByUnit = {}
    lastAlertAt = {}
end

function DispelAlert.ShowTestAlert()
    local adb = GetAlertsDB()
    local caps = DispelAlert.GetCapabilities()
    local sampleType = "Poison"
    for i = 1, #TYPE_ORDER do
        if caps[TYPE_ORDER[i]] then
            sampleType = TYPE_ORDER[i]
            break
        end
    end
    local typeLabel = DispelAlert.GetTypeLabel(sampleType)
    local channel = (adb and adb.dispelChannel) or "toast"
    if channel == "off" then
        channel = "toast"
    end
    if ns.Toast and ns.Toast.Emit then
        ns.Toast.Emit({
            title = string.format(L.DISPEL_TOAST_TITLE_SELF, typeLabel),
            message = L.DISPEL_TEST_MSG,
            iconID = DEFAULT_ICON_BY_TYPE[sampleType] or 136067,
            severity = SEVERITY_BY_TYPE[sampleType] or "poison",
            holdSeconds = 5.0,
            channel = channel,
            chat = (adb and adb.dispelChat) and true or false,
        })
    end
end

local function SafeClassRGB(unit)
    local classFile = nil
    if type(UnitClass) == "function" then
        local ok, _, cf = pcall(UnitClass, unit)
        if ok and type(cf) == "string" and not IsSecret(cf) then
            classFile = cf
        end
    end
    if classFile and type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[classFile] then
        local c = RAID_CLASS_COLORS[classFile]
        return c.r or 0.90, c.g or 0.94, c.b or 1.00
    end
    local fb = classFile and FALLBACK_CLASS_COLORS[classFile]
    if fb then
        return fb[1], fb[2], fb[3]
    end
    return 0.90, 0.94, 1.00
end

local function BuildCapTypesMap(caps)
    local map = {}
    if type(caps) == "table" then
        for i = 1, #TYPE_ORDER do
            local dtype = TYPE_ORDER[i]
            if caps[dtype] then
                map[dtype] = true
            end
        end
    end
    return map
end

local function BuildDispelTextMap()
    return {
        Poison = L.DISPEL_TYPE_POISON,
        Disease = L.DISPEL_TYPE_DISEASE,
        Curse = L.DISPEL_TYPE_CURSE,
        Magic = L.DISPEL_TYPE_MAGIC,
        None = L.DISPEL_TYPE_GENERIC,
    }
end

local function CollectBannerUnits(scope)
    local units = { "player" }
    if scope == "group" and IsInGroup and IsInGroup() and (not (IsInRaid and IsInRaid())) then
        local count = math.min(4, (GetNumSubgroupMembers and GetNumSubgroupMembers()) or 0)
        for i = 1, count do
            units[#units + 1] = "party" .. i
        end
    end
    return units
end

local function ApplyCombatBannerTheme()
    local p = (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette() or nil
    local bg = (p and p.bg) or { 0.08, 0.09, 0.12, 0.94 }
    local tc = (p and p.titleColor) or { 0.95, 0.97, 1.00 }
    local mc = (p and p.textMuted) or { 0.80, 0.84, 0.90 }
    for i = 1, #combatBannerSlots do
        local s = combatBannerSlots[i]
        if s then
            if s.bgTex then
                s.bgTex:SetColorTexture(bg[1], bg[2], bg[3], math.max(0.90, bg[4] or 0.94))
            end
            if s.typeFS then
                s.typeFS:SetTextColor(tc[1], tc[2], tc[3])
                if ns.Theme and ns.Theme.ApplyFont then ns.Theme.ApplyFont(s.typeFS, 12) end
            end
            if s.nameFS then
                s.nameFS:SetTextColor(mc[1], mc[2], mc[3])
                if ns.Theme and ns.Theme.ApplyFont then ns.Theme.ApplyFont(s.nameFS, 11) end
            end
            if s.unitFS and ns.Theme and ns.Theme.ApplyFont then
                ns.Theme.ApplyFont(s.unitFS, 11)
            end
        end
    end
end

function DispelAlert.SyncBannerPosition()
    if not combatBannerAnchor then
        return
    end
    local pos = (ns.db and ns.db.reagents and type(ns.db.reagents.toastPos) == "table")
        and ns.db.reagents.toastPos
        or { point = "TOP", relativePoint = "TOP", x = 0, y = -180 }
    combatBannerAnchor:ClearAllPoints()
    combatBannerAnchor:SetPoint(pos.point or "TOP", UIParent, pos.relativePoint or pos.point or "TOP", pos.x or 0, pos.y or -180)
end

local function EnsureCombatBannerAnchor()
    if combatBannerAnchor then
        return combatBannerAnchor
    end
    if (not HasNativeAuraContainer()) or (not UIParent) then
        return nil
    end
    local f = CreateFrame("Frame", "MajordomoCombatDispelBanner", UIParent)
    f:SetSize(BANNER_WIDTH, BANNER_ROW_HEIGHT)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(26)
    f:EnableMouse(false)
    f:Show()
    combatBannerAnchor = f
    DispelAlert.SyncBannerPosition()
    return f
end

local function EnsureCombatBannerSlot(index, includeTypes)
    if combatBannerSlots[index] then
        return combatBannerSlots[index]
    end
    local anchor = EnsureCombatBannerAnchor()
    if not anchor then
        return nil
    end

    local ok, ac = pcall(CreateFrame, "AuraContainer", nil, anchor, "CustomAuraContainerTemplate")
    if (not ok) or (not ac) or type(ac.AddAuraSlot) ~= "function" then
        return nil
    end
    ac:SetSize(BANNER_WIDTH, BANNER_ROW_HEIGHT)
    ac:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, -((index - 1) * (BANNER_ROW_HEIGHT + BANNER_ROW_GAP)))
    ac:SetFrameLevel(anchor:GetFrameLevel() + 1)
    ac:EnableMouse(false)
    if type(ac.SetEditModePreviewEnabled) == "function" then
        pcall(ac.SetEditModePreviewEnabled, ac, false)
    end

    local slotRec = { container = ac }
    local preserveStyle = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset
    local dispelTexts = BuildDispelTextMap()

    local okSlot, auraBtn = pcall(ac.AddAuraSlot, ac, "MD_ALERT", "HARMFUL", {
        candidateFilters = { includeDispelTypes = includeTypes },
        initializeFrame = function(ab)
            ab:SetAllPoints(ac)
            ab:SetFrameLevel(ac:GetFrameLevel() + 1)
            ab:EnableMouse(false)

            local bgTex = ab:CreateTexture(nil, "BACKGROUND")
            bgTex:SetPoint("TOPLEFT", ab, "TOPLEFT", 1, -1)
            bgTex:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -1, 1)
            bgTex:SetColorTexture(0.08, 0.09, 0.12, 0.94)
            slotRec.bgTex = bgTex

            local function MakeEdge()
                local e = ab:CreateTexture(nil, "BORDER")
                e:SetTexture("Interface\\Buttons\\WHITE8X8")
                ab:AddDispelTypeTexture(e, {
                    showWhenHarmful = true,
                    showWithoutDispelType = false,
                    style = preserveStyle,
                    customDispelColorMap = DISPEL_ACCENT_RGB,
                })
                return e
            end
            local eTop = MakeEdge()
            eTop:SetPoint("TOPLEFT", ab, "TOPLEFT", 0, 0)
            eTop:SetPoint("TOPRIGHT", ab, "TOPRIGHT", 0, 0)
            eTop:SetHeight(1)
            local eBot = MakeEdge()
            eBot:SetPoint("BOTTOMLEFT", ab, "BOTTOMLEFT", 0, 0)
            eBot:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", 0, 0)
            eBot:SetHeight(1)
            local eRight = MakeEdge()
            eRight:SetPoint("TOPRIGHT", ab, "TOPRIGHT", 0, 0)
            eRight:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", 0, 0)
            eRight:SetWidth(1)

            local stripe = ab:CreateTexture(nil, "ARTWORK")
            stripe:SetPoint("TOPLEFT", ab, "TOPLEFT", 0, 0)
            stripe:SetPoint("BOTTOMLEFT", ab, "BOTTOMLEFT", 0, 0)
            stripe:SetWidth(4)
            stripe:SetTexture("Interface\\Buttons\\WHITE8X8")
            ab:AddDispelTypeTexture(stripe, {
                showWhenHarmful = true,
                showWithoutDispelType = false,
                style = preserveStyle,
                customDispelColorMap = DISPEL_ACCENT_RGB,
            })

            local iconTex = ab:CreateTexture(nil, "ARTWORK")
            iconTex:SetSize(28, 28)
            iconTex:SetPoint("LEFT", stripe, "RIGHT", 8, 1)
            iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            if type(ab.SetIcon) == "function" then
                pcall(ab.SetIcon, ab, iconTex)
            end

            local unitFS = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            unitFS:SetPoint("TOPRIGHT", ab, "TOPRIGHT", -10, -7)
            unitFS:SetJustifyH("RIGHT")
            unitFS:SetWordWrap(false)
            slotRec.unitFS = unitFS

            local typeFS = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            typeFS:SetPoint("TOPLEFT", iconTex, "TOPRIGHT", 10, 1)
            typeFS:SetPoint("RIGHT", unitFS, "LEFT", -8, 0)
            typeFS:SetJustifyH("LEFT")
            typeFS:SetWordWrap(false)
            slotRec.typeFS = typeFS
            if type(ab.SetDispelTypeText) == "function" then
                pcall(ab.SetDispelTypeText, ab, typeFS, {
                    showWhenHarmful = true,
                    showWithoutDispelType = false,
                    customDispelTextMap = dispelTexts,
                })
            end

            local nameFS = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nameFS:SetPoint("TOPLEFT", typeFS, "BOTTOMLEFT", 0, -2)
            nameFS:SetPoint("RIGHT", ab, "RIGHT", -10, 0)
            nameFS:SetJustifyH("LEFT")
            nameFS:SetWordWrap(false)
            slotRec.nameFS = nameFS
            if type(ab.SetSpellName) == "function" then
                pcall(ab.SetSpellName, ab, nameFS)
            end

            if type(ab.SetDurationBar) == "function" then
                local durBar = CreateFrame("StatusBar", nil, ab)
                durBar:SetPoint("BOTTOMLEFT", ab, "BOTTOMLEFT", 4, 1)
                durBar:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -1, 1)
                durBar:SetHeight(3)
                durBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
                durBar:SetStatusBarColor(1.0, 1.0, 1.0, 0.85)
                durBar:EnableMouse(false)
                pcall(ab.SetDurationBar, ab, durBar)
            end

            local flashTex = ab:CreateTexture(nil, "OVERLAY")
            flashTex:SetPoint("TOPLEFT", ab, "TOPLEFT", 1, -1)
            flashTex:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -1, 1)
            flashTex:SetTexture("Interface\\Buttons\\WHITE8X8")
            flashTex:SetBlendMode("ADD")
            ab:AddDispelTypeTexture(flashTex, {
                showWhenHarmful = true,
                showWithoutDispelType = false,
                style = preserveStyle,
                customDispelColorMap = DISPEL_ACCENT_RGB,
            })
            if flashTex.CreateAnimationGroup and type(ab.AddAuraShownAnimation) == "function" then
                local okAg, ag = pcall(flashTex.CreateAnimationGroup, flashTex)
                if okAg and ag then
                    ag:SetLooping("REPEAT")
                    local a1 = ag:CreateAnimation("Alpha")
                    a1:SetFromAlpha(0.02)
                    a1:SetToAlpha(0.24)
                    a1:SetDuration(0.65)
                    a1:SetOrder(1)
                    local a2 = ag:CreateAnimation("Alpha")
                    a2:SetFromAlpha(0.24)
                    a2:SetToAlpha(0.02)
                    a2:SetDuration(0.65)
                    a2:SetOrder(2)
                    pcall(ab.AddAuraShownAnimation, ab, ag)
                end
            end
        end,
    })

    if not okSlot then
        ac:Hide()
        return nil
    end

    slotRec.auraBtn = auraBtn
    combatBannerSlots[index] = slotRec
    return slotRec
end

-- Out-of-combat only: binds Blizzard CustomAuraContainer slots for live combat-safe visual warnings.
function DispelAlert.RebuildCombatBanner()
    if not HasNativeAuraContainer() then
        return false
    end
    if ns.IsInCombat and ns.IsInCombat() then
        pendingBannerRebuild = true
        return false
    end
    pendingBannerRebuild = false

    local adb = GetAlertsDB()
    local enabled = (not adb) or (adb.dispelEnabled ~= false)
    local channel = (adb and adb.dispelChannel) or "toast"
    local caps, capCount = DispelAlert.GetCapabilities()

    if (not enabled) or (channel == "off") or (capCount == 0) then
        for i = 1, #combatBannerSlots do
            local s = combatBannerSlots[i]
            if s and s.container then
                if type(s.container.SetEnabled) == "function" then
                    pcall(s.container.SetEnabled, s.container, false)
                end
                s.container:Hide()
            end
        end
        return true
    end

    local includeTypes = BuildCapTypesMap(caps)
    local scope = (adb and adb.dispelScope) or "group"
    local units = CollectBannerUnits(scope)

    EnsureCombatBannerAnchor()
    DispelAlert.SyncBannerPosition()

    for i = 1, math.min(BANNER_MAX_SLOTS, #units) do
        local unit = units[i]
        local slotRec = EnsureCombatBannerSlot(i, includeTypes)
        if slotRec and slotRec.container then
            local ac = slotRec.container
            if type(ac.SetAuraSlotCandidateFilters) == "function" then
                pcall(ac.SetAuraSlotCandidateFilters, ac, "MD_ALERT", { includeDispelTypes = includeTypes })
            end
            if type(ac.SetUnit) == "function" then
                pcall(ac.SetUnit, ac, unit)
            end
            if slotRec.unitFS then
                local ur, ug, ub = SafeClassRGB(unit)
                slotRec.unitFS:SetText(SafeUnitName(unit))
                slotRec.unitFS:SetTextColor(ur, ug, ub)
            end
            if type(ac.SetEnabled) == "function" then
                pcall(ac.SetEnabled, ac, true)
            end
            ac:Show()
        end
    end

    for i = #units + 1, #combatBannerSlots do
        local s = combatBannerSlots[i]
        if s and s.container then
            if type(s.container.SetEnabled) == "function" then
                pcall(s.container.SetEnabled, s.container, false)
            end
            s.container:Hide()
        end
    end

    ApplyCombatBannerTheme()
    return true
end

function DispelAlert.Init()
    -- Event wiring is handled centrally by Core/Init.lua (UNIT_AURA, works in & out of combat).
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyCombatBannerTheme)
    end
    DispelAlert.RebuildCombatBanner()
end
