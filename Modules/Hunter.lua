local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Hunter Module
-- =============================================================================
-- Empirically verified in WoW Forever 1.60.1 (Build 71619, 02.01.2027) via
-- ForeverProbe v0.11.0:
--   - Aspects are NOT shapeshift forms (GetNumShapeshiftForms() == 0); they
--     are permanent player buffs (dur=0, exp=0) tracked out of combat via
--     C_UnitAuras and live in combat via UNIT_SPELLCAST_SUCCEEDED("player").
--   - Aspect IDs verified: Hawk R1-R7 (13165, 14318..14322, 25296), Monkey
--     (13163), Cheetah (5118), Pack (13159), Wild R1-R2 (20043, 20190),
--     Beast R1 (13161) + Forever R2-R4 (1299445..1299447), plus defensive
--     client-present Viper (415423 / 34074) & Falcon (469145) only if known.
--   - Trueshot Aura: Forever R1-R2 (1299346, 1299348) + Classic R3-R5
--     (19506, 20905, 20906); affects party AND raid (45 yds).
--   - Tracking: Global GetTrackingTexture is MISSING; C_Minimap.GetTrackingInfo
--     is 100% plain both out of and in combat. Active tracking also appears as
--     a permanent buff; spell-type trackings cast cleanly via spellID.
--   - Pet management & integrated Feed Pet: uses shared Core/PetManager.lua
--     (C_PetInfo.GetPetHappiness / GetPetFoodTypes / CanPetEatItem /
--     GetPetLoyalty / GetPetTrainingPoints, GetPetActionInfo(1..10)).
--     UnitHealth("pet") is SECRET even out of combat and is NEVER read.
--   - Ammo & Quivers: shared Core/AmmoTracker.lua with live in-combat count
--     via GetInventoryItemCount("player", 0), ammo-slot & quiver mismatch guards.
--   - C_Traits talent trees verified: 50 Beast Mastery, 163 Marksmanship,
--     51 Survival.
-- =============================================================================

local CALL_PET_SPELL_ID = 883
local REVIVE_PET_SPELL_ID = 982
local DISMISS_PET_SPELL_ID = 2641
local FEED_PET_SPELL_ID = 6991
local BEAST_TRAINING_SPELL_ID = 5149
local TAME_BEAST_SPELL_ID = 1515

local DEFAULT_AMMO_ICON = 132382
local DEFAULT_PET_ICON = 132161
local DEFAULT_TRACK_ICON = 132328
local FEED_PET_ICON = 132165
local TRUESHOT_ICON = 132329

local ASPECT_ORDER = { "HAWK", "MONKEY", "WILD", "BEAST", "VIPER", "FALCON", "CHEETAH", "PACK" }
local COMBAT_ASPECT_ORDER = { "HAWK", "MONKEY", "WILD", "BEAST", "VIPER", "FALCON" }

local ASPECT_DEFS = {
    HAWK    = { short = "HWK", labelKey = "HUNTER_ASPECT_HAWK",    iconSpellID = 13165,  isTravel = false },
    MONKEY  = { short = "MNK", labelKey = "HUNTER_ASPECT_MONKEY",  iconSpellID = 13163,  isTravel = false },
    WILD    = { short = "WLD", labelKey = "HUNTER_ASPECT_WILD",    iconSpellID = 20043,  isTravel = false },
    BEAST   = { short = "BST", labelKey = "HUNTER_ASPECT_BEAST",   iconSpellID = 13161,  isTravel = false },
    VIPER   = { short = "VPR", labelKey = "HUNTER_ASPECT_VIPER",   iconSpellID = 415423, isTravel = false },
    FALCON  = { short = "FLC", labelKey = "HUNTER_ASPECT_FALCON",  iconSpellID = 469145, isTravel = false },
    CHEETAH = { short = "CHT", labelKey = "HUNTER_ASPECT_CHEETAH", iconSpellID = 5118,   isTravel = true },
    PACK    = { short = "PCK", labelKey = "HUNTER_ASPECT_PACK",    iconSpellID = 13159,  isTravel = true },
}

local TRACKING_SPELLS = {
    { key = "beasts",     spellID = 1494,  short = "BST", labelKey = "HUNTER_TRACK_BEASTS" },
    { key = "humanoids",  spellID = 19883, short = "HUM", labelKey = "HUNTER_TRACK_HUMANOIDS" },
    { key = "undead",     spellID = 19884, short = "UND", labelKey = "HUNTER_TRACK_UNDEAD" },
    { key = "hidden",     spellID = 19885, short = "HID", labelKey = "HUNTER_TRACK_HIDDEN" },
    { key = "elementals", spellID = 19880, short = "ELM", labelKey = "HUNTER_TRACK_ELEMENTALS" },
    { key = "demons",     spellID = 19878, short = "DEM", labelKey = "HUNTER_TRACK_DEMONS" },
    { key = "giants",     spellID = 19882, short = "GNT", labelKey = "HUNTER_TRACK_GIANTS" },
    { key = "dragonkin",  spellID = 19879, short = "DRG", labelKey = "HUNTER_TRACK_DRAGONKIN" },
}

local TRACKING_BY_SPELL_ID = {}
for i = 1, #TRACKING_SPELLS do
    TRACKING_BY_SPELL_ID[TRACKING_SPELLS[i].spellID] = TRACKING_SPELLS[i]
end

local hunterModule = {
    id = "HUNTER",
    displayName = L.MODULE_HUNTER_NAME,

    spells = {
        aspects = {
            HAWK = {
                { rank = 1, spellID = 13165 },
                { rank = 2, spellID = 14318 },
                { rank = 3, spellID = 14319 },
                { rank = 4, spellID = 14320 },
                { rank = 5, spellID = 14321 },
                { rank = 6, spellID = 14322 },
                { rank = 7, spellID = 25296 },
            },
            MONKEY = {
                { rank = 1, spellID = 13163 },
            },
            CHEETAH = {
                { rank = 1, spellID = 5118 },
            },
            PACK = {
                { rank = 1, spellID = 13159 },
            },
            WILD = {
                { rank = 1, spellID = 20043 },
                { rank = 2, spellID = 20190 },
            },
            BEAST = {
                { rank = 1, spellID = 13161 },
                { rank = 2, spellID = 1299445 }, -- Verified Forever R2
                { rank = 3, spellID = 1299446 }, -- Verified Forever R3
                { rank = 4, spellID = 1299447 }, -- Verified Forever R4
            },
            VIPER = {
                { rank = 1, spellID = 34074 },
                { rank = 2, spellID = 415423 },
            },
            FALCON = {
                { rank = 1, spellID = 469145 },
            },
        },
        trueshot = {
            { rank = 1, spellID = 1299346 }, -- Verified Forever R1
            { rank = 2, spellID = 1299348 }, -- Verified Forever R2
            { rank = 3, spellID = 19506 },
            { rank = 4, spellID = 20905 },
            { rank = 5, spellID = 20906 },
        },
        mendPet = {
            { rank = 1, spellID = 136 },
            { rank = 2, spellID = 3111 },
            { rank = 3, spellID = 3661 },
            { rank = 4, spellID = 3662 },
            { rank = 5, spellID = 13542 },
            { rank = 6, spellID = 13543 },
            { rank = 7, spellID = 13544 },
        },
        petUtility = {
            callPet       = { { rank = 1, spellID = CALL_PET_SPELL_ID } },
            revivePet     = { { rank = 1, spellID = REVIVE_PET_SPELL_ID } },
            dismissPet    = { { rank = 1, spellID = DISMISS_PET_SPELL_ID } },
            feedPet       = { { rank = 1, spellID = FEED_PET_SPELL_ID } },
            beastTraining = { { rank = 1, spellID = BEAST_TRAINING_SPELL_ID } },
            tameBeast     = { { rank = 1, spellID = TAME_BEAST_SPELL_ID } },
        },
        tracking = {
            beasts     = { { rank = 1, spellID = 1494 } },
            humanoids  = { { rank = 1, spellID = 19883 } },
            undead     = { { rank = 1, spellID = 19884 } },
            hidden     = { { rank = 1, spellID = 19885 } },
            elementals = { { rank = 1, spellID = 19880 } },
            demons     = { { rank = 1, spellID = 19878 } },
            giants     = { { rank = 1, spellID = 19882 } },
            dragonkin  = { { rank = 1, spellID = 19879 } },
        },
    },
}

