-- Tests for Modules/Priest.lua (Fortitude, Divine Spirit, Shadow Protection modes,
-- Inner Fire charges & combat cast, Shadowform hybrid tracking, Fear Ward Auto-Tank/Pin,
-- Power Infusion partner pinning, Resurrection dead scan, Utility, Reagents, DispelGrid & Wardrobe).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ playerClass = "PRIEST" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/SpecInspector.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Core/ReagentManager.lua")
env:LoadFile("Core/DispelGrid.lua")
env:LoadFile("Core/Wardrobe.lua")
env:LoadFile("Modules/Priest.lua")

local mod = env.ns.activeModule
assert(mod and mod.id == "PRIEST", "Priest module did not register")
env.units.player.class = "PRIEST"
env.ns.db.reagents = {
    items = {},
    customItems = {},
}
mod.OnInitialize(env.ns)

-- Teach Priest spells (verified Forever 1.60.1 Build 71619)
env.knownSpells[10938] = true -- Power Word: Fortitude R6
env.knownSpells[21562] = true -- Prayer of Fortitude R1 (Holy Candle)
env.knownSpells[21564] = true -- Prayer of Fortitude R2 (Sacred Candle)
env.knownSpells[27841] = true -- Divine Spirit R4
env.knownSpells[27681] = true -- Prayer of Spirit R1
env.knownSpells[10958] = true -- Shadow Protection R3
env.knownSpells[27683] = true -- Prayer of Shadow Protection R1
env.knownSpells[10952] = true -- Inner Fire R6
env.knownSpells[15473] = true -- Shadowform
env.knownSpells[20770] = true -- Resurrection R5
env.knownSpells[6346]  = true -- Fear Ward
env.knownSpells[10060] = true -- Power Infusion
env.knownSpells[1706]  = true -- Levitate
env.knownSpells[10955] = true -- Shackle Undead R3
env.knownSpells[19312] = true -- Shadowguard R6 (Troll racial)
env.knownSpells[988]   = true -- Dispel Magic R2
env.knownSpells[552]   = true -- Abolish Disease

local now = 1000
local inGroup = true
local shapeshiftCount = 0
local shadowformShapeshiftActive = false
local holyCandles = 0
local sacredCandles = 20
local lightFeathers = 8
local party1Dead = false
local party2Dead = false
local targetUnitName = "Testmage"

local unitBuffs = {
    player = {},
    party1 = {},
    party2 = {},
}

_G.GetTime = function() return now end
_G.IsInGroup = function() return inGroup end
_G.IsInRaid = function() return false end
_G.GetNumSubgroupMembers = function() return inGroup and 2 or 0 end
_G.UnitExists = function(u)
    if u == "player" or u == "target" then return true end
    if inGroup and (u == "party1" or u == "party2") then return true end
    return false
end
_G.UnitIsPlayer = function(u)
    return u == "player" or u == "party1" or u == "party2" or u == "target"
end
_G.UnitIsConnected = function() return true end
_G.UnitIsVisible = function() return true end
_G.UnitIsUnit = function(a, b) return a == b end
_G.UnitIsDeadOrGhost = function(u)
    if u == "party1" then return party1Dead end
    if u == "party2" then return party2Dead end
    return false
end
_G.UnitClass = function(u)
    if u == "party1" then return "Warrior", "WARRIOR" end
    if u == "party2" then return "Mage", "MAGE" end
    return "Priest", "PRIEST"
end
_G.UnitName = function(u)
    if u == "party1" then return "Testtank" end
    if u == "party2" then return "Testmage" end
    if u == "target" then return targetUnitName end
    return "Testpriest"
end
_G.UnitGroupRolesAssigned = function(u)
    if u == "party1" then return "TANK" end
    return "NONE"
end
_G.GetNumShapeshiftForms = function() return shapeshiftCount end
_G.GetShapeshiftFormInfo = function(idx)
    if idx == 1 and shapeshiftCount >= 1 then
        return 136200, shadowformShapeshiftActive, true, 15473
    end
    return nil
