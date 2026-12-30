-- Verifies Wave 3 features:
-- - Core/Toast.lua (Emit routing to chat / banner / errors / toast)
-- - Core/ReadyCheck.lua (CollectIssues across actions + reagents, combat guard, test mode)
-- - Core/DispelAlert.lua (class capabilities, combat-safe debuff scan, secret fields, dedup, scope)

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ locale = "enUS", playerClass = "SHAMAN", clock = 500 })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/Toast.lua")
env:LoadFile("Core/ReadyCheck.lua")
env:LoadFile("Core/DispelAlert.lua")
env:LoadFile("Core/DispelGrid.lua")

local Toast = env.ns.Toast
local ReadyCheck = env.ns.ReadyCheck
local DispelAlert = env.ns.DispelAlert
local DispelGrid = env.ns.DispelGrid

-- 1. Toast.Emit dispatches to chat + errors + banner
env.prints = {}
env.uiErrors = {}
Toast.Emit({
    title = "Test",
    message = "Low stock",
    severity = "warn",
    channel = "errors",
    chat = true,
})
assert(#env.prints == 1 and string.find(env.prints[1], "Low stock", 1, true), "Toast.Emit should print to chat when chat=true")
assert(#env.uiErrors == 1 and string.find(env.uiErrors[1].msg, "Low stock", 1, true), "Toast.Emit should route to UIErrorsFrame")

-- 2. DispelAlert capabilities detection
local caps0, cnt0 = DispelAlert.GetCapabilities()
assert(cnt0 == 0 and next(caps0) == nil, "No spells learned -> 0 dispel capabilities")

env.knownSpells[526] = true  -- Shaman Cure Poison
env.knownSpells[2870] = true -- Shaman Cure Disease
local caps, cnt = DispelAlert.GetCapabilities()
assert(cnt == 2 and caps.Poison == 526 and caps.Disease == 2870, "Shaman should detect Poison & Disease")
assert(not caps.Curse and not caps.Magic, "Shaman should not detect Curse or Magic")

-- 3. DispelAlert scanning + combat safety + deduplication + re-trigger
local mockDebuffs = {
    player = {
        {
            name = "Corrosive Poison",
            dispelName = "Poison",
            icon = 132104,
            auraInstanceID = 777,
            spellId = 3397,
            dispellable = true,
        },
    },
    party1 = {
        {
            name = "Curse of Weakness",
            dispelName = "Curse",
            icon = 136138,
            auraInstanceID = 888,
            spellId = 702,
            dispellable = false,
        },
        {
            name = "Plague Cloud",
            dispelName = "Disease",
            icon = 136128,
            auraInstanceID = 889,
            spellId = 3296,
            dispellable = true,
        },
    },
}

env.units.party1 = { class = "WARRIOR", name = "TankGuy", visible = true, connected = true }

_G.C_UnitAuras.GetDebuffDataByIndex = function(unit, idx, filter)
    local list = mockDebuffs[unit]
    if not list then
        return nil
    end
    if filter == "HARMFUL|RAID_PLAYER_DISPELLABLE" then
        local matched = 0
        for i = 1, #list do
            if list[i].dispellable then
                matched = matched + 1
                if matched == idx then
                    return list[i]
                end
            end
        end
        return nil
    end
    return list[idx]
end

local emitted = {}
local origEmit = Toast.Emit
Toast.Emit = function(opts)
    emitted[#emitted + 1] = opts
end

-- Works EVEN DURING COMBAT!
env.inCombat = true
local fired1 = DispelAlert.HandleUnitAura("player")
assert(fired1 == true and #emitted == 1, "Should alert on Poison debuff during combat")
assert(emitted[1].severity == "poison", "Poison debuff must use poison severity")
assert(emitted[1].message == "Corrosive Poison", "Debuff name should be included")

-- Same debuff still active -> must NOT spam
env.clock = 505
local fired2 = DispelAlert.HandleUnitAura("player")
assert(fired2 == false and #emitted == 1, "Active debuff must not re-alert while still present")

-- Debuff removed, then re-applied -> MUST re-alert
mockDebuffs.player = {}
assert(DispelAlert.HandleUnitAura("player") == false, "Clearing debuff should not fire")
mockDebuffs.player = {
    {
        name = "Corrosive Poison",
        dispelName = "Poison",
        icon = 132104,
        auraInstanceID = 778,
        spellId = 3397,
        dispellable = true,
    },
}
env.clock = 510
assert(DispelAlert.HandleUnitAura("player") == true and #emitted == 2, "Re-applied debuff must fire again")

-- Scope self vs group
env.ns.db.alerts.dispelScope = "self"
assert(DispelAlert.HandleUnitAura("party1") == false, "party1 must be ignored when dispelScope is self")
env.ns.db.alerts.dispelScope = "group"
assert(DispelAlert.HandleUnitAura("party1") == true and #emitted == 3, "party1 Disease must fire when scope is group")
assert(emitted[3].severity == "disease", "party1 Disease must use disease severity")

-- Secret debuff fields (e.g., dungeon encounter): still triggers safe generic alert without crashing
local secretVal = {}
env.secretSet[secretVal] = true
mockDebuffs.player = {
    {
        name = secretVal,
        dispelName = secretVal,
        icon = secretVal,
        auraInstanceID = secretVal,
        spellId = secretVal,
        dispellable = true,
    },
}
env.clock = 520
assert(DispelAlert.HandleUnitAura("player") == true and #emitted == 4, "Secret dispellable debuff must still emit safe fallback alert")
assert(emitted[4].severity == "alert", "Secret debuff should fall back to alert severity")

-- 4. ReadyCheck.CollectIssues + Run
env.inCombat = false
emitted = {}
env.ns.activeModule = {
    id = "SHAMAN",
    GetActionDescriptors = function()
        return {
            { key = "shield", label = "Shield", statusText = "Missing", borderState = "alert", visible = true },
            { key = "imbue", label = "Weapon Imbue", statusText = "Expiring", borderState = "warn", visible = true },
            { key = "totem_earth", label = "Earth Totem", statusText = "Active", borderState = "ok", visible = true },
            { key = "hidden_one", label = "Hidden", statusText = "Missing", borderState = "alert", visible = false },
        }
    end,
}
env.ns.ReagentManager = {
    GetActiveSpecs = function()
        return { { itemID = 17030 } }
    end,
    EvaluateSpec = function()
        return { itemID = 17030, name = "Ankh", count = 1, target = 5, state = "low", iconID = 133448 }
    end,
}

local issues = ReadyCheck.Run(false)
assert(type(issues) == "table" and #issues == 3, "ReadyCheck should collect 2 action issues + 1 low reagent")
assert(#emitted == 1 and emitted[1].severity == "alert", "ReadyCheck should emit 1 combined alert toast")
assert(string.find(emitted[1].message, "Shield", 1, true) and string.find(emitted[1].message, "Ankh", 1, true),
    "ReadyCheck toast must summarize open issues")

-- Combat blocks ReadyCheck.Run
env.inCombat = true
assert(ReadyCheck.Run(false) == nil, "ReadyCheck.Run must skip during combat")
env.inCombat = false

-- Test mode emits green OK toast when no issues exist
env.ns.activeModule.GetActionDescriptors = function() return {} end
env.ns.ReagentManager.GetActiveSpecs = function() return {} end
emitted = {}
local okIssues = ReadyCheck.Run(true)
assert(#okIssues == 0 and #emitted == 1 and emitted[1].severity == "ok", "ReadyCheck test with 0 issues should emit ok toast")

Toast.Emit = origEmit

-- 5. DispelGrid BuildClickPlan per class + clamping + combat protection
local function MakeKnown(set)
    return function(sid) return set[sid] == true end
end

local shamanPlan = DispelGrid.BuildClickPlan("SHAMAN", MakeKnown({ [526] = true, [2870] = true, [370] = true }))
assert(shamanPlan.hasAny == true, "Shaman plan should be active")
assert(shamanPlan.left == 526 and shamanPlan.leftTypes.Poison, "Shaman left should be Cure Poison")
assert(shamanPlan.right == 2870 and shamanPlan.rightTypes.Disease, "Shaman right should be Cure Disease")
assert(shamanPlan.ctrlLeft == 370 and shamanPlan.ctrlLeftUnit == "target", "Shaman ctrl-left should be Purge on target")

local druidPlan = DispelGrid.BuildClickPlan("DRUID", MakeKnown({ [2893] = true, [2782] = true }))
assert(druidPlan.hasAny and druidPlan.left == 2893 and druidPlan.right == 2782, "Druid should prefer Abolish Poison + Remove Curse")

local paladinPlan = DispelGrid.BuildClickPlan("PALADIN", MakeKnown({ [4987] = true }))
assert(paladinPlan.hasAny and paladinPlan.left == 4987 and paladinPlan.leftTypes.Magic and paladinPlan.leftTypes.Poison,
    "Paladin Cleanse should cover Poison, Disease, Magic on left-click")

local magePlan = DispelGrid.BuildClickPlan("MAGE", MakeKnown({ [475] = true }))
assert(magePlan.hasAny and magePlan.left == 475 and magePlan.right == nil, "Mage left should be Remove Lesser Curse")

local warriorPlan = DispelGrid.BuildClickPlan("WARRIOR", MakeKnown({}))
assert(warriorPlan.hasAny == false, "Warrior must not enable DispelGrid")

-- Clamping & combat guard
assert(DispelGrid.IsEnabled() == true, "DispelGrid should be enabled by default")
DispelGrid.SetCellSize(99)
assert(DispelGrid.GetCellSize() == 36, "Cell size must clamp to max 36")
DispelGrid.SetCellSize(5)
assert(DispelGrid.GetCellSize() == 18, "Cell size must clamp to min 18")
DispelGrid.SetIdleOpacity(5)
assert(DispelGrid.GetIdleOpacity() == 15, "Idle opacity must clamp to min 15")
DispelGrid.SetIdleOpacity(200)
assert(DispelGrid.GetIdleOpacity() == 100, "Idle opacity must clamp to max 100")

env.inCombat = true
DispelGrid.SetEnabled(false)
assert(DispelGrid.IsEnabled() == true, "SetEnabled must be blocked during combat")
assert(DispelGrid.RebuildRoster() == false and DispelGrid.HasPendingRebuild() == true,
    "RebuildRoster must defer during combat")
env.inCombat = false

print("Wave 3 alerts (Toast, DispelAlert, ReadyCheck, DispelGrid) tests passed")
