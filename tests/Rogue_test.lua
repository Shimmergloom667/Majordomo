-- Tests for Modules/Rogue.lua, Thrown durability in Core/AmmoTracker.lua & Wardrobe Rogue presets.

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
env:LoadFile("Core/Wardrobe.lua")
env:LoadFile("Modules/Rogue.lua")

local mod = env.ns.activeModule
assert(mod and mod.id == "ROGUE", "Rogue module did not register")
assert(mod.handlesWeaponEnhancements == true, "Rogue module must claim weapon enhancement handling")
env.units.player.class = "ROGUE"
env.ns.db.reagents = {
    ammoEnabled = true,
    ammoTrackBoth = false,
    showWeaponEnhButton = true,
    trackWeaponEnh = true,
    warnVisual = true,
    items = {},
    customItems = {},
}
mod.OnInitialize(env.ns)

env.knownSpells[1787] = true -- Stealth R4
env.knownSpells[1857] = true -- Vanish R2
env.knownSpells[2094] = true -- Blind
env.knownSpells[1804] = true -- Pick Lock
env.knownSpells[1842] = true -- Disarm Trap
env.knownSpells[2842] = true -- Poisons

local stealthed = false
local hasOffhandWeapon = true
local mhWeaponID = 4925 -- Dagger
local thrownDurCur, thrownDurMax = 184, 200
local mhEnchant = nil
local ohEnchant = nil
local box1Locked = true
local box2Locked = false -- already unlocked box in bags!

_G.LOCKED = "Locked"
_G.UnitClass = function() return "Rogue", "ROGUE" end
_G.IsStealthed = function() return stealthed end
_G.GetShapeshiftForm = function() return stealthed and 1 or 0 end
_G.GetNumShapeshiftForms = function() return 1 end
_G.GetShapeshiftFormInfo = function()
    return stealthed and 136047 or 132320, stealthed, not env.inCombat, 1787
