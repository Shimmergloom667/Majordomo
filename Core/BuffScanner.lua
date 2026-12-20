local _, ns = ...

local BuffScanner = {}
ns.BuffScanner = BuffScanner

function BuffScanner.Init()
    -- Stateless scanner; kept for uniform lifecycle across core subsystems.
end

local function IsSecret(val)
    if type(ns.IsSecret) == "function" then
        return ns.IsSecret(val)
    end
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, val)
        if not ok or secret then
            return true
        end
    end
    return false
end

local function MatchesUnitFilter(eligibleFilter, unit, classFile)
    if eligibleFilter == nil then
        return true
    end
    if type(eligibleFilter) == "function" then
        local ok, matched = pcall(eligibleFilter, unit, classFile)
        return ok and matched and true or false
    end
    if type(eligibleFilter) == "table" then
        return (classFile and eligibleFilter[classFile]) and true or false
    end
    return false
end

-- Checks if unit has any buff matching validSpellIdSet.
-- Strictly returns nil when in combat lockdown (C_UnitAuras throws in combat in Forever 16001).
function BuffScanner.GetUnitBuffInfo(unit, validSpellIdSet, strict)
    if ns.IsInCombat() then
        return nil
    end
    if type(unit) ~= "string" or type(validSpellIdSet) ~= "table" then
        if strict then return nil end
        return { active = false }
    end
    if not UnitExists or not UnitExists(unit) then
        if strict then return nil end
        return { active = false }
    end
    if not (C_UnitAuras and C_UnitAuras.GetBuffDataByIndex) then
        if strict then return nil end
        return { active = false }
    end

    local now = GetTime and GetTime() or 0
    local bestRemaining = nil
    local matchedSpellId = nil
    local scanComplete = false

    for idx = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, unit, idx)
        if not ok then
            if strict then return nil end
            break
        end
        if IsSecret(aura) then
            if strict then return nil end
        elseif not aura then
            scanComplete = true
            break
        else
            local okId, spellId = pcall(function() return aura.spellId end)
            if strict and (not okId or IsSecret(spellId) or type(spellId) ~= "number") then
                return nil
            end
            if okId and not IsSecret(spellId) and type(spellId) == "number" and validSpellIdSet[spellId] then
                local okExp, expTime = pcall(function() return aura.expirationTime end)
                if strict and (not okExp or IsSecret(expTime) or type(expTime) ~= "number") then
                    return nil
                end
                local remaining = 0
                if okExp and not IsSecret(expTime) and type(expTime) == "number" then
                    if expTime == 0 then
                        remaining = math.huge
                    else
                        remaining = math.max(0, expTime - now)
                    end
                end
                if not bestRemaining or remaining > bestRemaining then
                    bestRemaining = remaining
                    matchedSpellId = spellId
                end
            end
        end
    end

    if strict and not scanComplete then
        return nil
    end
    if matchedSpellId then
        return {
            active = true,
            remaining = bestRemaining or 0,
            spellId = matchedSpellId,
        }
    end

    return { active = false, remaining = 0, spellId = nil }
end

function BuffScanner.ScanSelf(validSpellIdSet, thresholdSeconds)
    if ns.IsInCombat() then
        return nil
    end
    local threshold = type(thresholdSeconds) == "number" and thresholdSeconds or 300
    local info = BuffScanner.GetUnitBuffInfo("player", validSpellIdSet)
    if not info then
        return nil
    end
    local needsRefresh = (not info.active) or (info.remaining ~= math.huge and info.remaining < threshold)
    return {
        active = info.active,
        needsRefresh = needsRefresh,
        remaining = info.remaining,
        spellId = info.spellId,
    }
end

