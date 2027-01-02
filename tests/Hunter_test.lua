-- Tests for Modules/Hunter.lua (Aspects, Trueshot Aura, integrated Pet & Feed, C_Minimap Tracking, Ammo & Quiver).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ playerClass = "HUNTER" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/SpecInspector.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Core/ReagentManager.lua")
env:LoadFile("Core/AmmoTracker.lua")
env:LoadFile("Core/PetManager.lua")
env:LoadFile("Modules/Hunter.lua")

local mod = env.ns.activeModule
assert(mod and mod.id == "HUNTER", "Hunter module did not register")
env.units.player.class = "HUNTER"
env.ns.db.reagents = {
    ammoEnabled = true,
    ammoTrackBoth = false,
    items = {},
    customItems = {},
}
mod.OnInitialize(env.ns)

-- Teach Hunter spells (including Forever R2 Trueshot Aura & Forever R4 Aspect of the Beast)
env.knownSpells[25296]   = true -- Aspect of the Hawk R7
env.knownSpells[13163]   = true -- Aspect of the Monkey
env.knownSpells[5118]    = true -- Aspect of the Cheetah
env.knownSpells[13159]   = true -- Aspect of the Pack
env.knownSpells[1299447] = true -- Aspect of the Beast R4 (Forever)
env.knownSpells[1299348] = true -- Trueshot Aura R2 (Forever)
env.knownSpells[883]     = true -- Call Pet
env.knownSpells[982]     = true -- Revive Pet
env.knownSpells[2641]    = true -- Dismiss Pet
env.knownSpells[6991]    = true -- Feed Pet
env.knownSpells[5149]    = true -- Beast Training
env.knownSpells[1515]    = true -- Tame Beast
env.knownSpells[13544]   = true -- Mend Pet R7
env.knownSpells[1494]    = true -- Track Beasts
env.knownSpells[19883]   = true -- Track Humanoids

env.spellMeta[6991] = { name = "Feed Pet", iconID = 132165 }

-- Mock Pet, Tracking & Ammo/Quiver APIs
local petExists = true
local petDead = false
local petHap = 1
local petDmg = 75
local petActions = {
    [4] = { name = "Growl", tex = 132270, isToken = false, isActive = false, autoAllowed = true, autoEnabled = false, spellID = 14921 },
    [5] = { name = "Cower", tex = 132118, isToken = false, isActive = false, autoAllowed = true, autoEnabled = true, spellID = 1742 },
    [9] = { name = "PET_MODE_DEFENSIVEASSIST", tex = 132110, isToken = 1, isActive = true, autoAllowed = false, autoEnabled = false, spellID = nil },
}
local trackActiveIdx = 1
local equippedRanged = 16996 -- Bow
local equippedAmmo = 11285   -- Jagged Arrow
local ammoCount = 1200
local bag1Type = 1           -- Arrow Quiver

_G.UnitClass = function() return "Hunter", "HUNTER" end
_G.UnitLevel = function(u) return (u == "pet") and 60 or 60 end
_G.UnitExists = function(u)
    if u == "pet" then return petExists end
    return env.units[u] ~= nil
end
_G.UnitIsDead = function(u) return (u == "pet") and petDead or false end
_G.UnitIsDeadOrGhost = function(u) return (u == "pet") and petDead or false end
_G.UnitName = function(u) return (u == "pet") and "Lupos" or "Testplayer" end
_G.UnitCreatureFamily = function(u) return (u == "pet") and "Wolf" or nil end
_G.HasPetUI = function() return petExists, petExists end
_G.PetHasActionBar = function() return petExists end
_G.GetPetActionInfo = function(slot)
    local a = petActions[slot]
    if not a then return nil end
    return a.name, a.tex, a.isToken, a.isActive, a.autoAllowed, a.autoEnabled, a.spellID
end
_G.C_PetInfo = {
    GetPetHappiness = function() return petExists and petHap or nil, petDmg, 0 end,
    GetPetLoyalty = function() return petExists and "Best Friend" or nil end,
    GetPetFoodTypes = function() return petExists and { "Meat" } or {} end,
    GetPetTrainingPoints = function() return 300, 260 end,
    CanPetEatItem = function(id) return id == 8952 end,
}
_G.C_Minimap = {
    GetNumTrackingTypes = function() return 3 end,
    GetTrackingInfo = function(i)
        if i == 1 then return { name = "Track Beasts", active = (trackActiveIdx == 1), type = "spell", spellID = 1494, texture = 132328 } end
        if i == 2 then return { name = "Track Humanoids", active = (trackActiveIdx == 2), type = "spell", spellID = 19883, texture = 135942 } end
        return { name = "Innkeeper", active = true, type = "other", spellID = nil, texture = 136458 }
    end,
    SetTracking = function(idx, on)
        if on then trackActiveIdx = idx elseif trackActiveIdx == idx then trackActiveIdx = nil end
    end,
}
_G.GetInventoryItemID = function(_, slot)
    if slot == 18 then return equippedRanged end
    if slot == 0 then return equippedAmmo end
    return nil
