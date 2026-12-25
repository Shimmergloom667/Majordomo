-- Unit tests for Core/BuffScanner.lua (combat safety, secret values, permanent buffs, group/class scans).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ clock = 1000, inGroup = true })
env:LoadFile("Core/BuffScanner.lua")
local BuffScanner = env.ns.BuffScanner

local intSet = { [1459] = true, [1460] = true, [23028] = true }
local mightSet = { [19740] = true }
local wisdomSet = { [19742] = true }

-- 1. Combat lockdown strictly returns nil and NEVER invokes C_UnitAuras
env.inCombat = true
env.auraApiCalls = 0
assert(BuffScanner.GetUnitBuffInfo("player", intSet) == nil)
assert(BuffScanner.GetUnitBuffsWithSource("player", intSet) == nil)
assert(BuffScanner.ScanSelf(intSet, 300) == nil)
assert(BuffScanner.ScanGroup(intSet, nil, 300) == nil)
assert(BuffScanner.ScanGroupByClass({ MAGE = wisdomSet }, mightSet, 300) == nil)
assert(env.auraApiCalls == 0, "BuffScanner must never call C_UnitAuras in combat")
env.inCombat = false

-- 2. ScanSelf: missing, active, expiring, permanent (expirationTime == 0 -> math.huge)
local sMissing = BuffScanner.ScanSelf(intSet, 300)
assert(sMissing.active == false and sMissing.needsRefresh == true and sMissing.expirationTime == 0)

env:SetBuff("player", 1460, 120) -- 2 min remaining (< 300 threshold)
local sExpiring = BuffScanner.ScanSelf(intSet, 300)
assert(sExpiring.active == true and sExpiring.needsRefresh == true and sExpiring.remaining == 120 and sExpiring.expirationTime == 1120 and sExpiring.spellId == 1460)

env.buffs.player = {}
env:SetBuff("player", 23028, 1800) -- 30 min remaining
local sOk = BuffScanner.ScanSelf(intSet, 300)
assert(sOk.active == true and sOk.needsRefresh == false and sOk.remaining == 1800 and sOk.expirationTime == 2800)

env.buffs.player = {}
env:SetBuff("player", 1459, math.huge) -- permanent aura (expirationTime = 0)
local sPerm = BuffScanner.ScanSelf(intSet, 300)
assert(sPerm.active == true and sPerm.needsRefresh == false and sPerm.remaining == math.huge and sPerm.expirationTime == 0)

-- 3. Secret values in strict vs non-strict mode
local secretToken = {}
env.secretSet[secretToken] = true
env.buffs.player = { { spellId = secretToken, expirationTime = 1500 } }
assert(BuffScanner.GetUnitBuffInfo("player", intSet, true) == nil, "strict mode must return nil on secret spellId")
local nonStrict = BuffScanner.GetUnitBuffInfo("player", intSet, false)
assert(nonStrict and nonStrict.active == false, "non-strict mode skips secret entry cleanly")

env.buffs.player = {
    { spellId = 1459, expirationTime = 1500, duration = 600, sourceUnit = "player" },
    { spellId = 1460, expirationTime = 0, duration = 0, sourceUnit = "party1" },
}
local sourced = BuffScanner.GetUnitBuffsWithSource("player", intSet)
assert(#sourced == 2 and sourced[1].sourceUnit == "player" and sourced[1].remaining == 500
    and sourced[2].sourceUnit == "party1" and sourced[2].remaining == math.huge,
    "source scan returns all matching casters and durations")
env.buffs.player[2].sourceUnit = secretToken
assert(BuffScanner.GetUnitBuffsWithSource("player", intSet) == nil, "secret caster invalidates source scan")
env.buffs.player[2].sourceUnit = nil
assert(BuffScanner.GetUnitBuffsWithSource("player", intSet) == nil, "missing caster invalidates source scan")

-- 4. ScanGroup: respects eligibleClassSet, ignores dead/offline, prefers visible over out-of-range
env.buffs = {}
env.units = {
    player = { class = "MAGE", name = "SelfMage", guid = "P-1", visible = true, connected = true },
    party1 = { class = "WARRIOR", name = "Tank", guid = "P-2", visible = true, connected = true },
    party2 = { class = "PRIEST", name = "FarPriest", guid = "P-3", visible = false, connected = true },
    party3 = { class = "WARLOCK", name = "NearLock", guid = "P-4", visible = true, connected = true },
    party4 = { class = "DRUID", name = "DeadDruid", guid = "P-5", visible = true, connected = true, dead = true },
}
env:SetBuff("player", 1460, 1800)
local manaClasses = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true }
local grp = BuffScanner.ScanGroup(intSet, manaClasses, 300)
assert(grp.totalEligible == 3, "Warrior (non-mana) and dead Druid must be excluded; expected 3, got " .. tostring(grp.totalEligible))
assert(grp.missingCount == 2, "FarPriest and NearLock missing; got " .. tostring(grp.missingCount))
assert(grp.nextUnit == "party3" and grp.nextUnitName == "NearLock" and grp.nextUnitVisible == true,
    "Must prioritize visible unit over out-of-range unit")
assert(grp.playerRemaining == 1800 and grp.playerExpirationTime == 2800 and grp.minExpirationTime == 2800 and grp.playerMissing == false)

