-- Tests for Modules/Warrior.lua, Core/WeaponEnhancement.lua & Core/BuffFood.lua.

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New()
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/SpecInspector.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Core/ReagentManager.lua")
env:LoadFile("Core/AmmoTracker.lua")
env:LoadFile("Core/WeaponEnhancement.lua")
env:LoadFile("Core/BuffFood.lua")
env:LoadFile("Core/CampConsumables.lua")
env:LoadFile("Modules/Warrior.lua")

local mod = env.ns.activeModule
assert(mod and mod.id == "WARRIOR", "Warrior module did not register")
env.units.player.class = "WARRIOR"
env.ns.db.reagents = {
    ammoEnabled = true,
    ammoTrackBoth = false,
    showFoodButton = true,
    showWeaponEnhButton = true,
    trackWeaponEnh = true,
    items = {},
    customItems = {},
}
mod.OnInitialize(env.ns)

env.knownSpells[11551] = true -- Battle Shout R6
env.knownSpells[2457]  = true -- Battle Stance
env.knownSpells[71]    = true -- Defensive Stance
env.knownSpells[2458]  = true -- Berserker Stance
env.spellMeta[2457] = { name = "Battle Stance", iconID = 132349 }
env.spellMeta[71]   = { name = "Defensive Stance", iconID = 132341 }
env.spellMeta[2458] = { name = "Berserker Stance", iconID = 132275 }

local currentForm = 1 -- Battle Stance (mismatch for Prot!)
local hasShield = false
local hasOffhandWeapon = false
local mhWeaponID = 279259 -- 1H Sword
local mhEnchant = nil
local ohEnchant = nil
local playerClassFile = "WARRIOR"

_G.UnitClass = function() return playerClassFile, playerClassFile end
_G.GetShapeshiftForm = function() return currentForm end
_G.GetNumShapeshiftForms = function() return 3 end
_G.GetShapeshiftFormInfo = function(idx)
    local ids = { 2457, 71, 2458 }
    return 132349, (idx == currentForm), true, ids[idx]
end
_G.C_PaperDollInfo = {
    OffhandHasShield = function() return hasShield end,
    OffhandHasWeapon = function() return hasOffhandWeapon end,
    IsRangedSlotShown = function() return true end,
    AmmoNeeded = function() return true end,
    GetTemporaryEnchantmentInfo = function(slot)
        if slot == 16 then return mhEnchant end
        if slot == 17 then return ohEnchant end
        return nil
    end,
}
_G.GetInventoryItemID = function(_, slot)
    if slot == 16 then return mhWeaponID end
    if slot == 18 then return 16996 end  -- Bow
    if slot == 0  then return 11285 end  -- Jagged Arrow
    return nil
end
_G.GetInventoryItemCount = function(_, slot)
    return (slot == 0) and 192 or 1
end
_G.C_Item.GetItemInfoInstant = function(id)
    if id == 279259 then return id, nil, nil, "INVTYPE_WEAPON", 135349, 2, 7 end   -- 1H Sword
    if id == 6367   then return id, nil, nil, "INVTYPE_2HWEAPON", 132931, 2, 20 end -- Fishing Pole
    if id == 16996  then return id, nil, nil, "INVTYPE_RANGED", 135498, 2, 2 end
    if id == 11285  then return id, nil, nil, "INVTYPE_AMMO",   135661, 6, 2 end
    if id == 12404  then return id, nil, nil, "",               135252, 0, 8 end   -- Dense Sharpening Stone
    if id == 20749  then return id, nil, nil, "",               134727, 0, 8 end   -- Brilliant Wizard Oil
    if id == 6530   then return id, nil, nil, "",               134324, 0, 8 end   -- Nightcrawlers
    if id == 250068 then return id, nil, nil, "",               134062, 0, 5 end   -- Buff Food
    if id == 279981 then return id, nil, nil, "",               7808148, 0, 8 end  -- Basic Campfire Kit (0/8 Other!)
    if id == 13452  then return id, nil, nil, "",               134812, 0, 2 end   -- Elixir of the Mongoose (0/2 Elixir)
    if id == 14530  then return id, nil, nil, "",               133685, 0, 7 end   -- Heavy Runecloth Bandage (0/7 excluded)
    if id == 13446  then return id, nil, nil, "",               134834, 0, 1 end   -- Major Healing Potion (0/1 excluded)
    return id, nil, nil, "", 134400, 0, 0
