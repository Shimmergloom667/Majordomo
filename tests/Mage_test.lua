-- Unit tests for Modules/Mage.lua (ranks, Dalaran teleport, dynamic portal discovery, armor/int modes, trade plans).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ clock = 1000, playerClass = "MAGE", inGroup = true })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/SpecInspector.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Modules/Mage.lua")

local mage = env.ns.activeModule
mage.OnInitialize(env.ns)

local function GetAction(key)
    mage.RefreshState(env.ns, "TEST")
    local descs = mage.GetActionDescriptors(env.ns)
    for i = 1, #descs do
        if descs[i].key == key then
            return descs[i]
        end
    end
    error("Missing action descriptor: " .. tostring(key))
end

-- 1. Highest learned ranks (including R7 + Forever/SoD R8 water)
env.knownSpells[5504] = true   -- Water R1
env.knownSpells[10140] = true  -- Water R7
env.knownSpells[587] = true    -- Food R1
env.knownSpells[28612] = true  -- Food R7
env.knownSpells[1459] = true   -- AI R1
env.knownSpells[10157] = true  -- AI R5
env.knownSpells[23028] = true  -- Arcane Brilliance
env.knownSpells[168] = true    -- Frost Armor R1
env.knownSpells[10220] = true  -- Ice Armor R4
env.knownSpells[22783] = true  -- Mage Armor R3
env.knownSpells[3567] = true   -- Teleport: Orgrimmar
env.knownSpells[1297659] = true -- Teleport: Dalaran (Forever)

env.spellMeta[3567] = { name = "Teleport: Orgrimmar", iconID = 135759 }
env.spellMeta[1297659] = { name = "Teleport: Dalaran", iconID = 1536440 }

env.itemCounts[8079] = 20  -- Conjured Crystal Water
env.itemCounts[22895] = 10 -- Conjured Cinnamon Roll
env.itemCounts[17031] = 5  -- Rune of Teleportation
env.itemCounts[17032] = 3  -- Rune of Portals

local water = GetAction("water")
assert(water.spellID == 10140 and water.topBadge == "R7" and water.badge == "20" and water.borderState == "ok")

-- Learning R8 water promotes automatically
env.knownSpells[468766] = true
water = GetAction("water")
assert(water.spellID == 468766 and water.topBadge == "R8")

local food = GetAction("food")
assert(food.spellID == 28612 and food.topBadge == "R7" and food.badge == "10" and food.borderState == "warn")

-- 2. Armor toggle (Frost/Ice Armor <-> Mage Armor) & combat guard
local armor = GetAction("armor")
assert(armor.spellID == 10220 and armor.topBadge == "F" and armor.borderState == "alert")

env:SetBuff("player", 10220, 1800)
armor = GetAction("armor")
assert(armor.borderState == "ok")

mage.ToggleArmor(env.ns)
armor = GetAction("armor")
assert(armor.spellID == 22783 and armor.topBadge == "M")

env.inCombat = true
mage.ToggleArmor(env.ns)
assert(env.ns.db.moduleConfig.MAGE.preferredArmor == "MAGE", "Armor toggle must be blocked in combat")
env.inCombat = false

-- 3. Group Intellect: Single AI vs Group Arcane Brilliance
env.units.party1 = { class = "WARRIOR", name = "Tank", guid = "P-2", visible = true, connected = true }
env.units.party2 = { class = "PRIEST", name = "Healer", guid = "P-3", visible = true, connected = true }
env:SetBuff("player", 10157, 3000)

local intel = GetAction("intellect")
assert(intel.spellID == 10157 and intel.unit == "party2" and intel.badge == "1" and intel.borderState == "warn",
    "Must target unbuffed mana class (Priest) with warn border while self is buffed")

-- When self is also missing Intellect, border escalates to alert
env.buffs.player = nil
intel = GetAction("intellect")
assert(intel.unit == "player" and intel.borderState == "alert")
env:SetBuff("player", 10157, 3000)

-- Switch to GROUP mode (Arcane Brilliance) -> casts on player
env.ns.db.moduleConfig.MAGE.preferredIntellect = "GROUP"
intel = GetAction("intellect")
assert(intel.spellID == 23028 and intel.unit == "player" and intel.topBadge == "AB")

-- Once Priest has Brilliance, group is all buffed
env:SetBuff("party2", 23028, 3000)
intel = GetAction("intellect")
assert(intel.borderState == "ok")

-- 4. Travel list: includes Teleport: Dalaran (1297659) + dynamically discovered Forever portal without duplicates
env.spellBook = {
    { spellID = 1297659, name = "Teleport: Dalaran" },   -- already in static list -> must not duplicate
    { spellID = 1999999, name = "Portal: Karazhan" },    -- new dynamic Forever portal -> auto-discovered
}
local travel = GetAction("travel")
assert(travel.options and #travel.options == 3, "Expected 3 travel options (OG, Dalaran, dynamic Karazhan), got " .. tostring(travel.options and #travel.options))

local byId = {}
for i = 1, #travel.options do
    byId[travel.options[i].spellID] = travel.options[i]
end
assert(byId[3567] and byId[3567].shortLabel == "T:OG" and byId[3567].badge == "5")
assert(byId[1297659] and byId[1297659].shortLabel == "T:DL" and byId[1297659].badge == "5")
assert(byId[1999999] and byId[1999999].shortLabel == "P:KA" and byId[1999999].badge == "3")

-- 5. Trade plans (Warrior gets food only; Priest gets water + food)
local warPlan = mage.GetTradePlan(env.ns, "WARRIOR")
assert(#warPlan == 1 and warPlan[1].category == "food" and warPlan[1].amount == 20)
local priPlan = mage.GetTradePlan(env.ns, "PRIEST")
assert(#priPlan == 2 and priPlan[1].category == "water" and priPlan[1].amount == 40 and priPlan[2].category == "food" and priPlan[2].amount == 20)

print("Mage tests passed")
