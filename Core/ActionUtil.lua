local _, ns = ...
local L = ns.L

local ActionUtil = {}
ns.ActionUtil = ActionUtil

-- Shared status color palette across all class modules.
ActionUtil.COLORS = {
    disabled = { 0.60, 0.62, 0.68 },
    normal = { 0.78, 0.86, 0.96 },
    muted = { 0.72, 0.76, 0.84 },
    ok = { 0.65, 0.90, 0.72 },
    warn = { 0.95, 0.78, 0.30 },
    alert = { 0.95, 0.42, 0.42 },
    summaryReady = { 0.55, 0.85, 0.65 },
    summaryAlert = { 0.95, 0.48, 0.48 },
    badgeAlert = { 1.00, 0.35, 0.35 },
}

-- Evaluates bag stock state for conjured items or reagents.
function ActionUtil.EvaluateItemStock(spell, count, lowThreshold)
    if not spell then
        return {
            borderState = "disabled",
            statusColor = ActionUtil.COLORS.disabled,
        }
    end
    local n = type(count) == "number" and count or 0
    if n <= 0 then
        return {
            borderState = "alert",
            statusColor = ActionUtil.COLORS.alert,
        }
    end
    if type(lowThreshold) == "number" and n < lowThreshold then
        return {
            borderState = "warn",
            statusColor = ActionUtil.COLORS.warn,
        }
    end
    return {
        borderState = "ok",
        statusColor = ActionUtil.COLORS.ok,
    }
end

local function MakeTimer(expirationTime, statusBase, duration)
    if type(expirationTime) == "number" and expirationTime > 0 then
        return {
            expirationTime = expirationTime,
            duration = (type(duration) == "number" and duration > 0) and duration or 0,
            statusBase = statusBase,
        }
    end
    return nil
end

-- Evaluates status, border, color, and badge for a self-buff action descriptor.
-- opts: { optional = bool, optionalOffText = string, missingText = string }
function ActionUtil.EvaluateSelfBuff(core, spell, scan, opts)
    opts = opts or {}
    if not spell then
        return {
            borderState = "disabled",
            statusColor = ActionUtil.COLORS.disabled,
            statusText = L.LABEL_NOT_LEARNED,
            badge = "",
        }
    end

    if scan and scan.active then
        local dur = core.FormatDuration(scan.remaining)
        local hasTimedDur = (dur ~= "" and dur ~= "--")
        local statusText = hasTimedDur and string.format("%s (%s)", L.LABEL_ACTIVE, dur) or L.LABEL_ACTIVE
        local badge = hasTimedDur and dur or ""
        local timer = hasTimedDur and MakeTimer(scan.expirationTime, L.LABEL_ACTIVE, scan.duration) or nil
        if scan.needsRefresh then
            return {
                borderState = "warn",
                statusColor = ActionUtil.COLORS.warn,
                statusText = statusText,
                badge = badge,
                timer = timer,
            }
        end
        return {
            borderState = "ok",
            statusColor = ActionUtil.COLORS.ok,
            statusText = statusText,
            badge = badge,
            timer = timer,
        }
    end

    if opts.optional then
        return {
            borderState = "normal",
            statusColor = ActionUtil.COLORS.muted,
            statusText = opts.optionalOffText or L.LABEL_OPTIONAL_OFF,
            badge = "",
        }
    end

    return {
        borderState = "alert",
        statusColor = ActionUtil.COLORS.alert,
        statusText = opts.missingText or L.LABEL_MISSING,
        badge = "!",
    }
end