local function CollectGroupUnits()
    local units = {}
    if IsInRaid and IsInRaid() then
        local count = GetNumGroupMembers and GetNumGroupMembers() or 0
        for i = 1, count do
            units[#units + 1] = "raid" .. i
        end
    elseif IsInGroup and IsInGroup() then
        units[#units + 1] = "player"
        local count = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
        for i = 1, count do
            units[#units + 1] = "party" .. i
        end
    else
        units[#units + 1] = "player"
    end
    return units
end

function BuffScanner.ScanGroup(validSpellIdSet, eligibleFilter, thresholdSeconds)
    if ns.IsInCombat() then
        return nil
    end

    local threshold = type(thresholdSeconds) == "number" and thresholdSeconds or 300
    local units = CollectGroupUnits()
    local totalEligible = 0
    local missingUnits = {}
    local nextVisible = nil
    local nextFallback = nil
    local playerRemaining = nil
    local playerMissing = false
    local minRemaining = nil

    for i = 1, #units do
        local unit = units[i]
        if UnitExists and UnitExists(unit)
            and (not UnitIsDeadOrGhost or not UnitIsDeadOrGhost(unit))
            and (not UnitIsConnected or UnitIsConnected(unit))
        then
            local _, classFile = UnitClass(unit)
            if MatchesUnitFilter(eligibleFilter, unit, classFile) then
                totalEligible = totalEligible + 1
                local isSelf = (unit == "player") or (UnitIsUnit and UnitIsUnit(unit, "player"))
                local buffInfo = BuffScanner.GetUnitBuffInfo(unit, validSpellIdSet)
                if buffInfo and buffInfo.active then
                    if isSelf then
                        playerRemaining = buffInfo.remaining
                    end
                    if buffInfo.remaining and (not minRemaining or buffInfo.remaining < minRemaining) then
                        minRemaining = buffInfo.remaining
                    end
                end
                local needsBuff = (not buffInfo) or (not buffInfo.active)
                    or (buffInfo.remaining ~= math.huge and buffInfo.remaining < threshold)

                if needsBuff then
                    if isSelf then
                        playerMissing = true
                    end
                    local unitName = UnitName and UnitName(unit) or unit
                    local isVisible = isSelf or (UnitIsVisible and UnitIsVisible(unit)) or false
                    local entry = {
                        unit = unit,
                        name = unitName,
                        classFile = classFile,
                        remaining = buffInfo and buffInfo.remaining or 0,
                        isVisible = isVisible,
                    }
                    missingUnits[#missingUnits + 1] = entry
                    if isVisible and not nextVisible then
                        nextVisible = entry
                    elseif not nextFallback then
                        nextFallback = entry
                    end
                end
            end
        end
    end

    local chosen = nextVisible or nextFallback

    return {
        totalEligible = totalEligible,
        missingCount = #missingUnits,
        missingUnits = missingUnits,
        nextUnit = chosen and chosen.unit or nil,
        nextUnitName = chosen and chosen.name or nil,
        nextUnitVisible = chosen and chosen.isVisible or false,
        playerRemaining = playerRemaining,
        playerMissing = playerMissing,
        minRemaining = minRemaining,
    }
end

-- Scans group/raid members where each class expects its own valid spell-ID set
-- (e.g. Paladin Blessings: WARRIOR -> Might/Kings, PRIEST -> Wisdom/Kings).
-- spellSetByClass: { [classFile] = validSpellIdSet } (optional fallback: defaultSpellSet).
-- Strictly returns nil when in combat lockdown.
function BuffScanner.ScanGroupByClass(spellSetByClass, defaultSpellSet, thresholdSeconds)
    if ns.IsInCombat() then
        return nil
    end

    local threshold = type(thresholdSeconds) == "number" and thresholdSeconds or 300
    local units = CollectGroupUnits()
    local totalEligible = 0
    local missingUnits = {}
    local missingByClass = {}
    local nextVisible = nil
    local nextFallback = nil
    local playerRemaining = nil
    local playerMissing = false
    local minRemaining = nil

    for i = 1, #units do
        local unit = units[i]
        if UnitExists and UnitExists(unit)
            and (not UnitIsDeadOrGhost or not UnitIsDeadOrGhost(unit))
            and (not UnitIsConnected or UnitIsConnected(unit))
        then
            local _, classFile = UnitClass(unit)
            local validSet = (classFile and spellSetByClass and spellSetByClass[classFile]) or defaultSpellSet
            if type(validSet) == "table" then
                totalEligible = totalEligible + 1
                local isSelf = (unit == "player") or (UnitIsUnit and UnitIsUnit(unit, "player"))
                local buffInfo = BuffScanner.GetUnitBuffInfo(unit, validSet)
                if buffInfo and buffInfo.active then
                    if isSelf then
                        playerRemaining = buffInfo.remaining
                    end
                    if buffInfo.remaining and (not minRemaining or buffInfo.remaining < minRemaining) then
                        minRemaining = buffInfo.remaining
                    end
                end
                local needsBuff = (not buffInfo) or (not buffInfo.active)
                    or (buffInfo.remaining ~= math.huge and buffInfo.remaining < threshold)

                if needsBuff then
                    if isSelf then
                        playerMissing = true
                    end
                    local unitName = UnitName and UnitName(unit) or unit
                    local isVisible = isSelf or (UnitIsVisible and UnitIsVisible(unit)) or false
                    local entry = {
                        unit = unit,
                        name = unitName,
                        classFile = classFile,
                        remaining = buffInfo and buffInfo.remaining or 0,
                        isVisible = isVisible,
                    }
                    missingUnits[#missingUnits + 1] = entry
                    if classFile then
                        if not missingByClass[classFile] then
                            missingByClass[classFile] = {}
                        end
                        missingByClass[classFile][#missingByClass[classFile] + 1] = entry
                    end
                    if isVisible and not nextVisible then
                        nextVisible = entry
                    elseif not nextFallback then
                        nextFallback = entry
                    end
                end
            end
        end
    end

    local chosen = nextVisible or nextFallback

    return {
        totalEligible = totalEligible,
        missingCount = #missingUnits,
        missingUnits = missingUnits,
        missingByClass = missingByClass,
        nextUnit = chosen and chosen.unit or nil,
        nextUnitName = chosen and chosen.name or nil,
        nextUnitVisible = chosen and chosen.isVisible or false,
        playerRemaining = playerRemaining,
        playerMissing = playerMissing,
        minRemaining = minRemaining,
    }
end

-- Scans party/raid members for dead, connected players (excluding the player themselves).
-- Prioritizes reachable corpses (not released as ghost) for out-of-combat resurrection helpers.
-- Strictly returns nil during combat lockdown.
function BuffScanner.ScanDeadGroupMembers()
    if ns.IsInCombat() then
        return nil
    end

    local units = CollectGroupUnits()
    local deadUnits = {}
    local nextVisibleDead = nil
    local nextDead = nil
    local nextFallback = nil

    for i = 1, #units do
        local unit = units[i]
        local isSelf = (unit == "player") or (UnitIsUnit and UnitIsUnit(unit, "player"))
        if not isSelf
            and UnitExists and UnitExists(unit)
            and (not UnitIsConnected or UnitIsConnected(unit))
            and UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)
        then
            local _, classFile = UnitClass(unit)
            local unitName = UnitName and UnitName(unit) or unit
            local isVisible = (UnitIsVisible and UnitIsVisible(unit)) and true or false
            local isGhost = (UnitIsGhost and UnitIsGhost(unit)) and true or false
            local entry = {
                unit = unit,
                name = unitName,
                classFile = classFile,
                isVisible = isVisible,
                isGhost = isGhost,
            }
            deadUnits[#deadUnits + 1] = entry
            if (not isGhost) and isVisible and not nextVisibleDead then
                nextVisibleDead = entry
            elseif (not isGhost) and not nextDead then
                nextDead = entry
            elseif not nextFallback then
                nextFallback = entry
            end
        end
    end

    local chosen = nextVisibleDead or nextDead or nextFallback

    return {
        deadCount = #deadUnits,
        deadUnits = deadUnits,
        nextUnit = chosen and chosen.unit or nil,
        nextUnitName = chosen and chosen.name or nil,
        nextUnitVisible = chosen and chosen.isVisible or false,
        nextUnitIsGhost = chosen and chosen.isGhost or false,
    }
end
