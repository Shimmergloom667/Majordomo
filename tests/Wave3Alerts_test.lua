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

-- 6. Native Blizzard CustomAuraContainerTemplate combat engine (DispelGrid + DispelAlert)
local createdContainers = {}
local envNative = WowMock.New({ locale = "deDE", playerClass = "SHAMAN", inGroup = true })
envNative.knownSpells[526] = true  -- Cure Poison
envNative.knownSpells[2870] = true -- Cure Disease
envNative.units.party1 = { class = "WARRIOR", name = "TankGuy", visible = true, connected = true }
_G.GetNumSubgroupMembers = function() return 1 end
_G.C_AuraContainerUtil = {}
_G.Enum = _G.Enum or {}
_G.Enum.CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 3 }
local nativeOrigCreate = _G.CreateFrame
local function Noop() end

local function MakeMockRegion()
    local r = { _shown = true }
    r.SetPoint = Noop
    r.ClearAllPoints = Noop
    r.SetAllPoints = Noop
    r.SetSize = Noop
    r.SetWidth = Noop
    r.SetHeight = Noop
    r.SetTexture = Noop
    r.SetColorTexture = Noop
    r.SetTexCoord = Noop
    r.SetBlendMode = Noop
    r.SetText = Noop
    r.SetTextColor = Noop
    r.SetJustifyH = Noop
    r.SetWordWrap = Noop
    function r:Show() self._shown = true end
    function r:Hide() self._shown = false end
    r.CreateAnimationGroup = function()
        local ag = {}
        ag.SetLooping = Noop
        ag.CreateAnimation = function()
            return {
                SetFromAlpha = Noop,
                SetToAlpha = Noop,
                SetDuration = Noop,
                SetOrder = Noop,
            }
        end
        ag.Play = Noop
        ag.Stop = Noop
        ag.IsPlaying = function() return false end
        return ag
    end
    return r
end

local function EnrichMockFrame(f)
    f._level = 1
    f._shown = true
    f._attrs = {}
    f.SetSize = Noop
    f.SetWidth = Noop
    f.SetHeight = Noop
    f.SetPoint = Noop
    f.ClearAllPoints = Noop
    f.SetAllPoints = Noop
    f.SetFrameStrata = Noop
    function f:SetFrameLevel(l) self._level = l end
    function f:GetFrameLevel() return self._level end
    f.SetMovable = Noop
    f.SetClampedToScreen = Noop
    f.EnableMouse = Noop
    f.RegisterForClicks = Noop
    f.RegisterForDrag = Noop
    f.SetBackdrop = Noop
    f.SetBackdropColor = Noop
    f.SetBackdropBorderColor = Noop
    f.SetAlpha = Noop
    function f:SetAttribute(k, v) self._attrs[k] = v end
    function f:GetAttribute(k) return self._attrs[k] end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false end
    function f:IsShown() return self._shown end
    f.CreateTexture = function() return MakeMockRegion() end
    f.CreateFontString = function() return MakeMockRegion() end
    return f
end