local ASPECT_SPELL_SET = {}
local ASPECT_KEY_BY_SPELL_ID = {}
for key, ranks in pairs(hunterModule.spells.aspects) do
    for i = 1, #ranks do
        local sid = ranks[i].spellID
        ASPECT_SPELL_SET[sid] = true
        ASPECT_KEY_BY_SPELL_ID[sid] = key
    end
end

local TRUESHOT_SPELL_SET = {}
for i = 1, #hunterModule.spells.trueshot do
    TRUESHOT_SPELL_SET[hunterModule.spells.trueshot[i].spellID] = true
end

local state = {
    aspect = {
        bestByKey = {},
        knownCount = 0,
        activeKey = nil,
        activeSpellID = nil,
        preferredKey = nil,
    },
    trueshot = {
        best = nil,
        active = false,
        groupScan = nil,
    },
    pet = {
        knowsCall = false,
        knowsRevive = false,
        knowsDismiss = false,
        knowsFeed = false,
        knowsTrain = false,
        knowsTame = false,
        bestMend = nil,
        snapshot = nil,
        selectedFood = nil,
        bagFoods = {},
    },
    tracking = {
        active = nil,    -- { index, name, spellID, texture, short }
        preferredSpellID = nil,
        options = {},    -- list of { index, name, spellID, texture, active, short }
    },
    ammo = nil,
}

local function GetConfig(core)
    if not (core and core.db and core.db.moduleConfig) then
        return nil
    end
    if type(core.db.moduleConfig.HUNTER) ~= "table" then
        core.db.moduleConfig.HUNTER = {}
    end
    local cfg = core.db.moduleConfig.HUNTER
    if cfg.preferredAspect ~= "AUTO" and not ASPECT_DEFS[cfg.preferredAspect] then
        cfg.preferredAspect = "AUTO"
    end
    if cfg.warnPackInGroup == nil then
        cfg.warnPackInGroup = true
    end
    if cfg.feedAtContent == nil then
        cfg.feedAtContent = true
    end
    if cfg.warnTauntInGroup == nil then
        cfg.warnTauntInGroup = true
    end
    if cfg.warnAggressiveInGroup == nil then
        cfg.warnAggressiveInGroup = true
    end
    if cfg.warnPassiveInGroup == nil then
        cfg.warnPassiveInGroup = true
    end
    if cfg.trackPetFoodInSupplies == nil then
        cfg.trackPetFoodInSupplies = true
    end
    if cfg.showTrackingButton == nil then
        cfg.showTrackingButton = true
    end
    if cfg.petFoodID ~= nil and (type(cfg.petFoodID) ~= "number" or cfg.petFoodID <= 0) then
        cfg.petFoodID = nil
    end
    if cfg.lastTrackingSpellID ~= nil and (type(cfg.lastTrackingSpellID) ~= "number" or cfg.lastTrackingSpellID <= 0) then
        cfg.lastTrackingSpellID = nil
    end
    return cfg
end

local function IsSecretSafe(core, val)
    return (core and core.IsSecret and core.IsSecret(val)) and true or false
end

local function IsInGroupOrInstance(core)
    if core.PetManager and type(core.PetManager.IsInGroupOrInstance) == "function" then
        return core.PetManager.IsInGroupOrInstance()
    end
    if (type(IsInRaid) == "function" and IsInRaid()) or (type(IsInGroup) == "function" and IsInGroup()) then
        return true
    end
    if type(IsInInstance) == "function" then
        local ok, inInst = pcall(IsInInstance)
        if ok and inInst and not IsSecretSafe(core, inInst) then
            return true
        end
    end
    return false
end

local function GetSpellNameByID(core, spellID, fallback)
    if core and core.SpellUtil and type(core.SpellUtil.GetSpellMeta) == "function" then
        local meta = core.SpellUtil.GetSpellMeta(spellID)
        if meta and type(meta.name) == "string" and meta.name ~= "" then
            return meta.name
        end
    end
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
            return info.name
        end
    end
    return fallback or tostring(spellID)
end

local function ResolvePreferredCombatAspect(cfg)
    local pref = cfg and cfg.preferredAspect or "AUTO"
    if pref ~= "AUTO" and state.aspect.bestByKey[pref] and not ASPECT_DEFS[pref].isTravel then
        return pref
    end
    for i = 1, #COMBAT_ASPECT_ORDER do
        local key = COMBAT_ASPECT_ORDER[i]
        if state.aspect.bestByKey[key] then
            return key
        end
    end
    for i = 1, #ASPECT_ORDER do
        local key = ASPECT_ORDER[i]
        if state.aspect.bestByKey[key] then
            return key
        end
    end
    return nil
end

