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

-- Checks whether a unit is within casting range of rangeSpellID (or fallback UnitInRange / UnitIsVisible).
-- Always returns true for the player themselves. Safe against combat/secret values.
function BuffScanner.IsUnitInRange(unit, rangeSpellID, isSelf)
    if isSelf or unit == "player" or (UnitIsUnit and UnitIsUnit(unit, "player")) then
        return true
    end
    if type(unit) ~= "string" then
        return false
    end
    if type(rangeSpellID) == "number" and C_Spell and type(C_Spell.IsSpellInRange) == "function" then
        local ok, inRange = pcall(C_Spell.IsSpellInRange, rangeSpellID, unit)
        if ok and not IsSecret(inRange) and type(inRange) == "boolean" then
            return inRange
        end
    end
    if type(UnitInRange) == "function" then
        local ok, inRange, checkedRange = pcall(UnitInRange, unit)
        if ok and not IsSecret(inRange) and not IsSecret(checkedRange) and checkedRange and type(inRange) == "boolean" then
            return inRange
        end
    end
    return (UnitIsVisible and UnitIsVisible(unit)) and true or false
end

-- Caps the refresh warning threshold for short-duration buffs (e.g. 10m Thorns -> 2m,
-- 5m Blessings -> 1m) while preserving the user's setting (3m/5m/10m) for 30m-60m buffs.
function BuffScanner.GetEffectiveThreshold(thresholdSeconds, durationSeconds)
    local threshold = type(thresholdSeconds) == "number" and thresholdSeconds or 300
    if type(durationSeconds) == "number" and durationSeconds > 0 and durationSeconds ~= math.huge then
        local maxForBuff = durationSeconds * 0.2
        if maxForBuff < threshold then
            return maxForBuff
        end
    end
    return threshold
end

-- Returns every matching aura, including its caster token, or nil for an incomplete scan.
function BuffScanner.GetUnitBuffsWithSource(unit, validSpellIdSet)
    if ns.IsInCombat() or type(unit) ~= "string" or type(validSpellIdSet) ~= "table"
        or not UnitExists or not UnitExists(unit)
        or not (C_UnitAuras and type(C_UnitAuras.GetBuffDataByIndex) == "function") then
        return nil
    end
    local result = {}
    local now = GetTime and GetTime() or 0
    for idx = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, unit, idx)
        if not ok or IsSecret(aura) then return nil end
        if not aura then return result end
        local okFields, spellId, source, expiration, duration = pcall(function()
            return aura.spellId, aura.sourceUnit, aura.expirationTime, aura.duration
        end)
        if not okFields or IsSecret(spellId) or type(spellId) ~= "number" then return nil end
        if validSpellIdSet[spellId] then
            if IsSecret(source) or type(source) ~= "string" or source == ""
                or IsSecret(expiration) or type(expiration) ~= "number"
                or IsSecret(duration) or (duration ~= nil and type(duration) ~= "number") then
                return nil
            end
            result[#result + 1] = {
                spellId = spellId,
                sourceUnit = source,
                remaining = expiration == 0 and math.huge or math.max(0, expiration - now),
                expirationTime = expiration == 0 and 0 or expiration,
                duration = duration or 0,
            }
        end
    end
    return nil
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
    local bestDuration = nil
    local bestExpirationTime = 0
    local bestApplications = 0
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
                local okDur, durVal = pcall(function() return aura.duration end)
                local duration = 0
                if okDur and not IsSecret(durVal) and type(durVal) == "number" and durVal > 0 then
                    duration = durVal
                end
                local okApps, appsVal = pcall(function() return aura.applications end)
                local applications = 0
                if okApps and not IsSecret(appsVal) and type(appsVal) == "number" and appsVal > 0 then
                    applications = appsVal
                end
                local remaining = 0
                local expirationTime = 0
                if okExp and not IsSecret(expTime) and type(expTime) == "number" then
                    if expTime == 0 then
                        remaining = math.huge
                    else
                        remaining = math.max(0, expTime - now)
                        expirationTime = expTime
                    end
                end
                if not bestRemaining or remaining > bestRemaining then
                    bestRemaining = remaining
                    bestDuration = duration
                    bestExpirationTime = expirationTime
                    bestApplications = applications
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
            duration = bestDuration or 0,
            expirationTime = bestExpirationTime or 0,
            applications = bestApplications or 0,
            spellId = matchedSpellId,
        }
    end

    return { active = false, remaining = 0, duration = 0, expirationTime = 0, applications = 0, spellId = nil }
end