end
_G.C_PaperDollInfo = {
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
    if slot == 17 and hasOffhandWeapon then return 4925 end
    if slot == 18 then return 3111 end -- Crude Throwing Axe (Thrown)
    return nil
end
_G.GetInventoryItemCount = function() return 1 end
_G.GetInventoryItemDurability = function(slot)
    if slot == 18 then
        return thrownDurCur, thrownDurMax
    end
    return nil, nil
end
_G.C_Item.GetItemInfoInstant = function(id)
    if id == 4925  then return id, nil, nil, "INVTYPE_WEAPON", 135349, 2, 15 end  -- Dagger
    if id == 6367  then return id, nil, nil, "INVTYPE_2HWEAPON", 132931, 2, 20 end -- Fishing Pole
    if id == 3111  then return id, nil, nil, "INVTYPE_THROWN", 135424, 2, 16 end  -- Crude Throwing Axe
    if id == 8928  then return id, nil, nil, "", 132273, 0, 8 end                 -- Instant Poison VI
    if id == 20844 then return id, nil, nil, "", 132290, 0, 8 end                 -- Deadly Poison V
    if id == 6530  then return id, nil, nil, "", 134324, 0, 8 end                 -- Nightcrawlers
    if id == 5060  then return id, nil, nil, "", 134065, 15, 1 end                -- Thieves' Tools
    if id == 4637  then return id, nil, nil, "", 134344, 15, 0 end                -- Steel Lockbox
    if id == 5758  then return id, nil, nil, "", 134344, 15, 0 end                -- Mithril Lockbox
    return id, nil, nil, "", 134400, 0, 0
end
_G.C_Item.GetItemInfo = function(id)
    local names = {
        [3111]  = "Crude Throwing Axe",
        [8928]  = "Instant Poison VI",
        [20844] = "Deadly Poison V",
        [6530]  = "Nightcrawlers",
        [5060]  = "Thieves' Tools",
        [4637]  = "Steel Lockbox",
        [5758]  = "Mithril Lockbox",
    }
    return names[id] or ("Item#" .. tostring(id)), nil, 1, 60, 1, nil, nil, (id == 3111 and 1 or 20), nil, 134400
end
_G.C_Spell.GetSpellInfo = function(sid)
    if sid == 1804 then return { name = "Pick Lock", iconID = 136058 } end
    return { name = "Spell#" .. tostring(sid), iconID = 134400 }
end
_G.C_TooltipInfo = {
    GetBagItem = function(bag, slot)
        if bag == 0 and slot == 4 then
            return { lines = box1Locked and { { leftText = "Steel Lockbox" }, { leftText = "Locked" } } or { { leftText = "Steel Lockbox" } } }
        end
        if bag == 0 and slot == 5 then
            return { lines = box2Locked and { { leftText = "Mithril Lockbox" }, { leftText = "Locked" } } or { { leftText = "Mithril Lockbox" } } }
        end
        return { lines = {} }
    end,
}

_G.NUM_BAG_SLOTS = 1
_G.C_Container.GetContainerNumSlots = function(b) return (b == 0) and 6 or 0 end
_G.C_Container.GetContainerNumFreeSlots = function(b) return (b == 0) and 1 or 0, 0 end
_G.C_Container.GetContainerItemInfo = function(b, s)
    if b == 0 and s == 1 then return { itemID = 8928, stackCount = 14 } end  -- Instant Poison VI
    if b == 0 and s == 2 then return { itemID = 20844, stackCount = 12 } end -- Deadly Poison V
    if b == 0 and s == 3 then return { itemID = 6530, stackCount = 10 } end  -- Nightcrawlers
    if b == 0 and s == 4 then return { itemID = 4637, stackCount = 1 } end   -- Steel Lockbox (locked)
    if b == 0 and s == 5 then return { itemID = 5758, stackCount = 1 } end   -- Mithril Lockbox (unlocked!)
    return nil
end
env.itemCounts[8928]  = 14
env.itemCounts[20844] = 12
env.itemCounts[6530]  = 10
env.itemCounts[5060]  = 0 -- Start with NO Thieves' Tools

local function FindDesc(list, key)
    for i = 1, #list do
        if list[i].key == key then return list[i] end
    end
    return nil
end

-- 1. Auto-pick MH=Instant VI, OH=Deadly V; suppress generic WeaponEnhancement button when not fishing
mod.RefreshState(env.ns, "TEST")
local descs = mod.GetActionDescriptors(env.ns)
local dMH = FindDesc(descs, "poisonMH")
local dOH = FindDesc(descs, "poisonOH")
local dStealth = FindDesc(descs, "stealth")
local dPick = FindDesc(descs, "picklock")
local dAmmo = FindDesc(descs, "ammo")
local coreEnh = env.ns.WeaponEnhancement.GetActionDescriptor(env.ns)

assert(dMH and dMH.visible == true and dMH.itemID == 8928 and dMH.targetSlot == 16, "Expected MH auto-pick Instant Poison VI (8928)")
assert(dOH and dOH.visible == true and dOH.itemID == 20844 and dOH.targetSlot == 17, "Expected OH auto-pick Deadly Poison V (20844)")
assert(coreEnh and coreEnh.visible == false, "Generic WeaponEnhancement must hide for Rogue unless fishing")
assert(dStealth and dStealth.visible == true and dStealth.actionType == "macro" and dStealth.iconSpellID == 1787
    and string.find(dStealth.macrotext or "", "/cancelaura [stealth]", 1, true) and dStealth.borderState == "normal",
    "Expected Stealth R4 toggle macro ready")
assert(dPick and dPick.visible == true and dPick.borderState == "alert", "Expected Pick Lock alert when Thieves' Tools == 0")
assert(dAmmo and dAmmo.visible == true and dAmmo.actionType == "spell" and dAmmo.badge == "184" and dAmmo.borderState == "ok",
    "Expected Thrown durability 184/200 ok")
assert(#env.ns.AmmoTracker.GetSpecs() == 0, "Thrown durability weapons must not be added to consumable AmmoTracker specs")

-- 2. Equip Fishing Pole -> generic WeaponEnhancement automatically re-appears for fishing lure!
mhWeaponID = 6367
local fishEnh = env.ns.WeaponEnhancement.GetActionDescriptor(env.ns)
assert(fishEnh and fishEnh.visible == true and fishEnh.itemID == 6530, "Fishing pole should re-enable Core WeaponEnhancement lure button")
mhWeaponID = 4925

-- 3. Add Thieves' Tools -> Pick Lock switches to 1-click macro for the 1 still-locked box (ignoring unlocked Mithril box!)
env.itemCounts[5060] = 1
mod.RefreshState(env.ns, "TEST_TOOLS")
dPick = FindDesc(mod.GetActionDescriptors(env.ns), "picklock")
assert(dPick.borderState == "warn" and dPick.badge == "1", "Expected exactly 1 locked box badge (ignoring unlocked box)")
assert(dPick.actionType == "macro" and dPick.macrotext == "/cast Pick Lock\n/use 0 4", "Expected 1-click Pick Lock macro for bag 0 slot 4")

-- 4. Active poisons + low charge warning & live combat updates (plain in Forever)
env.inCombat = true
stealthed = true
mhEnchant = { enchantID = 625, remainingTimeMs = 1500000, chargesRemaining = 80, hasExpirationTime = true }
ohEnchant = { enchantID = 627, remainingTimeMs = 1500000, chargesRemaining = 12, hasExpirationTime = true } -- <= 15 low charges!
assert(mod.OnCombatStateChange(env.ns, "UPDATE_STEALTH") == true)
assert(mod.OnCombatStateChange(env.ns, "UNIT_INVENTORY_CHANGED") == true)

local combatDescs = mod.GetActionDescriptors(env.ns)
assert(FindDesc(combatDescs, "stealth").borderState == "ok", "Stealth should update to ok in combat")
assert(FindDesc(combatDescs, "poisonMH").borderState == "ok", "MH poison with 80 charges should be ok")
assert(FindDesc(combatDescs, "poisonOH").borderState == "warn", "OH poison with 12 charges (<=15) should warn")
env.inCombat = false

-- 5. Thrown durability low & broken states
thrownDurCur = 20
mod.RefreshState(env.ns, "TEST_THROWN_LOW")
assert(FindDesc(mod.GetActionDescriptors(env.ns), "ammo").borderState == "warn", "Thrown at 20/200 should warn")
thrownDurCur = 0
mod.RefreshState(env.ns, "TEST_THROWN_BROKEN")
assert(FindDesc(mod.GetActionDescriptors(env.ns), "ammo").borderState == "alert", "Thrown at 0/200 should alert")
thrownDurCur = 184

-- 6. Class reagents & active poisons exposed to ReagentManager
local specs = mod.GetReagentSpecs(env.ns)
local hasFlash, hasBlind, hasTools, hasMH, hasOH = false, false, false, false, false
for i = 1, #specs do
    local id = specs[i].itemID
    if id == 5140 then hasFlash = true end
    if id == 5530 then hasBlind = true end
    if id == 5060 then hasTools = true end
    if id == 8928 then hasMH = true end
    if id == 20844 then hasOH = true end
end
assert(hasFlash and hasBlind and hasTools and hasMH and hasOH, "Expected Flash/Blinding Powder, Thieves' Tools & MH/OH poisons in ReagentSpecs")

-- 7. Slash commands & Wardrobe Rogue spec presets
assert(mod.HandleSlashCommand(env.ns, "charges", "25") == true)
assert(env.ns.db.moduleConfig.ROGUE.lowChargeThreshold == 25, "Expected charges threshold updated to 25")
assert(mod.HandleSlashCommand(env.ns, "poison", "mh 20844") == true)
assert(env.ns.db.moduleConfig.ROGUE.mhPoisonID == 20844, "Expected MH poison pinned to 20844")

local crit = env.ns.Wardrobe.GetAvailableCriteria()
assert(crit[1].id == "rogue_assassination" and crit[2].id == "rogue_combat" and crit[3].id == "rogue_subtlety",
    "Expected Wardrobe to expose all 3 Rogue spec presets")

print("Rogue module, Thrown durability & Wardrobe Rogue preset tests passed")
