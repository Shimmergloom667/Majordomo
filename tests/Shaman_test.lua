-- Unit tests for Modules/Shaman.lua (Totem sets, MultiCast sync, in-combat totem timers,
-- color-coded shield charges, combat-safe weapon enchants + dual-wield, Ancestral Spirit, reagents).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ clock = 1000, playerClass = "SHAMAN", inGroup = true })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Modules/Shaman.lua")

local shaman = env.ns.activeModule
shaman.OnInitialize(env.ns)

-- Mock Forever Shaman-specific APIs (matching live Build 71619 probe findings)
local totemState = {
    [1] = { have = true, name = "", start = 0, dur = 0, icon = nil, spellID = 0 }, -- unlocked Fire, inactive
    [2] = { have = true, name = "", start = 0, dur = 0, icon = nil, spellID = 0 }, -- unlocked Earth, inactive
    [3] = { have = true, name = "", start = 0, dur = 0, icon = nil, spellID = 0 }, -- unlocked Water, inactive
    [4] = { have = false, name = "", start = 0, dur = 0, icon = nil, spellID = 0 }, -- locked Air (L28)
}
local multiCastSpells = {
    [1] = { 6363, 8190, 8227 },       -- Fire: Searing R2, Magma R1, Flametongue R1
    [2] = { 8155, 8160, 8143, 2484 }, -- Earth: Stoneskin R3, Strength R2, Tremor, Earthbind
    [3] = { 5394, 5675, 8166 },       -- Water: Healing Stream R1, Mana Spring R1, Poison Cleansing
    [4] = {},                         -- Air: none at L28
}
local multiCastSlots = {
    [133] = 6363, -- Page 1 Fire
    [134] = 8155, -- Page 1 Earth
    [135] = 5394, -- Page 1 Water
    [136] = nil,  -- Page 1 Air
}
local setMultiCastCalls = {}
local offHandItemID = 15123 -- Shield (classID 4)
local weaponEnchants = {
    [0] = {
        { hasEnchant = false, enchantType = 0, timeLeft = 0, charges = 0, enchantID = 0, enchantIconID = 0 },
        { hasEnchant = true, enchantType = 3, timeLeft = 3540000, charges = 0, enchantID = 12, enchantIconID = 135847 },
    },
    [1] = {
        { hasEnchant = false, enchantType = 0, timeLeft = 0, charges = 0, enchantID = 0, enchantIconID = 0 },
    },
}

local SECRET_BOOL = {}
local SECRET_NUM = {}
env.secretSet[SECRET_BOOL] = true
env.secretSet[SECRET_NUM] = true

_G.GetMultiCastBarIndex = function()
    return 12
end
_G.GetMultiCastTotemSpells = function(slot)
    local list = multiCastSpells[slot] or {}
    return unpack(list)
end
_G.GetActionInfo = function(actionSlot)
    local sid = multiCastSlots[actionSlot]
    if sid then
        return "spell", sid, "spell"
    end
    return nil
