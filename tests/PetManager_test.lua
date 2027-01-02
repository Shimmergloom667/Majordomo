-- Tests for Core/PetManager.lua (shared Pet infrastructure for Hunter & Warlock).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ playerClass = "HUNTER" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/ReagentManager.lua")
env:LoadFile("Core/BuffFood.lua")
env:LoadFile("Core/PetManager.lua")

local PM = env.ns.PetManager
assert(type(PM) == "table", "PetManager did not register on ns")

local petExists = true
local petDead = false
local petName = "BrokenTooth"
local petFamily = "Cat"
local petLevel = 42
local hasPetUI = true
local isHunterPet = true
local petHappiness = 2
local petDmgPct = 100
local petLoyaltyRate = 0
local petLoyalty = "Best Friend"
local petFoods = { "Meat", "Fish" }
local tpTotal, tpUsed = 180, 120
local petActions = {}
local edibleMap = {
    [8952] = true,  -- Roasted Quail (Meat, L45, player buff food pinned -> deprioritized)
    [2672] = true,  -- Stringy Wolf Meat (raw trade good class 7, L1)
    [3712] = true,  -- Turtle Meat (raw trade good class 7, L35)
    [159]  = false, -- Refreshing Spring Water
}
local toggledSlots = {}
local inInstance = false

_G.UnitExists = function(u)
    if u == "pet" then return petExists end
    return env.units[u] ~= nil
end
_G.UnitIsDead = function(u) return (u == "pet") and petDead or false end
_G.UnitIsDeadOrGhost = function(u) return (u == "pet") and petDead or false end
_G.UnitName = function(u) return (u == "pet") and petName or "Testplayer" end
_G.UnitCreatureFamily = function(u) return (u == "pet") and petFamily or nil end
_G.UnitLevel = function(u) return (u == "pet") and petLevel or 60 end
_G.HasPetUI = function() return hasPetUI, isHunterPet end
_G.PetHasActionBar = function() return petExists end
_G.IsInInstance = function() return inInstance end
_G.GetPetActionInfo = function(slot)
    local a = petActions[slot]
    if not a then return nil end
    return a.name, a.tex, a.isToken, a.isActive, a.autoAllowed, a.autoEnabled, a.spellID
