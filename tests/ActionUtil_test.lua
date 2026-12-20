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

local sbWarn = AU.EvaluateSelfBuff(env.ns, { spellID = 467 }, { active = true, needsRefresh = true, remaining = 120 })
assert(sbWarn.borderState == "warn" and sbWarn.badge == "2m")

local sbOk = AU.EvaluateSelfBuff(env.ns, { spellID = 467 }, { active = true, needsRefresh = false, remaining = 600 })
assert(sbOk.borderState == "ok" and sbOk.badge == "10m")

-- 3. EvaluateGroupBuff
local gbUnlearned = AU.EvaluateGroupBuff(env.ns, nil, nil)
assert(gbUnlearned.borderState == "disabled" and gbUnlearned.unit == "player")

local missingScan = {
    totalEligible = 3,
    missingCount = 2,
    missingUnits = {
        { unit = "party1", name = "AllyOne", isVisible = true },
        { unit = "party2", name = "AllyTwo", isVisible = false },
    },
    nextUnit = "party1",
    nextUnitName = "AllyOne",
    nextUnitVisible = true,
}

local gbSingle = AU.EvaluateGroupBuff(env.ns, { spellID = 1126 }, missingScan)
assert(gbSingle.unit == "party1" and gbSingle.borderState == "alert" and gbSingle.badge == "2" and gbSingle.badgeColor ~= nil)
assert(string.find(gbSingle.statusText, "AllyOne", 1, true))

local gbGroup = AU.EvaluateGroupBuff(env.ns, { spellID = 21849 }, missingScan, {
    isGroupCast = true,
    groupModeLabel = "Gift of the Wild",
})
assert(gbGroup.unit == "player" and gbGroup.borderState == "alert")
assert(string.find(gbGroup.statusText, "Gift of the Wild", 1, true))

local buffedScan = {
    totalEligible = 3,
    missingCount = 0,
    missingUnits = {},
    playerRemaining = 1800,
    minRemaining = 1200,
}
local gbOk = AU.EvaluateGroupBuff(env.ns, { spellID = 1126 }, buffedScan)
assert(gbOk.borderState == "ok" and gbOk.badge == "30m" and string.find(gbOk.statusText, L.LABEL_ALL_BUFFED, 1, true))

-- 4. AppendGroupMissingTooltip
local lines = {}
local mockTip = {
    AddLine = function(_, text)
        lines[#lines + 1] = text
    end,
}
AU.AppendGroupMissingTooltip(mockTip, missingScan)
assert(#lines == 4, "Expected header + 2 units + click hint, got " .. tostring(#lines))
assert(string.find(lines[3], L.LABEL_OUT_OF_RANGE, 1, true))

lines = {}
AU.AppendGroupMissingTooltip(mockTip, buffedScan)
assert(#lines == 1 and lines[1] == L.LABEL_ALL_BUFFED)

print("ActionUtil tests passed")