end
_G.GetInventoryItemCount = function(_, slot)
    return (slot == 0) and ammoCount or 1
end
_G.NUM_BAG_SLOTS = 4
_G.C_Container.GetContainerNumSlots = function(b)
    if b == 0 then return 16 end
    if b == 1 then return 16 end
    return 0
end
_G.C_Container.GetContainerNumFreeSlots = function(b)
    if b == 0 then return 4, 0 end
    if b == 1 then return 10, bag1Type end
    return 0, 0
end
_G.C_Container.GetContainerItemInfo = function(b, s)
    if b == 0 and s == 1 then return { itemID = 8952, stackCount = 14 } end
    if b == 1 and s == 1 then return { itemID = 11285, stackCount = 200 } end
    return nil
end
_G.C_Item.GetItemInfoInstant = function(id)
    if id == 16996 then return id, nil, nil, "INVTYPE_RANGED", 135498, 2, 2 end      -- Bow
    if id == 15995 then return id, nil, nil, "INVTYPE_RANGEDRIGHT", 135610, 2, 3 end -- Gun
    if id == 11285 then return id, nil, nil, "INVTYPE_AMMO", 135661, 6, 2 end        -- Jagged Arrow
    if id == 8952  then return id, nil, nil, "", 133971, 0, 5 end                    -- Roasted Quail
    return id, nil, nil, "", 134400, 0, 0
end
_G.C_Item.GetItemInfo = function(id)
    if id == 8952 then return "Roasted Quail", nil, 1, 55, 45, nil, nil, 20, nil, 133971 end
    if id == 11285 then return "Jagged Arrow", nil, 1, 40, 40, nil, nil, 200, nil, 135661 end
    return "Item#" .. tostring(id), nil, 1, 60, 1, nil, nil, 20, nil, 134400
end
env.itemCounts[8952] = 14
env.itemCounts[11285] = 1200

local function FindDesc(descs, key)
    for i = 1, #descs do
        if descs[i].key == key then return descs[i] end
    end
    return nil
end

