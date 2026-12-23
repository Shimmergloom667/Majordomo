-- Unit tests for Core/ActionUtil.lua (stock evaluation, self/group buff evaluation, tooltip helper).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ locale = "enUS" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/ActionUtil.lua")

local AU = env.ns.ActionUtil
local L = env.ns.L

-- 1. EvaluateItemStock
local sNone = AU.EvaluateItemStock(nil, 20, 20)
assert(sNone.borderState == "disabled")

local sEmpty = AU.EvaluateItemStock({ spellID = 5504 }, 0, 20)
assert(sEmpty.borderState == "alert")

local sLow = AU.EvaluateItemStock({ spellID = 5504 }, 10, 20)
assert(sLow.borderState == "warn")

local sOk = AU.EvaluateItemStock({ spellID = 5504 }, 20, 20)
assert(sOk.borderState == "ok")

-- 2. EvaluateSelfBuff
local sbUnlearned = AU.EvaluateSelfBuff(env.ns, nil, nil)
assert(sbUnlearned.borderState == "disabled" and sbUnlearned.statusText == L.LABEL_NOT_LEARNED)

local sbMissing = AU.EvaluateSelfBuff(env.ns, { spellID = 467 }, { active = false, needsRefresh = true })
assert(sbMissing.borderState == "alert" and sbMissing.badge == "!" and sbMissing.statusText == L.LABEL_MISSING)

local sbOptional = AU.EvaluateSelfBuff(env.ns, { spellID = 467 }, { active = false, needsRefresh = true }, { optional = true })
assert(sbOptional.borderState == "normal" and sbOptional.badge == "" and sbOptional.statusText == L.LABEL_OPTIONAL_OFF)

local sbWarn = AU.EvaluateSelfBuff(env.ns, { spellID = 467 }, { active = true, needsRefresh = true, remaining = 120, expirationTime = 1120 })
assert(sbWarn.borderState == "warn" and sbWarn.badge == "2m")
assert(sbWarn.timer and sbWarn.timer.expirationTime == 1120 and sbWarn.timer.statusBase == L.LABEL_ACTIVE)

local sbOk = AU.EvaluateSelfBuff(env.ns, { spellID = 467 }, { active = true, needsRefresh = false, remaining = 600, expirationTime = 1600 })
assert(sbOk.borderState == "ok" and sbOk.badge == "10m")
assert(sbOk.timer and sbOk.timer.expirationTime == 1600 and sbOk.timer.statusBase == L.LABEL_ACTIVE)

local sbPerm = AU.EvaluateSelfBuff(env.ns, { spellID = 465 }, { active = true, needsRefresh = false, remaining = math.huge, expirationTime = 0 })
assert(sbPerm.borderState == "ok" and sbPerm.badge == "" and sbPerm.timer == nil, "Permanent buffs must not attach a countdown timer")

-- 3. EvaluateGroupBuff
local gbUnlearned = AU.EvaluateGroupBuff(env.ns, nil, nil)
assert(gbUnlearned.borderState == "disabled" and gbUnlearned.unit == "player")

local missingOthersScan = {
    totalEligible = 3,
    missingCount = 2,
    playerMissing = false,
    missingUnits = {
        { unit = "party1", name = "AllyOne", isVisible = true },
        { unit = "party2", name = "AllyTwo", isVisible = false },
    },
    nextUnit = "party1",
    nextUnitName = "AllyOne",
    nextUnitVisible = true,
}

local gbOthersOnly = AU.EvaluateGroupBuff(env.ns, { spellID = 1126 }, missingOthersScan)
assert(gbOthersOnly.unit == "party1" and gbOthersOnly.borderState == "warn" and gbOthersOnly.badge == "2" and gbOthersOnly.badgeColor ~= nil,
    "When player is buffed and only group members are missing, border must be warn (yellow)")
assert(string.find(gbOthersOnly.statusText, "AllyOne", 1, true))

local missingSelfScan = {
    totalEligible = 3,
    missingCount = 2,
    playerMissing = true,
    missingUnits = {
        { unit = "player", name = "Testplayer", isVisible = true },
        { unit = "party1", name = "AllyOne", isVisible = true },
    },
    nextUnit = "player",
    nextUnitName = "Testplayer",
    nextUnitVisible = true,
}