-- Reads active & available spell trackings via C_Minimap (verified 100% plain even in combat).
local function RefreshTrackingState(core)
    local cfg = GetConfig(core)
    local options = {}
    local activeEntry = nil
    local seenSpell = {}

    if C_Minimap and type(C_Minimap.GetNumTrackingTypes) == "function" and type(C_Minimap.GetTrackingInfo) == "function" then
        local okN, count = pcall(C_Minimap.GetNumTrackingTypes)
        if okN and type(count) == "number" and not IsSecretSafe(core, count) then
            for i = 1, count do
                local okI, info = pcall(C_Minimap.GetTrackingInfo, i)
                if okI and type(info) == "table" and not IsSecretSafe(core, info) then
                    local tType = (not IsSecretSafe(core, info.type)) and info.type or nil
                    local sid = (type(info.spellID) == "number" and not IsSecretSafe(core, info.spellID)) and info.spellID or nil
                    if tType == "spell" or (sid and TRACKING_BY_SPELL_ID[sid]) then
                        local name = (type(info.name) == "string" and not IsSecretSafe(core, info.name) and info.name ~= "")
                            and info.name or (sid and GetSpellNameByID(core, sid) or nil)
                        local active = (not IsSecretSafe(core, info.active)) and (info.active and true or false) or false
                        local tex = (not IsSecretSafe(core, info.texture)) and info.texture or nil
                        local def = sid and TRACKING_BY_SPELL_ID[sid] or nil
                        local entry = {
                            index = i,
                            name = name or L.LABEL_HUNTER_TRACKING,
                            spellID = sid,
                            texture = tex or DEFAULT_TRACK_ICON,
                            active = active,
                            short = (def and def.short) or (name and string.upper(string.sub(name, 1, 3))) or "TRK",
                        }
                        options[#options + 1] = entry
                        if sid then
                            seenSpell[sid] = true
                        end
                        if active and not activeEntry then
                            activeEntry = entry
                        end
                    end
                end
            end
        end
    end

    -- Fallback / supplement from known Hunter Track spells (e.g. headless tests without C_Minimap).
    local isKnown = core.SpellUtil and core.SpellUtil.IsSpellKnownSafe
    if type(isKnown) == "function" then
        for i = 1, #TRACKING_SPELLS do
            local def = TRACKING_SPELLS[i]
            if not seenSpell[def.spellID] and isKnown(def.spellID) then
                local meta = core.SpellUtil and core.SpellUtil.GetSpellMeta and core.SpellUtil.GetSpellMeta(def.spellID)
                options[#options + 1] = {
                    index = nil,
                    name = (meta and meta.name) or L[def.labelKey],
                    spellID = def.spellID,
                    texture = (meta and meta.iconID) or DEFAULT_TRACK_ICON,
                    active = false,
                    short = def.short,
                }
                seenSpell[def.spellID] = true
            end
        end
    end

    if activeEntry and activeEntry.spellID and cfg then
        cfg.lastTrackingSpellID = activeEntry.spellID
    end

    local prefSpell = (activeEntry and activeEntry.spellID)
        or (cfg and cfg.lastTrackingSpellID and seenSpell[cfg.lastTrackingSpellID] and cfg.lastTrackingSpellID)
        or (options[1] and options[1].spellID)
        or nil

    state.tracking.active = activeEntry
    state.tracking.options = options
    state.tracking.preferredSpellID = prefSpell
end

-- =============================================================================
-- Module Lifecycle & State Refresh
-- =============================================================================

function hunterModule.OnInitialize(core)
    GetConfig(core)
end

function hunterModule.RefreshState(core)
    local cfg = GetConfig(core)
    local inCombat = core.IsInCombat and core.IsInCombat()
    local isKnown = core.SpellUtil and core.SpellUtil.IsSpellKnownSafe
    local getBest = core.SpellUtil and core.SpellUtil.GetHighestKnownSpell

    -- 1. Learned Aspects
    state.aspect.bestByKey = {}
    state.aspect.knownCount = 0
    for i = 1, #ASPECT_ORDER do
        local key = ASPECT_ORDER[i]
        local best = getBest and getBest(hunterModule.spells.aspects[key]) or nil
        if best then
            state.aspect.bestByKey[key] = best
            state.aspect.knownCount = state.aspect.knownCount + 1
        end
    end
    state.aspect.preferredKey = ResolvePreferredCombatAspect(cfg)

    -- 2. Trueshot Aura
    state.trueshot.best = getBest and getBest(hunterModule.spells.trueshot) or nil

    -- 3. Pet Utility Spells & Shared PetManager Snapshot
    state.pet.knowsCall = (isKnown and isKnown(CALL_PET_SPELL_ID)) and true or false
    state.pet.knowsRevive = (isKnown and isKnown(REVIVE_PET_SPELL_ID)) and true or false
    state.pet.knowsDismiss = (isKnown and isKnown(DISMISS_PET_SPELL_ID)) and true or false
    state.pet.knowsFeed = (isKnown and isKnown(FEED_PET_SPELL_ID)) and true or false
    state.pet.knowsTrain = (isKnown and isKnown(BEAST_TRAINING_SPELL_ID)) and true or false
    state.pet.knowsTame = (isKnown and isKnown(TAME_BEAST_SPELL_ID)) and true or false
    state.pet.bestMend = getBest and getBest(hunterModule.spells.mendPet) or nil

    if core.PetManager and type(core.PetManager.Refresh) == "function" then
        state.pet.snapshot = core.PetManager.Refresh(core)
    else
        state.pet.snapshot = nil
    end

    -- 4. Tracking (100% plain even in combat)
    RefreshTrackingState(core)

    -- 5. Ammo (100% plain even in combat)
    if core.AmmoTracker and type(core.AmmoTracker.GetPrimaryStatus) == "function" then
        state.ammo = core.AmmoTracker.GetPrimaryStatus()
    else
        state.ammo = nil
    end

    -- 6. Out-of-combat aura scans & bag pet-food scan
    if not inCombat then
        local activeAspectAura = core.BuffScanner and core.BuffScanner.GetUnitBuffInfo
            and core.BuffScanner.GetUnitBuffInfo("player", ASPECT_SPELL_SET) or nil
        if activeAspectAura and activeAspectAura.active then
            state.aspect.activeSpellID = activeAspectAura.spellId
            state.aspect.activeKey = ASPECT_KEY_BY_SPELL_ID[activeAspectAura.spellId] or state.aspect.activeKey
        else
            state.aspect.activeSpellID = nil
            state.aspect.activeKey = nil
        end

        if state.trueshot.best then
            local tsAura = core.BuffScanner and core.BuffScanner.GetUnitBuffInfo
                and core.BuffScanner.GetUnitBuffInfo("player", TRUESHOT_SPELL_SET) or nil
            state.trueshot.active = (tsAura and tsAura.active) and true or false
            if core.BuffScanner and core.BuffScanner.ScanGroup then
                state.trueshot.groupScan = core.BuffScanner.ScanGroup(
                    TRUESHOT_SPELL_SET,
                    nil,
                    0,
                    state.trueshot.best.spellID
                )
            end
        else
            state.trueshot.active = false
            state.trueshot.groupScan = nil
        end

        if core.PetManager and type(core.PetManager.ResolvePetFood) == "function" then
            local food, bagFoods = core.PetManager.ResolvePetFood(core, cfg and cfg.petFoodID)
            state.pet.selectedFood = food
            state.pet.bagFoods = bagFoods or {}
        else
            state.pet.selectedFood = nil
            state.pet.bagFoods = {}
        end
    end
end

-- Live in-combat tracking via UNIT_SPELLCAST_SUCCEEDED("player", spellID) (100% plain in Forever).
function hunterModule.OnPlayerSpellCast(core, spellID)
    if type(spellID) ~= "number" or IsSecretSafe(core, spellID) then
        return false
    end

    local aspectKey = ASPECT_KEY_BY_SPELL_ID[spellID]
    if aspectKey then
        if state.aspect.activeKey == aspectKey and state.aspect.activeSpellID == spellID then
            -- Re-casting the same aspect toggles it off in Classic/Forever.
            state.aspect.activeKey = nil
            state.aspect.activeSpellID = nil
        else
            state.aspect.activeKey = aspectKey
            state.aspect.activeSpellID = spellID
        end
        return true
    end

    if TRUESHOT_SPELL_SET[spellID] then
        state.trueshot.active = true
        return true
    end

    if spellID == FEED_PET_SPELL_ID then
        if core.PetManager and type(core.PetManager.NotifyFeedPetCast) == "function" then
            core.PetManager.NotifyFeedPetCast()
        end
        return true
    end

    return false
end

-- Live in-combat updates for plain APIs (Ammo count, C_Minimap tracking, Pet state).
function hunterModule.OnCombatStateChange(core, event)
    if event == "BAG_UPDATE_DELAYED" or event == "UNIT_INVENTORY_CHANGED" then
        if core.AmmoTracker and type(core.AmmoTracker.GetPrimaryStatus) == "function" then
            state.ammo = core.AmmoTracker.GetPrimaryStatus()
            return true
        end
    elseif event == "MINIMAP_UPDATE_TRACKING" then
        RefreshTrackingState(core)
        return true
    elseif event == "UNIT_PET" or event == "UNIT_HAPPINESS" or event == "PET_BAR_UPDATE"
        or event == "PET_UI_UPDATE" or event == "UNIT_PET_TRAINING_POINTS"
    then
        if core.PetManager and type(core.PetManager.Refresh) == "function" then
            state.pet.snapshot = core.PetManager.Refresh(core)
            return true
        end
    end
    return false
end

-- =============================================================================
-- Supplies / ReagentManager Integration (Optional Pinned Pet Food)
-- =============================================================================

function hunterModule.GetReagentSpecs(core)
    local cfg = GetConfig(core)
    if not (cfg and cfg.trackPetFoodInSupplies ~= false) then
        return {}
    end
    local food = state.pet.selectedFood
    -- Only auto-register pet food in Supplies when pinned or when a Hunter pet is active and eats it.
    if food and type(food.itemID) == "number" and (food.isPinned or (state.pet.snapshot and state.pet.snapshot.isHunterPet)) then
        local stack = (type(food.stackSize) == "number" and food.stackSize > 0) and food.stackSize or 20
        return {
            {
                itemID = food.itemID,
                label = food.name,
                stackSize = stack,
                defaultLow = math.max(5, math.floor(stack * 0.25)),
                defaultTarget = stack,
                learned = true,
            },
        }
    end
    return {}
end

-- =============================================================================
-- Ready-Check Guard & Summary Status
-- =============================================================================

function hunterModule.GetReadyCheckIssues(core)
    local cfg = GetConfig(core)
    local issues = {}
    local inGroup = IsInGroupOrInstance(core)

    if state.aspect.knownCount > 0 then
        if state.aspect.activeKey == "PACK" and (not cfg or cfg.warnPackInGroup ~= false) and inGroup then
            issues[#issues + 1] = {
                key = "hunter:pack_active",
                text = L.HUNTER_RC_PACK_ACTIVE,
                severity = "alert",
                iconID = 132267,
            }
        elseif state.aspect.activeKey == "CHEETAH" and (not cfg or cfg.warnPackInGroup ~= false) then
            issues[#issues + 1] = {
                key = "hunter:cheetah_active",
                text = L.HUNTER_RC_CHEETAH_ACTIVE,
                severity = "warn",
                iconID = 132242,
            }
        elseif not state.aspect.activeKey then
            issues[#issues + 1] = {
                key = "hunter:no_aspect",
                text = L.HUNTER_RC_NO_ASPECT,
                severity = "alert",
                iconID = 136076,
            }
        end
    end

    if core.PetManager and type(core.PetManager.GetReadyCheckIssues) == "function" then
        local petIssues = core.PetManager.GetReadyCheckIssues(core, {
            expectPet = state.pet.knowsCall,
            warnTauntInGroup = (not cfg) or (cfg.warnTauntInGroup ~= false),
            warnCCBreakerInGroup = (not cfg) or (cfg.warnTauntInGroup ~= false),
            warnAggressiveInGroup = (not cfg) or (cfg.warnAggressiveInGroup ~= false),
            warnPassiveInGroup = (not cfg) or (cfg.warnPassiveInGroup ~= false),
            checkHappiness = true,
            warnContent = false,
            iconID = DEFAULT_PET_ICON,
        })
        for i = 1, #petIssues do
            issues[#issues + 1] = petIssues[i]
        end
    end

    return issues
end

function hunterModule.GetSummaryStatus(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local inGroup = IsInGroupOrInstance(core)
    local pet = state.pet.snapshot

    if state.aspect.activeKey == "PACK" and (not cfg or cfg.warnPackInGroup ~= false) and inGroup then
        return { text = L.HUNTER_SUMMARY_PACK_ON, color = C.summaryAlert }
    end

    if pet and pet.exists and pet.dead then
        return { text = L.HUNTER_SUMMARY_PET_DEAD, color = C.summaryAlert }
    end

    if core.PetManager and type(core.PetManager.GetGroupWarnings) == "function" then
        local gw = core.PetManager.GetGroupWarnings({
            warnTauntInGroup = (not cfg) or (cfg.warnTauntInGroup ~= false),
            warnAggressiveInGroup = (not cfg) or (cfg.warnAggressiveInGroup ~= false),
        })
        if gw.tauntInGroup then
            return { text = L.HUNTER_SUMMARY_PET_TAUNT, color = C.summaryAlert }
        end
    end

    if pet and pet.exists and (not pet.dead) and pet.isHunterPet and type(pet.happiness) == "number" and pet.happiness <= 1 then
        return { text = L.HUNTER_SUMMARY_PET_UNHAPPY, color = C.summaryAlert }
    end

    if state.aspect.knownCount > 0 and not state.aspect.activeKey then
        return { text = L.HUNTER_SUMMARY_NO_ASPECT, color = C.summaryAlert }
    end

    if state.trueshot.best and not state.trueshot.active then
        return { text = L.HUNTER_SUMMARY_TRUESHOT_MISSING, color = C.warn }
    end

    if state.pet.knowsCall and (not pet or not pet.exists) then
        return { text = L.HUNTER_SUMMARY_PET_MISSING, color = C.warn }
    end

    if core.ReagentManager and core.ReagentManager.GetSummaryAlert then
        local alert = core.ReagentManager.GetSummaryAlert()
        if alert then
            return alert
        end
    end

    return { text = L.LABEL_READY, color = C.ok }
end

-- =============================================================================
-- Action Descriptors
-- =============================================================================

local function BuildAspectDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local inGroup = IsInGroupOrInstance(core)

    local activeKey = state.aspect.activeKey
    local prefKey = state.aspect.preferredKey
    local prefSpell = prefKey and state.aspect.bestByKey[prefKey] or nil
    local activeDef = activeKey and ASPECT_DEFS[activeKey] or nil
    local prefDef = prefKey and ASPECT_DEFS[prefKey] or ASPECT_DEFS.HAWK

    local borderState, statusText, statusColor, badge, badgeColor = "disabled", L.LABEL_NOT_LEARNED, C.disabled, "", nil
    local castSpellID = prefSpell and prefSpell.spellID or nil
    local iconSpellID = (activeDef and activeDef.iconSpellID) or prefDef.iconSpellID

    if state.aspect.knownCount > 0 then
        if activeKey == "PACK" and (not cfg or cfg.warnPackInGroup ~= false) and inGroup then
            borderState = "alert"
            statusColor = C.alert
            statusText = L.HUNTER_PACK_WARNING
            badge = "!"
            badgeColor = C.alert
        elseif activeKey == "CHEETAH" and (not cfg or cfg.warnPackInGroup ~= false) and inGroup then
            borderState = "warn"
            statusColor = C.warn
            statusText = L.HUNTER_CHEETAH_GROUP_WARNING
            badge = "!"
            badgeColor = C.warn
        elseif activeKey and activeDef then
            borderState = activeDef.isTravel and "normal" or "ok"
            statusColor = activeDef.isTravel and C.muted or C.ok
            statusText = L[activeDef.labelKey]
            if not activeDef.isTravel then
                local actBest = state.aspect.bestByKey[activeKey]
                castSpellID = (actBest and actBest.spellID) or castSpellID
            end
        else
            borderState = "alert"
            statusColor = C.alert
            statusText = L.HUNTER_NO_ASPECT
            badge = "!"
            badgeColor = C.alert
        end
    end

    local options = {}
    for i = 1, #ASPECT_ORDER do
        local key = ASPECT_ORDER[i]
        local sp = state.aspect.bestByKey[key]
        if sp then
            local def = ASPECT_DEFS[key]
            options[#options + 1] = {
                key = "aspect_" .. key,
                spellID = sp.spellID,
                iconSpellID = def.iconSpellID,
                label = L[def.labelKey],
                shortLabel = def.short,
                selected = (activeKey == key),
                aspectKey = key,
            }
        end
    end

    return {
        key = "aspect",
        globalName = "MajordomoBtnHunterAspect",
        section = "buffs",
        label = L.LABEL_HUNTER_ASPECT,
        spellID = castSpellID,
        iconSpellID = iconSpellID,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = activeDef and activeDef.short or "",
        options = (#options > 0) and options or nil,
        menuTitle = L.MENU_HUNTER_ASPECT,
        onSelectOption = function(opt)
            if cfg and opt.aspectKey and ASPECT_DEFS[opt.aspectKey] and not ASPECT_DEFS[opt.aspectKey].isTravel then
                cfg.preferredAspect = opt.aspectKey
                core.RequestRefresh("HUNTER_ASPECT_SELECT")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_HUNTER_ASPECT, statusText), statusColor[1], statusColor[2], statusColor[3])
            if prefKey and ASPECT_DEFS[prefKey] then
                tooltip:AddLine(string.format("%s: %s", L.HUNTER_OPT_ASPECT_LABEL, L[ASPECT_DEFS[prefKey].labelKey]), 0.78, 0.88, 1.0)
            end
            tooltip:AddLine(L.TIP_RIGHTCLICK_CHANGE, 0.65, 0.78, 0.95)
        end,
    }
end

local function BuildTrueshotDescriptor(core)
    local C = core.ActionUtil.COLORS
    local best = state.trueshot.best
    local visible = (best ~= nil)

    local borderState, statusText, statusColor, badge, badgeColor = "normal", L.LABEL_NOT_LEARNED, C.muted, "", nil
    local partyStates = nil

    if best then
        if state.trueshot.active then
            borderState = "ok"
            statusColor = C.ok
            statusText = L.LABEL_ACTIVE
            if state.trueshot.groupScan and (state.trueshot.groupScan.totalEligible or 0) > 1 then
                partyStates = state.trueshot.groupScan.partyStates
            end
        else
            borderState = "warn"
            statusColor = C.warn
            statusText = L.LABEL_MISSING
            badge = "!"
            badgeColor = C.warn
        end
    end

    return {
        key = "trueshot",
        globalName = "MajordomoBtnHunterTrueshot",
        section = "buffs",
        label = L.LABEL_HUNTER_TRUESHOT,
        spellID = best and best.spellID or nil,
        iconSpellID = (best and best.spellID) or 19506,
        iconTexture = (not best) and TRUESHOT_ICON or nil,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = best and ("R" .. best.rank) or "",
        partyStates = partyStates,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_HUNTER_TRUESHOT, statusText), statusColor[1], statusColor[2], statusColor[3])
            if state.trueshot.groupScan and (state.trueshot.groupScan.totalEligible or 0) > 1 and core.ActionUtil.AppendGroupMissingTooltip then
                core.ActionUtil.AppendGroupMissingTooltip(tooltip, state.trueshot.groupScan)
            end
        end,
    }