function BuffScanner.ScanSelf(validSpellIdSet, thresholdSeconds)
    if ns.IsInCombat() then
        return nil
    end
    local info = BuffScanner.GetUnitBuffInfo("player", validSpellIdSet)
    if not info then
        return nil
    end
    local effThreshold = BuffScanner.GetEffectiveThreshold(thresholdSeconds, info.duration)
    local needsRefresh = (not info.active) or (info.remaining ~= math.huge and info.remaining < effThreshold)
    return {
        active = info.active,
        needsRefresh = needsRefresh,
        remaining = info.remaining,
        duration = info.duration or 0,
        expirationTime = info.expirationTime or 0,
        applications = info.applications or 0,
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

function BuffScanner.ScanGroup(validSpellIdSet, eligibleFilter, thresholdSeconds, rangeSpellID)
    if ns.IsInCombat() then
        return nil
    end

    local threshold = type(thresholdSeconds) == "number" and thresholdSeconds or 300
    local units = CollectGroupUnits()
    local totalEligible = 0
    local missingUnits = {}
    local actuallyMissingCount = 0
    local expiringCount = 0
    local nextSelf = nil
    local nextVisible = nil
    local nextFallback = nil
    local playerRemaining = nil
    local playerExpirationTime = nil
    local playerDuration = nil
    local playerMissing = false
    local playerActuallyMissing = false
    local playerExpiring = false
    local minRemaining = nil
    local minExpirationTime = nil
    local minDuration = nil
    local isPartyOnly = (IsInGroup and IsInGroup()) and (not (IsInRaid and IsInRaid()))
    local partyStates = isPartyOnly and {} or nil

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
                        playerExpirationTime = buffInfo.expirationTime
                        playerDuration = buffInfo.duration
                    end
                    if buffInfo.remaining and (not minRemaining or buffInfo.remaining < minRemaining) then
                        minRemaining = buffInfo.remaining
                        minExpirationTime = buffInfo.expirationTime
                        minDuration = buffInfo.duration
                    end
                end
                local effThreshold = BuffScanner.GetEffectiveThreshold(threshold, buffInfo and buffInfo.duration)
                local isExpiring = (buffInfo and buffInfo.active) and true or false
                local needsBuff = (not buffInfo) or (not buffInfo.active)
                    or (buffInfo.remaining ~= math.huge and buffInfo.remaining < effThreshold)

                if partyStates then
                    local pIdx = tonumber(string.match(unit, "^party(%d+)$"))
                    if pIdx and pIdx >= 1 and pIdx <= 4 then
                        partyStates[pIdx] = {
                            index = pIdx,
                            unit = unit,
                            classFile = classFile,
                            covered = not needsBuff,
                        }
                    end
                end

                if needsBuff then
                    if isExpiring then
                        expiringCount = expiringCount + 1
                    else
                        actuallyMissingCount = actuallyMissingCount + 1
                    end
                    if isSelf then
                        playerMissing = true
                        if isExpiring then
                            playerExpiring = true
                        else
                            playerActuallyMissing = true
                        end
                    end
                    local unitName = UnitName and UnitName(unit) or unit
                    local isInRange = BuffScanner.IsUnitInRange(unit, rangeSpellID, isSelf)
                    local entry = {
                        unit = unit,
                        name = unitName,
                        classFile = classFile,
                        remaining = buffInfo and buffInfo.remaining or 0,
                        expirationTime = buffInfo and buffInfo.expirationTime or 0,
                        isExpiring = isExpiring,
                        isVisible = isInRange,
                    }
                    missingUnits[#missingUnits + 1] = entry
                    if isSelf and not nextSelf then
                        nextSelf = entry
                    elseif isInRange and not nextVisible then
                        nextVisible = entry
                    elseif not nextFallback then
                        nextFallback = entry
                    end
                end
            end
        end
    end

    local chosen = nextSelf or nextVisible or nextFallback

    return {
        totalEligible = totalEligible,
        missingCount = #missingUnits,
        actuallyMissingCount = actuallyMissingCount,
        expiringCount = expiringCount,
        missingUnits = missingUnits,
        nextUnit = chosen and chosen.unit or nil,
        nextUnitName = chosen and chosen.name or nil,
        nextUnitVisible = chosen and chosen.isVisible or false,
        playerRemaining = playerRemaining,
        playerExpirationTime = playerExpirationTime,
        playerDuration = playerDuration,
        playerMissing = playerMissing,
        playerActuallyMissing = playerActuallyMissing,
        playerExpiring = playerExpiring,
        minRemaining = minRemaining,
        minExpirationTime = minExpirationTime,
        minDuration = minDuration,
        partyStates = partyStates,
    }
end

-- Scans group/raid members where each class expects its own valid spell-ID set
-- (e.g. Paladin Blessings: WARRIOR -> Might/Kings, PRIEST -> Wisdom/Kings).
-- spellSetByClass: { [classFile] = validSpellIdSet } (optional fallback: defaultSpellSet).
-- Strictly returns nil when in combat lockdown.
function BuffScanner.ScanGroupByClass(spellSetByClass, defaultSpellSet, thresholdSeconds, rangeSpellID)
    if ns.IsInCombat() then
        return nil
    end

    local threshold = type(thresholdSeconds) == "number" and thresholdSeconds or 300
    local units = CollectGroupUnits()
    local totalEligible = 0
    local missingUnits = {}
    local missingByClass = {}
    local actuallyMissingCount = 0
    local expiringCount = 0
    local nextSelf = nil
    local nextVisible = nil
    local nextFallback = nil
    local playerRemaining = nil
    local playerExpirationTime = nil
    local playerDuration = nil
    local playerMissing = false
    local playerActuallyMissing = false
    local playerExpiring = false
    local minRemaining = nil
    local minExpirationTime = nil
    local minDuration = nil
    local isPartyOnly = (IsInGroup and IsInGroup()) and (not (IsInRaid and IsInRaid()))
    local partyStates = isPartyOnly and {} or nil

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
                        playerExpirationTime = buffInfo.expirationTime
                        playerDuration = buffInfo.duration
                    end
                    if buffInfo.remaining and (not minRemaining or buffInfo.remaining < minRemaining) then
                        minRemaining = buffInfo.remaining
                        minExpirationTime = buffInfo.expirationTime
                        minDuration = buffInfo.duration
                    end
                end
                local effThreshold = BuffScanner.GetEffectiveThreshold(threshold, buffInfo and buffInfo.duration)
                local isExpiring = (buffInfo and buffInfo.active) and true or false
                local needsBuff = (not buffInfo) or (not buffInfo.active)
                    or (buffInfo.remaining ~= math.huge and buffInfo.remaining < effThreshold)

                if partyStates then
                    local pIdx = tonumber(string.match(unit, "^party(%d+)$"))
                    if pIdx and pIdx >= 1 and pIdx <= 4 then
                        partyStates[pIdx] = {
                            index = pIdx,
                            unit = unit,
                            classFile = classFile,
                            covered = not needsBuff,
                        }
                    end
                end

                if needsBuff then
                    if isExpiring then
                        expiringCount = expiringCount + 1
                    else
                        actuallyMissingCount = actuallyMissingCount + 1
                    end
                    if isSelf then
                        playerMissing = true
                        if isExpiring then
                            playerExpiring = true
                        else
                            playerActuallyMissing = true
                        end
                    end
                    local unitName = UnitName and UnitName(unit) or unit
                    local isInRange = BuffScanner.IsUnitInRange(unit, rangeSpellID, isSelf)
                    local entry = {
                        unit = unit,
                        name = unitName,
                        classFile = classFile,
                        remaining = buffInfo and buffInfo.remaining or 0,
                        expirationTime = buffInfo and buffInfo.expirationTime or 0,
                        isExpiring = isExpiring,
                        isVisible = isInRange,
                    }
                    missingUnits[#missingUnits + 1] = entry
                    if classFile then
                        if not missingByClass[classFile] then
                            missingByClass[classFile] = {}
                        end
                        missingByClass[classFile][#missingByClass[classFile] + 1] = entry
                    end
                    if isSelf and not nextSelf then
                        nextSelf = entry
                    elseif isInRange and not nextVisible then
                        nextVisible = entry
                    elseif not nextFallback then
                        nextFallback = entry
                    end
                end
            end
        end
    end

    local chosen = nextSelf or nextVisible or nextFallback

    return {
        totalEligible = totalEligible,
        missingCount = #missingUnits,
        actuallyMissingCount = actuallyMissingCount,
        expiringCount = expiringCount,
        missingUnits = missingUnits,
        missingByClass = missingByClass,
        nextUnit = chosen and chosen.unit or nil,
        nextUnitName = chosen and chosen.name or nil,
        nextUnitVisible = chosen and chosen.isVisible or false,
        playerRemaining = playerRemaining,
        playerExpirationTime = playerExpirationTime,
        playerDuration = playerDuration,
        playerMissing = playerMissing,
        playerActuallyMissing = playerActuallyMissing,
        playerExpiring = playerExpiring,
        minRemaining = minRemaining,
        minExpirationTime = minExpirationTime,
        minDuration = minDuration,
        partyStates = partyStates,
    }
end

-- Scans party/raid members for dead, connected players (excluding the player themselves).
-- Prioritizes reachable corpses (not released as ghost) for out-of-combat resurrection helpers.
-- Strictly returns nil during combat lockdown.
function BuffScanner.ScanDeadGroupMembers(rangeSpellID)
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
            local isInRange = BuffScanner.IsUnitInRange(unit, rangeSpellID, false)
            local isGhost = (UnitIsGhost and UnitIsGhost(unit)) and true or false
            local entry = {
                unit = unit,
                name = unitName,
                classFile = classFile,
                isVisible = isInRange,
                isGhost = isGhost,
            }
            deadUnits[#deadUnits + 1] = entry
            if (not isGhost) and isInRange and not nextVisibleDead then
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