local gbSelfMissing = AU.EvaluateGroupBuff(env.ns, { spellID = 1126 }, missingSelfScan)
assert(gbSelfMissing.unit == "player" and gbSelfMissing.borderState == "alert" and gbSelfMissing.badge == "2",
    "When player themselves is missing the buff, border must be alert (red)")

local gbGroup = AU.EvaluateGroupBuff(env.ns, { spellID = 21849 }, missingOthersScan, {
    isGroupCast = true,
    groupModeLabel = "Gift of the Wild",
})
assert(gbGroup.unit == "player" and gbGroup.borderState == "warn")
assert(string.find(gbGroup.statusText, "Gift of the Wild", 1, true))

local buffedScan = {
    totalEligible = 3,
    missingCount = 0,
    missingUnits = {},
    playerRemaining = 1800,
    playerExpirationTime = 2800,
    minRemaining = 1200,
    minExpirationTime = 2200,
}
local gbOk = AU.EvaluateGroupBuff(env.ns, { spellID = 1126 }, buffedScan)
assert(gbOk.borderState == "ok" and gbOk.badge == "30m" and string.find(gbOk.statusText, L.LABEL_ALL_BUFFED, 1, true))
assert(gbOk.timer and gbOk.timer.expirationTime == 2800 and gbOk.timer.statusBase == L.LABEL_ALL_BUFFED)
assert(gbOthersOnly.timer == nil, "Group buff with missing units must not attach a countdown timer")

-- 4. AppendGroupMissingTooltip
local lines = {}
local mockTip = {
    AddLine = function(_, text)
        lines[#lines + 1] = text
    end,
}
AU.AppendGroupMissingTooltip(mockTip, missingOthersScan)
assert(#lines == 4, "Expected header + 2 units + click hint, got " .. tostring(#lines))
assert(string.find(lines[3], L.LABEL_OUT_OF_RANGE, 1, true))

lines = {}
AU.AppendGroupMissingTooltip(mockTip, buffedScan)
assert(#lines == 1 and lines[1] == L.LABEL_ALL_BUFFED)

-- 5. Expiring-only group buff shows warn (yellow), "expiring" status, and remaining time in tooltip
local expiringOnlyScan = {
    totalEligible = 2,
    missingCount = 2,
    actuallyMissingCount = 0,
    expiringCount = 2,
    playerMissing = true,
    playerActuallyMissing = false,
    playerExpiring = true,
    missingUnits = {
        { unit = "player", name = "Testplayer", isVisible = true, isExpiring = true, remaining = 118 },
        { unit = "party1", name = "AllyOne", isVisible = true, isExpiring = true, remaining = 95 },
    },
    nextUnit = "player",
    nextUnitName = "Testplayer",
    nextUnitVisible = true,
}
local gbExpiring = AU.EvaluateGroupBuff(env.ns, { spellID = 467 }, expiringOnlyScan)
assert(gbExpiring.borderState == "warn", "Expiring-only group buff must be warn (yellow), not alert (red)")
assert(string.find(gbExpiring.statusText, "expiring", 1, true), "Status text must say expiring, not missing")

lines = {}
AU.AppendGroupMissingTooltip(mockTip, expiringOnlyScan)
assert(string.find(lines[1], "Expiring", 1, true), "Tooltip header must say Expiring")
assert(string.find(lines[2], "(1m)", 1, true), "Tooltip entry must show remaining duration")

-- 6. Tooltip uses live expirationTime - GetTime() when available
env.clock = 1000
local liveExpiringScan = {
    totalEligible = 1,
    missingCount = 1,
    actuallyMissingCount = 0,
    expiringCount = 1,
    missingUnits = {
        { unit = "player", name = "Testplayer", isVisible = true, isExpiring = true, remaining = 55, expirationTime = 1055 },
    },
    nextUnit = "player",
    nextUnitName = "Testplayer",
    nextUnitVisible = true,
}
env.clock = 1012 -- 43s remaining live
lines = {}
AU.AppendGroupMissingTooltip(mockTip, liveExpiringScan)
assert(string.find(lines[2], "(43s)", 1, true), "Tooltip should compute live remaining seconds from expirationTime, got: " .. tostring(lines[2]))

print("ActionUtil tests passed")