end
_G.TogglePetAutocast = function(slot)
    toggledSlots[#toggledSlots + 1] = slot
    if petActions[slot] then
        petActions[slot].autoEnabled = not petActions[slot].autoEnabled
    end
end
_G.C_PetInfo = {
    GetPetHappiness = function()
        if not (petExists and isHunterPet) then return nil end
        return petHappiness, petDmgPct, petLoyaltyRate
    end,
    GetPetLoyalty = function()
        return (petExists and isHunterPet) and petLoyalty or nil
    end,
    GetPetFoodTypes = function()
        return (petExists and isHunterPet) and petFoods or {}
    end,
    GetPetTrainingPoints = function()
        return tpTotal, tpUsed
    end,
    CanPetEatItem = function(id)
        return edibleMap[id] == true
    end,
}

_G.NUM_BAG_SLOTS = 4
local bagItems = {
    [1] = { itemID = 8952, stackCount = 10 },
    [2] = { itemID = 2672, stackCount = 8 },
    [3] = { itemID = 3712, stackCount = 15 },
    [4] = { itemID = 159,  stackCount = 20 },
}
_G.C_Container.GetContainerNumSlots = function(b) return (b == 0) and 16 or 0 end
_G.C_Container.GetContainerItemInfo = function(b, s) return (b == 0) and bagItems[s] or nil end
_G.C_Item.GetItemInfoInstant = function(id)
    if id == 2672 or id == 3712 then return id, nil, nil, "", 133970, 7, 8 end -- Trade Goods / Meat
    return id, nil, nil, "", 133971, 0, 5 -- Consumable / Food & Drink
end
_G.C_Item.GetItemInfo = function(id)
    if id == 8952 then return "Roasted Quail", nil, 1, 55, 45, nil, nil, 20, nil, 133971 end
    if id == 3712 then return "Turtle Meat", nil, 1, 35, 0, nil, nil, 20, nil, 133970 end
    if id == 2672 then return "Stringy Wolf Meat", nil, 1, 5, 0, nil, nil, 20, nil, 133970 end
    return "Item#" .. tostring(id), nil, 1, 5, 1, nil, nil, 20, nil, 134400
end

-- 1. Hunter Pet snapshot: happiness, diet, loyalty, training points, stance & Growl detection
petActions = {
    [4] = { name = "Growl", tex = 132270, isToken = false, isActive = false, autoAllowed = true, autoEnabled = true, spellID = 14919 },
    [8] = { name = "PET_MODE_AGGRESSIVE", tex = 132117, isToken = true, isActive = true, autoAllowed = false, autoEnabled = false, spellID = nil },
    [9] = { name = "PET_MODE_DEFENSIVE", tex = 132110, isToken = true, isActive = false, autoAllowed = false, autoEnabled = false, spellID = nil },
    [10] = { name = "PET_MODE_PASSIVE", tex = 132311, isToken = true, isActive = false, autoAllowed = false, autoEnabled = false, spellID = nil },
}

local st = PM.Refresh(env.ns)
assert(st.exists == true and st.dead == false, "Pet should exist and be alive")
assert(st.isHunterPet == true and st.happiness == 2 and st.damagePct == 100, "Expected Content (100%) Hunter pet")
assert(st.loyaltyName == "Best Friend" and #st.foodTypes == 2, "Expected loyalty and 2 food types")
assert(st.trainingFree == 60, "Expected 180-120=60 free training points")
assert(st.stance == "AGGRESSIVE", "Expected AGGRESSIVE stance, got " .. tostring(st.stance))
assert(st.taunt.slot == 4 and st.taunt.kind == "GROWL" and st.taunt.autoEnabled == true, "Expected Growl autocast detected on slot 4")

-- 2. Group warnings & Ready-Check issues (Growl ON + Aggressive in party)
env.inGroup = false
local gwSolo = PM.GetGroupWarnings()
assert(gwSolo.tauntInGroup == false and gwSolo.aggressiveInGroup == false, "Solo should not trigger group taunt/aggressive warnings")

env.inGroup = true
local gwGrp = PM.GetGroupWarnings()
assert(gwGrp.tauntInGroup == true and gwGrp.aggressiveInGroup == true, "Group should warn on Growl autocast + Aggressive stance")

petHappiness = 1
petDmgPct = 75
PM.Refresh(env.ns)
local issues = PM.GetReadyCheckIssues(env.ns, { expectPet = true, checkHappiness = true })
local issueKeys = {}
for i = 1, #issues do issueKeys[issues[i].key] = issues[i].severity end
assert(issueKeys["pet:taunt_autocast"] == "alert", "Expected alert for Growl autocast in group")
assert(issueKeys["pet:aggressive"] == "warn", "Expected warn for Aggressive stance in group")
assert(issueKeys["pet:unhappy"] == "alert", "Expected alert for Unhappy Hunter pet")

-- 3. ToggleTauntAutocast flips Growl off out of combat
assert(PM.ToggleTauntAutocast() == true, "ToggleTauntAutocast should succeed out of combat")
assert(toggledSlots[1] == 4 and petActions[4].autoEnabled == false, "Expected slot 4 autocast toggled off")

-- 4. Pet food scanning via C_PetInfo.CanPetEatItem avoids pinned player buff food and prefers near-pet-level raw meat
env.ns.db.reagents.selectedFoodID = 8952 -- Player buff food pinned
local food, bagList = PM.ResolvePetFood(env.ns, nil)
assert(#bagList == 3, "Expected 3 edible items (water excluded), got " .. #bagList)
assert(food and food.itemID == 3712, "Expected L35 Turtle Meat (3712) over L5 Wolf Meat and player buff food, got " .. tostring(food and food.itemID))

-- 5. Shared Warlock Voidwalker Torment autocast detection + Forever PET_MODE_DEFENSIVEASSIST token
isHunterPet = false
petFamily = "Voidwalker"
petName = "Kragthak"
petActions = {
    [4] = { name = "Torment", tex = 136160, isToken = false, isActive = false, autoAllowed = true, autoEnabled = true, spellID = 7810 },
    [5] = { name = "Seduction", tex = 136175, isToken = false, isActive = false, autoAllowed = true, autoEnabled = true, spellID = 6358 },
    [9] = { name = "PET_MODE_DEFENSIVEASSIST", tex = 132110, isToken = 1, isActive = true, autoAllowed = false, autoEnabled = false, spellID = nil },
}
local wl = PM.Refresh(env.ns)
assert(wl.isHunterPet == false and wl.happiness == nil, "Warlock pet should have nil happiness")
assert(wl.stance == "DEFENSIVE", "PET_MODE_DEFENSIVEASSIST with isToken=1 must map to DEFENSIVE, got " .. tostring(wl.stance))
assert(wl.taunt.slot == 4 and wl.taunt.kind == "TORMENT" and wl.taunt.autoEnabled == true, "Expected Warlock Torment autocast detected")
assert(wl.ccBreaker.slot == 5 and wl.ccBreaker.kind == "SEDUCTION" and wl.ccBreaker.autoEnabled == true, "Expected Seduction CC autocast detected")
local autoList = PM.GetAutocastActions()
assert(#autoList == 2, "Expected 2 autocast-capable pet actions, got " .. #autoList)
assert(PM.ToggleActionAutocast(5) == true and petActions[5].autoEnabled == false, "ToggleActionAutocast(5) should toggle Seduction off")
PM.Refresh(env.ns)
local wlIssues = PM.GetReadyCheckIssues(env.ns, { expectPet = true, checkHappiness = false })
assert(#wlIssues == 1 and wlIssues[1].key == "pet:taunt_autocast", "Expected Warlock Torment group ready-check alert")

-- 5b. Passive stance in group & Hunter Thunderstomp CC-breaker warning
petActions = {
    [4] = { name = "Thunderstomp", tex = 132368, isToken = false, isActive = false, autoAllowed = true, autoEnabled = true, spellID = 26188 },
    [10] = { name = "PET_MODE_PASSIVE", tex = 132311, isToken = 1, isActive = true, autoAllowed = false, autoEnabled = false, spellID = nil },
}
PM.Refresh(env.ns)
local passIssues = PM.GetReadyCheckIssues(env.ns, { expectPet = true, checkHappiness = false })
local pMap = {}
for i = 1, #passIssues do pMap[passIssues[i].key] = passIssues[i].severity end
assert(pMap["pet:cc_autocast"] == "warn", "Expected Thunderstomp CC-breaker ReadyCheck warning")
assert(pMap["pet:passive"] == "warn", "Expected Passive stance ReadyCheck warning in group")

-- 6. Combat safety: Refresh must NEVER call C_UnitAuras during InCombatLockdown
env.inCombat = true
env.auraApiCalls = 0
PM.NotifyFeedPetCast()
local cSt = PM.Refresh(env.ns)
assert(env.auraApiCalls == 0, "PetManager.Refresh must not call C_UnitAuras during combat!")
assert(cSt.feeding.active == true, "NotifyFeedPetCast timer should stay active during combat")
assert(PM.ToggleTauntAutocast() == false, "ToggleTauntAutocast must block in combat")

print("PetManager tests passed")
