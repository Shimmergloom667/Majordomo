-- Tests for Modules/Warlock.lua (Armors, Demons & PetManager, Emergency Healthstone + Trade,
-- Soulstone Group Scan & Item Cooldown, Soul Shards & Soul Bags, Summoning, Utility & Wardrobe Presets).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ playerClass = "WARLOCK" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/SpecInspector.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Core/ReagentManager.lua")
env:LoadFile("Core/PetManager.lua")
env:LoadFile("Modules/Warlock.lua")

local mod = env.ns.activeModule
assert(mod and mod.id == "WARLOCK", "Warlock module did not register")
env.units.player.class = "WARLOCK"
env.ns.db.reagents = {
    items = {},
    customItems = {},
}
mod.OnInitialize(env.ns)

-- Teach Warlock spells (verified Forever 1.60.1 Build 71619)
env.knownSpells[11735]  = true -- Demon Armor R5
env.knownSpells[403619] = true -- Fel Armor (SoD-range)
env.knownSpells[688]    = true -- Summon Imp
env.knownSpells[697]    = true -- Summon Voidwalker
env.knownSpells[712]    = true -- Summon Succubus
env.knownSpells[691]    = true -- Summon Felhunter
env.knownSpells[1122]   = true -- Inferno
env.knownSpells[18540]  = true -- Ritual of Doom
env.knownSpells[11695]  = true -- Health Funnel R7
env.knownSpells[18788]  = true -- Demonic Sacrifice
env.knownSpells[19028]  = true -- Soul Link
env.knownSpells[6201]   = true -- Create Healthstone (Minor)
env.knownSpells[11730]  = true -- Create Healthstone (Major)
env.knownSpells[20757]  = true -- Create Soulstone (Major)
env.knownSpells[1120]   = true -- Drain Soul R1
env.knownSpells[11675]  = true -- Drain Soul R4
env.knownSpells[698]    = true -- Ritual of Summoning
env.knownSpells[437169] = true -- Portal of Summoning (SoD-range)
env.knownSpells[5697]   = true -- Unending Breath
env.knownSpells[11743]  = true -- Detect Greater Invisibility
env.knownSpells[17728]  = true -- Create Major Spellstone
env.knownSpells[17953]  = true -- Create Major Firestone

local now = 1000
local inGroup = false
local petExists = true
local petDead = false
local petGuid = "Pet-0-0000-0000-0000-1860-00000001" -- Voidwalker (npcID=1860)
local petFamily = "Voidwalker"
local petActions = {
    [4] = { name = "Torment", tex = 136160, isToken = false, isActive = false, autoAllowed = true, autoEnabled = true, spellID = 11775 },
    [9] = { name = "PET_MODE_DEFENSIVEASSIST", tex = 132110, isToken = 1, isActive = true, autoAllowed = false, autoEnabled = false, spellID = nil },
}
local itemCooldowns = {}

_G.GetTime = function() return now end
_G.IsInGroup = function() return inGroup end
_G.IsInRaid = function() return false end
_G.IsInInstance = function() return false end
_G.GetNumSubgroupMembers = function() return inGroup and 1 or 0 end
_G.UnitClass = function(u)
    if u == "party1" then return "Priest", "PRIEST" end
    return "Warlock", "WARLOCK"
end
_G.UnitName = function(u)
    if u == "pet" then return "Krakthok" end
    if u == "party1" then return "Testhealer" end
    return "Testlock"
end
_G.UnitExists = function(u)
    if u == "pet" then return petExists end
    if u == "party1" then return inGroup end
    return u == "player"
end
_G.UnitIsDead = function(u) return (u == "pet") and petDead or false end
_G.UnitIsDeadOrGhost = function(u) return (u == "pet") and petDead or false end
_G.UnitIsConnected = function() return true end
_G.UnitCreatureFamily = function(u) return (u == "pet") and petFamily or nil end
_G.UnitLevel = function() return 60 end
_G.UnitGUID = function(u)
    if u == "pet" and petExists then return petGuid end
    return "Player-0000-00000001"