-- 5. ScanGroupByClass: different expected buff sets per class
env.buffs = {}
env:SetBuff("party1", 19740, 600) -- Warrior has Might
env:SetBuff("party2", 19740, 600) -- Priest has Might, but expects Wisdom!
local byClass = BuffScanner.ScanGroupByClass(
    { WARRIOR = mightSet, PRIEST = wisdomSet, MAGE = wisdomSet },
    nil,
    300
)
assert(byClass.totalEligible == 3, "Expected 3 matched classes (player, party1, party2)")
assert(byClass.missingCount == 2, "player (MAGE) and party2 (PRIEST) missing Wisdom")
assert(byClass.playerMissing == true, "player is missing Wisdom")
assert(byClass.missingByClass.PRIEST and #byClass.missingByClass.PRIEST == 1)
assert(byClass.missingByClass.WARRIOR == nil)

-- 6. ScanGroup with custom predicate filter (e.g., player + TANK role only)
env.buffs = {}
env.units.party1.role = "TANK"
env.units.party2.role = "HEALER"
env.units.party3.role = "DAMAGER"
local tankOnly = BuffScanner.ScanGroup(intSet, function(unit)
    return unit == "player" or UnitGroupRolesAssigned(unit) == "TANK"
end, 300)
assert(tankOnly.totalEligible == 2, "Expected player + party1 (TANK), got " .. tostring(tankOnly.totalEligible))
assert(tankOnly.missingCount == 2)

-- 7. ScanDeadGroupMembers: excludes player, prefers visible non-ghost corpse, blocked in combat
env.units.player.dead = true
env.units.party1.dead = false
env.units.party2.ghost = true
env.units.party2.visible = true
env.units.party3.dead = true
env.units.party3.visible = false
env.units.party4.dead = true
env.units.party4.visible = true

local dead = BuffScanner.ScanDeadGroupMembers()
assert(dead.deadCount == 3, "Expected 3 dead party members (excluding player), got " .. tostring(dead.deadCount))
assert(dead.nextUnit == "party4" and dead.nextUnitIsGhost == false and dead.nextUnitVisible == true,
    "Must prioritize visible non-ghost corpse (party4)")

env.inCombat = true
assert(BuffScanner.ScanDeadGroupMembers() == nil, "ScanDeadGroupMembers must return nil in combat")
env.inCombat = false

-- 8. Short-duration buff threshold capping & expiring vs actually missing
assert(BuffScanner.GetEffectiveThreshold(300, 3600) == 300, "60m buff keeps full 5m threshold")
assert(BuffScanner.GetEffectiveThreshold(300, 600) == 120, "10m buff (Thorns) caps threshold at 20% (2m)")
assert(BuffScanner.GetEffectiveThreshold(300, 300) == 60, "5m buff caps threshold at 20% (1m)")

env.units = {
    player = { class = "DRUID", name = "SelfDruid", guid = "P-1", visible = true, connected = true },
    party1 = { class = "ROGUE", name = "AllyRogue", guid = "P-2", visible = true, connected = true },
}
env.buffs = {}
env:SetBuff("player", 467, 240, 600) -- 4m left on 10m Thorns
env:SetBuff("party1", 467, 240, 600)
local thornsSet = { [467] = true }
local thornsOk = BuffScanner.ScanGroup(thornsSet, nil, 300)
assert(thornsOk.missingCount == 0, "4m remaining on 10m Thorns must not warn even with 5m global threshold")

env.buffs = {}
env:SetBuff("player", 467, 118, 600) -- 1m 58s left on 10m Thorns (< 2m cap)
env:SetBuff("party1", 467, 118, 600)
local thornsExp = BuffScanner.ScanGroup(thornsSet, nil, 300)
assert(thornsExp.missingCount == 2 and thornsExp.actuallyMissingCount == 0 and thornsExp.expiringCount == 2,
    "Both units have Thorns active and expiring, not actually missing")
assert(thornsExp.playerActuallyMissing == false and thornsExp.playerExpiring == true)
assert(thornsExp.missingUnits[1].isExpiring == true and thornsExp.missingUnits[1].remaining == 118 and thornsExp.missingUnits[1].expirationTime == 1118)

-- 9. Real spell range check (C_Spell.IsSpellInRange) + self-first priority in raids
env.inGroup = true
env.inRaid = false
env.units = {
    player = { class = "DRUID", name = "SelfDruid", guid = "P-1", visible = true, connected = true },
    party1 = { class = "ROGUE", name = "FarMate", guid = "P-2", visible = true, inRange = false, connected = true },
    party2 = { class = "PRIEST", name = "NearMate", guid = "P-3", visible = true, inRange = true, connected = true },
}
env.buffs = {}
env:SetBuff("player", 5232, 3600, 3600)
local wildSet = { [5232] = true }
local ranged = BuffScanner.ScanGroup(wildSet, nil, 300, 5232)
assert(ranged.missingCount == 2)
assert(ranged.missingUnits[1].unit == "party1" and ranged.missingUnits[1].isVisible == false,
    "Visible unit beyond 30 yd spell range must be flagged out of range")
assert(ranged.nextUnit == "party2" and ranged.nextUnitVisible == true,
    "Must pick in-range party2 over out-of-range party1")

-- In raid, self (raid2) is prioritized ahead of earlier missing raid1
env.inRaid = true
env.units = {
    player = { class = "DRUID", name = "SelfDruid", guid = "P-1", visible = true, connected = true },
    raid1 = { class = "WARRIOR", name = "OtherRaider", guid = "P-2", visible = true, inRange = true, connected = true },
    raid2 = { class = "DRUID", name = "SelfDruid", guid = "P-1", visible = true, inRange = true, connected = true },
}
env.buffs = {}
local raidScan = BuffScanner.ScanGroup(wildSet, nil, 300, 5232)
assert(raidScan.missingCount == 2 and raidScan.nextUnit == "raid2",
    "Self (raid2) must be prioritized first in raids when missing the buff")

print("BuffScanner tests passed")
