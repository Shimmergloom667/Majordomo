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

local COOLDOWN_PER_KEY = 1.5
local activeByUnit = {} -- [unit] = { [key] = true }
local lastAlertAt = {}  -- [key] = timestamp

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

            if ns.Toast and ns.Toast.Emit then
                ns.Toast.Emit({
                    title = title,
                    message = msg,
                    iconID = d.iconID,
                    severity = d.severity,
                    holdSeconds = 4.5,
                    channel = (adb and adb.dispelChannel) or "toast",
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

function DispelAlert.Init()
    -- Event wiring is handled centrally by Core/Init.lua (UNIT_AURA, works in & out of combat).
end
