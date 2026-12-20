-- Unit tests for Core/SpecInspector.lua (WoW Forever C_Traits API, 0-point nil handling, throttling, combat/secret safety).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ clock = 1000, playerClass = "WARRIOR", inGroup = true })
env:LoadFile("Core/SpecInspector.lua")
local SI = env.ns.SpecInspector
SI.Init()

-- 1. Self talent tree via C_ClassTalents.GetActiveConfigID (live Forever Warrior 3/11/31 -> protection)
env.activeTraitConfigID = 2696922
env:SetTraitConfig(2696922, 1117, {
    { groupID = 11650, skillLineID = 26, name = "Arms", spent = 3 },
    { groupID = 11657, skillLineID = 256, name = "Fury", spent = 11 },
    { groupID = 11670, skillLineID = 257, name = "Protection", spent = 31 },
})
local selfSpec, selfPts = SI.ReadTalentTree("WARRIOR", false)
assert(selfSpec == "protection", "Expected protection, got " .. tostring(selfSpec))
assert(selfPts.arms == 3 and selfPts.fury == 11 and selfPts.protection == 31)
assert(SI.GetUnitSpec("player", "WARRIOR") == "protection")
assert(SI.IsTank("player") == true, "Protection Warrior with role NONE should be detected as tank")

-- 2. Inspect talent tree with 0-point tree omitted (live Forever Paladin 18/nil/33 -> retribution)
env.hasValidInspectData = true
env:SetTraitConfig(-1, 1100, {
    { groupID = 11486, skillLineID = 594, name = "Holy", spent = 18 },
    { groupID = 11541, skillLineID = 267, name = "Protection", spent = 0, omitIfZero = true },
    { groupID = 11559, skillLineID = 184, name = "Retribution", spent = 33 },
})
local palSpec, palPts = SI.ReadTalentTree("PALADIN", true)
assert(palSpec == "retribution", "0-point nil Protection tree must be treated as 0, expected retribution, got " .. tostring(palSpec))
assert(palPts.holy == 18 and palPts.protection == 0 and palPts.retribution == 33)

env.activeTraitConfigID = 2696923
env:SetTraitConfig(2696923, 1101, {
    { groupID = 11486, skillLineID = 594, spent = 14 },
    { groupID = 11541, skillLineID = 267, omitIfZero = false },
    { groupID = 11559, skillLineID = 184, spent = 25 },
})
local ownPalSpec, ownPalPts = SI.ReadTalentTree("PALADIN", false)
assert(ownPalSpec == "retribution" and ownPalPts.protection == 0,
    "A nil spent value in a returned group must count as zero")
env.activeTraitConfigID = 2696922

-- 3. Invalid inspect data returns nil
env.hasValidInspectData = false
assert(SI.ReadTalentTree("PALADIN", true) == nil, "Must return nil when HasValidInspectData is false")
env.hasValidInspectData = true

-- 4. Tied talent trees or all-zero trees return nil
env:SetTraitConfig(-1, 1100, {
    { groupID = 11486, skillLineID = 594, spent = 20 },
    { groupID = 11541, skillLineID = 267, spent = 0, omitIfZero = true },
    { groupID = 11559, skillLineID = 184, spent = 20 },
})
assert(SI.ReadTalentTree("PALADIN", true) == nil, "Tied trees must return nil")

env:SetTraitConfig(-1, 1100, {
    { groupID = 11486, skillLineID = 594, spent = 0, omitIfZero = true },
    { groupID = 11541, skillLineID = 267, spent = 0, omitIfZero = true },
    { groupID = 11559, skillLineID = 184, spent = 0, omitIfZero = true },
})
assert(SI.ReadTalentTree("PALADIN", true) == nil, "Zero spent points must return nil")