end
_G.HasPetUI = function() return petExists, false end
_G.PetHasActionBar = function() return petExists end
_G.GetPetActionInfo = function(slot)
    local a = petActions[slot]
    if not a then return nil end
    return a.name, a.tex, a.isToken, a.isActive, a.autoAllowed, a.autoEnabled, a.spellID
end
_G.C_PetInfo = {
    GetPetHappiness = function() return nil end,
    GetPetLoyalty = function() return nil end,
    GetPetFoodTypes = function() return nil end,
    GetPetTrainingPoints = function() return 0, 0 end,
}

-- Mock bags: Bag 1 is a 20-slot Soul Bag (bagType=4) with 12 shards; Bag 0 holds stones.
local bagShards = 12
local bagHealthstone = nil
local bagSoulstone = nil
local bagSpellstone = nil

_G.NUM_BAG_SLOTS = 4
_G.C_Item.GetItemCount = function(id)
    if id == 6265 then return bagShards end
    if bagHealthstone and id == bagHealthstone then return 1 end
    if bagSoulstone and id == bagSoulstone then return 1 end
    if bagSpellstone and id == bagSpellstone then return 1 end
    return 0
end
_G.C_Item.GetItemInfoInstant = function(id)
    if id == 21340 then return id, "Container", "Soul Bag", "INVTYPE_BAG", 133670, 1, 1 end
    return id, "Consumable", "Other", "", 135230, 0, 8
end
_G.C_Container.GetContainerNumSlots = function(bag)
    if bag == 0 then return 16 end
    if bag == 1 then return 20 end
    return 0
end
_G.C_Container.GetContainerNumFreeSlots = function(bag)
    if bag == 1 then return math.max(0, 20 - bagShards), 4 end
    return 10, 0
end
_G.C_Container.ContainerIDToInventoryID = function(bag) return 30 + bag end
_G.GetInventoryItemID = function(_, slot)
    if slot == 31 then return 21340 end -- Soul Pouch
    return nil
end
_G.C_Container.GetContainerItemInfo = function(bag, slot)
    if bag == 0 and slot == 1 and bagHealthstone then
        return { itemID = bagHealthstone, stackCount = 1, isBound = false, isLocked = false }
    end
    return nil
end
_G.C_Container.GetItemCooldown = function(id)
    local cd = itemCooldowns[id]
    if cd then
        return cd.start, cd.dur, 1
    end
    return 0, 0, 1
end

local function FindDesc(key)
    local list = mod.GetActionDescriptors(env.ns)
    for i = 1, #list do
        if list[i].key == key then
            return list[i]
        end
    end
    return nil
end

