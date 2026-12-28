-- Generic contract test for EVERY class module listed in Majordomo.toc (`Modules/*.lua`).
-- Automatically covers any future class module added to Majordomo without extra wiring.

local WowMock = require("tests.helpers.wow_mock")

local VALID_BORDER_STATES = {
    normal = true,
    ok = true,
    warn = true,
    alert = true,
    selected = true,
    disabled = true,
}

local ALL_CLASSES = {
    "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
    "SHAMAN", "MAGE", "WARLOCK", "DRUID",
}

local function CollectSpellIdsRecursive(tbl, out)
    if type(tbl) ~= "table" then
        return
    end
    if type(tbl.spellID) == "number" then
        out[tbl.spellID] = true
    end
    for _, v in pairs(tbl) do
        if type(v) == "table" then
            CollectSpellIdsRecursive(v, out)
        end
    end
end

local probeEnv = WowMock.New()
local moduleFiles = probeEnv:ReadTocFiles("^Modules/.+%.lua$")
assert(#moduleFiles >= 2, "Expected at least 2 class modules in Majordomo.toc")

local seenModuleIds = {}
local seenGlobalNames = {}

for idx = 1, #moduleFiles do
    local modFile = moduleFiles[idx]
    local env = WowMock.New()
    env:LoadFile("Locale.lua")
    env:LoadFile("Core/SpellUtil.lua")
    env:LoadFile("Core/BuffScanner.lua")
    env:LoadFile("Core/SpecInspector.lua")
    env:LoadFile("Core/ActionUtil.lua")
    env:LoadFile(modFile)

    local mod = env.ns.activeModule
    assert(type(mod) == "table", modFile .. " did not call ns.RegisterModule")
    assert(type(mod.id) == "string" and mod.id ~= "", modFile .. " missing string .id")
    assert(not seenModuleIds[mod.id], "Duplicate module id: " .. mod.id)
    seenModuleIds[mod.id] = true

    assert(type(mod.displayName) == "string" and mod.displayName ~= "", mod.id .. " missing .displayName")
    assert(type(mod.OnInitialize) == "function", mod.id .. " missing OnInitialize(core)")
    assert(type(mod.RefreshState) == "function", mod.id .. " missing RefreshState(core)")
    assert(type(mod.GetActionDescriptors) == "function", mod.id .. " missing GetActionDescriptors(core)")

    -- 1. Initialize and verify config namespace creation
    mod.OnInitialize(env.ns)
    assert(type(env.ns.db.moduleConfig[mod.id]) == "table", mod.id .. " must initialize core.db.moduleConfig[id]")

    -- 2. Run RefreshState + GetActionDescriptors with NO spells learned (Level 1 state)
    env.units.player.class = mod.id
    mod.RefreshState(env.ns, "TEST_LVL1")
    local descsLvl1 = mod.GetActionDescriptors(env.ns)
    assert(type(descsLvl1) == "table" and #descsLvl1 > 0, mod.id .. " must return at least 1 action descriptor")

    -- 3. Learn all spells defined by the module and test again (Solo + Party)
    local allSpells = {}
    CollectSpellIdsRecursive(mod.spells, allSpells)
    for sid in pairs(allSpells) do
        env.knownSpells[sid] = true
    end
    env.inGroup = true
    env.units.party1 = { class = "WARRIOR", name = "AllyOne", guid = "Player-0001-00000002", visible = true, connected = true }
    env.units.party2 = { class = "PRIEST", name = "AllyTwo", guid = "Player-0001-00000003", visible = false, connected = true }

    mod.RefreshState(env.ns, "TEST_LEARNED_PARTY")
    local descs = mod.GetActionDescriptors(env.ns)
    assert(type(descs) == "table" and #descs == #descsLvl1, mod.id .. " descriptor count should stay consistent")

    local seenKeys = {}
    for i = 1, #descs do
        local d = descs[i]
        assert(type(d.key) == "string" and d.key ~= "", mod.id .. " descriptor missing .key")
        assert(not seenKeys[d.key], mod.id .. " duplicate descriptor key: " .. d.key)
        seenKeys[d.key] = true

        assert(type(d.globalName) == "string" and d.globalName ~= "", mod.id .. "/" .. d.key .. " missing .globalName")
        assert(not seenGlobalNames[d.globalName], "Duplicate global button name across modules: " .. d.globalName)
        seenGlobalNames[d.globalName] = true

        assert(type(d.label) == "string" and d.label ~= "", mod.id .. "/" .. d.key .. " missing .label")
        assert(VALID_BORDER_STATES[d.borderState], mod.id .. "/" .. d.key .. " invalid borderState: " .. tostring(d.borderState))
        assert(d.spellID == nil or type(d.spellID) == "number", mod.id .. "/" .. d.key .. " spellID must be numeric or nil")
        assert(d.iconSpellID == nil or type(d.iconSpellID) == "number", mod.id .. "/" .. d.key .. " iconSpellID must be numeric or nil")

        if d.options ~= nil then
            assert(type(d.options) == "table", mod.id .. "/" .. d.key .. " options must be a table")
            for j = 1, #d.options do
                local opt = d.options[j]
                assert(type(opt.key) == "string" and opt.key ~= "", mod.id .. "/" .. d.key .. " option missing .key")
                assert(opt.spellID == nil or type(opt.spellID) == "number", mod.id .. "/" .. d.key .. " option spellID must be numeric or nil")
            end
        end
    end

    -- 4. Combat lockdown safety: RefreshState must NEVER call C_UnitAuras during combat
    env.inCombat = true
    env.auraApiCalls = 0
    mod.RefreshState(env.ns, "TEST_COMBAT")
    assert(env.auraApiCalls == 0, mod.id .. " called C_UnitAuras during InCombatLockdown!")
    local combatDescs = mod.GetActionDescriptors(env.ns)
    assert(type(combatDescs) == "table" and #combatDescs == #descs, mod.id .. " failed GetActionDescriptors in combat")
    env.inCombat = false

    -- 5. Optional hooks contract checks
    if type(mod.GetSummaryStatus) == "function" then
        local st = mod.GetSummaryStatus(env.ns)
        assert(type(st) == "table" and type(st.text) == "string", mod.id .. " GetSummaryStatus must return { text, color }")
    end
    if type(mod.GetHelpLines) == "function" then
        local help = mod.GetHelpLines(env.ns)
        assert(type(help) == "table", mod.id .. " GetHelpLines must return a table")
    end
    if type(mod.GetReagentSpecs) == "function" then
        local specs = mod.GetReagentSpecs(env.ns)
        assert(type(specs) == "table", mod.id .. " GetReagentSpecs must return a table")
        for r = 1, #specs do
            local sp = specs[r]
            assert(type(sp.itemID) == "number", mod.id .. " reagent spec missing numeric itemID")
            assert(type(sp.stackSize) == "number" and sp.stackSize > 0, mod.id .. " reagent spec missing positive stackSize")
            assert(type(sp.defaultLow) == "number" and sp.defaultLow >= 0, mod.id .. " reagent spec missing defaultLow")
            assert(type(sp.defaultTarget) == "number" and sp.defaultTarget >= 0, mod.id .. " reagent spec missing defaultTarget")
        end
    end
    if type(mod.GetTradePlan) == "function" then
        for c = 1, #ALL_CLASSES do
            local plan = mod.GetTradePlan(env.ns, ALL_CLASSES[c])
            assert(type(plan) == "table", mod.id .. " GetTradePlan must return table for " .. ALL_CLASSES[c])
            for p = 1, #plan do
                assert(type(plan[p].spellList) == "table", mod.id .. " trade plan entry missing spellList")
                assert(type(plan[p].amount) == "number", mod.id .. " trade plan entry missing numeric amount")
            end
        end
    end
    if type(mod.GetSettingsControls) == "function" then
        local ctrls = mod.GetSettingsControls(env.ns)
        assert(type(ctrls) == "table" and #ctrls > 0, mod.id .. " GetSettingsControls must return non-empty table")
        for c = 1, #ctrls do
            local ctrl = ctrls[c]
            assert(ctrl.type == "toggle" or ctrl.type == "choice" or ctrl.type == "info",
                mod.id .. " invalid settings control type: " .. tostring(ctrl.type))
            if ctrl.type == "toggle" then
                assert(type(ctrl.label) == "string" and ctrl.label ~= "", mod.id .. " toggle missing label")
                assert(type(ctrl.get) == "function" and type(ctrl.set) == "function", mod.id .. " toggle missing get/set")
            elseif ctrl.type == "choice" then
                assert(type(ctrl.label) == "string" and ctrl.label ~= "", mod.id .. " choice missing label")
                assert(type(ctrl.options) == "table" and #ctrl.options > 0, mod.id .. " choice missing options")
                assert(type(ctrl.get) == "function" and type(ctrl.set) == "function", mod.id .. " choice missing get/set")
            elseif ctrl.type == "info" then
                assert(type(ctrl.text) == "string" and ctrl.text ~= "", mod.id .. " info missing text")
            end
        end
    end
    if type(mod.ResetModuleSettings) == "function" then
        mod.ResetModuleSettings(env.ns)
    end
end

print("ModuleContract tests passed (" .. tostring(#moduleFiles) .. " modules verified)")