-- 5. Background inspect workflow: NotifyInspect -> INSPECT_READY -> cached spec + throttle + InspectFrame guard
env.units.party1 = { class = "WARRIOR", name = "FuryAlly", guid = "Player-0001-00000010", role = "NONE", visible = true, connected = true }
env.units.party2 = { class = "PALADIN", name = "ProtAlly", guid = "Player-0001-00000011", role = "NONE", visible = true, connected = true }
env.canInspect = true
env.inInspectRange = true
env:SetTraitConfig(-1, 1117, {
    { groupID = 11650, skillLineID = 26, spent = 7 },
    { groupID = 11657, skillLineID = 256, spent = 31 },
    { groupID = 11670, skillLineID = 257, spent = 13 },
})

-- InspectFrame shown blocks background inspect
_G.InspectFrame = { IsShown = function() return true end }
assert(SI.GetUnitSpec("party1", "WARRIOR") == nil)
assert(#env.notifiedInspects == 0, "Must not call NotifyInspect while InspectFrame is open")
_G.InspectFrame = nil

-- Combat blocks background inspect
env.inCombat = true
assert(SI.GetUnitSpec("party1", "WARRIOR") == nil)
assert(#env.notifiedInspects == 0, "Must not call NotifyInspect in combat")
env.inCombat = false

-- Trigger inspect for party1
assert(SI.GetUnitSpec("party1", "WARRIOR") == nil)
assert(#env.notifiedInspects == 1 and env.notifiedInspects[1] == "party1")

-- Global 5s throttle blocks immediate second inspect for party2
assert(SI.GetUnitSpec("party2", "PALADIN") == nil)
assert(#env.notifiedInspects == 1, "Must respect pending/global inspect throttle")

-- INSPECT_READY populates cache
env:FireEvent("INSPECT_READY", "Player-0001-00000010")
assert(SI.GetUnitSpec("party1", "WARRIOR") == "fury", "Cached spec should return fury")
assert(SI.IsTank("party1") == false, "Fury Warrior should not be detected as tank")

-- Assigned DAMAGER role overrides Protection talent tree in IsTank
env.units.player.role = "DAMAGER"
assert(SI.IsTank("player") == false, "Explicit DAMAGER role must take precedence over talents")
env.units.player.role = "TANK"
assert(SI.IsTank("player") == true)
env.units.player.role = "NONE"

-- 6. InvalidateGuid + GROUP_ROSTER_UPDATE clear cache cleanly
SI.InvalidateGuid("Player-0001-00000010")
assert(SI.GetUnitSpec("party1", "WARRIOR", { requestInspect = false }) == nil)

env.clock = 1010
env:SetTraitConfig(-1, 1100, {
    { groupID = 11486, skillLineID = 594, spent = 0, omitIfZero = true },
    { groupID = 11541, skillLineID = 267, spent = 31 },
    { groupID = 11559, skillLineID = 184, spent = 10 },
})
SI.GetUnitSpec("party2", "PALADIN")
env:FireEvent("INSPECT_READY", "Player-0001-00000011")
assert(SI.IsTank("party2") == true, "Protection Paladin should be detected as tank")

env:FireEvent("GROUP_ROSTER_UPDATE")
assert(SI.GetUnitSpec("party2", "PALADIN", { requestInspect = false }) == nil, "GROUP_ROSTER_UPDATE must clear cached specs")

-- 7. Secret value guard on spent points
local secretVal = {}
env.secretSet[secretVal] = true
env:SetTraitConfig(-1, 1117, {
    { groupID = 11650, skillLineID = 26, spent = secretVal },
    { groupID = 11657, skillLineID = 256, spent = 31 },
    { groupID = 11670, skillLineID = 257, spent = 0, omitIfZero = true },
})
assert(SI.ReadTalentTree("WARRIOR", true) == nil, "Secret spent value must not produce a valid spec")

env:FireEvent("ACTIVE_COMBAT_CONFIG_CHANGED")
assert(env.refreshes[#env.refreshes] == "ACTIVE_COMBAT_CONFIG_CHANGED")
env:FireEvent("PLAYER_ROLES_ASSIGNED")
assert(env.refreshes[#env.refreshes] == "PLAYER_ROLES_ASSIGNED")

print("SpecInspector tests passed")