-- 1. Unhappy pet + no Aspect -> Pet button switches to 1-click Feed Pet macro, Aspect alerts!
env.buffs.player = {}
mod.RefreshState(env.ns, "TEST_1")
local descs = mod.GetActionDescriptors(env.ns)
assert(#descs == 5, "Expected 5 Hunter descriptors, got " .. #descs)

local aspectD = FindDesc(descs, "aspect")
assert(aspectD.borderState == "alert" and aspectD.spellID == 25296, "No Aspect should alert and cast Hawk R7 (25296)")

local tsD = FindDesc(descs, "trueshot")
assert(tsD.visible == true and tsD.spellID == 1299348 and tsD.borderState == "warn", "Trueshot Aura R2 (Forever 1299348) should warn when missing")

local petD = FindDesc(descs, "pet")
assert(petD.visible == true and petD.actionType == "macro", "Unhappy pet with food should switch Pet button to Feed macro")
assert(petD.macrotext == "/cast Feed Pet\n/use item:8952", "Unexpected Feed macrotext: " .. tostring(petD.macrotext))
assert(petD.borderState == "alert" and petD.badge == "14" and petD.topBadge == "75%", "Expected alert, food badge 14, topBadge 75%")

local trackD = FindDesc(descs, "tracking")
assert(trackD.visible == true and trackD.borderState == "ok" and trackD.spellID == 1494, "Track Beasts should be active via C_Minimap")

local ammoD = FindDesc(descs, "ammo")
assert(ammoD.visible == true and (ammoD.borderState == "normal" or ammoD.borderState == "ok") and ammoD.badge == "1200", "Arrows should show 1200")

-- 2. Aspect of the Pack in group -> alert + Ready-Check issue + left-click casts Hawk
env.inGroup = true
env.buffs.player = {
    { spellId = 13159, name = "Aspect of the Pack", duration = 0, expirationTime = 0 },
    { spellId = 1299348, name = "Trueshot Aura", duration = 0, expirationTime = 0 },
}
petHap = 3
petDmg = 125
petActions[4].autoEnabled = true -- Growl ON in group!
mod.RefreshState(env.ns, "TEST_PACK_GROWL")
descs = mod.GetActionDescriptors(env.ns)
aspectD = FindDesc(descs, "aspect")
assert(aspectD.borderState == "alert" and aspectD.spellID == 25296, "Pack in group must alert and cast Hawk R7 on click")
petD = FindDesc(descs, "pet")
assert(petD.borderState == "alert" and petD.actionType == "spell" and petD.spellID == 13544, "Happy pet with Growl ON in group must alert & keep Mend Pet R7 on left-click")
assert(petD.topBadge == "GRW!", "Expected GRW! topBadge when Growl is ON in group")
local hasGrowlOpt, hasCowerOpt = false, false
for i = 1, #(petD.options or {}) do
    local k = petD.options[i].key
    if k == "pet_autocast_4" then hasGrowlOpt = true end
    if k == "pet_autocast_5" then hasCowerOpt = true end
end
assert(hasGrowlOpt and hasCowerOpt, "Pet right-click menu must expose all autocast-capable pet bar actions (Growl + Cower)")

local rc = mod.GetReadyCheckIssues(env.ns)
local rcMap = {}
for i = 1, #rc do rcMap[rc[i].key] = rc[i].severity end
assert(rcMap["hunter:pack_active"] == "alert", "ReadyCheck must flag Pack in group")
assert(rcMap["pet:taunt_autocast"] == "alert", "ReadyCheck must flag Growl autocast in group")

-- 3. Dead pet -> Revive Pet; Missing pet -> Call Pet
petDead = true
mod.RefreshState(env.ns, "TEST_DEAD")
petD = FindDesc(mod.GetActionDescriptors(env.ns), "pet")
assert(petD.borderState == "alert" and petD.spellID == 982, "Dead pet must set Revive Pet (982)")

petExists = false
petDead = false
mod.RefreshState(env.ns, "TEST_MISSING")
petD = FindDesc(mod.GetActionDescriptors(env.ns), "pet")
assert(petD.borderState == "warn" and petD.spellID == 883, "Missing pet must set Call Pet (883)")

-- 4. Live in-combat updates (Aspect spellcast, Ammo decrement, Tracking switch) without calling C_UnitAuras
petExists = true
petActions[4].autoEnabled = false
env.inCombat = true
env.auraApiCalls = 0
assert(mod.OnPlayerSpellCast(env.ns, 25296) == true, "Casting Hawk in combat must update Aspect state")
ammoCount = 1195
assert(mod.OnCombatStateChange(env.ns, "BAG_UPDATE_DELAYED") == true, "Ammo count must update in combat")
trackActiveIdx = 2
assert(mod.OnCombatStateChange(env.ns, "MINIMAP_UPDATE_TRACKING") == true, "C_Minimap tracking must update in combat")
assert(env.auraApiCalls == 0, "In-combat updates must never touch C_UnitAuras")

descs = mod.GetActionDescriptors(env.ns)
assert(FindDesc(descs, "aspect").borderState == "ok", "Aspect should be ok after casting Hawk in combat")
assert(FindDesc(descs, "ammo").badge == "1195", "Ammo badge should reflect live combat count 1195")
assert(FindDesc(descs, "tracking").spellID == 19883, "Tracking should reflect Track Humanoids (19883) in combat")
env.inCombat = false
mod.RefreshState(env.ns, "TEST_POST_COMBAT")

-- 5. Slash commands & Supplies integration
local specs = mod.GetReagentSpecs(env.ns)
assert(#specs == 1 and specs[1].itemID == 8952, "Active pet food should register in ReagentSpecs")
assert(mod.HandleSlashCommand(env.ns, "aspect", "monkey") == true)
assert(env.ns.db.moduleConfig.HUNTER.preferredAspect == "MONKEY")
assert(mod.HandleSlashCommand(env.ns, "feed", "8952") == true)
assert(env.ns.db.moduleConfig.HUNTER.petFoodID == 8952)
mod.ResetModuleSettings(env.ns)
assert(env.ns.db.moduleConfig.HUNTER.preferredAspect == "AUTO" and env.ns.db.moduleConfig.HUNTER.petFoodID == nil)

print("Hunter tests passed")