end
_G.C_Item.GetItemCount = function(id)
    if id == 17028 then return holyCandles end
    if id == 17029 then return sacredCandles end
    if id == 17056 then return lightFeathers end
    return 0
end
_G.C_UnitAuras.GetBuffDataByIndex = function(unit, idx)
    local list = unitBuffs[unit]
    return list and list[idx] or nil
end

local function FindDesc(key)
    local descs = mod.GetActionDescriptors(env.ns)
    for i = 1, #descs do
        if descs[i].key == key then
            return descs[i]
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- 1. Fortitude (all classes) vs. Divine Spirit (mana classes only)
-- ---------------------------------------------------------------------------
mod.RefreshState(env.ns)
local fort = FindDesc("fortitude")
local spirit = FindDesc("spirit")
assert(fort and fort.visible and fort.borderState == "alert" and fort.badge == "3", "All 3 members should miss Fortitude")
assert(spirit and spirit.visible and spirit.borderState == "alert" and spirit.badge == "2", "Only Priest + Mage (2 mana classes) should need Divine Spirit, not Warrior")

-- Buff everyone with Fortitude (1h) & Divine Spirit (1h)
unitBuffs.player = {
    { spellId = 10938, expirationTime = now + 3600, duration = 3600, applications = 0 },
    { spellId = 27841, expirationTime = now + 3600, duration = 3600, applications = 0 },
    { spellId = 10952, expirationTime = now + 500,  duration = 600,  applications = 18 }, -- Inner Fire (18 charges)
}
unitBuffs.party1 = {
    { spellId = 21564, expirationTime = now + 3600, duration = 3600, applications = 0 },
}
unitBuffs.party2 = {
    { spellId = 21564, expirationTime = now + 3600, duration = 3600, applications = 0 },
    { spellId = 27681, expirationTime = now + 3600, duration = 3600, applications = 0 },
}
mod.RefreshState(env.ns)
fort = FindDesc("fortitude")
spirit = FindDesc("spirit")
assert(fort.borderState == "ok", "Fortitude should be ok when all buffed")
assert(spirit.borderState == "ok", "Divine Spirit should be ok when all mana classes buffed")

-- ---------------------------------------------------------------------------
-- 2. Shadow Protection situational default OFF -> SELF -> GROUP
-- ---------------------------------------------------------------------------
local sp = FindDesc("shadowProt")
assert(sp and sp.visible and sp.borderState == "normal", "Shadow Protection defaults to silent OFF mode")

assert(mod.HandleSlashCommand(env.ns, "shadowprot", "group"), "Slash /md shadowprot group should succeed")
mod.RefreshState(env.ns)
sp = FindDesc("shadowProt")
assert(sp.borderState == "alert" and sp.badge == "3", "Shadow Protection in GROUP mode should flag all 3 unbuffed members")

assert(mod.HandleSlashCommand(env.ns, "shadowprot", "off"), "Slash /md shadowprot off should succeed")
mod.RefreshState(env.ns)
sp = FindDesc("shadowProt")
assert(sp.borderState == "normal", "Shadow Protection back to OFF should be silent again")

-- ---------------------------------------------------------------------------
-- 3. Inner Fire charges badge & low-charge warning (<= 3) + combat cast refresh
-- ---------------------------------------------------------------------------
local innerFire = FindDesc("innerFire")
assert(innerFire and innerFire.visible and innerFire.borderState == "ok" and innerFire.badge == "18",
    "Inner Fire with 18 charges should be ok with badge 18, got " .. tostring(innerFire and innerFire.badge))

unitBuffs.player[3].applications = 3
mod.RefreshState(env.ns)
innerFire = FindDesc("innerFire")
assert(innerFire.borderState == "warn" and innerFire.badge == "3",
    "Inner Fire at <=3 charges should warn with badge 3")