end
_G.C_Item.GetItemInfo = function(id)
    if id == 279981 then return "Basic Campfire Kit", nil, 1, 1, 1, nil, nil, 20, nil, 7808148 end
    if id == 13452  then return "Elixir of the Mongoose", nil, 1, 55, 46, nil, nil, 20, nil, 134812 end
    return "Item#" .. tostring(id), nil, 1, 60, 1, nil, nil, (id == 11285 and 200 or 20), nil, 134400
end
_G.NUM_BAG_SLOTS = 1
_G.C_Container.GetContainerNumSlots = function(b) return (b == 0) and 9 or 0 end
_G.C_Container.GetContainerNumFreeSlots = function(b) return (b == 0) and 1 or 0, 0 end
_G.C_Container.GetContainerItemInfo = function(b, s)
    if b == 0 and s == 1 then return { itemID = 12404, stackCount = 8 } end   -- Dense Sharpening Stone
    if b == 0 and s == 2 then return { itemID = 11285, stackCount = 192 } end
    if b == 0 and s == 3 then return { itemID = 250068, stackCount = 11 } end -- Buff Food
    if b == 0 and s == 4 then return { itemID = 6530, stackCount = 20 } end   -- Nightcrawlers (lure)
    if b == 0 and s == 5 then return { itemID = 20749, stackCount = 3 } end   -- Brilliant Wizard Oil
    if b == 0 and s == 6 then return { itemID = 279981, stackCount = 5 } end  -- Basic Campfire Kit
    if b == 0 and s == 7 then return { itemID = 13452, stackCount = 4 } end   -- Elixir of the Mongoose
    if b == 0 and s == 8 then return { itemID = 14530, stackCount = 15 } end  -- Bandage (must be excluded)
    if b == 0 and s == 9 then return { itemID = 13446, stackCount = 5 } end   -- Healing Potion (must be excluded)
    return nil
end
env.itemCounts[12404]  = 8
env.itemCounts[11285]  = 192
env.itemCounts[250068] = 11
env.itemCounts[6530]   = 20
env.itemCounts[20749]  = 3
env.itemCounts[279981] = 5
env.itemCounts[13452]  = 4

env.ns.SpecInspector.IsTank = function() return true end

local function FindDesc(list, key)
    for i = 1, #list do
        if list[i].key == key then return list[i] end
    end
    return nil
end

-- 1. Warrior Prot without shield & wrong stance + Core WeaponEnhancement picks Dense Sharpening Stone (not lure!)
mod.RefreshState(env.ns, "TEST")
local descs = mod.GetActionDescriptors(env.ns)
local dShout = FindDesc(descs, "shout")
local dStance = FindDesc(descs, "stance")
local dAmmo = FindDesc(descs, "ammo")
local dEnh = env.ns.WeaponEnhancement.GetActionDescriptor(env.ns)

assert(dShout and dShout.spellID == 11551 and dShout.borderState == "alert", "Expected Battle Shout R6 missing alert")
assert(dStance and dStance.borderState == "alert", "Expected Prot without shield alert")
assert(dStance.spellID == 71 and dStance.iconTexture == 132349 and dStance.topBadge == "BAT",
    "Prot in Battle Stance must display active Battle icon & BAT badge while clicking casts Defensive")
assert(dAmmo and dAmmo.visible == true and dAmmo.badge == "192", "Expected Jagged Arrow 192")
assert(dEnh and dEnh.visible == true and dEnh.actionType == "item" and dEnh.itemID == 12404 and dEnh.targetSlot == 16,
    "Expected Warrior blade auto-pick Dense Sharpening Stone 12404 on MH slot 16")