-- 1. Armor missing -> alert, Demon Armor R5
mod.RefreshState(env.ns, "TEST")
local armorDesc = FindDesc("armor")
assert(armorDesc and armorDesc.spellID == 11735, "Expected Demon Armor R5 (11735)")
assert(armorDesc.borderState == "alert", "Expected alert when armor is missing")
assert(armorDesc.options and #armorDesc.options == 2, "Expected Demon + Fel Armor flyout options")

-- Cast Fel Armor in combat via OnPlayerSpellCast -> updates active armor live
assert(mod.OnPlayerSpellCast(env.ns, 403619) == true, "Expected OnPlayerSpellCast to handle Fel Armor")
armorDesc = FindDesc("armor")
assert(armorDesc.borderState == "ok", "Expected ok state after casting armor")

-- 2. Demon identity via NPC-ID (1860 = Voidwalker), Soul Link missing -> warn & cast Soul Link
local demonDesc = FindDesc("demon")
assert(demonDesc and demonDesc.topBadge == "VW", "Expected Voidwalker topBadge 'VW' from npcID=1860")
assert(demonDesc.spellID == 19028 and demonDesc.borderState == "warn", "Expected Soul Link cast when learned & missing")

-- Activate Soul Link buff & enter group with Voidwalker Torment autocast ON -> alert!
env.buffs.player = {
    { spellId = 11735, name = "Demon Armor", expirationTime = now + 1500, duration = 1800 },
    { spellId = 25228, name = "Soul Link", expirationTime = 0, duration = 0 },
}
inGroup = true
mod.RefreshState(env.ns, "TEST_GROUP")
demonDesc = FindDesc("demon")
assert(demonDesc.borderState == "alert", "Expected alert when Voidwalker Torment auto-cast is ON in group")
assert(demonDesc.spellID == 11695, "Expected Health Funnel R7 as default click when demon active & Soul Link up")

-- Check ReadyCheck catches Torment autocast & missing Soulstone
local rcIssues = mod.GetReadyCheckIssues(env.ns)
local foundTaunt, foundSS = false, false
for i = 1, #rcIssues do
    if rcIssues[i].key == "pet:taunt_autocast" then foundTaunt = true end
    if rcIssues[i].key == "warlock:soulstone" then foundSS = true end
end
assert(foundTaunt, "Expected ReadyCheck issue for Voidwalker Torment autocast in group")
assert(foundSS, "Expected ReadyCheck issue for missing Soulstone in group")

-- 3. Demonic Sacrifice active & no demon out -> OK, NO pet:missing ReadyCheck warning!
petExists = false
env.buffs.player = {
    { spellId = 11735, name = "Demon Armor", expirationTime = now + 1500, duration = 1800 },
    { spellId = 18791, name = "Touch of Fire", expirationTime = now + 1200, duration = 1800 },
}
mod.RefreshState(env.ns, "TEST_SAC")
demonDesc = FindDesc("demon")
assert(demonDesc.borderState == "ok" and demonDesc.topBadge == "SAC", "Expected OK + SAC badge when Demonic Sacrifice is active")
local rcSac = mod.GetReadyCheckIssues(env.ns)
for i = 1, #rcSac do
    assert(rcSac[i].key ~= "pet:missing", "Demonic Sacrifice must suppress pet:missing ReadyCheck warning")
end

-- 4. Healthstone Emergency Button + Improved 2/2 (19013) + TradeManager
bagHealthstone = nil
mod.RefreshState(env.ns, "TEST_HS_EMPTY")
local hsDesc = FindDesc("healthstone")
assert(hsDesc.actionType == "spell" and hsDesc.spellID == 11730 and hsDesc.borderState == "warn",
    "Expected Create Major Healthstone (11730) when bags empty")

bagHealthstone = 19013 -- Major Healthstone (2/2 Improved)
mod.RefreshState(env.ns, "TEST_HS_READY")
hsDesc = FindDesc("healthstone")
assert(hsDesc.actionType == "item" and hsDesc.itemID == 19013 and hsDesc.trackCooldown == true and hsDesc.borderState == "ok",
    "Expected emergency item action on Major Healthstone 2/2 (19013)")

-- Verify SpellUtil.FindBagStacksForSpellList + GetTradePlan locate Improved Healthstone 19013
local tradePlan = mod.GetTradePlan(env.ns, "WARRIOR")
assert(#tradePlan == 1 and tradePlan[1].amount == 1, "Expected 1x Healthstone trade plan")
local tradeStacks = env.ns.SpellUtil.FindBagStacksForSpellList(tradePlan[1].spellList)
assert(#tradeStacks == 1 and tradeStacks[1].itemID == 19013, "Trade stack finder must resolve Improved Healthstone 19013")

-- Healthstone on 2m item cooldown (plain in Forever even in combat)
itemCooldowns[19013] = { start = now - 30, dur = 120 }
mod.RefreshState(env.ns, "TEST_HS_CD")
hsDesc = FindDesc("healthstone")
assert(hsDesc.borderState == "normal" and hsDesc.timer ~= nil, "Expected cooldown state + timer on Healthstone")

-- 5. Soulstone: bag item -> macro apply, group buff scan clears ReadyCheck warning
bagSoulstone = 16896 -- Major Soulstone
mod.RefreshState(env.ns, "TEST_SS_BAG")
local ssDesc = FindDesc("soulstone")
assert(ssDesc.actionType == "macro" and ssDesc.itemID == 16896 and string.find(ssDesc.macrotext, "item:16896", 1, true),
    "Expected Soulstone macro action when Major Soulstone in bag")
assert(ssDesc.options and #ssDesc.options >= 2, "Expected group targets + create option in Soulstone flyout")

-- Apply Soulstone buff to party1 (Testhealer) -> activeTarget detected & ReadyCheck clean
env.units.party1 = { class = "PRIEST", name = "Testhealer", isPlayer = true, visible = true }
env.buffs.party1 = {
    { spellId = 20765, name = "Soulstone Resurrection", expirationTime = now + 1600, duration = 1800 },
}
bagSoulstone = nil
mod.RefreshState(env.ns, "TEST_SS_ACTIVE")
ssDesc = FindDesc("soulstone")
assert(ssDesc.borderState == "ok" and string.find(ssDesc.statusText, "Testhealer", 1, true),
    "Expected active Soulstone target 'Testhealer' in status text")
local rcAfterSS = mod.GetReadyCheckIssues(env.ns)
for i = 1, #rcAfterSS do
    assert(rcAfterSS[i].key ~= "warlock:soulstone", "Active Soulstone on party1 must clear ReadyCheck warning")
end

-- 6. Soul Shards, Soul Bag & noShop ReagentSpec
local shardDesc = FindDesc("shards")
assert(shardDesc and shardDesc.badge == "12" and shardDesc.topBadge == "12/20", "Expected 12 shards and 12/20 Soul Bag topBadge")
assert(shardDesc.spellID == 11675, "Expected Drain Soul R4 as left-click spell")
local rSpecs = mod.GetReagentSpecs(env.ns)
local foundShardSpec, foundInfernal, foundDoom = nil, nil, nil
for i = 1, #rSpecs do
    if rSpecs[i].itemID == 6265 then foundShardSpec = rSpecs[i] end
    if rSpecs[i].itemID == 5565 then foundInfernal = rSpecs[i] end
    if rSpecs[i].itemID == 16583 then foundDoom = rSpecs[i] end
end
assert(foundShardSpec and foundShardSpec.noShop == true and foundShardSpec.learned == true,
    "Soul Shard spec must be learned and marked noShop=true")
assert(foundInfernal and foundInfernal.learned == true, "Infernal Stone spec must be active when Inferno known")
assert(foundDoom and foundDoom.learned == true, "Demonic Figurine spec must be active when Ritual of Doom known")

-- 7. Summoning (Ritual + Portal) & Utility (Spellstone enchant-item)
local summonDesc = FindDesc("summon")
assert(summonDesc and summonDesc.spellID == 698 and summonDesc.options and #summonDesc.options == 2,
    "Expected Ritual + Portal of Summoning options")

bagSpellstone = 13603 -- Major Spellstone in bag -> weapon slot 16 apply
env.ns.db.moduleConfig.WARLOCK.preferredUtility = "spellstone"
mod.RefreshState(env.ns, "TEST_UTIL")
local utilDesc = FindDesc("utility")
assert(utilDesc and utilDesc.actionType == "item" and utilDesc.itemID == 13603 and utilDesc.targetSlot == 16,
    "Expected Major Spellstone in bag to apply to weapon slot 16")

-- 8. In-combat live shard update via OnCombatStateChange
env.inCombat = true
bagShards = 7
assert(mod.OnCombatStateChange(env.ns, "BAG_UPDATE_DELAYED") == true, "Expected combat bag update to refresh shards")
shardDesc = FindDesc("shards")
assert(shardDesc.badge == "7", "Expected live in-combat shard count update to 7")
env.inCombat = false

-- 9. Slash commands
assert(mod.HandleSlashCommand(env.ns, "armor", "fel") == true)
assert(env.ns.db.moduleConfig.WARLOCK.preferredArmor == "FEL")
assert(mod.HandleSlashCommand(env.ns, "demon", "succubus") == true)
assert(env.ns.db.moduleConfig.WARLOCK.preferredDemon == "SUCCUBUS")
assert(mod.HandleSlashCommand(env.ns, "shards", "20") == true)
assert(mod.HandleSlashCommand(env.ns, "ss", "") == true)

print("Warlock_test: ALL PASSED")