end

local function FormatHappinessLabel(hap, dmgPct)
    local pctStr = (type(dmgPct) == "number" and dmgPct > 0) and string.format(" (%d%%)", dmgPct) or ""
    if hap == 3 then
        return L.HUNTER_PET_HAPPY .. pctStr
    elseif hap == 2 then
        return L.HUNTER_PET_CONTENT .. pctStr
    elseif hap == 1 then
        return L.HUNTER_PET_UNHAPPY .. pctStr
    end
    return L.LABEL_READY
end

local function FormatStanceLabel(stance)
    if stance == "PASSIVE" then return L.PET_STANCE_PASSIVE end
    if stance == "DEFENSIVE" then return L.PET_STANCE_DEFENSIVE end
    if stance == "AGGRESSIVE" then return L.PET_STANCE_AGGRESSIVE end
    if stance == "ASSIST" then return L.PET_STANCE_ASSIST end
    return L.LABEL_NONE
end

local function BuildPetDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local pet = state.pet.snapshot
    local food = state.pet.selectedFood
    local bagFoods = state.pet.bagFoods or {}

    local hasAnyPetSpell = state.pet.knowsCall or state.pet.knowsTame or state.pet.knowsRevive
        or state.pet.knowsFeed or (state.pet.bestMend ~= nil)
    local petExists = (pet and pet.exists) and true or false
    local petDead = (pet and pet.dead) and true or false
    local visible = hasAnyPetSpell or petExists

    local feedSpellName = GetSpellNameByID(core, FEED_PET_SPELL_ID, "Feed Pet")
    local canFeedNow = petExists and (not petDead) and state.pet.knowsFeed
        and food and (food.count or 0) > 0 and (food.canEat ~= false)

    local gw = (core.PetManager and type(core.PetManager.GetGroupWarnings) == "function")
        and core.PetManager.GetGroupWarnings({
            warnTauntInGroup = (not cfg) or (cfg.warnTauntInGroup ~= false),
            warnCCBreakerInGroup = (not cfg) or (cfg.warnTauntInGroup ~= false),
            warnAggressiveInGroup = (not cfg) or (cfg.warnAggressiveInGroup ~= false),
            warnPassiveInGroup = (not cfg) or (cfg.warnPassiveInGroup ~= false),
        })
        or { tauntInGroup = false, aggressiveInGroup = false, ccBreakerInGroup = false, passiveInGroup = false }

    local borderState, statusText, statusColor = "normal", L.LABEL_READY, C.muted
    local badge, badgeColor, topBadge = "", nil, ""
    local actionType = "spell"
    local spellID = nil
    local macrotext = nil
    local iconSpellID = CALL_PET_SPELL_ID
    local iconTexture = nil
    local timer = nil

    local hap = pet and pet.happiness or nil
    local feeding = pet and pet.feeding or nil
    local feedAtContent = (not cfg) or (cfg.feedAtContent ~= false)
    local wantsFeed = petExists and (not petDead) and pet.isHunterPet and (not (feeding and feeding.active))
        and ((hap == 1) or (hap == 2 and feedAtContent))

    if not petExists then
        borderState = state.pet.knowsCall and "warn" or "normal"
        statusColor = state.pet.knowsCall and C.warn or C.muted
        statusText = L.HUNTER_PET_MISSING
        spellID = state.pet.knowsCall and CALL_PET_SPELL_ID or (state.pet.knowsTame and TAME_BEAST_SPELL_ID or nil)
        iconSpellID = spellID or CALL_PET_SPELL_ID
        badge = state.pet.knowsCall and "?" or ""
        badgeColor = state.pet.knowsCall and C.warn or nil
    elseif petDead then
        borderState = "alert"
        statusColor = C.alert
        statusText = L.HUNTER_PET_DEAD
        spellID = state.pet.knowsRevive and REVIVE_PET_SPELL_ID or nil
        iconSpellID = REVIVE_PET_SPELL_ID
        badge = "!"
        badgeColor = C.alert
    elseif wantsFeed then
        if canFeedNow then
            actionType = "macro"
            macrotext = string.format("/cast %s\n/use item:%d", feedSpellName, food.itemID)
            iconTexture = food.iconID
            iconSpellID = FEED_PET_SPELL_ID
            borderState = (hap == 1) and "alert" or "warn"
            statusColor = (hap == 1) and C.alert or C.warn
            statusText = (hap == 1) and L.HUNTER_PET_FEED_NOW or L.HUNTER_PET_CONTENT_FEED
            badge = tostring(food.count)
            badgeColor = statusColor
        else
            borderState = (hap == 1) and "alert" or "warn"
            statusColor = (hap == 1) and C.alert or C.warn
            statusText = L.HUNTER_PET_NO_FOOD
            spellID = (state.pet.bestMend and state.pet.bestMend.spellID)
                or (state.pet.knowsFeed and FEED_PET_SPELL_ID)
                or CALL_PET_SPELL_ID
            iconSpellID = FEED_PET_SPELL_ID
            badge = "!"
            badgeColor = statusColor
        end
    else
        -- Pet is alive and either happy, already eating, or feed-at-content is disabled.
        spellID = (state.pet.bestMend and state.pet.bestMend.spellID)
            or (state.pet.knowsFeed and FEED_PET_SPELL_ID)
            or (state.pet.knowsCall and CALL_PET_SPELL_ID)
            or nil
        iconSpellID = spellID or CALL_PET_SPELL_ID

        if gw.tauntInGroup then
            borderState = "alert"
            statusColor = C.alert
            statusText = string.format(L.HUNTER_PET_TAUNT_ALERT, (pet.taunt and pet.taunt.name) or L.PET_TAUNT_GENERIC)
            badge = "!"
            badgeColor = C.alert
        elseif gw.ccBreakerInGroup then
            borderState = "warn"
            statusColor = C.warn
            statusText = string.format(L.HUNTER_PET_CC_WARN, (pet.ccBreaker and pet.ccBreaker.name) or L.PET_TAUNT_GENERIC)
            badge = "!"
            badgeColor = C.warn
        elseif gw.aggressiveInGroup then
            borderState = "warn"
            statusColor = C.warn
            statusText = L.HUNTER_PET_AGGRO_WARN
            badge = "!"
            badgeColor = C.warn
        elseif gw.passiveInGroup then
            borderState = "warn"
            statusColor = C.warn
            statusText = L.HUNTER_PET_PASSIVE_WARN
            badge = "P"
            badgeColor = C.warn
        elseif feeding and feeding.active then
            borderState = "ok"
            statusColor = C.ok
            statusText = L.HUNTER_PET_FEEDING
            iconSpellID = FEED_PET_SPELL_ID
            if feeding.expirationTime and feeding.expirationTime > 0 then
                timer = {
                    expirationTime = feeding.expirationTime,
                    duration = feeding.duration or 20,
                    keepBadge = false,
                }
            end
        else
            borderState = "ok"
            statusColor = C.ok
            statusText = FormatHappinessLabel(hap, pet and pet.damagePct)
            if food and food.count and food.count > 0 then
                badge = tostring(food.count)
            end
        end
    end

    if petExists and not petDead then
        if gw.tauntInGroup then
            topBadge = "GRW!"
        elseif pet and type(pet.damagePct) == "number" and pet.damagePct > 0 then
            topBadge = tostring(pet.damagePct) .. "%"
        elseif pet and (pet.trainingFree or 0) > 0 then
            topBadge = "+" .. tostring(pet.trainingFree)
        end
    end

    -- Integrated right-click flyout: Feed Pet + edible food picker + Growl toggle + Pet utility spells
    local options = {}

    if canFeedNow then
        options[#options + 1] = {
            key = "pet_feed_now",
            macrotext = string.format("/cast %s\n/use item:%d", feedSpellName, food.itemID),
            iconTexture = food.iconID,
            iconSpellID = FEED_PET_SPELL_ID,
            label = string.format(L.HUNTER_PET_ACTION_FEED, food.name, food.count),
            shortLabel = "FEED",
            badge = tostring(food.count),
        }
    end

    -- Generic autocast switcher for all autocast-capable pet bar abilities (Growl, Cower, Prowl, Dash, Thunderstomp, ...)
    local autoActions = (core.PetManager and type(core.PetManager.GetAutocastActions) == "function")
        and core.PetManager.GetAutocastActions() or {}
    for i = 1, #autoActions do
        local a = autoActions[i]
        local aName = a.name or (a.spellID and GetSpellNameByID(core, a.spellID)) or ("Slot " .. tostring(a.slot))
        options[#options + 1] = {
            key = "pet_autocast_" .. tostring(a.slot),
            spellID = nil,
            iconSpellID = a.spellID,
            iconTexture = a.texture,
            label = a.autoEnabled and string.format(L.HUNTER_PET_TOGGLE_TAUNT_OFF, aName)
                or string.format(L.HUNTER_PET_TOGGLE_TAUNT_ON, aName),
            shortLabel = a.autoEnabled and "ON" or "OFF",
            badge = a.autoEnabled and L.ON or L.OFF,
            selected = a.autoEnabled,
            selectOnly = true,
            toggleAutocastSlot = a.slot,
        }
    end

    if state.pet.bestMend then
        options[#options + 1] = {
            key = "pet_mend",
            spellID = state.pet.bestMend.spellID,
            label = L.HUNTER_PET_ACTION_MEND,
            shortLabel = "MEND",
        }
    end
    if state.pet.knowsCall then
        options[#options + 1] = {
            key = "pet_call",
            spellID = CALL_PET_SPELL_ID,
            label = L.HUNTER_PET_ACTION_CALL,
            shortLabel = "CALL",
        }
    end
    if state.pet.knowsRevive then
        options[#options + 1] = {
            key = "pet_revive",
            spellID = REVIVE_PET_SPELL_ID,
            label = L.HUNTER_PET_ACTION_REVIVE,
            shortLabel = "REV",
        }
    end
    if state.pet.knowsDismiss then
        options[#options + 1] = {
            key = "pet_dismiss",
            spellID = DISMISS_PET_SPELL_ID,
            label = L.HUNTER_PET_ACTION_DISMISS,
            shortLabel = "DIS",
        }
    end
    if state.pet.knowsTrain then
        local tp = (pet and pet.trainingFree) or 0
        options[#options + 1] = {
            key = "pet_train",
            spellID = BEAST_TRAINING_SPELL_ID,
            label = (tp > 0) and string.format(L.HUNTER_PET_ACTION_TRAIN_PTS, tp) or L.HUNTER_PET_ACTION_TRAIN,
            shortLabel = (tp > 0) and ("+" .. tp) or "TRN",
            badge = (tp > 0) and tostring(tp) or nil,
        }
    end
    if state.pet.knowsTame then
        options[#options + 1] = {
            key = "pet_tame",
            spellID = TAME_BEAST_SPELL_ID,
            label = L.HUNTER_PET_ACTION_TAME,
            shortLabel = "TAME",
        }
    end

    -- Edible bag food selector (pin preferred pet food)
    local maxFoods = math.min(#bagFoods, 5)
    for i = 1, maxFoods do
        local f = bagFoods[i]
        options[#options + 1] = {
            key = "pet_food_" .. tostring(f.itemID),
            itemID = f.itemID,
            iconTexture = f.iconID,
            label = string.format(L.HUNTER_PET_FOOD_PIN, f.name, f.count),
            badge = tostring(f.count),
            selected = (cfg and cfg.petFoodID == f.itemID),
            selectOnly = true,
            pinFoodID = f.itemID,
        }
    end
    if cfg and cfg.petFoodID then
        options[#options + 1] = {
            key = "pet_food_auto",
            iconTexture = FEED_PET_ICON,
            label = L.HUNTER_PET_FOOD_AUTO,
            shortLabel = "AUTO",
            selectOnly = true,
            pinFoodID = false,
        }
    end

    return {
        key = "pet",
        globalName = "MajordomoBtnHunterPet",
        section = "utility",
        label = (pet and pet.name) or L.LABEL_HUNTER_PET,
        actionType = actionType,
        spellID = (actionType == "spell") and spellID or nil,
        macrotext = macrotext,
        iconSpellID = iconSpellID,
        iconTexture = iconTexture,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = topBadge,
        timer = timer,
        options = (#options > 0) and options or nil,
        menuTitle = L.MENU_HUNTER_PET,
        onSelectOption = function(opt)
            if type(opt.toggleAutocastSlot) == "number" then
                if core.PetManager and type(core.PetManager.ToggleActionAutocast) == "function" then
                    core.PetManager.ToggleActionAutocast(opt.toggleAutocastSlot)
                end
            elseif opt.pinFoodID == false and cfg then
                cfg.petFoodID = nil
                core.RequestRefresh("HUNTER_FOOD_PIN")
            elseif type(opt.pinFoodID) == "number" and cfg then
                cfg.petFoodID = opt.pinFoodID
                core.RequestRefresh("HUNTER_FOOD_PIN")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_HUNTER_PET, statusText), statusColor[1], statusColor[2], statusColor[3])
            if pet and pet.exists then
                local infoParts = {}
                if pet.family then infoParts[#infoParts + 1] = pet.family end
                if (pet.level or 0) > 0 then infoParts[#infoParts + 1] = "Lvl " .. tostring(pet.level) end
                if #infoParts > 0 then
                    tooltip:AddLine(table.concat(infoParts, " - "), 0.85, 0.90, 0.96)
                end
                if pet.loyaltyName then
                    tooltip:AddLine(string.format(L.HUNTER_TIP_PET_LOYALTY, pet.loyaltyName), 0.78, 0.88, 1.0)
                end
                if pet.foodTypes and #pet.foodTypes > 0 then
                    tooltip:AddLine(string.format(L.HUNTER_TIP_PET_DIET, table.concat(pet.foodTypes, ", ")), 0.78, 0.88, 1.0)
                end
                if pet.stance then
                    local sc = (gw.aggressiveInGroup or gw.passiveInGroup) and C.warn or { 0.78, 0.88, 1.0 }
                    tooltip:AddLine(string.format(L.HUNTER_TIP_PET_STANCE, FormatStanceLabel(pet.stance)), sc[1], sc[2], sc[3])
                end
                if #autoActions > 0 then
                    for i = 1, #autoActions do
                        local a = autoActions[i]
                        local isAlert = (pet.taunt and pet.taunt.slot == a.slot and gw.tauntInGroup)
                        local isWarn = (pet.ccBreaker and pet.ccBreaker.slot == a.slot and gw.ccBreakerInGroup)
                        local ac = isAlert and C.alert or (isWarn and C.warn or { 0.78, 0.88, 1.0 })
                        tooltip:AddLine(string.format(
                            L.HUNTER_TIP_PET_TAUNT,
                            a.name or L.PET_TAUNT_GENERIC,
                            a.autoEnabled and L.ON or L.OFF
                        ), ac[1], ac[2], ac[3])
                    end
                end
                if (pet.trainingFree or 0) > 0 then
                    tooltip:AddLine(string.format(L.HUNTER_TIP_PET_TP, pet.trainingFree), C.ok[1], C.ok[2], C.ok[3])
                end
            end
            if food then
                local fc = (food.count > 0) and { 0.65, 0.92, 0.68 } or C.alert
                tooltip:AddLine(string.format(L.HUNTER_TIP_PET_FOOD, food.name, food.count or 0), fc[1], fc[2], fc[3])
            end
            tooltip:AddLine(L.HUNTER_TIP_PET_RIGHTCLICK, 0.65, 0.78, 0.95)
        end,
    }
end

local function BuildTrackingDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local trk = state.tracking
    local visible = ((not cfg) or (cfg.showTrackingButton ~= false)) and (#trk.options > 0)

    local active = trk.active
    local borderState = active and "ok" or "normal"
    local statusColor = active and C.ok or C.muted
    local statusText = active and active.name or L.HUNTER_TRACK_NONE
    local castSpellID = (active and active.spellID) or trk.preferredSpellID

    local options = {}
    for i = 1, #trk.options do
        local o = trk.options[i]
        options[#options + 1] = {
            key = "track_" .. tostring(o.spellID or o.index or i),
            spellID = o.spellID,
            iconTexture = o.texture,
            label = o.name,
            shortLabel = o.short,
            selected = o.active,
            selectOnly = (o.spellID == nil) and true or nil,
            trackIndex = o.index,
            trackSpellID = o.spellID,
        }
    end
    if active and active.index and C_Minimap and type(C_Minimap.SetTracking) == "function" then
        options[#options + 1] = {
            key = "track_off",
            iconTexture = DEFAULT_TRACK_ICON,
            label = L.HUNTER_TRACK_OFF,
            shortLabel = "OFF",
            selectOnly = true,
            disableTrackIndex = active.index,
        }
    end

    return {
        key = "tracking",
        globalName = "MajordomoBtnHunterTracking",
        section = "utility",
        label = L.LABEL_HUNTER_TRACKING,
        spellID = castSpellID,
        iconSpellID = castSpellID or 1494,
        iconTexture = (active and active.texture) or DEFAULT_TRACK_ICON,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        topBadge = active and active.short or "",
        options = (#options > 0) and options or nil,
        menuTitle = L.MENU_HUNTER_TRACKING,
        onSelectOption = function(opt)
            if type(opt.disableTrackIndex) == "number" and C_Minimap and type(C_Minimap.SetTracking) == "function" then
                pcall(C_Minimap.SetTracking, opt.disableTrackIndex, false)
                core.RequestRefresh("HUNTER_TRACK_OFF")
            elseif opt.selectOnly and type(opt.trackIndex) == "number" and C_Minimap and type(C_Minimap.SetTracking) == "function" then
                pcall(C_Minimap.SetTracking, opt.trackIndex, true)
                core.RequestRefresh("HUNTER_TRACK_SET")
            elseif type(opt.trackSpellID) == "number" and cfg then
                cfg.lastTrackingSpellID = opt.trackSpellID
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_HUNTER_TRACKING, statusText), statusColor[1], statusColor[2], statusColor[3])
            tooltip:AddLine(L.TIP_RIGHTCLICK_CHANGE, 0.65, 0.78, 0.95)
        end,
    }
end

local function BuildAmmoDescriptor(core)
    if core.AmmoTracker and type(core.AmmoTracker.BuildActionDescriptor) == "function" then
        return core.AmmoTracker.BuildActionDescriptor(core, {
            globalName = "MajordomoBtnHunterAmmo",
            ammo = state.ammo,
            useLiveFallback = false,
            showQuiverInfo = true,
            section = "utility",
        })
    end
    local C = core.ActionUtil.COLORS
    return {
        key = "ammo",
        globalName = "MajordomoBtnHunterAmmo",
        section = "utility",
        label = L.LABEL_AMMO,
        actionType = "item",
        iconTexture = DEFAULT_AMMO_ICON,
        visible = false,
        borderState = "normal",
        statusText = L.LABEL_NONE,
        statusColor = C.muted,
        badge = "",
    }
end

function hunterModule.GetActionDescriptors(core)
    return {
        BuildAspectDescriptor(core),
        BuildTrueshotDescriptor(core),
        BuildPetDescriptor(core),
        BuildTrackingDescriptor(core),
        BuildAmmoDescriptor(core),
    }
end

-- =============================================================================
-- Settings Controls & Slash Commands
-- =============================================================================

function hunterModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    return {
        {
            type = "choice",
            section = L.MODULE_HUNTER_NAME,
            label = L.HUNTER_OPT_ASPECT_LABEL,
            options = {
                { id = "AUTO",   label = L.HUNTER_OPT_ASPECT_AUTO },
                { id = "HAWK",   label = L.HUNTER_ASPECT_HAWK },
                { id = "MONKEY", label = L.HUNTER_ASPECT_MONKEY },
                { id = "WILD",   label = L.HUNTER_ASPECT_WILD },
                { id = "BEAST",  label = L.HUNTER_ASPECT_BEAST },
            },
            get = function()
                return (cfg and cfg.preferredAspect) or "AUTO"
            end,
            set = function(val)
                if cfg then
                    cfg.preferredAspect = val
                    core.RequestRefresh("HUNTER_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_HUNTER_NAME,
            label = L.HUNTER_OPT_WARN_PACK,
            get = function()
                return (not cfg) or (cfg.warnPackInGroup ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnPackInGroup = checked and true or false
                    core.RequestRefresh("HUNTER_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_HUNTER_NAME,
            label = L.HUNTER_OPT_FEED_AT_CONTENT,
            get = function()
                return (not cfg) or (cfg.feedAtContent ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.feedAtContent = checked and true or false
                    core.RequestRefresh("HUNTER_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_HUNTER_NAME,
            label = L.HUNTER_OPT_WARN_TAUNT_GROUP,
            get = function()
                return (not cfg) or (cfg.warnTauntInGroup ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnTauntInGroup = checked and true or false
                    core.RequestRefresh("HUNTER_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_HUNTER_NAME,
            label = L.HUNTER_OPT_WARN_AGGRO_GROUP,
            get = function()
                return (not cfg) or (cfg.warnAggressiveInGroup ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnAggressiveInGroup = checked and true or false
                    core.RequestRefresh("HUNTER_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_HUNTER_NAME,
            label = L.HUNTER_OPT_WARN_PASSIVE_GROUP,
            get = function()
                return (not cfg) or (cfg.warnPassiveInGroup ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnPassiveInGroup = checked and true or false
                    core.RequestRefresh("HUNTER_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_HUNTER_NAME,
            label = L.HUNTER_OPT_TRACK_FOOD_SUPPLIES,
            get = function()
                return (not cfg) or (cfg.trackPetFoodInSupplies ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.trackPetFoodInSupplies = checked and true or false
                    core.RequestRefresh("HUNTER_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_HUNTER_NAME,
            label = L.HUNTER_OPT_SHOW_TRACKING,
            get = function()
                return (not cfg) or (cfg.showTrackingButton ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.showTrackingButton = checked and true or false
                    core.RequestRefresh("HUNTER_SETTINGS")
                end
            end,
        },
    }
end

function hunterModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.preferredAspect = "AUTO"
    cfg.warnPackInGroup = true
    cfg.feedAtContent = true
    cfg.warnTauntInGroup = true
    cfg.warnAggressiveInGroup = true
    cfg.warnPassiveInGroup = true
    cfg.trackPetFoodInSupplies = true
    cfg.showTrackingButton = true
    cfg.petFoodID = nil
    core.RequestRefresh("HUNTER_RESET")
end

function hunterModule.GetHelpLines()
    return {
        L.HELP_HUNTER_ASPECT,
        L.HELP_HUNTER_PET,
        L.HELP_HUNTER_FEED,
        L.HELP_HUNTER_TRACK,
    }
end

function hunterModule.HandleSlashCommand(core, cmd, arg)
    local cfg = GetConfig(core)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))

    if cmd == "aspect" then
        local map = {
            auto = "AUTO",
            hawk = "HAWK",
            monkey = "MONKEY",
            wild = "WILD",
            beast = "BEAST",
            viper = "VIPER",
            falcon = "FALCON",
        }
        if map[sub] and cfg then
            cfg.preferredAspect = map[sub]
            core.RequestRefresh("HUNTER_CMD")
            core.Print(string.format("%s: %s", L.LABEL_HUNTER_ASPECT, map[sub]))
            return true
        end
        core.Print(L.HELP_HUNTER_ASPECT)
        return true
    end

    if cmd == "pet" then
        if sub == "growl" or sub == "taunt" then
            if core.PetManager and core.PetManager.ToggleTauntAutocast then
                core.PetManager.ToggleTauntAutocast()
            end
            return true
        end
        local pet = state.pet.snapshot
        if pet and pet.exists then
            core.Print(string.format(
                "%s: %s | %s | %s",
                pet.name or L.LABEL_HUNTER_PET,
                pet.dead and L.HUNTER_PET_DEAD or FormatHappinessLabel(pet.happiness, pet.damagePct),
                FormatStanceLabel(pet.stance),
                (pet.taunt and pet.taunt.slot)
                    and string.format(L.HUNTER_TIP_PET_TAUNT, pet.taunt.name or L.PET_TAUNT_GENERIC, pet.taunt.autoEnabled and L.ON or L.OFF)
                    or "-"
            ))
        else
            core.Print(L.HUNTER_PET_MISSING)
        end
        return true
    end

    if cmd == "feed" or cmd == "petfood" then
        if sub == "auto" and cfg then
            cfg.petFoodID = nil
            core.RequestRefresh("HUNTER_CMD")
            core.Print(L.HUNTER_PET_FOOD_AUTO)
            return true
        end
        local idNum = tonumber(sub)
        if idNum and idNum > 0 and cfg then
            cfg.petFoodID = math.floor(idNum)
            core.RequestRefresh("HUNTER_CMD")
            core.Print(string.format("%s: #%d", L.LABEL_HUNTER_PET, cfg.petFoodID))
            return true
        end
        core.Print(L.HELP_HUNTER_FEED)
        return true
    end

    if cmd == "track" or cmd == "tracking" then
        if sub == "toggle" and cfg then
            cfg.showTrackingButton = not (cfg.showTrackingButton ~= false)
            core.RequestRefresh("HUNTER_CMD")
            core.Print(string.format("%s: %s", L.LABEL_HUNTER_TRACKING, cfg.showTrackingButton and L.ON or L.OFF))
            return true
        end
        core.Print(L.HELP_HUNTER_TRACK)
        return true
    end

    return false
end

ns.RegisterModule("HUNTER", hunterModule)