_G.UIParent = EnrichMockFrame(nativeOrigCreate("Frame", "UIParent"))
_G.CreateFrame = function(frameType, name, parent, template)
    local f = EnrichMockFrame(nativeOrigCreate(frameType, name, parent, template))
    if frameType == "AuraContainer" and template == "CustomAuraContainerTemplate" then
        f._slots = {}
        f._unit = nil
        f._enabled = false
        f._editPreview = true
        function f:SetEditModePreviewEnabled(val) self._editPreview = val and true or false end
        function f:SetUnit(u) self._unit = u end
        function f:SetEnabled(val) self._enabled = val and true or false end
        function f:AddAuraSlot(slotKey, filterStr, opts)
            local ab = EnrichMockFrame(nativeOrigCreate("Frame", nil, self))
            ab._dispelTextures = {}
            ab._dispelTextOpts = nil
            ab._iconTex = nil
            ab._spellNameFS = nil
            ab._durBar = nil
            ab._shownAnims = {}
            ab.AddDispelTypeTexture = function(btn, tex, topts)
                btn._dispelTextures[#btn._dispelTextures + 1] = { tex = tex, opts = topts }
            end
            ab.SetDispelTypeText = function(btn, _, topts) btn._dispelTextOpts = topts end
            ab.SetIcon = function(btn, tex) btn._iconTex = tex end
            ab.SetSpellName = function(btn, fs) btn._spellNameFS = fs end
            ab.SetDurationBar = function(btn, bar) btn._durBar = bar end
            ab.AddAuraShownAnimation = function(btn, ag) btn._shownAnims[#btn._shownAnims + 1] = ag end
            if opts and type(opts.initializeFrame) == "function" then
                opts.initializeFrame(ab)
            end
            self._slots[slotKey] = {
                filter = filterStr,
                candidateFilters = opts and opts.candidateFilters or nil,
                frame = ab,
            }
            return ab
        end
        function f:SetAuraSlotCandidateFilters(slotKey, cf)
            if self._slots[slotKey] then
                self._slots[slotKey].candidateFilters = cf
            end
        end
        createdContainers[#createdContainers + 1] = f
    elseif frameType == "StatusBar" then
        f.SetStatusBarTexture = Noop
        f.SetStatusBarColor = Noop
    end
    return f
end

envNative:LoadFile("Locale.lua")
envNative:LoadFile("Core/SpellUtil.lua")
envNative:LoadFile("Core/Toast.lua")
envNative:LoadFile("Core/DispelAlert.lua")
envNative:LoadFile("Core/DispelGrid.lua")

assert(envNative.ns.DispelGrid.IsUsingNativeAuraContainer() == true, "DispelGrid must detect native AuraContainer")
assert(envNative.ns.DispelAlert.IsUsingNativeCombatBanner() == true, "DispelAlert must detect native AuraContainer")

createdContainers = {}
assert(envNative.ns.DispelGrid.RebuildRoster() == true, "Native DispelGrid.RebuildRoster should succeed")
assert(#createdContainers == 2, "Should create 2 AuraContainers for player + party1, got " .. #createdContainers)
for i = 1, 2 do
    local ac = createdContainers[i]
    assert(ac._editPreview == false, "Edit mode preview must be disabled on AuraContainer")
    assert(ac._enabled == true, "Active grid cell AuraContainer must be enabled")
    local slot = ac._slots["MD_DISPEL"]
    assert(slot and slot.filter == "HARMFUL", "Grid slot must watch HARMFUL auras")
    assert(slot.candidateFilters.includeDispelTypes.Poison == true and slot.candidateFilters.includeDispelTypes.Disease == true,
        "Shaman grid slot must include Poison and Disease")
    assert(not slot.candidateFilters.includeDispelTypes.Curse, "Shaman grid slot must not include Curse")
    assert(slot.frame._dispelTextOpts.customDispelTextMap.Poison == "L", "Poison must map to L click hint")
    assert(slot.frame._dispelTextOpts.customDispelTextMap.Disease == "R", "Disease must map to R click hint")
    assert(#slot.frame._dispelTextures >= 6, "Fill + 4 border edges + pulse glow must register as dispel textures")
    assert(slot.frame._durBar ~= nil, "Duration bar must be attached to grid cell overlay")
end
assert(createdContainers[1]._unit == "player" and createdContainers[2]._unit == "party1", "Units must bind to player and party1")

-- Combat banner slots for DispelAlert (player + party1 in group scope)
local alertStart = #createdContainers
assert(envNative.ns.DispelAlert.RebuildCombatBanner() == true, "RebuildCombatBanner should succeed")
assert(#createdContainers - alertStart == 2, "Combat banner should create 2 AuraContainers for player + party1")
local pBanner = createdContainers[alertStart + 1]
local pSlot = pBanner._slots["MD_ALERT"]
assert(pBanner._unit == "player" and pBanner._enabled == true, "Player combat banner must be enabled")
assert(pSlot.frame._iconTex ~= nil and pSlot.frame._spellNameFS ~= nil and pSlot.frame._durBar ~= nil,
    "Combat banner must wire native icon, spell name, and duration bar")
assert(pSlot.frame._dispelTextOpts.customDispelTextMap.Poison == "Gift", "deDE combat banner must localize Poison as Gift")

-- Combat defers RebuildCombatBanner cleanly
envNative.inCombat = true
assert(envNative.ns.DispelAlert.RebuildCombatBanner() == false and envNative.ns.DispelAlert.HasPendingBannerRebuild() == true,
    "RebuildCombatBanner must defer during combat")
envNative.inCombat = false

-- Disabling alerts disables combat banner containers
envNative.ns.db.alerts.dispelEnabled = false
assert(envNative.ns.DispelAlert.RebuildCombatBanner() == true)
assert(pBanner._enabled == false, "Disabling dispel alerts must disable combat banner AuraContainers")

-- Compile check for Lua 5.1 syntax & upvalue limits
for _, fpath in ipairs({ "Core/DispelGrid.lua", "Core/DispelAlert.lua", "Core/Toast.lua", "Core/Init.lua", "Core/Settings.lua", "Core/Onboarding.lua", "Core/ProfileUtil.lua" }) do
    local fn, loadErr = loadfile(fpath)
    assert(fn, "Failed to compile " .. fpath .. ": " .. tostring(loadErr))
end

_G.C_AuraContainerUtil = nil
_G.CreateFrame = nativeOrigCreate
_G.UIParent = nil

print("Wave 3 alerts (Toast, DispelAlert, ReadyCheck, DispelGrid) tests passed")