-- Evaluates status, unit, border, color, and badge for a group/solo buff action descriptor.
-- opts: { isGroupCast = bool, groupModeLabel = string, customNextStatus = string }
function ActionUtil.EvaluateGroupBuff(core, spell, groupScan, opts)
    opts = opts or {}
    if not spell then
        return {
            unit = "player",
            borderState = "disabled",
            statusColor = ActionUtil.COLORS.disabled,
            statusText = L.LABEL_NOT_LEARNED,
            badge = "",
            badgeColor = nil,
        }
    end

    if groupScan and groupScan.missingCount and groupScan.missingCount > 0 then
        local unit = opts.isGroupCast and "player" or (groupScan.nextUnit or "player")
        local onlyExpiring = (groupScan.actuallyMissingCount == 0 and (groupScan.expiringCount or 0) > 0)
        local countLabel = string.format(onlyExpiring and L.LABEL_EXPIRING_COUNT or L.LABEL_MISSING_COUNT, groupScan.missingCount)
        local statusText
        if opts.isGroupCast and opts.groupModeLabel then
            statusText = string.format("%s (%s)", countLabel, opts.groupModeLabel)
        elseif groupScan.nextUnitName then
            if groupScan.nextUnitVisible then
                statusText = opts.customNextStatus or string.format("%s - %s", countLabel, groupScan.nextUnitName)
            else
                statusText = string.format("%s (%s)", countLabel, L.LABEL_OUT_OF_RANGE)
            end
        else
            statusText = countLabel
        end

        -- Alert (red) only when the player themselves completely lacks the buff.
        -- Warn (yellow) when the player still has the buff (expiring soon or only others missing/expiring).
        local selfActuallyMissing = groupScan.playerActuallyMissing
        if selfActuallyMissing == nil then
            local playerMissing = groupScan.playerMissing
            if playerMissing == nil and type(groupScan.missingUnits) == "table" then
                playerMissing = false
                for i = 1, #groupScan.missingUnits do
                    local entry = groupScan.missingUnits[i]
                    if entry.unit == "player" and not entry.isExpiring then
                        playerMissing = true
                        break
                    end
                end
            end
            selfActuallyMissing = (playerMissing ~= false) and (not onlyExpiring)
        end

        return {
            unit = unit,
            borderState = selfActuallyMissing and "alert" or "warn",
            statusColor = selfActuallyMissing and ActionUtil.COLORS.alert or ActionUtil.COLORS.warn,
            statusText = statusText,
            badge = tostring(groupScan.missingCount),
            badgeColor = selfActuallyMissing and ActionUtil.COLORS.badgeAlert or ActionUtil.COLORS.warn,
            partyStates = groupScan.partyStates,
        }
    end

    local rem = nil
    local expTime = nil
    local durTotal = nil
    if groupScan then
        if groupScan.playerRemaining ~= nil then
            rem = groupScan.playerRemaining
            expTime = groupScan.playerExpirationTime
            durTotal = groupScan.playerDuration
        else
            rem = groupScan.minRemaining
            expTime = groupScan.minExpirationTime
            durTotal = groupScan.minDuration
        end
    end
    local dur = rem and core.FormatDuration(rem) or ""
    local hasTimedDur = (dur ~= "" and dur ~= "--")
    local isSolo = (not groupScan) or ((groupScan.totalEligible or 1) <= 1)
    local baseText = isSolo and L.LABEL_ACTIVE or L.LABEL_ALL_BUFFED
    local statusText = hasTimedDur and string.format("%s (%s)", baseText, dur) or baseText
    local badge = hasTimedDur and dur or ""
    local timer = hasTimedDur and MakeTimer(expTime, baseText, durTotal) or nil

    return {
        unit = "player",
        borderState = "ok",
        statusColor = ActionUtil.COLORS.ok,
        statusText = statusText,
        badge = badge,
        badgeColor = nil,
        timer = timer,
        partyStates = groupScan and groupScan.partyStates or nil,
    }
end

-- Appends the standard missing/expiring members list (or all-buffed line) to a GameTooltip.
-- opts: { maxEntries = 10, formatSuffix = function(entry), showAllBuffed = true }
function ActionUtil.AppendGroupMissingTooltip(tooltip, groupScan, opts)
    if not (tooltip and groupScan) then
        return
    end
    opts = opts or {}
    local maxEntries = opts.maxEntries or 10

    if groupScan.missingCount and groupScan.missingCount > 0 then
        local onlyExpiring = (groupScan.actuallyMissingCount == 0 and (groupScan.expiringCount or 0) > 0)
        if onlyExpiring then
            tooltip:AddLine(string.format(L.TIP_GROUP_EXPIRING_HEADER, groupScan.missingCount), 0.95, 0.78, 0.30)
        else
            tooltip:AddLine(string.format(L.TIP_GROUP_MISSING_HEADER, groupScan.missingCount), 1.0, 0.45, 0.45)
        end
        local units = groupScan.missingUnits or {}
        local limit = math.min(#units, maxEntries)
        for idx = 1, limit do
            local entry = units[idx]
            local suffix = ""
            if entry.isExpiring and ns.FormatDuration then
                local rem = entry.remaining
                if type(entry.expirationTime) == "number" and entry.expirationTime > 0 and GetTime then
                    rem = math.max(0, entry.expirationTime - GetTime())
                end
                if type(rem) == "number" and rem > 0 then
                    suffix = " (" .. ns.FormatDuration(rem) .. ")"
                end
            end
            if not entry.isVisible then
                suffix = suffix .. " (" .. L.LABEL_OUT_OF_RANGE .. ")"
            end
            if type(opts.formatSuffix) == "function" then
                suffix = opts.formatSuffix(entry, suffix) or suffix
            end
            tooltip:AddLine("  - " .. tostring(entry.name) .. suffix, 0.9, 0.9, 0.9)
        end
        if groupScan.nextUnitName then
            tooltip:AddLine(string.format(L.TIP_CLICK_TO_BUFF, groupScan.nextUnitName), 0.6, 0.9, 0.6)
        end
    elseif opts.showAllBuffed ~= false then
        tooltip:AddLine(L.LABEL_ALL_BUFFED, 0.6, 0.9, 0.6)
    end
end
