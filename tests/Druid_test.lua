-- Unit tests for Modules/Druid.lua (Mark/Gift of the Wild, Thorns modes, Revive/Rebirth + seeds, Moonglade).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ clock = 1000, playerClass = "DRUID", inGroup = true })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/SpecInspector.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Modules/Druid.lua")
env.ns.SpecInspector.Init()

local druid = env.ns.activeModule
druid.OnInitialize(env.ns)

local function GetAction(key)
    druid.RefreshState(env.ns, "TEST")
    local descs = druid.GetActionDescriptors(env.ns)
    for i = 1, #descs do
        if descs[i].key == key then
            return descs[i]
        end
    end
    error("Missing action descriptor: " .. tostring(key))
end

-- 1. Level 10 leveling state: Mark R2, Thorns R1, Moonglade learned; Revive/Rebirth not yet learned
env.knownSpells[1126] = true  -- Mark R1
env.knownSpells[5232] = true  -- Mark R2
env.knownSpells[467] = true   -- Thorns R1
env.knownSpells[18960] = true -- Teleport: Moonglade

env.units.party1 = { class = "WARRIOR", name = "TankBear", guid = "P-2", role = "TANK", visible = true, connected = true }
env.units.party2 = { class = "PRIEST", name = "Healer", guid = "P-3", role = "HEALER", visible = true, connected = true }

local wild = GetAction("wild")
assert(wild.spellID == 5232 and wild.topBadge == "R2" and wild.borderState == "alert" and wild.badge == "3")

local thorns = GetAction("thorns")
assert(thorns.spellID == 467 and thorns.unit == "player" and thorns.borderState == "alert" and thorns.badge == "!",
    "Default thorns mode SELF checks player only")

local moonglade = GetAction("moonglade")
assert(moonglade.spellID == 18960 and moonglade.topBadge == "MG" and moonglade.borderState == "normal")

local rez = GetAction("rez")
assert(rez.spellID == nil and rez.borderState == "disabled")

-- 2. Buff Mark on self & party, then promote to Gift of the Wild (GROUP mode)
env:SetBuff("player", 5232, 1800)
env:SetBuff("party1", 5232, 1800)
env:SetBuff("party2", 5232, 1800)
wild = GetAction("wild")
assert(wild.borderState == "ok")

env.knownSpells[9885] = true  -- Mark R7
env.knownSpells[21850] = true -- Gift R2 (reagent 17026 Wild Thornroot)
env.itemCounts[17026] = 14
env.buffs.party2 = nil
env.ns.db.moduleConfig.DRUID.preferredWild = "GROUP"
wild = GetAction("wild")
assert(wild.spellID == 21850 and wild.unit == "player" and wild.topBadge == "GW2" and wild.badge == "1")
assert(wild.options[2].badge == "14", "Gift option badge should show Wild Thornroot count")

-- 3. Thorns target modes: SELF -> TANK -> ALL -> OFF + combat lock guard
env:SetBuff("player", 467, 600)
thorns = GetAction("thorns")
assert(thorns.borderState == "ok", "SELF thorns should be ok when player is buffed")

assert(druid.SetThornsMode(env.ns, "tank"))
thorns = GetAction("thorns")
assert(thorns.unit == "party1" and thorns.badge == "1" and thorns.borderState == "warn",
    "TANK mode must target unbuffed tank (party1) with warn border while player is buffed")

env:SetBuff("party1", 467, 600)
thorns = GetAction("thorns")
assert(thorns.borderState == "ok", "TANK mode should be ok once player and tank have Thorns")

assert(druid.SetThornsMode(env.ns, "all"))
thorns = GetAction("thorns")
assert(thorns.unit == "party2" and thorns.badge == "1" and thorns.borderState == "warn",
    "ALL mode must detect unbuffed healer (party2) with warn border while player is buffed")

env.buffs.player = nil
assert(druid.SetThornsMode(env.ns, "off"))
thorns = GetAction("thorns")
assert(thorns.borderState == "normal" and thorns.topBadge == "OFF",
    "OFF mode must not alert when Thorns is missing")

env.inCombat = true
assert(not druid.SetThornsMode(env.ns, "self"), "SetThornsMode must be blocked during combat")
assert(env.ns.db.moduleConfig.DRUID.thornsMode == "OFF")
env.inCombat = false

-- Slash command cycle: OFF -> SELF
assert(druid.HandleSlashCommand(env.ns, "thorns", ""))
assert(env.ns.db.moduleConfig.DRUID.thornsMode == "SELF")

-- 4. Revive (Forever L12-60) & Rebirth (seeds + dead party member scan)
env.knownSpells[437138] = true  -- Revive R1
env.knownSpells[1237948] = true -- Revive R2 (Forever)
env.knownSpells[20484] = true   -- Rebirth R1 (Maple Seed 17034)
env.knownSpells[20739] = true   -- Rebirth R2 (Stranglethorn Seed 17035)
env.itemCounts[17035] = 0

rez = GetAction("rez")
assert(rez.spellID == 1237948 and rez.topBadge == "R2" and rez.borderState == "warn" and rez.badge == "0",
    "0 seeds for highest Rebirth rank should warn")

env.itemCounts[17035] = 5
rez = GetAction("rez")
assert(rez.borderState == "normal" and rez.badge == "5")

-- Dead party member -> rez targets dead player and alerts summary
env.units.party2.dead = true
rez = GetAction("rez")
assert(rez.unit == "party2" and rez.borderState == "alert" and rez.badge == "1")
local summary = druid.GetSummaryStatus(env.ns)
assert(string.find(summary.text, "1 dead", 1, true), "Summary should prioritize dead group member")

-- Switch preferred rez to REBIRTH -> uses Rebirth R2 on dead unit
env.ns.db.moduleConfig.DRUID.preferredRez = "REBIRTH"
rez = GetAction("rez")
assert(rez.spellID == 20739 and rez.topBadge == "BR" and rez.unit == "party2")

-- 5. Thorns TANK mode detects Protection Warrior without assigned group role via C_Traits inspect
env:SetBuff("player", 467, 600)
env.units.party1.role = "NONE"
env.buffs.party1 = nil
env.canInspect = true
env.inInspectRange = true
env.hasValidInspectData = true
env:SetTraitConfig(-1, 1117, {
    { groupID = 11650, skillLineID = 26, spent = 3 },
    { groupID = 11657, skillLineID = 256, spent = 11 },
    { groupID = 11670, skillLineID = 257, spent = 31 },
})
assert(druid.SetThornsMode(env.ns, "tank"))
druid.RefreshState(env.ns, "TEST_INSPECT_TRIGGER")
env:FireEvent("INSPECT_READY", "P-2")
thorns = GetAction("thorns")
assert(thorns.unit == "party1" and thorns.borderState == "warn",
    "TANK mode should detect inspected Protection Warrior with warn border while player is buffed")

print("Druid tests passed")