-- Combat cast tracking updates Inner Fire timer safely
assert(mod.OnPlayerSpellCast(env.ns, 10952) == true, "Casting Inner Fire should return changed=true")

-- ---------------------------------------------------------------------------
-- 4. Shadowform hybrid tracking (Aura fallback, Shapeshift live, Off-Heal toggle)
-- ---------------------------------------------------------------------------
local sf = FindDesc("shadowform")
assert(sf and sf.visible and sf.borderState == "alert", "Inactive Shadowform should alert by default")

-- Shapeshift slot active (100% combat-safe path)
shapeshiftCount = 1
shadowformShapeshiftActive = true
assert(mod.OnCombatStateChange(env.ns, "UPDATE_SHAPESHIFT_FORM") == true, "Shapeshift change should report changed=true")
sf = FindDesc("shadowform")
assert(sf.borderState == "ok", "Active Shadowform via Shapeshift should be ok")

-- Off-heal silence toggle via slash command
shadowformShapeshiftActive = false
mod.RefreshState(env.ns)
assert(mod.HandleSlashCommand(env.ns, "shadowform", "off"), "/md shadowform off should succeed")
sf = FindDesc("shadowform")
assert(sf.borderState == "normal", "Shadowform warning disabled should stay normal when inactive")

-- ---------------------------------------------------------------------------
-- 5. Fear Ward Auto-Tank, Active detection, Cooldown & Pin
-- ---------------------------------------------------------------------------
local fw = FindDesc("fearWard")
assert(fw and fw.visible and fw.unit == "party1" and fw.borderState == "warn",
    "Fear Ward AUTO should target tank (party1) and warn when missing")

unitBuffs.party1[2] = { spellId = 6346, expirationTime = now + 500, duration = 600, applications = 0 }
mod.RefreshState(env.ns)
fw = FindDesc("fearWard")
assert(fw.borderState == "ok", "Fear Ward active on tank should be ok")

-- Pin target via slash command
targetUnitName = "Testmage"
assert(mod.HandleSlashCommand(env.ns, "fearward", "target"), "/md fearward target should pin Testmage")
mod.RefreshState(env.ns)
fw = FindDesc("fearWard")
assert(fw.unit == "party2" and fw.borderState == "warn", "Pinned Fear Ward should target party2 (Testmage)")

-- Combat cast starts 30s cooldown
assert(mod.OnPlayerSpellCast(env.ns, 6346) == true, "Fear Ward cast should register cooldown")
fw = FindDesc("fearWard")
assert(fw.borderState == "normal", "Fear Ward on cooldown should not warn")

-- ---------------------------------------------------------------------------
-- 6. Power Infusion partner pinning & 180s cooldown
-- ---------------------------------------------------------------------------
local pi = FindDesc("powerInfusion")
assert(pi and pi.visible and pi.unit == "player" and pi.borderState == "ok", "PI defaults to self and is ready")

assert(mod.HandleSlashCommand(env.ns, "pi", "target"), "/md pi target should pin Testmage")
mod.RefreshState(env.ns)
pi = FindDesc("powerInfusion")
assert(pi.unit == "party2" and pi.badge == "TES", "Pinned PI should target party2 with short badge")

assert(mod.OnPlayerSpellCast(env.ns, 10060) == true, "PI cast should start 180s cooldown")
pi = FindDesc("powerInfusion")
assert(pi.borderState == "normal", "PI on cooldown should switch to normal")

-- ---------------------------------------------------------------------------
-- 7. Resurrection dead group scan
-- ---------------------------------------------------------------------------
local rez = FindDesc("resurrection")
assert(rez and rez.visible and rez.borderState == "normal", "No dead allies -> Rez normal")

party1Dead = true
mod.RefreshState(env.ns)
rez = FindDesc("resurrection")
assert(rez.borderState == "alert" and rez.badge == "1" and rez.unit == "party1",
    "Dead tank should put Resurrection into alert state targeting party1")