end
_G.SetMultiCastSpell = function(actionSlot, spellID)
    multiCastSlots[actionSlot] = spellID
    setMultiCastCalls[#setMultiCastCalls + 1] = { slot = actionSlot, spellID = spellID }
end
_G.GetTotemInfo = function(slot)
    if env.inCombat then
        return SECRET_BOOL, SECRET_NUM, SECRET_NUM, SECRET_NUM, SECRET_NUM, SECRET_NUM, SECRET_NUM
    end
    local t = totemState[slot]
    if not t then
        return false, "", 0, 0, nil, 0, 0
    end
    return t.have, t.name, t.start, t.dur, t.icon, 1, t.spellID
end
_G.GetTotemDuration = function(slot)
    local t = totemState[slot]
    if t and t.have and t.dur and t.dur > 0 then
        return { _mockDurationObj = true }
    end
    return nil
end
_G.GetInventoryItemID = function(unit, invSlot)
    if unit == "player" and invSlot == 17 then
        return offHandItemID
    end
    return nil
end
_G.C_Item.GetWeaponEnchantInfo = function(wSlot)
    return weaponEnchants[wSlot] or {}
end
local origGetItemInfoInstant = _G.C_Item.GetItemInfoInstant
_G.C_Item.GetItemInfoInstant = function(itemID)
    if itemID == 15123 then
        return itemID, nil, nil, "INVTYPE_SHIELD", 134956, 4, 6
    elseif itemID == 99999 then
        return itemID, nil, nil, "INVTYPE_WEAPON", 133478, 2, 4
    end
    if origGetItemInfoInstant then
        return origGetItemInfoInstant(itemID)
    end
    return nil
end

-- Level 28 Shaman setup
env.knownSpells[66842] = true -- Call of the Elements
env.knownSpells[36936] = true -- Totemic Recall
env.knownSpells[437009] = true -- Totemic Call
env.knownSpells[905] = true   -- Lightning Shield R3
env.knownSpells[8038] = true  -- Frostbrand Weapon R2
env.knownSpells[8017] = true  -- Rockbiter Weapon R1
env.knownSpells[20609] = true -- Ancestral Spirit R2
env.knownSpells[131] = true   -- Water Breathing
env.knownSpells[546] = true   -- Water Walking
env.itemCounts[5175] = 1      -- Earth Totem
env.itemCounts[5176] = 1      -- Fire Totem
env.itemCounts[5177] = 1      -- Water Totem

env.spellMeta[8155] = { name = "Stoneskin Totem", iconID = 136098 }
env.spellMeta[8143] = { name = "Tremor Totem", iconID = 136108 }
env.spellMeta[6363] = { name = "Searing Totem", iconID = 135825 }
env.spellMeta[5394] = { name = "Healing Stream Totem", iconID = 135127 }

local function GetAction(key)
    shaman.RefreshState(env.ns, "TEST")
    local descs = shaman.GetActionDescriptors(env.ns)
    for i = 1, #descs do
        if descs[i].key == key then
            return descs[i]
        end
    end
    error("Missing action descriptor: " .. tostring(key))
end

-- 1. Level 28 baseline: Air hidden, inactive totems with have=true/dur=0 must NOT show as active
local setAct = GetAction("totemSet")
assert(setAct.visible == true and setAct.spellID == 66842 and setAct.borderState == "normal")

local earth = GetAction("totemEarth")
assert(earth.visible == true and earth.spellID == 8155 and earth.borderState == "normal",
    "Unlocked Earth slot with dur=0 must not appear active")

local air = GetAction("totemAir")
assert(air.visible == false, "Air totem slot with 0 learned totems must be hidden")

-- 2. Active standard totem & situational alt totem (Normal style preserves assigned spellID)
totemState[2] = { have = true, name = "Stoneskin Totem III", start = 950, dur = 300, icon = 136098, spellID = 8155 }
earth = GetAction("totemEarth")
assert(earth.borderState == "ok" and earth.timer and earth.timer.expirationTime == 1250)

totemState[2] = { have = true, name = "Tremor Totem", start = 980, dur = 300, icon = 136108, spellID = 8143 }
earth = GetAction("totemEarth")
assert(earth.spellID == 8155, "Left-click must stay bound to assigned totem in Normal style")
assert(earth.borderState == "selected" and earth.topBadge == "ALT" and earth.iconTexture == 136108,
    "Situational alt totem must show selected border, ALT topBadge, and active icon")

-- 3. Right-click option selection syncs Blizzard MultiCast action slot (134 = Page 1 Earth)
earth.onSelectOption({ spellID = 8160, label = "Strength of Earth Totem" }, false)
assert(#setMultiCastCalls == 1 and setMultiCastCalls[1].slot == 134 and setMultiCastCalls[1].spellID == 8160,
    "Selecting a totem must sync Blizzard MultiCast slot 134")

-- 4. In-combat totem tracking via UNIT_SPELLCAST_SUCCEEDED + GetTotemDuration (never reads secret GetTotemInfo)
totemState[1] = { have = true, name = "", start = 0, dur = 0, icon = nil, spellID = 0 }
totemState[2] = { have = true, name = "", start = 0, dur = 0, icon = nil, spellID = 0 }
totemState[3] = { have = true, name = "", start = 0, dur = 0, icon = nil, spellID = 0 }
shaman.RefreshState(env.ns, "PRE_COMBAT")

env.inCombat = true
assert(shaman.OnPlayerSpellCast(env.ns, 66842) == true, "Call of the Elements in combat must start local timers")
local combatDescs = shaman.GetActionDescriptors(env.ns)
local combatFire
for i = 1, #combatDescs do
    if combatDescs[i].key == "totemFire" then combatFire = combatDescs[i] end
end
assert(combatFire and combatFire.borderState == "ok" and combatFire.timer and combatFire.timer.expirationTime == 1035,
    "Searing Totem R2 (6363) must use 35s duration in combat")

-- Totem destroyed/expired in combat -> GetTotemDuration(1) == nil clears Fire slot immediately
assert(shaman.OnTotemUpdate(env.ns, 1) == true, "PLAYER_TOTEM_UPDATE with nil GetTotemDuration must clear slot")
combatDescs = shaman.GetActionDescriptors(env.ns)
for i = 1, #combatDescs do
    if combatDescs[i].key == "totemFire" then combatFire = combatDescs[i] end
end
assert(combatFire.borderState == "normal" and combatFire.timer == nil)

-- Totemic Recall in combat clears all active totems
assert(shaman.OnPlayerSpellCast(env.ns, 36936) == true, "Totemic Recall must clear all active totems")
env.inCombat = false

-- 5. Shield charges color coding (3=ok/blue, 2=warn, 1=alert) + keepBadge on timer
env.buffs.player = { { spellId = 905, expirationTime = 1600, duration = 600, applications = 3 } }
local shield = GetAction("shield")
assert(shield.borderState == "ok" and shield.badge == "3" and shield.timer and shield.timer.keepBadge == true)

env.buffs.player = { { spellId = 905, expirationTime = 1600, duration = 600, applications = 2 } }
shield = GetAction("shield")
assert(shield.borderState == "warn" and shield.badge == "2")

env.buffs.player = { { spellId = 905, expirationTime = 1600, duration = 600, applications = 1 } }
shield = GetAction("shield")
assert(shield.borderState == "alert" and shield.badge == "1")

-- 6. Weapon enchants: 1H+Shield (MH only, active with enchantIconID) + Dual-Wield (MH active, OH missing)
local imbue = GetAction("imbue")
assert(imbue.borderState == "ok" and imbue.iconTexture == 135847 and imbue.timer ~= nil)

offHandItemID = 99999 -- Dual-wield weapon (classID 2)
imbue = GetAction("imbue")
assert(imbue.borderState == "warn" and imbue.badge == "OH", "Dual-wield with missing OH imbue must warn with OH badge")

weaponEnchants[1] = {
    { hasEnchant = true, enchantType = 3, timeLeft = 1800000, charges = 0, enchantID = 12, enchantIconID = 135847 },
}
imbue = GetAction("imbue")
assert(imbue.borderState == "ok", "Dual-wield with both MH and OH active must be ok")

-- 7. Ancestral Spirit dead scan & ReagentSpecs (Ankh, Shiny Fish Scales, Fish Oil)
env.units.party1 = { class = "WARRIOR", name = "FallenTank", guid = "P-2", visible = true, connected = true, dead = true }
local rez = GetAction("rez")
assert(rez.visible == true and rez.unit == "party1" and rez.borderState == "alert" and rez.badge == "1")

env.knownSpells[20608] = true -- Reincarnation
local specs = shaman.GetReagentSpecs(env.ns)
assert(#specs == 3 and specs[1].itemID == 17030 and specs[1].learned == true, "Ankh spec must be learned with Reincarnation")
assert(specs[2].itemID == 17057 and specs[2].learned == true, "Shiny Fish Scales spec must be learned with Water Breathing")
assert(specs[3].itemID == 17058 and specs[3].learned == true, "Fish Oil spec must be learned with Water Walking")

-- 8. Slash commands & combat lock guard
env.knownSpells[408510] = true -- Water Shield
assert(shaman.HandleSlashCommand(env.ns, "shield", ""))
assert(env.ns.db.moduleConfig.SHAMAN.preferredShield == "WATER")
assert(shaman.HandleSlashCommand(env.ns, "imbue", "frostbrand"))
assert(env.ns.db.moduleConfig.SHAMAN.preferredImbue == "FROSTBRAND")
assert(shaman.HandleSlashCommand(env.ns, "totemset", "ancestors"))
assert(env.ns.db.moduleConfig.SHAMAN.preferredSet == "ANCESTORS")

env.inCombat = true
assert(shaman.HandleSlashCommand(env.ns, "shield", ""))
assert(env.ns.db.moduleConfig.SHAMAN.preferredShield == "WATER", "Slash command must not mutate config in combat")
env.inCombat = false

print("Shaman module tests passed")