assert(#dEnh.options == 3 and dEnh.options[3].itemID == 6530, "Expected all 3 bag enhancements in flyout with lure sorted last")

local rcIssues = mod.GetReadyCheckIssues(env.ns)
assert(#rcIssues == 2, "Expected 2 ReadyCheck issues (no shield + wrong stance), got " .. #rcIssues)

-- 2. In-combat Battle Shout cast timer + Defensive Stance + Shield + Stone applied
env.inCombat = true
assert(mod.OnPlayerSpellCast(env.ns, 11551) == true, "Expected combat cast timer update for Battle Shout")
currentForm = 2
hasShield = true
mhEnchant = { enchantID = 1643, remainingTimeMs = 1795000, chargesRemaining = 0, hasExpirationTime = true }
assert(mod.OnCombatStateChange(env.ns, "UNIT_INVENTORY_CHANGED") == true)

local combatDescs = mod.GetActionDescriptors(env.ns)
assert(FindDesc(combatDescs, "shout").borderState == "ok", "Shout should be ok after combat cast")
assert(FindDesc(combatDescs, "shout").timer ~= nil, "Shout should carry countdown timer in combat")
assert(FindDesc(combatDescs, "stance").borderState == "ok", "Stance & shield should be ok in Defensive + Shield")
assert(env.ns.WeaponEnhancement.GetActionDescriptor(env.ns).borderState == "ok", "Weapon enhancement should be ok after applying")
env.inCombat = false

-- 3. Dual Wield: MH enchanted, OH missing -> next click targets slot 17 (OH)!
hasShield = false
hasOffhandWeapon = true
ohEnchant = nil
local dwEnh = env.ns.WeaponEnhancement.GetActionDescriptor(env.ns)
assert(dwEnh.targetSlot == 17 and dwEnh.topBadge == "OH" and dwEnh.borderState == "warn", "Dual wield should target missing OH slot 17")

-- 4. Caster class (Mage) auto-picks Brilliant Wizard Oil instead of sharpening stone!
playerClassFile = "MAGE"
hasOffhandWeapon = false
mhEnchant = nil
local mageEnh = env.ns.WeaponEnhancement.GetActionDescriptor(env.ns)
assert(mageEnh.itemID == 20749, "Expected Mage to auto-pick Brilliant Wizard Oil 20749, got " .. tostring(mageEnh.itemID))

-- 5. Fishing Pole equipped -> auto-picks Nightcrawlers lure!
mhWeaponID = 6367
local fishEnh = env.ns.WeaponEnhancement.GetActionDescriptor(env.ns)
assert(fishEnh.itemID == 6530, "Expected Fishing Pole to auto-pick Nightcrawlers 6530, got " .. tostring(fishEnh.itemID))

-- 6. Core BuffFood Schnucker button detects bag food & Well Fed aura
local foodDesc = env.ns.BuffFood.GetActionDescriptor(env.ns)
assert(foodDesc and foodDesc.visible == true and foodDesc.itemID == 250068 and foodDesc.borderState == "warn", "Expected Buff Food visible & warn when not Well Fed")

env.buffs.player = {
    { name = "Well Fed", icon = 136000, spellId = 19705, expirationTime = env.clock + 900, duration = 900 },
}
local foodFed = env.ns.BuffFood.GetActionDescriptor(env.ns)
assert(foodFed.borderState == "ok" and foodFed.timer ~= nil, "Expected Buff Food ok + timer when Well Fed active")

-- 7. Shaman Flametongue imbue (type == 3) MUST NOT falsely trigger WeaponEnhancement active state!
mhWeaponID = 279259
playerClassFile = "SHAMAN"
mhEnchant = { enchantID = 5, remainingTimeMs = 3000000, chargesRemaining = 0, hasExpirationTime = true }
_G.C_Item.GetWeaponEnchantInfo = function(slotIdx)
    if slotIdx == 0 then
        return {
            { type = nil, hasEnchant = false, enchantID = 0, enchantIconID = 0 },
            { type = 3, hasEnchant = true, enchantID = 5, enchantIconID = 135814 }, -- Flametongue Imbue
        }
    end
    return {}
end
local shamanEnh = env.ns.WeaponEnhancement.GetActionDescriptor(env.ns)
assert(shamanEnh.borderState ~= "ok", "Shaman type=3 imbue must NOT mark WeaponEnhancement as active!")

-- 8. CampConsumables collects Basic Campfire Kit + Elixir, excludes sharpening stones, bandages & potions, no targetSlot!
local campDesc = env.ns.CampConsumables.GetActionDescriptor(env.ns)
assert(campDesc and campDesc.visible == true, "Expected CampConsumables visible")
assert(campDesc.targetSlot == nil, "CampConsumables must NOT set targetSlot")
assert(campDesc.borderState == "normal", "CampConsumables must stay neutral (normal), got " .. tostring(campDesc.borderState))
assert(campDesc.itemID == 279981, "Expected Basic Campfire Kit (priority 25) picked first, got " .. tostring(campDesc.itemID))
assert(#campDesc.options == 2, "Expected exactly 2 camp/utility items (Campfire Kit + Elixir), got " .. tostring(#campDesc.options))

print("Warrior, WeaponEnhancement, BuffFood & CampConsumables tests passed")