party1Dead = false

-- ---------------------------------------------------------------------------
-- 8. Utility (Levitate + Light Feather count + Racial Shadowguard)
-- ---------------------------------------------------------------------------
local util = FindDesc("utility")
assert(util and util.visible and util.spellID == 1706 and util.badge == "8",
    "Utility should default to Levitate with 8 Light Feathers")

-- ---------------------------------------------------------------------------
-- 9. Reagent specs: Sacred Candle (supersedes Holy Candle) + Light Feather
-- ---------------------------------------------------------------------------
local specs = mod.GetReagentSpecs(env.ns)
local hasHoly, hasSacred, hasFeather = false, false, false
for i = 1, #specs do
    if specs[i].itemID == 17028 then hasHoly = true end
    if specs[i].itemID == 17029 then hasSacred = true end
    if specs[i].itemID == 17056 then hasFeather = true end
end
assert(not hasHoly, "Holy Candle should be superseded once Prayer of Fortitude R2 is learned")
assert(hasSacred and hasFeather, "Sacred Candle and Light Feather should both be tracked")

-- When only Prayer of Fortitude R1 is learned, Holy Candle IS tracked
env.knownSpells[21564] = nil
env.knownSpells[27681] = nil
env.knownSpells[27683] = nil
local lowSpecs = mod.GetReagentSpecs(env.ns)
local lowHasHoly = false
for i = 1, #lowSpecs do
    if lowSpecs[i].itemID == 17028 then lowHasHoly = true end
end
assert(lowHasHoly, "Holy Candle should be tracked when only Prayer of Fortitude R1 is known")

-- Restore R2 and verify ReadyCheck alert when Prayer mode selected with 0 Sacred Candles
env.knownSpells[21564] = true
env.ns.db.moduleConfig.PRIEST.preferredFortitude = "GROUP"
sacredCandles = 0
mod.RefreshState(env.ns)
local rcIssues = mod.GetReadyCheckIssues(env.ns)
assert(#rcIssues >= 1 and rcIssues[1].key == "reagent:17029", "ReadyCheck should flag 0 Sacred Candles in Prayer mode")

-- ---------------------------------------------------------------------------
-- 10. Core integrations: DispelGrid offensive Ctrl+Left & Wardrobe Priest presets
-- ---------------------------------------------------------------------------
local dPlan = env.ns.DispelGrid.BuildClickPlan("PRIEST", function(sid) return env.knownSpells[sid] == true end)
assert(dPlan.left == 988 and dPlan.right == 552 and dPlan.ctrlLeft == 988 and dPlan.ctrlLeftUnit == "target",
    "Priest DispelGrid plan must wire Left=Dispel Magic, Right=Abolish Disease, Ctrl+Left=offensive Dispel Magic on target")

local wSpecs = env.ns.Wardrobe.GetSpecPresetsForClass and env.ns.Wardrobe.GetSpecPresetsForClass("PRIEST")
if type(wSpecs) == "table" then
    assert(#wSpecs == 3, "Expected 3 Priest presets in Wardrobe, got " .. tostring(#wSpecs))
else
    assert(env.ns.Wardrobe.SPEC_PRESETS.priest_discipline and env.ns.Wardrobe.SPEC_PRESETS.priest_holy and env.ns.Wardrobe.SPEC_PRESETS.priest_shadow,
        "All 3 Priest Wardrobe spec presets must exist")
end

-- Verify GetSummaryStatus and descriptor globalNames / options contract
local summary = mod.GetSummaryStatus(env.ns)
assert(type(summary) == "table" and type(summary.text) == "string", "GetSummaryStatus must return { text, color }")
local allDescs = mod.GetActionDescriptors(env.ns)
for i = 1, #allDescs do
    assert(type(allDescs[i].globalName) == "string" and allDescs[i].globalName ~= "", "Missing globalName on " .. tostring(allDescs[i].key))
end

print("Priest module tests passed!")
