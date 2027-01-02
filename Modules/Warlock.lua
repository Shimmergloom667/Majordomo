local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Warlock Module
-- =============================================================================
-- Empirically verified in WoW Forever 1.60.1 (Build 71619, 02.01.2027) via
-- ForeverProbe v0.12.0 (`/probe verify warlock` & `/probe warlock` incl. combat):
--   - Armors: Demon Skin R1-R2 (687, 696; live duration 1800s / 30 min),
--     Demon Armor R1-R5 (706, 1086, 11733..11735), plus defensive SoD-range
--     Fel Armor (403619) only when known.
--   - Demons: Imp (688, npcID=416), Voidwalker (697, npcID=1860), Succubus
--     (712, npcID=1863), Felhunter (691, npcID=417), defensive SoD Felguard
--     (427733, npcID=17252), Inferno (1122, reagent 5565), Ritual of Doom
--     (18540, reagent 16583), Subjugate Demon R1-R3 (1098, 11725, 11726),
--     Fel Domination (18708), Demonic Sacrifice (18788, buffs 18789..18792),
--     Soul Link (19028, buff 25228), Health Funnel R1-R7 (755..11695).
--     PetActionBar (1..10), UnitExists/UnitGUID/UnitCreatureFamily/HasPetUI are
--     100% plain both out of and in combat; UnitHealth("pet") is SECRET and never read.
--   - Healthstones: Create Healthstone R1-R5 (6201, 6202, 5699, 11729, 11730)
--     with all 15 Classic/Forever item IDs (0/2, 1/2, 2/2 Improved Healthstone).
--     Emergency button: uses stone if in bags (with 2m item CD), creates if empty.
--     Integrated with Core/TradeManager for group & whisper auto-trade.
--   - Soulstones: Create Soulstone R1-R5 (693, 20752, 20755..20757) -> items
--     5232, 16892, 16893, 16895, 16896 -> buffs 20707, 20762..20765.
--     C_Container.GetItemCooldown is plain even in combat (global GetItemCooldown
--     is nil; C_Spell.GetSpellCooldown is SECRET in combat).
--   - Soul Shards (6265): class=15/1, maxStack=1, BoP; UnitPower(SoulShards) is
--     unused (0/0). Counted via C_Item.GetItemCount(6265, false) & bag scan
--     (100% plain in combat); Soul Bags detected via bagType==4 or class=1/1.
--   - Spellstone (2362/17727/17728 -> 5522/13602/13603) & Firestone (6366/17951..17953
--     -> 1254/13699..13701) enchant weapons in Forever and are offered in Utility.
--   - Summoning: Ritual of Summoning (698) & defensive SoD Portal of Summoning (437169).
-- =============================================================================

local SOUL_SHARD_ID = 6265
local INFERNAL_STONE_ID = 5565
local DEMONIC_FIGURINE_ID = 16583

local FEL_DOMINATION_SPELL_ID = 18708
local DEMONIC_SACRIFICE_SPELL_ID = 18788
local SOUL_LINK_SPELL_ID = 19028
local SOUL_LINK_BUFF_ID = 25228
local INFERNO_SPELL_ID = 1122
local RITUAL_OF_DOOM_SPELL_ID = 18540
local RITUAL_OF_SUMMONING_SPELL_ID = 698
local PORTAL_OF_SUMMONING_SPELL_ID = 437169
local UNENDING_BREATH_SPELL_ID = 5697
local EYE_OF_KILROGG_SPELL_ID = 126
local SENSE_DEMONS_SPELL_ID = 5500

local ARMOR_DURATION = 1800      -- Verified live: Demon Skin duration = 1800s (30 min)
local SOULSTONE_DURATION = 1800  -- 30 min Soulstone Resurrection buff & cooldown
local HEALTHSTONE_CD_SEC = 120   -- 2 min Healthstone cooldown

local DEFAULT_ARMOR_ICON = 136185
local DEFAULT_DEMON_ICON = 136218
local DEFAULT_HS_ICON = 135230
local DEFAULT_SS_ICON = 136210
local DEFAULT_SHARD_ICON = 134075
local DEFAULT_SUMMON_ICON = 136223
local DEFAULT_UTILITY_ICON = 136148

local DEMON_ORDER = { "IMP", "VOIDWALKER", "SUCCUBUS", "FELHUNTER", "FELGUARD" }

local DEMON_DEFS = {
    IMP = {
        key = "IMP",
        spellID = 688,
        npcID = 416,
        shardCost = 0,
        short = "IMP",
        labelKey = "WARLOCK_DEMON_IMP",
        iconID = 136218,
        families = { imp = true, wichtel = true },
        petSpells = { [3110] = true, [6307] = true, [7804] = true, [7805] = true, [11766] = true, [11767] = true, [4511] = true, [2947] = true },
    },
    VOIDWALKER = {
        key = "VOIDWALKER",
        spellID = 697,
        npcID = 1860,
        shardCost = 1,
        short = "VW",
        labelKey = "WARLOCK_DEMON_VOIDWALKER",
        iconID = 136221,
        families = { voidwalker = true, leerwandler = true },
        petSpells = { [3716] = true, [7809] = true, [7810] = true, [7811] = true, [11774] = true, [11775] = true, [17735] = true, [7812] = true, [17767] = true },
    },
    SUCCUBUS = {
        key = "SUCCUBUS",
        spellID = 712,
        npcID = 1863,
        shardCost = 1,
        short = "SUC",
        labelKey = "WARLOCK_DEMON_SUCCUBUS",
        iconID = 136220,
        families = { succubus = true, sukkubus = true, sayaad = true },
        petSpells = { [6358] = true, [7870] = true, [6360] = true, [7814] = true },
    },
    FELHUNTER = {
        key = "FELHUNTER",
        spellID = 691,
        npcID = 417,
        shardCost = 1,
        short = "FH",
        labelKey = "WARLOCK_DEMON_FELHUNTER",
        iconID = 136217,
        families = { felhunter = true, ["teufelsjäger"] = true, teufelsjaeger = true },
        petSpells = { [19244] = true, [19647] = true, [19505] = true, [19736] = true, [19480] = true, [19478] = true },
    },
    FELGUARD = {
        key = "FELGUARD",
        spellID = 427733, -- SoD-range candidate; only shown if IsSpellKnown == true
        npcID = 17252,
        shardCost = 1,
        short = "FG",
        labelKey = "WARLOCK_DEMON_FELGUARD",
        iconID = 136216,
        families = { felguard = true, teufelswache = true },
        petSpells = {},
    },
}

local DEMON_BY_NPC_ID = {}
for i = 1, #DEMON_ORDER do
    local d = DEMON_DEFS[DEMON_ORDER[i]]
    if d.npcID then
        DEMON_BY_NPC_ID[d.npcID] = d.key
    end
end

-- Demonic Sacrifice buffs (Forever verified names & IDs)
local SACRIFICE_BUFF_IDS = {
    [18789] = true, -- Burning Shadow (Imp)
    [18790] = true, -- Fel Stamina (Voidwalker)
    [18791] = true, -- Touch of Fire (Succubus)
    [18792] = true, -- Fel Energy (Felhunter)
}

local SOULSTONE_BUFF_IDS = {
    [20707] = 1, -- Minor
    [20762] = 2, -- Lesser
    [20763] = 3, -- Normal
    [20764] = 4, -- Greater
    [20765] = 5, -- Major
}

local REZ_CLASS_PRIORITY = {
    PRIEST = 1,
    PALADIN = 2,
    SHAMAN = 3,
    DRUID = 4,
    WARLOCK = 5,
    WARRIOR = 6,
    MAGE = 7,
    HUNTER = 8,
    ROGUE = 9,
}

local warlockModule = {
    id = "WARLOCK",
    displayName = L.MODULE_WARLOCK_NAME,

    spells = {
        demonArmor = {
            { rank = 1, spellID = 687 },   -- Demon Skin R1 (live verified, 1800s)
            { rank = 2, spellID = 696 },   -- Demon Skin R2
            { rank = 3, spellID = 706 },   -- Demon Armor R1
            { rank = 4, spellID = 1086 },  -- Demon Armor R2
            { rank = 5, spellID = 11733 }, -- Demon Armor R3
            { rank = 6, spellID = 11734 }, -- Demon Armor R4
            { rank = 7, spellID = 11735 }, -- Demon Armor R5
        },
        felArmor = {
            { rank = 1, spellID = 403619 }, -- SoD-range candidate; only active if known
        },
        demons = {
            { rank = 1, key = "IMP",        spellID = 688 },
            { rank = 2, key = "VOIDWALKER", spellID = 697 },
            { rank = 3, key = "SUCCUBUS",   spellID = 712 },
            { rank = 4, key = "FELHUNTER",  spellID = 691 },
            { rank = 5, key = "FELGUARD",   spellID = 427733 },
        },
        subjugate = {
            { rank = 1, spellID = 1098 },
            { rank = 2, spellID = 11725 },
            { rank = 3, spellID = 11726 },
        },
        healthFunnel = {
            { rank = 1, spellID = 755 },
            { rank = 2, spellID = 3698 },
            { rank = 3, spellID = 3699 },
            { rank = 4, spellID = 3700 },
            { rank = 5, spellID = 11693 },
            { rank = 6, spellID = 11694 },
            { rank = 7, spellID = 11695 },
        },
        healthstone = {
            { rank = 1, spellID = 6201,  itemID = 5512, itemIDs = { 5512, 19004, 19005 } }, -- Minor (0/2, 1/2, 2/2)
            { rank = 2, spellID = 6202,  itemID = 5511, itemIDs = { 5511, 19006, 19007 } }, -- Lesser
            { rank = 3, spellID = 5699,  itemID = 5509, itemIDs = { 5509, 19008, 19009 } }, -- Normal
            { rank = 4, spellID = 11729, itemID = 5510, itemIDs = { 5510, 19010, 19011 } }, -- Greater
            { rank = 5, spellID = 11730, itemID = 9421, itemIDs = { 9421, 19012, 19013 } }, -- Major
        },
        soulstone = {
            { rank = 1, spellID = 693,   itemID = 5232,  buffID = 20707 }, -- Minor
            { rank = 2, spellID = 20752, itemID = 16892, buffID = 20762 }, -- Lesser
            { rank = 3, spellID = 20755, itemID = 16893, buffID = 20763 }, -- Normal
            { rank = 4, spellID = 20756, itemID = 16895, buffID = 20764 }, -- Greater
            { rank = 5, spellID = 20757, itemID = 16896, buffID = 20765 }, -- Major
        },
        drainSoul = {
            { rank = 1, spellID = 1120 },
            { rank = 2, spellID = 8288 },
            { rank = 3, spellID = 8289 },
            { rank = 4, spellID = 11675 },
        },
        summon = {
            { rank = 1, spellID = RITUAL_OF_SUMMONING_SPELL_ID, shardCost = 1, key = "RITUAL" },
            { rank = 2, spellID = PORTAL_OF_SUMMONING_SPELL_ID, shardCost = 5, key = "PORTAL" },
        },
        detectInvis = {
            { rank = 1, spellID = 132 },
            { rank = 2, spellID = 2970 },
            { rank = 3, spellID = 11743 },
        },
        spellstone = {
            { rank = 1, spellID = 2362,  itemID = 5522 },
            { rank = 2, spellID = 17727, itemID = 13602 },
            { rank = 3, spellID = 17728, itemID = 13603 },
        },
        firestone = {
            { rank = 1, spellID = 6366,  itemID = 1254 },
            { rank = 2, spellID = 17951, itemID = 13699 },
            { rank = 3, spellID = 17952, itemID = 13700 },
            { rank = 4, spellID = 17953, itemID = 13701 },
        },
    },
}

local armorValidSet = nil
local demonArmorSet = nil
local felArmorSet = nil

local state = {
    armor = {
        bestDemon = nil,
        bestFel = nil,
        activeScan = nil,
        castExpireAt = 0,
    },
    demon = {
        knownByKey = {},
        knownCount = 0,
        activeKey = nil,
        snapshot = nil,
        bestFunnel = nil,
        bestSubjugate = nil,
        knowsFelDom = false,
        knowsSacrifice = false,
        knowsSoulLink = false,
        knowsInferno = false,
        knowsDoom = false,
        sacrificeActive = false,
        sacrificeName = nil,
        sacrificeExpireAt = 0,
        soulLinkActive = false,
    },
    healthstone = {
        bestSpell = nil,
        knownSpells = {},
        bagCount = 0,
        bagItemID = nil,
        cdStart = 0,
        cdDuration = 0,
        cdRemaining = 0,
    },
    soulstone = {
        bestSpell = nil,
        bagCount = 0,
        bagItemID = nil,
        cdStart = 0,
        cdDuration = 0,
        cdRemaining = 0,
        lastCastCdEnd = 0,
        activeTarget = nil, -- { unit, name, classFile, isPlayer, expirationTime, remaining, duration }
        groupTargets = {},  -- sorted list of { unit, name, classFile, isPlayer }
    },
    shards = {
        count = 0,
        soulBagTotal = 0,
        soulBagUsed = 0,
        soulBagFree = 0,
        hasSoulBag = false,
        bestDrain = nil,
        knownDrains = {},
    },
    summon = {
        knowsRitual = false,
        knowsPortal = false,
    },
    utility = {
        knowsBreath = false,
        bestDetectInvis = nil,
        knowsSenseDemons = false,
        knowsEye = false,
        bestSpellstone = nil,
        bagSpellstoneID = nil,
        bestFirestone = nil,
        bagFirestoneID = nil,
        available = {},
    },
}

local function GetConfig(core)
    if not (core and core.db and core.db.moduleConfig) then
        return nil
    end
    if type(core.db.moduleConfig.WARLOCK) ~= "table" then
        core.db.moduleConfig.WARLOCK = {}
    end
    local cfg = core.db.moduleConfig.WARLOCK
    if cfg.preferredArmor ~= "AUTO" and cfg.preferredArmor ~= "DEMON" and cfg.preferredArmor ~= "FEL" then
        cfg.preferredArmor = "AUTO"
    end
    if cfg.preferredDemon ~= nil and not DEMON_DEFS[cfg.preferredDemon] then
        cfg.preferredDemon = nil
    end
    if cfg.preferredSummon ~= "RITUAL" and cfg.preferredSummon ~= "PORTAL" then
        cfg.preferredSummon = "RITUAL"
    end
    if type(cfg.preferredUtility) ~= "string" then
        cfg.preferredUtility = nil
    end
    if type(cfg.preferredDrainRank) ~= "number" then
        cfg.preferredDrainRank = nil
    end
    if type(cfg.soulstoneTargetName) ~= "string" then
        cfg.soulstoneTargetName = nil
    end
    if cfg.autoTradeEnabled == nil then
        cfg.autoTradeEnabled = true
    end
    if cfg.allowGroupTrade == nil then
        cfg.allowGroupTrade = true
    end
    if cfg.allowNonGroupTrade == nil then
        cfg.allowNonGroupTrade = false
    end
    if type(cfg.whisperTriggers) ~= "table" then
        cfg.whisperTriggers = { "hs", "gs", "healthstone", "gesundheitsstein", "stein", "stone", "cookie", "keks" }
    end
    if cfg.warnTauntInGroup == nil then
        cfg.warnTauntInGroup = true
    end
    if cfg.warnCCBreakerInGroup == nil then
        cfg.warnCCBreakerInGroup = true
    end
    if cfg.warnAggressiveInGroup == nil then
        cfg.warnAggressiveInGroup = true
    end
    if cfg.warnPassiveInGroup == nil then
        cfg.warnPassiveInGroup = true
    end
    if cfg.warnSoulstoneReadyCheck == nil then
        cfg.warnSoulstoneReadyCheck = true
    end
    if cfg.showUtilityButton == nil then
        cfg.showUtilityButton = true
    end
    return cfg
end

local function IsSecretSafe(core, val)
    return (core and core.IsSecret and core.IsSecret(val)) and true or false
end

local function GetBuffThreshold(core)
    return (core and core.db and type(core.db.buffRefreshThreshold) == "number" and core.db.buffRefreshThreshold) or 300
end

local function IsInGroupOrInstance(core)
    if core.PetManager and type(core.PetManager.IsInGroupOrInstance) == "function" then
        return core.PetManager.IsInGroupOrInstance()
    end
    return ((type(IsInRaid) == "function" and IsInRaid()) or (type(IsInGroup) == "function" and IsInGroup())) and true or false
end

local function GetItemCooldownSafe(core, itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return 0, 0, 0
    end
    local fn = (C_Container and type(C_Container.GetItemCooldown) == "function" and C_Container.GetItemCooldown)
        or (C_Item and type(C_Item.GetItemCooldown) == "function" and C_Item.GetItemCooldown)
    if not fn then
        return 0, 0, 0
    end
    local ok, startTime, duration = pcall(fn, itemID)
    if not ok then
        return 0, 0, 0
    end
    if IsSecretSafe(core, startTime) or IsSecretSafe(core, duration) then
        return 0, 0, 0
    end
    if type(startTime) ~= "number" or type(duration) ~= "number" or startTime <= 0 or duration <= 1.5 then
        return 0, 0, 0
    end
    local now = (type(GetTime) == "function") and GetTime() or 0
    local rem = math.max(0, (startTime + duration) - now)
    if rem <= 0 then
        return 0, 0, 0
    end
    return startTime, duration, rem
end

local function ExtractNpcIdFromGuid(core, guid)
    if type(guid) ~= "string" or IsSecretSafe(core, guid) then
        return nil
    end
    local _, _, _, _, _, npcStr = string.match(guid, "^([^-]+)%-([^-]+)%-([^-]+)%-([^-]+)%-([^-]+)%-([^-]+)")
    return npcStr and tonumber(npcStr) or nil
end

local function DetectActiveDemonKey(core, petSnap)
    if not (petSnap and petSnap.exists) then
        return nil
    end

    -- 1. Language-independent NPC ID from UnitGUID("pet") (verified live in Forever: Pet-...-416 = Imp)
    if type(UnitGUID) == "function" then
        local ok, guid = pcall(UnitGUID, "pet")
        if ok then
            local npcID = ExtractNpcIdFromGuid(core, guid)
            if npcID and DEMON_BY_NPC_ID[npcID] then
                return DEMON_BY_NPC_ID[npcID]
            end
        end
    end

    -- 2. Language-independent signature spells on the PetActionBar
    if type(petSnap.actionsBySpellID) == "table" then
        for i = 1, #DEMON_ORDER do
            local def = DEMON_DEFS[DEMON_ORDER[i]]
            for sid in pairs(def.petSpells) do
                if petSnap.actionsBySpellID[sid] then
                    return def.key
                end
            end
        end
    end

    -- 3. Fallback via UnitCreatureFamily("pet") (enUS / deDE)
    if type(petSnap.family) == "string" and petSnap.family ~= "" then
        local lower = string.lower(petSnap.family)
        for i = 1, #DEMON_ORDER do
            local def = DEMON_DEFS[DEMON_ORDER[i]]
            if def.families[lower] then
                return def.key
            end
        end
    end

    return nil
end

local function ScanShardsAndSoulBags(core)
    local total = core.SpellUtil.CountItemSafe(SOUL_SHARD_ID)
    local soulBagTotal = 0
    local soulBagUsed = 0
    local soulBagFree = 0
    local hasSoulBag = false

    if C_Container and type(C_Container.GetContainerNumSlots) == "function" then
        local maxBag = NUM_BAG_SLOTS or 4
        for bag = 1, maxBag do
            local okN, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
            if okN and type(numSlots) == "number" and not IsSecretSafe(core, numSlots) and numSlots > 0 then
                local isSoulBag = false
                local freeSlots = 0
                if type(C_Container.GetContainerNumFreeSlots) == "function" then
                    local okF, free, bagType = pcall(C_Container.GetContainerNumFreeSlots, bag)
                    if okF and type(free) == "number" and not IsSecretSafe(core, free) then
                        freeSlots = free
                    end
                    if okF and type(bagType) == "number" and not IsSecretSafe(core, bagType) and bagType == 4 then
                        isSoulBag = true
                    end
                end
                if not isSoulBag and type(C_Container.ContainerIDToInventoryID) == "function"
                    and type(GetInventoryItemID) == "function"
                    and C_Item and type(C_Item.GetItemInfoInstant) == "function"
                then
                    local okInv, invID = pcall(C_Container.ContainerIDToInventoryID, bag)
                    if okInv and type(invID) == "number" then
                        local okB, bagItemID = pcall(GetInventoryItemID, "player", invID)
                        if okB and type(bagItemID) == "number" then
                            local okInst, _, _, _, _, _, cId, scId = pcall(C_Item.GetItemInfoInstant, bagItemID)
                            -- Verified in Forever: all 5 Soul Bags have classID=1, subClassID=1.
                            if okInst and cId == 1 and scId == 1 then
                                isSoulBag = true
                            end
                        end
                    end
                end
                if isSoulBag then
                    hasSoulBag = true
                    soulBagTotal = soulBagTotal + numSlots
                    soulBagFree = soulBagFree + freeSlots
                    soulBagUsed = soulBagUsed + math.max(0, numSlots - freeSlots)
                end
            end
        end
    end

    state.shards.count = total
    state.shards.soulBagTotal = soulBagTotal
    state.shards.soulBagUsed = soulBagUsed
    state.shards.soulBagFree = soulBagFree
    state.shards.hasSoulBag = hasSoulBag
end

local function ScanPlayerDemonBuffs(core)
    state.demon.sacrificeActive = false
    state.demon.sacrificeName = nil
    state.demon.sacrificeExpireAt = 0
    state.demon.soulLinkActive = false

    if core.IsInCombat() then
        return
    end
    if not (C_UnitAuras and type(C_UnitAuras.GetBuffDataByIndex) == "function") then
        return
    end

    for idx = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", idx)
        if not ok or not aura or IsSecretSafe(core, aura) then
            break
        end
        local sid = aura.spellId
        if type(sid) == "number" and not IsSecretSafe(core, sid) then
            if SACRIFICE_BUFF_IDS[sid] then
                state.demon.sacrificeActive = true
                state.demon.sacrificeName = (type(aura.name) == "string" and not IsSecretSafe(core, aura.name)) and aura.name or L.WARLOCK_DEMON_DEMONIC_SACRIFICE
                state.demon.sacrificeExpireAt = (type(aura.expirationTime) == "number" and not IsSecretSafe(core, aura.expirationTime)) and aura.expirationTime or 0
            elseif sid == SOUL_LINK_BUFF_ID or sid == SOUL_LINK_SPELL_ID then
                state.demon.soulLinkActive = true
            end
        end
    end
end

local function CollectGroupUnits()
    local units = { "player" }
    local inRaid = (type(IsInRaid) == "function" and IsInRaid()) and true or false
    if inRaid then
        local n = (type(GetNumGroupMembers) == "function" and GetNumGroupMembers()) or 0
        for i = 1, n do
            local u = "raid" .. i
            if type(UnitExists) == "function" and UnitExists(u) and not (type(UnitIsUnit) == "function" and UnitIsUnit(u, "player")) then
                units[#units + 1] = u
            end
        end
    elseif type(IsInGroup) == "function" and IsInGroup() then
        local n = (type(GetNumSubgroupMembers) == "function" and GetNumSubgroupMembers()) or 0
        for i = 1, n do
            local u = "party" .. i
            if type(UnitExists) == "function" and UnitExists(u) then
                units[#units + 1] = u
            end
        end
    end
    return units
end

local function ScanSoulstoneGroup(core)
    state.soulstone.activeTarget = nil
    state.soulstone.groupTargets = {}

    local units = CollectGroupUnits()
    local targets = {}
    for i = 1, #units do
        local u = units[i]
        local name = (type(UnitName) == "function") and UnitName(u) or nil
        if type(name) == "string" and name ~= "" and not IsSecretSafe(core, name) then
            local _, classFile = UnitClass(u)
            local isDead = (type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost(u)) and true or false
            local connected = (type(UnitIsConnected) ~= "function") or (UnitIsConnected(u) ~= false)
            if connected then
                targets[#targets + 1] = {
                    unit = u,
                    name = name,
                    classFile = (type(classFile) == "string" and not IsSecretSafe(core, classFile)) and classFile or nil,
                    isPlayer = (u == "player"),
                    isDead = isDead,
                }
            end
        end
    end

    table.sort(targets, function(a, b)
        local pa = REZ_CLASS_PRIORITY[a.classFile or ""] or 99
        local pb = REZ_CLASS_PRIORITY[b.classFile or ""] or 99
        if pa ~= pb then
            return pa < pb
        end
        if a.isPlayer ~= b.isPlayer then
            return not a.isPlayer
        end
        return a.name < b.name
    end)
    state.soulstone.groupTargets = targets

    if core.IsInCombat() then
        return
    end
    if not (C_UnitAuras and type(C_UnitAuras.GetBuffDataByIndex) == "function") then
        return
    end

    local now = (type(GetTime) == "function") and GetTime() or 0
    for i = 1, #units do
        local u = units[i]
        for idx = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, u, idx)
            if not ok or not aura or IsSecretSafe(core, aura) then
                break
            end
            local sid = aura.spellId
            if type(sid) == "number" and not IsSecretSafe(core, sid) and SOULSTONE_BUFF_IDS[sid] then
                local exp = (type(aura.expirationTime) == "number" and not IsSecretSafe(core, aura.expirationTime)) and aura.expirationTime or 0
                local dur = (type(aura.duration) == "number" and not IsSecretSafe(core, aura.duration)) and aura.duration or SOULSTONE_DURATION
                local rem = (exp > 0) and math.max(0, exp - now) or 0
                local uName = (type(UnitName) == "function") and UnitName(u) or u
                local _, classFile = UnitClass(u)
                state.soulstone.activeTarget = {
                    unit = u,
                    name = (type(uName) == "string" and not IsSecretSafe(core, uName)) and uName or u,
                    classFile = classFile,
                    isPlayer = (u == "player"),
                    expirationTime = exp,
                    duration = (dur > 0) and dur or SOULSTONE_DURATION,
                    remaining = rem,
                    spellID = sid,
                }
                return
            end
        end
    end
end

local function RefreshStonesAndCooldowns(core)
    local hsTotal, _, hsItemID = core.SpellUtil.CountConjuredItems(warlockModule.spells.healthstone)
    state.healthstone.bagCount = hsTotal
    state.healthstone.bagItemID = hsItemID
    if hsItemID then
        local s, d, rem = GetItemCooldownSafe(core, hsItemID)
        state.healthstone.cdStart = s
        state.healthstone.cdDuration = d
        state.healthstone.cdRemaining = rem
    else
        state.healthstone.cdStart = 0
        state.healthstone.cdDuration = 0
        state.healthstone.cdRemaining = 0
    end

    local ssTotal, _, ssItemID = core.SpellUtil.CountConjuredItems(warlockModule.spells.soulstone)
    state.soulstone.bagCount = ssTotal
    state.soulstone.bagItemID = ssItemID
    local probeSsID = ssItemID or (state.soulstone.bestSpell and state.soulstone.bestSpell.itemID) or 5232
    local sStart, sDur, sRem = GetItemCooldownSafe(core, probeSsID)
    if sRem <= 0 and state.soulstone.lastCastCdEnd > 0 then
        local now = (type(GetTime) == "function") and GetTime() or 0
        if state.soulstone.lastCastCdEnd > now then
            sRem = state.soulstone.lastCastCdEnd - now
            sDur = SOULSTONE_DURATION
            sStart = state.soulstone.lastCastCdEnd - SOULSTONE_DURATION
        else
            state.soulstone.lastCastCdEnd = 0
        end
    end
    state.soulstone.cdStart = sStart
    state.soulstone.cdDuration = sDur
    state.soulstone.cdRemaining = sRem

    local _, _, spellstoneID = core.SpellUtil.CountConjuredItems(warlockModule.spells.spellstone)
    state.utility.bagSpellstoneID = spellstoneID
    local _, _, firestoneID = core.SpellUtil.CountConjuredItems(warlockModule.spells.firestone)
    state.utility.bagFirestoneID = firestoneID
end

local function ResolvePreferredArmorSpell(core)
    local cfg = GetConfig(core)
    local pref = (cfg and cfg.preferredArmor) or "AUTO"
    if pref == "FEL" and state.armor.bestFel then
        return state.armor.bestFel, "FEL"
    end
    if pref == "DEMON" and state.armor.bestDemon then
        return state.armor.bestDemon, "DEMON"
    end
    if state.armor.bestDemon then
        return state.armor.bestDemon, "DEMON"
    end
    if state.armor.bestFel then
        return state.armor.bestFel, "FEL"
    end
    return nil, "DEMON"
end

local function ResolvePreferredDemonDef(core)
    local cfg = GetConfig(core)
    local prefKey = cfg and cfg.preferredDemon
    if prefKey and state.demon.knownByKey[prefKey] then
        return DEMON_DEFS[prefKey]
    end
    if state.demon.activeKey and state.demon.knownByKey[state.demon.activeKey] then
        return DEMON_DEFS[state.demon.activeKey]
    end
    for i = 1, #DEMON_ORDER do
        local k = DEMON_ORDER[i]
        if state.demon.knownByKey[k] then
            return DEMON_DEFS[k]
        end
    end
    return DEMON_DEFS.IMP
end

local function FindSoulstoneTargetUnit(core)
    local cfg = GetConfig(core)
    local wantedName = cfg and cfg.soulstoneTargetName
    if wantedName and wantedName ~= "" then
        for i = 1, #state.soulstone.groupTargets do
            local t = state.soulstone.groupTargets[i]
            if t.name == wantedName and not t.isDead then
                return t
            end
        end
    end
    return nil
end

-- =============================================================================
-- Module Lifecycle
-- =============================================================================

function warlockModule.OnInitialize(core)
    GetConfig(core)
    demonArmorSet = core.SpellUtil.BuildSpellIdSet({ warlockModule.spells.demonArmor })
    felArmorSet = core.SpellUtil.BuildSpellIdSet({ warlockModule.spells.felArmor })
    armorValidSet = core.SpellUtil.BuildSpellIdSet({
        warlockModule.spells.demonArmor,
        warlockModule.spells.felArmor,
    })
end

function warlockModule.RefreshState(core)
    if core.IsInCombat() then
        return
    end
    local threshold = GetBuffThreshold(core)

    -- 1. Armors
    state.armor.bestDemon = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.demonArmor)
    state.armor.bestFel = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.felArmor)
    state.armor.activeScan = core.BuffScanner.ScanSelf(armorValidSet, threshold)
    if state.armor.activeScan and state.armor.activeScan.active and (state.armor.activeScan.expirationTime or 0) > 0 then
        state.armor.castExpireAt = state.armor.activeScan.expirationTime
    end

    -- 2. Demons & PetManager
    state.demon.knownByKey = {}
    state.demon.knownCount = 0
    for i = 1, #DEMON_ORDER do
        local def = DEMON_DEFS[DEMON_ORDER[i]]
        if core.SpellUtil.IsSpellKnownSafe(def.spellID) then
            state.demon.knownByKey[def.key] = true
            state.demon.knownCount = state.demon.knownCount + 1
        end
    end
    state.demon.bestFunnel = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.healthFunnel)
    state.demon.bestSubjugate = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.subjugate)
    state.demon.knowsFelDom = core.SpellUtil.IsSpellKnownSafe(FEL_DOMINATION_SPELL_ID)
    state.demon.knowsSacrifice = core.SpellUtil.IsSpellKnownSafe(DEMONIC_SACRIFICE_SPELL_ID)
    state.demon.knowsSoulLink = core.SpellUtil.IsSpellKnownSafe(SOUL_LINK_SPELL_ID)
    state.demon.knowsInferno = core.SpellUtil.IsSpellKnownSafe(INFERNO_SPELL_ID)
    state.demon.knowsDoom = core.SpellUtil.IsSpellKnownSafe(RITUAL_OF_DOOM_SPELL_ID)

    if core.PetManager and type(core.PetManager.Refresh) == "function" then
        state.demon.snapshot = core.PetManager.Refresh(core)
    else
        state.demon.snapshot = nil
    end
    state.demon.activeKey = DetectActiveDemonKey(core, state.demon.snapshot)
    ScanPlayerDemonBuffs(core)

    -- 3. Healthstones & Soulstones
    state.healthstone.bestSpell = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.healthstone)
    state.healthstone.knownSpells = {}
    for i = #warlockModule.spells.healthstone, 1, -1 do
        local entry = warlockModule.spells.healthstone[i]
        if core.SpellUtil.IsSpellKnownSafe(entry.spellID) then
            state.healthstone.knownSpells[#state.healthstone.knownSpells + 1] = entry
        end
    end
    state.soulstone.bestSpell = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.soulstone)

    -- 4. Shards & Drain Soul
    state.shards.bestDrain = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.drainSoul)
    state.shards.knownDrains = {}
    for i = #warlockModule.spells.drainSoul, 1, -1 do
        local entry = warlockModule.spells.drainSoul[i]
        if core.SpellUtil.IsSpellKnownSafe(entry.spellID) then
            state.shards.knownDrains[#state.shards.knownDrains + 1] = entry
        end
    end
    ScanShardsAndSoulBags(core)

    -- 5. Summoning
    state.summon.knowsRitual = core.SpellUtil.IsSpellKnownSafe(RITUAL_OF_SUMMONING_SPELL_ID)
    state.summon.knowsPortal = core.SpellUtil.IsSpellKnownSafe(PORTAL_OF_SUMMONING_SPELL_ID)

    -- 6. Utility & Forever Weapon Stones
    state.utility.knowsBreath = core.SpellUtil.IsSpellKnownSafe(UNENDING_BREATH_SPELL_ID)
    state.utility.bestDetectInvis = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.detectInvis)
    state.utility.knowsSenseDemons = core.SpellUtil.IsSpellKnownSafe(SENSE_DEMONS_SPELL_ID)
    state.utility.knowsEye = core.SpellUtil.IsSpellKnownSafe(EYE_OF_KILROGG_SPELL_ID)
    state.utility.bestSpellstone = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.spellstone)
    state.utility.bestFirestone = core.SpellUtil.GetHighestKnownSpell(warlockModule.spells.firestone)

    -- Refresh bag stones & cooldowns last (after bestSpellstone/bestFirestone/bestSoulstone)
    RefreshStonesAndCooldowns(core)
    ScanSoulstoneGroup(core)
end

-- Live in-combat updates using only verified plain APIs (Shards, Bag Stones, Item CD, PetActionBar).
function warlockModule.OnCombatStateChange(core, event)
    if event == "BAG_UPDATE_DELAYED" or event == "UNIT_INVENTORY_CHANGED" then
        ScanShardsAndSoulBags(core)
        RefreshStonesAndCooldowns(core)
        return true
    end
    if event == "UNIT_PET" or event == "PET_BAR_UPDATE" or event == "PET_UI_UPDATE" then
        if core.PetManager and type(core.PetManager.Refresh) == "function" then
            state.demon.snapshot = core.PetManager.Refresh(core)
        end
        state.demon.activeKey = DetectActiveDemonKey(core, state.demon.snapshot)
        return true
    end
    return false
end

-- Tracks player casts live (even in combat, since UNIT_SPELLCAST_SUCCEEDED is plain).
function warlockModule.OnPlayerSpellCast(core, spellID)
    if type(spellID) ~= "number" or IsSecretSafe(core, spellID) then
        return false
    end
    local now = (type(GetTime) == "function") and GetTime() or 0
    if (armorValidSet and armorValidSet[spellID]) then
        state.armor.castExpireAt = now + ARMOR_DURATION
        state.armor.activeScan = {
            active = true,
            spellId = spellID,
            expirationTime = now + ARMOR_DURATION,
            duration = ARMOR_DURATION,
            remaining = ARMOR_DURATION,
            needsRefresh = false,
        }
        return true
    end
    if spellID == SOUL_LINK_SPELL_ID then
        state.demon.soulLinkActive = true
        return true
    end
    if spellID == DEMONIC_SACRIFICE_SPELL_ID then
        state.demon.sacrificeActive = true
        state.demon.sacrificeExpireAt = now + 1800
        return true
    end
    if SOULSTONE_BUFF_IDS[spellID] then
        state.soulstone.lastCastCdEnd = now + SOULSTONE_DURATION
        state.soulstone.cdStart = now
        state.soulstone.cdDuration = SOULSTONE_DURATION
        state.soulstone.cdRemaining = SOULSTONE_DURATION
        return true
    end
    -- Remember summoned demon as preferred when user casts Summon Demon directly
    for i = 1, #DEMON_ORDER do
        local def = DEMON_DEFS[DEMON_ORDER[i]]
        if def.spellID == spellID then
            local cfg = GetConfig(core)
            if cfg then
                cfg.preferredDemon = def.key
            end
            return true
        end
    end
    return false
end

-- =============================================================================
-- Action Descriptors
-- =============================================================================

local function BuildArmorDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local prefSpell, prefKind = ResolvePreferredArmorSpell(core)
    local scan = state.armor.activeScan
    local threshold = GetBuffThreshold(core)

    local activeKind = nil
    if scan and scan.active and scan.spellId then
        if felArmorSet and felArmorSet[scan.spellId] then
            activeKind = "FEL"
        elseif demonArmorSet and demonArmorSet[scan.spellId] then
            activeKind = "DEMON"
        end
    end

    local statusText, statusColor, borderState, badge, badgeColor
    local timer = nil

    if not prefSpell then
        statusText = L.LABEL_NOT_LEARNED
        statusColor = C.muted
        borderState = "disabled"
    elseif scan and scan.active then
        local rem = scan.remaining or 0
        local exp = scan.expirationTime or 0
        local dur = (type(scan.duration) == "number" and scan.duration > 0) and scan.duration or ARMOR_DURATION
        if exp > 0 then
            timer = { expirationTime = exp, duration = dur, threshold = threshold }
        end
        if activeKind and activeKind ~= prefKind and cfg and cfg.preferredArmor ~= "AUTO" then
            statusText = (activeKind == "FEL") and L.WARLOCK_ARMOR_FEL or L.WARLOCK_ARMOR_DEMON
            statusColor = C.warn
            borderState = "warn"
            badge = "!"
            badgeColor = C.warn
        elseif scan.needsRefresh then
            statusText = core.FormatDuration(rem)
            statusColor = C.warn
            borderState = "warn"
            badge = core.FormatDuration(rem)
            badgeColor = C.warn
        else
            statusText = (rem > 0) and core.FormatDuration(rem) or L.LABEL_ACTIVE
            statusColor = C.ok
            borderState = "ok"
            badge = (rem > 0) and core.FormatDuration(rem) or ""
            badgeColor = C.ok
        end
    else
        statusText = L.LABEL_MISSING
        statusColor = C.alert
        borderState = "alert"
        badge = "!"
        badgeColor = C.alert
    end

    local options = {}
    if state.armor.bestDemon then
        options[#options + 1] = {
            key = "DEMON",
            label = L.WARLOCK_ARMOR_DEMON,
            shortLabel = "DEM",
            spellID = state.armor.bestDemon.spellID,
            iconSpellID = state.armor.bestDemon.spellID,
            learned = true,
            selected = (prefKind == "DEMON"),
        }
    end
    if state.armor.bestFel then
        options[#options + 1] = {
            key = "FEL",
            label = L.WARLOCK_ARMOR_FEL,
            shortLabel = "FEL",
            spellID = state.armor.bestFel.spellID,
            iconSpellID = state.armor.bestFel.spellID,
            learned = true,
            selected = (prefKind == "FEL"),
        }
    end

    return {
        key = "armor",
        globalName = "MajordomoBtnWarlockArmor",
        section = "buffs",
        label = L.LABEL_WARLOCK_ARMOR,
        menuTitle = L.MENU_WARLOCK_ARMOR,
        spellID = prefSpell and prefSpell.spellID or nil,
        iconSpellID = (prefSpell and prefSpell.spellID) or 687,
        iconTexture = (not prefSpell) and DEFAULT_ARMOR_ICON or nil,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = (prefKind == "FEL") and "FEL" or (prefSpell and ("R" .. tostring(prefSpell.rank)) or ""),
        timer = timer,
        options = (#options > 1) and options or nil,
        onSelectOption = function(opt)
            if cfg and (opt.key == "DEMON" or opt.key == "FEL") then
                cfg.preferredArmor = opt.key
                core.RequestRefresh("WARLOCK_ARMOR")
            end
        end,
    }
end

local function BuildDemonDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local pet = state.demon.snapshot
    local prefDef = ResolvePreferredDemonDef(core)
    local activeDef = state.demon.activeKey and DEMON_DEFS[state.demon.activeKey] or nil
    local petAlive = pet and pet.exists and (not pet.dead)
    local inGroup = IsInGroupOrInstance(core)

    local gw = (core.PetManager and type(core.PetManager.GetGroupWarnings) == "function")
        and core.PetManager.GetGroupWarnings({
            warnTauntInGroup = (not cfg) or (cfg.warnTauntInGroup ~= false),
            warnCCBreakerInGroup = (not cfg) or (cfg.warnCCBreakerInGroup ~= false),
            warnAggressiveInGroup = (not cfg) or (cfg.warnAggressiveInGroup ~= false),
            warnPassiveInGroup = (not cfg) or (cfg.warnPassiveInGroup ~= false),
        }) or {}

    local spellID = nil
    local iconSpellID = prefDef.spellID
    local iconTexture = prefDef.iconID
    local borderState = "normal"
    local statusText = L.LABEL_NOT_LEARNED
    local statusColor = C.muted
    local badge = ""
    local badgeColor = C.normal
    local topBadge = prefDef.short
    local timer = nil

    if state.demon.knownCount == 0 then
        borderState = "disabled"
        iconTexture = DEFAULT_DEMON_ICON
    elseif not petAlive then
        if state.demon.sacrificeActive then
            -- Demonic Sacrifice spec: intentionally no pet out!
            spellID = prefDef.spellID
            iconSpellID = DEMONIC_SACRIFICE_SPELL_ID
            iconTexture = nil
            topBadge = "SAC"
            borderState = "ok"
            statusText = string.format(L.WARLOCK_DEMON_SACRIFICE, state.demon.sacrificeName or "")
            statusColor = C.ok
            if state.demon.sacrificeExpireAt > 0 then
                local now = (type(GetTime) == "function") and GetTime() or 0
                local rem = math.max(0, state.demon.sacrificeExpireAt - now)
                if rem > 0 then
                    badge = core.FormatDuration(rem)
                    badgeColor = C.ok
                    timer = { expirationTime = state.demon.sacrificeExpireAt, duration = 1800, threshold = GetBuffThreshold(core) }
                end
            end
        else
            spellID = prefDef.spellID
            iconSpellID = prefDef.spellID
            iconTexture = prefDef.iconID
            if prefDef.shardCost > 0 and state.shards.count < prefDef.shardCost then
                borderState = "alert"
                statusText = L.WARLOCK_DEMON_NO_SHARDS
                statusColor = C.alert
                badge = "0"
                badgeColor = C.alert
            else
                borderState = "alert"
                statusText = L.WARLOCK_DEMON_MISSING
                statusColor = C.alert
                badge = "!"
                badgeColor = C.alert
            end
        end
    else
        -- Demon is active & alive
        local displayDef = activeDef or prefDef
        iconTexture = displayDef.iconID
        iconSpellID = displayDef.spellID
        topBadge = displayDef.short

        if state.demon.knowsSoulLink and not state.demon.soulLinkActive then
            spellID = SOUL_LINK_SPELL_ID
            iconSpellID = SOUL_LINK_SPELL_ID
            iconTexture = nil
            borderState = "warn"
            statusText = L.WARLOCK_DEMON_SOUL_LINK_MISSING
            statusColor = C.warn
            badge = "SL"
            badgeColor = C.warn
        else
            -- Default click when demon is out & ready: Health Funnel (if learned), else re-summon preferred demon
            spellID = (state.demon.bestFunnel and state.demon.bestFunnel.spellID) or displayDef.spellID
            if gw.tauntInGroup then
                borderState = "alert"
                statusText = string.format(L.HUNTER_PET_TAUNT_ALERT, (pet.taunt and pet.taunt.name) or L.PET_TAUNT_GENERIC)
                statusColor = C.alert
                badge = "!"
                badgeColor = C.alert
            elseif gw.ccBreakerInGroup then
                borderState = "warn"
                statusText = string.format(L.HUNTER_PET_CC_WARN, (pet.ccBreaker and pet.ccBreaker.name) or L.PET_TAUNT_GENERIC)
                statusColor = C.warn
                badge = "CC"
                badgeColor = C.warn
            elseif gw.aggressiveInGroup then
                borderState = "warn"
                statusText = L.HUNTER_PET_AGGRO_WARN
                statusColor = C.warn
                badge = "AGG"
                badgeColor = C.warn
            elseif gw.passiveInGroup then
                borderState = "warn"
                statusText = L.HUNTER_PET_PASSIVE_WARN
                statusColor = C.warn
                badge = "PAS"
                badgeColor = C.warn
            else
                borderState = "ok"
                local dName = (activeDef and L[activeDef.labelKey]) or (pet and pet.name) or L.LABEL_WARLOCK_DEMON
                statusText = string.format(L.WARLOCK_DEMON_ACTIVE, dName)
                statusColor = C.ok
                badge = state.demon.soulLinkActive and "SL" or ""
                badgeColor = C.ok
            end
        end
    end

    -- Build right-click flyout: all known demons + Demonology cooldowns + generic PetActionBar autocast switcher
    local options = {}
    for i = 1, #DEMON_ORDER do
        local def = DEMON_DEFS[DEMON_ORDER[i]]
        if state.demon.knownByKey[def.key] then
            options[#options + 1] = {
                key = "demon_" .. def.key,
                demonKey = def.key,
                spellID = def.spellID,
                iconSpellID = def.spellID,
                iconTexture = def.iconID,
                label = L[def.labelKey],
                shortLabel = def.short,
                badge = (def.shardCost > 0) and tostring(state.shards.count) or nil,
                learned = true,
                selected = (prefDef.key == def.key),
            }
        end
    end

    -- Generic autocast toggles for active demon (Firebolt, Phase Shift, Fire Shield, Torment, Suffering, Seduction, Spell Lock, Devour Magic, ...)
    local autoActions = (core.PetManager and type(core.PetManager.GetAutocastActions) == "function")
        and core.PetManager.GetAutocastActions() or {}
    for i = 1, #autoActions do
        local a = autoActions[i]
        local aMeta = a.spellID and core.SpellUtil.GetSpellMeta(a.spellID) or nil
        local aName = a.name or (aMeta and aMeta.name) or ("Slot " .. tostring(a.slot))
        options[#options + 1] = {
            key = "pet_autocast_" .. tostring(a.slot),
            spellID = nil,
            iconSpellID = a.spellID,
            iconTexture = a.texture or (aMeta and aMeta.iconID),
            label = a.autoEnabled and string.format(L.HUNTER_PET_TOGGLE_TAUNT_OFF, aName)
                or string.format(L.HUNTER_PET_TOGGLE_TAUNT_ON, aName),
            shortLabel = a.autoEnabled and "ON" or "OFF",
            badge = a.autoEnabled and L.ON or L.OFF,
            selected = a.autoEnabled,
            selectOnly = true,
            toggleAutocastSlot = a.slot,
        }
    end

    if state.demon.knowsFelDom then
        options[#options + 1] = {
            key = "demon_feldom",
            spellID = FEL_DOMINATION_SPELL_ID,
            label = L.WARLOCK_DEMON_FEL_DOMINATION,
            shortLabel = "FD",
            learned = true,
        }
    end
    if state.demon.knowsSoulLink then
        options[#options + 1] = {
            key = "demon_soullink",
            spellID = SOUL_LINK_SPELL_ID,
            label = L.WARLOCK_DEMON_SOUL_LINK,
            shortLabel = "SL",
            learned = true,
            selected = state.demon.soulLinkActive,
        }
    end
    if state.demon.knowsSacrifice then
        options[#options + 1] = {
            key = "demon_sacrifice",
            spellID = DEMONIC_SACRIFICE_SPELL_ID,
            label = L.WARLOCK_DEMON_DEMONIC_SACRIFICE,
            shortLabel = "SAC",
            learned = true,
            selected = state.demon.sacrificeActive,
        }
    end
    if state.demon.bestFunnel then
        options[#options + 1] = {
            key = "demon_funnel",
            spellID = state.demon.bestFunnel.spellID,
            label = L.WARLOCK_DEMON_HEALTH_FUNNEL,
            shortLabel = "FUN",
            learned = true,
        }
    end
    if state.demon.bestSubjugate then
        options[#options + 1] = {
            key = "demon_subjugate",
            spellID = state.demon.bestSubjugate.spellID,
            label = L.WARLOCK_DEMON_SUBJUGATE,
            shortLabel = "SUB",
            learned = true,
        }
    end
    if state.demon.knowsInferno then
        options[#options + 1] = {
            key = "demon_inferno",
            spellID = INFERNO_SPELL_ID,
            label = L.WARLOCK_DEMON_INFERNO,
            shortLabel = "INF",
            badge = tostring(core.SpellUtil.CountItemSafe(INFERNAL_STONE_ID)),
            learned = true,
        }
    end
    if state.demon.knowsDoom then
        options[#options + 1] = {
            key = "demon_doom",
            spellID = RITUAL_OF_DOOM_SPELL_ID,
            label = L.WARLOCK_DEMON_RITUAL_OF_DOOM,
            shortLabel = "DOM",
            badge = tostring(core.SpellUtil.CountItemSafe(DEMONIC_FIGURINE_ID)),
            learned = true,
        }
    end

    return {
        key = "demon",
        globalName = "MajordomoBtnWarlockDemon",
        section = "demon",
        sectionTitle = L.SECTION_WARLOCK_DEMON,
        label = (petAlive and pet and pet.name) or L.LABEL_WARLOCK_DEMON,
        menuTitle = L.MENU_WARLOCK_DEMON,
        spellID = spellID,
        iconSpellID = iconSpellID,
        iconTexture = iconTexture,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = topBadge,
        timer = timer,
        options = (#options > 0) and options or nil,
        onSelectOption = function(opt)
            if type(opt.toggleAutocastSlot) == "number" then
                if core.PetManager and type(core.PetManager.ToggleActionAutocast) == "function" then
                    core.PetManager.ToggleActionAutocast(opt.toggleAutocastSlot)
                end
            elseif opt.demonKey and DEMON_DEFS[opt.demonKey] and cfg then
                cfg.preferredDemon = opt.demonKey
                core.RequestRefresh("WARLOCK_DEMON_SELECT")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_WARLOCK_DEMON, statusText), statusColor[1], statusColor[2], statusColor[3])
            if petAlive and pet then
                if pet.stance then
                    tooltip:AddLine(string.format(L.HUNTER_TIP_PET_STANCE, tostring(pet.stance)), 0.85, 0.90, 0.98)
                end
                if pet.taunt and pet.taunt.slot then
                    local tr, tg, tb = (gw.tauntInGroup and 1.0 or 0.78), (gw.tauntInGroup and 0.35 or 0.86), (gw.tauntInGroup and 0.35 or 0.94)
                    tooltip:AddLine(string.format(L.HUNTER_TIP_PET_TAUNT, pet.taunt.name or L.PET_TAUNT_GENERIC, pet.taunt.autoEnabled and L.ON or L.OFF), tr, tg, tb)
                end
                if inGroup and gw.ccBreakerInGroup and pet.ccBreaker and pet.ccBreaker.name then
                    tooltip:AddLine(string.format(L.HUNTER_PET_CC_WARN, pet.ccBreaker.name), 0.95, 0.78, 0.30)
                end
            end
            tooltip:AddLine(L.WARLOCK_TIP_DEMON_RIGHTCLICK, 0.65, 0.72, 0.82, true)
        end,
    }
end

local function BuildHealthstoneDescriptor(core)
    local C = core.ActionUtil.COLORS
    local best = state.healthstone.bestSpell
    local bagCount = state.healthstone.bagCount or 0
    local bagItemID = state.healthstone.bagItemID
    local cdRem = state.healthstone.cdRemaining or 0

    local actionType = "spell"
    local spellID = best and best.spellID or nil
    local itemID = nil
    local iconSpellID = (best and best.spellID) or 6201
    local iconTexture = DEFAULT_HS_ICON
    local borderState = "disabled"
    local statusText = L.LABEL_NOT_LEARNED
    local statusColor = C.muted
    local badge = ""
    local badgeColor = C.normal
    local topBadge = best and ("R" .. tostring(best.rank)) or ""
    local timer = nil

    if bagCount > 0 and bagItemID then
        -- Emergency button mode: left-click uses the Healthstone immediately!
        actionType = "item"
        spellID = nil
        itemID = bagItemID
        iconSpellID = nil
        if cdRem > 0 then
            borderState = "normal"
            statusText = string.format(L.WARLOCK_HS_ON_CD, core.FormatDuration(cdRem))
            statusColor = C.warn
            badge = core.FormatDuration(cdRem)
            badgeColor = C.warn
            timer = { expirationTime = state.healthstone.cdStart + state.healthstone.cdDuration, duration = HEALTHSTONE_CD_SEC, threshold = 15 }
        else
            borderState = "ok"
            statusText = L.WARLOCK_HS_READY
            statusColor = C.ok
            badge = tostring(bagCount)
            badgeColor = C.ok
        end
    elseif best then
        actionType = "spell"
        spellID = best.spellID
        if state.shards.count <= 0 then
            borderState = "alert"
            statusText = L.WARLOCK_HS_NO_SHARDS
            statusColor = C.alert
            badge = "0"
            badgeColor = C.alert
        else
            borderState = "warn"
            statusText = L.WARLOCK_HS_MISSING
            statusColor = C.warn
            badge = "0"
            badgeColor = C.warn
        end
    end

    local options = {}
    if bagCount > 0 and bagItemID then
        local meta = core.ReagentManager and core.ReagentManager.GetItemMeta
            and core.ReagentManager.GetItemMeta(bagItemID, L.LABEL_WARLOCK_HEALTHSTONE, 1)
            or { name = L.LABEL_WARLOCK_HEALTHSTONE, iconID = DEFAULT_HS_ICON }
        options[#options + 1] = {
            key = "hs_use",
            actionType = "item",
            itemID = bagItemID,
            iconTexture = meta.iconID or DEFAULT_HS_ICON,
            label = string.format(L.WARLOCK_HS_USE, meta.name),
            shortLabel = "USE",
            badge = tostring(bagCount),
            learned = true,
            selected = true,
        }
    end
    for i = 1, #state.healthstone.knownSpells do
        local entry = state.healthstone.knownSpells[i]
        local meta = core.SpellUtil.GetSpellMeta(entry.spellID)
        options[#options + 1] = {
            key = "hs_create_" .. tostring(entry.rank),
            spellID = entry.spellID,
            iconSpellID = entry.spellID,
            label = string.format(L.WARLOCK_HS_CREATE_RANK, meta.name or L.LABEL_WARLOCK_HEALTHSTONE, entry.rank),
            shortLabel = "R" .. tostring(entry.rank),
            learned = true,
        }
    end

    return {
        key = "healthstone",
        globalName = "MajordomoBtnWarlockHealthstone",
        section = "stones",
        sectionTitle = L.SECTION_WARLOCK_STONES,
        label = L.LABEL_WARLOCK_HEALTHSTONE,
        menuTitle = L.MENU_WARLOCK_HEALTHSTONE,
        actionType = actionType,
        spellID = spellID,
        itemID = itemID,
        iconSpellID = iconSpellID,
        iconTexture = iconTexture,
        trackCooldown = (actionType == "item"),
        visible = (best ~= nil) or (bagCount > 0),
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = topBadge,
        timer = timer,
        options = (#options > 0) and options or nil,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_WARLOCK_HEALTHSTONE, statusText), statusColor[1], statusColor[2], statusColor[3])
            tooltip:AddLine(L.WARLOCK_TIP_HS_RIGHTCLICK, 0.65, 0.72, 0.82, true)
        end,
    }
end

local function BuildSoulstoneDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local best = state.soulstone.bestSpell
    local bagCount = state.soulstone.bagCount or 0
    local bagItemID = state.soulstone.bagItemID
    local cdRem = state.soulstone.cdRemaining or 0
    local active = state.soulstone.activeTarget
    local pinnedTarget = FindSoulstoneTargetUnit(core)

    local actionType = "spell"
    local spellID = best and best.spellID or nil
    local itemID = nil
    local macrotext = nil
    local iconSpellID = (best and best.spellID) or 693
    local iconTexture = DEFAULT_SS_ICON
    local borderState = "disabled"
    local statusText = L.LABEL_NOT_LEARNED
    local statusColor = C.muted
    local badge = ""
    local badgeColor = C.normal
    local topBadge = best and ("R" .. tostring(best.rank)) or ""
    local timer = nil

    if bagCount > 0 and bagItemID then
        actionType = "macro"
        spellID = nil
        itemID = bagItemID
        iconSpellID = nil
        if pinnedTarget and pinnedTarget.unit then
            macrotext = string.format("/use [@%s,help,nodead] item:%d\n/use [help,nodead] item:%d\n/use [@player] item:%d",
                pinnedTarget.unit, bagItemID, bagItemID, bagItemID)
        else
            macrotext = string.format("/use [help,nodead] item:%d\n/use [@player] item:%d", bagItemID, bagItemID)
        end
    end

    if active then
        local rem = active.remaining or 0
        if active.expirationTime and active.expirationTime > 0 then
            timer = { expirationTime = active.expirationTime, duration = active.duration or SOULSTONE_DURATION, threshold = GetBuffThreshold(core) }
        end
        borderState = (rem > 0 and rem <= GetBuffThreshold(core)) and "warn" or "ok"
        statusColor = (borderState == "warn") and C.warn or C.ok
        statusText = active.isPlayer
            and string.format(L.WARLOCK_SS_ACTIVE_SELF, core.FormatDuration(rem))
            or string.format(L.WARLOCK_SS_ACTIVE_ON, active.name, core.FormatDuration(rem))
        badge = core.FormatDuration(rem)
        badgeColor = statusColor
    elseif cdRem > 0 then
        borderState = "normal"
        statusText = string.format(L.WARLOCK_SS_ON_CD, core.FormatDuration(cdRem))
        statusColor = C.normal
        badge = core.FormatDuration(cdRem)
        badgeColor = C.normal
        timer = { expirationTime = state.soulstone.cdStart + state.soulstone.cdDuration, duration = SOULSTONE_DURATION, threshold = 60 }
    elseif bagCount > 0 and bagItemID then
        borderState = IsInGroupOrInstance(core) and "warn" or "ok"
        statusColor = (borderState == "warn") and C.warn or C.ok
        statusText = pinnedTarget
            and string.format(L.WARLOCK_SS_READY_TARGET, pinnedTarget.name)
            or L.WARLOCK_SS_READY_BAG
        badge = "1"
        badgeColor = statusColor
    elseif best then
        if state.shards.count <= 0 then
            borderState = "alert"
            statusText = L.WARLOCK_SS_NO_SHARDS
            statusColor = C.alert
            badge = "0"
            badgeColor = C.alert
        else
            borderState = IsInGroupOrInstance(core) and "warn" or "normal"
            statusText = L.WARLOCK_SS_MISSING
            statusColor = (borderState == "warn") and C.warn or C.normal
            badge = "0"
            badgeColor = statusColor
        end
    end

    -- Right-click menu: group targets (healers prioritized) to apply Soulstone + Create Soulstone
    local options = {}
    if bagCount > 0 and bagItemID then
        local maxTargets = math.min(#state.soulstone.groupTargets, 8)
        for i = 1, maxTargets do
            local t = state.soulstone.groupTargets[i]
            if not t.isDead then
                options[#options + 1] = {
                    key = "ss_target_" .. t.unit,
                    targetName = t.name,
                    macrotext = string.format("/use [@%s,help,nodead] item:%d", t.unit, bagItemID),
                    iconTexture = DEFAULT_SS_ICON,
                    label = string.format(L.WARLOCK_SS_APPLY_TO, t.name),
                    shortLabel = string.upper(string.sub(t.name, 1, 3)),
                    selected = (cfg and cfg.soulstoneTargetName == t.name),
                    learned = true,
                }
            end
        end
    end
    if best then
        options[#options + 1] = {
            key = "ss_create",
            spellID = best.spellID,
            iconSpellID = best.spellID,
            label = L.WARLOCK_SS_CREATE,
            shortLabel = "NEW",
            badge = tostring(state.shards.count),
            learned = true,
        }
    end

    return {
        key = "soulstone",
        globalName = "MajordomoBtnWarlockSoulstone",
        section = "stones",
        sectionTitle = L.SECTION_WARLOCK_STONES,
        label = L.LABEL_WARLOCK_SOULSTONE,
        menuTitle = L.MENU_WARLOCK_SOULSTONE,
        actionType = actionType,
        spellID = spellID,
        itemID = itemID,
        macrotext = macrotext,
        iconSpellID = iconSpellID,
        iconTexture = iconTexture,
        trackCooldown = (bagItemID ~= nil),
        visible = (best ~= nil) or (bagCount > 0) or (active ~= nil),
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = topBadge,
        timer = timer,
        options = (#options > 0) and options or nil,
        onSelectOption = function(opt)
            if opt.targetName and cfg then
                cfg.soulstoneTargetName = opt.targetName
                core.RequestRefresh("WARLOCK_SS_TARGET")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_WARLOCK_SOULSTONE, statusText), statusColor[1], statusColor[2], statusColor[3])
            tooltip:AddLine(L.WARLOCK_TIP_SS_RIGHTCLICK, 0.65, 0.72, 0.82, true)
        end,
    }
end

local function BuildShardsDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local count = state.shards.count or 0

    local specTarget = 10
    local specLow = 3
    if core.ReagentManager and type(core.ReagentManager.GetItemConfig) == "function" then
        local rCfg = core.ReagentManager.GetItemConfig({
            itemID = SOUL_SHARD_ID,
            defaultLow = 3,
            defaultTarget = state.shards.hasSoulBag and state.shards.soulBagTotal or 10,
            maxLimit = 64,
        })
        if rCfg then
            specLow = rCfg.low or specLow
            specTarget = rCfg.target or specTarget
        end
    end

    local drainSpell = state.shards.bestDrain
    if cfg and type(cfg.preferredDrainRank) == "number" then
        for i = 1, #state.shards.knownDrains do
            if state.shards.knownDrains[i].rank == cfg.preferredDrainRank then
                drainSpell = state.shards.knownDrains[i]
                break
            end
        end
    end

    local borderState, statusText, statusColor, badgeColor
    if count <= 0 and specLow > 0 then
        borderState = "alert"
        statusText = string.format(L.WARLOCK_SHARDS_EMPTY, specTarget)
        statusColor = C.alert
        badgeColor = C.alert
    elseif count < specLow then
        borderState = "warn"
        statusText = string.format(L.WARLOCK_SHARDS_LOW, count, specTarget)
        statusColor = C.warn
        badgeColor = C.warn
    else
        borderState = "ok"
        statusColor = C.ok
        badgeColor = C.ok
        if state.shards.hasSoulBag and state.shards.soulBagTotal > 0 then
            statusText = string.format(L.WARLOCK_SHARDS_WITH_BAG, count, state.shards.soulBagUsed, state.shards.soulBagTotal)
        else
            statusText = string.format(L.WARLOCK_SHARDS_STATUS, count)
        end
    end

    local options = {}
    for i = 1, #state.shards.knownDrains do
        local d = state.shards.knownDrains[i]
        options[#options + 1] = {
            key = "drain_r" .. tostring(d.rank),
            drainRank = d.rank,
            spellID = d.spellID,
            iconSpellID = d.spellID,
            label = string.format(L.WARLOCK_SHARDS_DRAIN_RANK, d.rank),
            shortLabel = "R" .. tostring(d.rank),
            learned = true,
            selected = (drainSpell and drainSpell.rank == d.rank),
        }
    end
    local presets = { 5, 10, 20, 28 }
    for i = 1, #presets do
        local t = presets[i]
        options[#options + 1] = {
            key = "shard_target_" .. tostring(t),
            shardTarget = t,
            iconTexture = DEFAULT_SHARD_ICON,
            label = string.format(L.WARLOCK_SHARDS_SET_TARGET, t),
            shortLabel = tostring(t),
            selectOnly = true,
            selected = (specTarget == t),
        }
    end

    local visible = (state.shards.bestDrain ~= nil) or (count > 0) or state.shards.hasSoulBag
        or (state.healthstone.bestSpell ~= nil) or (state.soulstone.bestSpell ~= nil)
        or (state.demon.knownCount > 1)

    return {
        key = "shards",
        globalName = "MajordomoBtnWarlockShards",
        section = "stones",
        sectionTitle = L.SECTION_WARLOCK_STONES,
        label = L.LABEL_WARLOCK_SHARDS,
        menuTitle = L.MENU_WARLOCK_SHARDS,
        spellID = drainSpell and drainSpell.spellID or nil,
        iconSpellID = drainSpell and drainSpell.spellID or nil,
        iconTexture = DEFAULT_SHARD_ICON,
        keepIconColor = true,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = tostring(count),
        badgeColor = badgeColor,
        topBadge = (state.shards.hasSoulBag and state.shards.soulBagTotal > 0)
            and (tostring(state.shards.soulBagUsed) .. "/" .. tostring(state.shards.soulBagTotal))
            or (drainSpell and ("R" .. tostring(drainSpell.rank)) or ""),
        options = (#options > 0) and options or nil,
        onSelectOption = function(opt)
            if type(opt.drainRank) == "number" and cfg then
                cfg.preferredDrainRank = opt.drainRank
                core.RequestRefresh("WARLOCK_DRAIN_RANK")
            elseif type(opt.shardTarget) == "number" and core.ReagentManager and core.ReagentManager.SetItemConfig then
                local lowVal = math.max(1, math.floor(opt.shardTarget * 0.3))
                core.ReagentManager.SetItemConfig(SOUL_SHARD_ID, lowVal, opt.shardTarget, 64)
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_WARLOCK_SHARDS, statusText), statusColor[1], statusColor[2], statusColor[3])
            tooltip:AddLine(L.WARLOCK_TIP_SHARDS_RIGHTCLICK, 0.65, 0.72, 0.82, true)
        end,
    }
end

local function BuildSummonDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local knowsRitual = state.summon.knowsRitual
    local knowsPortal = state.summon.knowsPortal
    local visible = knowsRitual or knowsPortal

    local usePortal = knowsPortal and ((not knowsRitual) or (cfg and cfg.preferredSummon == "PORTAL"))
    local spellID = usePortal and PORTAL_OF_SUMMONING_SPELL_ID or (knowsRitual and RITUAL_OF_SUMMONING_SPELL_ID or nil)
    local neededShards = usePortal and 5 or 1

    local borderState, statusText, statusColor, badgeColor
    if not spellID then
        borderState = "disabled"
        statusText = L.LABEL_NOT_LEARNED
        statusColor = C.muted
        badgeColor = C.muted
    elseif state.shards.count < neededShards then
        borderState = "warn"
        statusText = string.format(L.WARLOCK_SUMMON_NEED_SHARDS, neededShards)
        statusColor = C.warn
        badgeColor = C.warn
    else
        borderState = "normal"
        statusText = string.format(L.WARLOCK_SUMMON_READY, state.shards.count)
        statusColor = C.normal
        badgeColor = C.normal
    end

    local options = {}
    if knowsRitual then
        options[#options + 1] = {
            key = "RITUAL",
            spellID = RITUAL_OF_SUMMONING_SPELL_ID,
            iconSpellID = RITUAL_OF_SUMMONING_SPELL_ID,
            label = L.WARLOCK_SUMMON_RITUAL,
            shortLabel = "SUM",
            badge = "1",
            learned = true,
            selected = not usePortal,
        }
    end
    if knowsPortal then
        options[#options + 1] = {
            key = "PORTAL",
            spellID = PORTAL_OF_SUMMONING_SPELL_ID,
            iconSpellID = PORTAL_OF_SUMMONING_SPELL_ID,
            label = L.WARLOCK_SUMMON_PORTAL,
            shortLabel = "PRT",
            badge = "5",
            learned = true,
            selected = usePortal,
        }
    end

    return {
        key = "summon",
        globalName = "MajordomoBtnWarlockSummon",
        section = "utility",
        label = usePortal and L.WARLOCK_SUMMON_PORTAL or L.LABEL_WARLOCK_SUMMON,
        menuTitle = L.MENU_WARLOCK_SUMMON,
        spellID = spellID,
        iconSpellID = spellID or RITUAL_OF_SUMMONING_SPELL_ID,
        iconTexture = (not spellID) and DEFAULT_SUMMON_ICON or nil,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = tostring(state.shards.count),
        badgeColor = badgeColor,
        topBadge = usePortal and "PRT" or "SUM",
        options = (#options > 1) and options or nil,
        onSelectOption = function(opt)
            if cfg and (opt.key == "RITUAL" or opt.key == "PORTAL") then
                cfg.preferredSummon = opt.key
                core.RequestRefresh("WARLOCK_SUMMON")
            end
        end,
    }
end

local function BuildUtilityDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)

    local options = {}
    if state.utility.knowsBreath then
        options[#options + 1] = {
            key = "breath",
            actionType = "spell",
            spellID = UNENDING_BREATH_SPELL_ID,
            iconSpellID = UNENDING_BREATH_SPELL_ID,
            label = L.WARLOCK_UTIL_BREATH,
            shortLabel = "BRH",
            learned = true,
        }
    end
    if state.utility.bestDetectInvis then
        options[#options + 1] = {
            key = "detect_invis",
            actionType = "spell",
            spellID = state.utility.bestDetectInvis.spellID,
            iconSpellID = state.utility.bestDetectInvis.spellID,
            label = L.WARLOCK_UTIL_DETECT_INVIS,
            shortLabel = "INV",
            learned = true,
        }
    end
    if state.utility.knowsSenseDemons then
        options[#options + 1] = {
            key = "sense_demons",
            actionType = "spell",
            spellID = SENSE_DEMONS_SPELL_ID,
            iconSpellID = SENSE_DEMONS_SPELL_ID,
            label = L.WARLOCK_UTIL_SENSE_DEMONS,
            shortLabel = "SNS",
            learned = true,
        }
    end
    if state.utility.knowsEye then
        options[#options + 1] = {
            key = "eye",
            actionType = "spell",
            spellID = EYE_OF_KILROGG_SPELL_ID,
            iconSpellID = EYE_OF_KILROGG_SPELL_ID,
            label = L.WARLOCK_UTIL_EYE,
            shortLabel = "EYE",
            learned = true,
        }
    end
    if state.utility.bestSpellstone or state.utility.bagSpellstoneID then
        if state.utility.bagSpellstoneID then
            options[#options + 1] = {
                key = "spellstone",
                actionType = "item",
                itemID = state.utility.bagSpellstoneID,
                targetSlot = 16,
                iconSpellID = (state.utility.bestSpellstone and state.utility.bestSpellstone.spellID) or 2362,
                label = string.format(L.WARLOCK_UTIL_USE_STONE, L.WARLOCK_UTIL_SPELLSTONE),
                shortLabel = "SPL",
                badge = "1",
                learned = true,
            }
        else
            options[#options + 1] = {
                key = "spellstone",
                actionType = "spell",
                spellID = state.utility.bestSpellstone.spellID,
                iconSpellID = state.utility.bestSpellstone.spellID,
                label = string.format(L.WARLOCK_UTIL_CREATE_STONE, L.WARLOCK_UTIL_SPELLSTONE),
                shortLabel = "SPL",
                learned = true,
            }
        end
    end
    if state.utility.bestFirestone or state.utility.bagFirestoneID then
        if state.utility.bagFirestoneID then
            options[#options + 1] = {
                key = "firestone",
                actionType = "item",
                itemID = state.utility.bagFirestoneID,
                targetSlot = 16,
                iconSpellID = (state.utility.bestFirestone and state.utility.bestFirestone.spellID) or 6366,
                label = string.format(L.WARLOCK_UTIL_USE_STONE, L.WARLOCK_UTIL_FIRESTONE),
                shortLabel = "FIR",
                badge = "1",
                learned = true,
            }
        else
            options[#options + 1] = {
                key = "firestone",
                actionType = "spell",
                spellID = state.utility.bestFirestone.spellID,
                iconSpellID = state.utility.bestFirestone.spellID,
                label = string.format(L.WARLOCK_UTIL_CREATE_STONE, L.WARLOCK_UTIL_FIRESTONE),
                shortLabel = "FIR",
                learned = true,
            }
        end
    end

    local chosen = options[1]
    if cfg and cfg.preferredUtility then
        for i = 1, #options do
            if options[i].key == cfg.preferredUtility then
                chosen = options[i]
                break
            end
        end
    end
    if chosen then
        chosen.selected = true
    end

    local visible = (#options > 0) and ((not cfg) or (cfg.showUtilityButton ~= false))

    return {
        key = "utility",
        globalName = "MajordomoBtnWarlockUtility",
        section = "utility",
        label = (chosen and chosen.label) or L.LABEL_WARLOCK_UTILITY,
        menuTitle = L.MENU_WARLOCK_UTILITY,
        actionType = (chosen and chosen.actionType) or "spell",
        spellID = chosen and chosen.spellID or nil,
        itemID = chosen and chosen.itemID or nil,
        targetSlot = chosen and chosen.targetSlot or nil,
        iconSpellID = chosen and chosen.iconSpellID or nil,
        iconTexture = (not chosen) and DEFAULT_UTILITY_ICON or nil,
        visible = visible,
        borderState = chosen and "normal" or "disabled",
        statusText = (chosen and chosen.label) or L.LABEL_NOT_LEARNED,
        statusColor = chosen and C.normal or C.muted,
        badge = (chosen and chosen.badge) or "",
        topBadge = (chosen and chosen.shortLabel) or "",
        options = (#options > 1) and options or nil,
        onSelectOption = function(opt)
            if cfg and opt.key then
                cfg.preferredUtility = opt.key
                core.RequestRefresh("WARLOCK_UTILITY")
            end
        end,
    }
end

function warlockModule.GetActionDescriptors(core)
    return {
        BuildArmorDescriptor(core),
        BuildDemonDescriptor(core),
        BuildHealthstoneDescriptor(core),
        BuildSoulstoneDescriptor(core),
        BuildShardsDescriptor(core),
        BuildSummonDescriptor(core),
        BuildUtilityDescriptor(core),
    }
end

-- =============================================================================
-- Summary, Ready Check, Reagents, Trade & Announce
-- =============================================================================

function warlockModule.GetSummaryStatus(core)
    local C = core.ActionUtil.COLORS
    local pet = state.demon.snapshot
    local petAlive = pet and pet.exists and (not pet.dead)

    if state.demon.knownCount > 0 and (not petAlive) and (not state.demon.sacrificeActive) then
        return { text = L.WARLOCK_DEMON_MISSING, color = C.summaryAlert }
    end

    local prefArmor = ResolvePreferredArmorSpell(core)
    if prefArmor then
        local scan = state.armor.activeScan
        if not (scan and scan.active) then
            return { text = string.format("%s: %s", L.LABEL_WARLOCK_ARMOR, L.LABEL_MISSING), color = C.summaryAlert }
        elseif scan.needsRefresh then
            return {
                text = string.format("%s: %s", L.LABEL_WARLOCK_ARMOR, core.FormatDuration(scan.remaining)),
                color = C.warn,
                timer = (type(scan.expirationTime) == "number" and scan.expirationTime > 0)
                    and { expirationTime = scan.expirationTime, prefix = L.LABEL_WARLOCK_ARMOR } or nil,
            }
        end
    end

    if petAlive and state.demon.knowsSoulLink and not state.demon.soulLinkActive then
        return { text = L.WARLOCK_DEMON_SOUL_LINK_MISSING, color = C.warn }
    end

    local reagentAlert = core.ReagentManager and core.ReagentManager.GetSummaryAlert
        and core.ReagentManager.GetSummaryAlert()
    if reagentAlert then
        return reagentAlert
    end

    return { text = L.LABEL_READY, color = C.summaryReady }
end

function warlockModule.GetReadyCheckIssues(core)
    local cfg = GetConfig(core)
    local issues = {}

    if core.PetManager and type(core.PetManager.GetReadyCheckIssues) == "function" and state.demon.knownCount > 0 then
        local petIssues = core.PetManager.GetReadyCheckIssues(core, {
            expectPet = not state.demon.sacrificeActive,
            checkHappiness = false,
            iconID = DEFAULT_DEMON_ICON,
            warnTauntInGroup = (not cfg) or (cfg.warnTauntInGroup ~= false),
            warnCCBreakerInGroup = (not cfg) or (cfg.warnCCBreakerInGroup ~= false),
            warnAggressiveInGroup = (not cfg) or (cfg.warnAggressiveInGroup ~= false),
            warnPassiveInGroup = (not cfg) or (cfg.warnPassiveInGroup ~= false),
        })
        for i = 1, #petIssues do
            issues[#issues + 1] = petIssues[i]
        end
    end

    local pet = state.demon.snapshot
    if pet and pet.exists and (not pet.dead) and state.demon.knowsSoulLink and not state.demon.soulLinkActive then
        issues[#issues + 1] = {
            key = "warlock:soullink",
            text = L.WARLOCK_RC_SOUL_LINK_MISSING,
            severity = "warn",
            iconID = 136160,
        }
    end

    if ((not cfg) or (cfg.warnSoulstoneReadyCheck ~= false))
        and state.soulstone.bestSpell
        and IsInGroupOrInstance(core)
        and (not state.soulstone.activeTarget)
        and ((state.soulstone.cdRemaining or 0) <= 0)
    then
        issues[#issues + 1] = {
            key = "warlock:soulstone",
            text = L.WARLOCK_RC_SS_MISSING,
            severity = "warn",
            iconID = DEFAULT_SS_ICON,
        }
    end

    return issues
end

function warlockModule.GetReagentSpecs(core)
    local needsShards = (state.shards.bestDrain ~= nil)
        or (state.healthstone.bestSpell ~= nil)
        or (state.soulstone.bestSpell ~= nil)
        or (state.demon.knownCount > 1)
        or (state.shards.count > 0)
        or state.shards.hasSoulBag

    local shardSpellIDs = { 697, 712, 691, 698, 437169 }
    for i = 1, #warlockModule.spells.healthstone do
        shardSpellIDs[#shardSpellIDs + 1] = warlockModule.spells.healthstone[i].spellID
    end
    for i = 1, #warlockModule.spells.soulstone do
        shardSpellIDs[#shardSpellIDs + 1] = warlockModule.spells.soulstone[i].spellID
    end

    local defaultShardTarget = (state.shards.hasSoulBag and state.shards.soulBagTotal > 0) and state.shards.soulBagTotal or 10

    return {
        {
            itemID = SOUL_SHARD_ID,
            label = L.REAGENT_NAME_SOUL_SHARD,
            stackSize = 1,
            defaultLow = 3,
            defaultTarget = defaultShardTarget,
            maxLimit = 64,
            learned = needsShards,
            noShop = true, -- Farmed BoP reagent: track stock & Ready Check, never show in AH/Vendor Shopping List
            spellIDs = shardSpellIDs,
        },
        {
            itemID = INFERNAL_STONE_ID,
            label = L.REAGENT_NAME_INFERNAL_STONE,
            stackSize = 5,
            defaultLow = 1,
            defaultTarget = 5,
            learned = state.demon.knowsInferno or core.SpellUtil.IsSpellKnownSafe(INFERNO_SPELL_ID),
            spellIDs = { INFERNO_SPELL_ID },
        },
        {
            itemID = DEMONIC_FIGURINE_ID,
            label = L.REAGENT_NAME_DEMONIC_FIGURINE,
            stackSize = 5,
            defaultLow = 1,
            defaultTarget = 5,
            learned = state.demon.knowsDoom or core.SpellUtil.IsSpellKnownSafe(RITUAL_OF_DOOM_SPELL_ID),
            spellIDs = { RITUAL_OF_DOOM_SPELL_ID },
        },
    }
end

function warlockModule.GetTradeConfig(core)
    return GetConfig(core)
end

function warlockModule.SetAutoTradeEnabled(core, enabled)
    local cfg = GetConfig(core)
    if cfg then
        cfg.autoTradeEnabled = enabled and true or false
    end
end

function warlockModule.GetTradePlan(core, _)
    if not state.healthstone.bestSpell and (state.healthstone.bagCount or 0) <= 0 then
        return {}
    end
    return {
        {
            label = L.LABEL_WARLOCK_HEALTHSTONE,
            amount = 1,
            spellList = warlockModule.spells.healthstone,
        },
    }
end

function warlockModule.GetAnnounceMessage()
    return L.ANNOUNCE_WARLOCK_MESSAGE
end

-- =============================================================================
-- Settings Controls & Slash Commands
-- =============================================================================

function warlockModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    return {
        {
            type = "choice",
            section = L.MODULE_WARLOCK_NAME,
            label = L.WARLOCK_OPT_ARMOR_LABEL,
            options = {
                { id = "AUTO",  label = L.WARLOCK_OPT_ARMOR_AUTO },
                { id = "DEMON", label = L.WARLOCK_ARMOR_DEMON },
                { id = "FEL",   label = L.WARLOCK_ARMOR_FEL },
            },
            get = function()
                return (cfg and cfg.preferredArmor) or "AUTO"
            end,
            set = function(val)
                if cfg then
                    cfg.preferredArmor = val
                    core.RequestRefresh("WARLOCK_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            section = L.MODULE_WARLOCK_NAME,
            label = L.WARLOCK_OPT_DEMON_LABEL,
            options = {
                { id = "IMP",        label = L.WARLOCK_DEMON_IMP },
                { id = "VOIDWALKER", label = L.WARLOCK_DEMON_VOIDWALKER },
                { id = "SUCCUBUS",   label = L.WARLOCK_DEMON_SUCCUBUS },
                { id = "FELHUNTER",  label = L.WARLOCK_DEMON_FELHUNTER },
            },
            get = function()
                return (cfg and cfg.preferredDemon) or "IMP"
            end,
            set = function(val)
                if cfg then
                    cfg.preferredDemon = val
                    core.RequestRefresh("WARLOCK_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_WARLOCK_NAME,
            label = L.WARLOCK_OPT_WARN_TAUNT_GROUP,
            get = function()
                return (not cfg) or (cfg.warnTauntInGroup ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnTauntInGroup = checked and true or false
                    core.RequestRefresh("WARLOCK_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_WARLOCK_NAME,
            label = L.WARLOCK_OPT_WARN_CC_GROUP,
            get = function()
                return (not cfg) or (cfg.warnCCBreakerInGroup ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnCCBreakerInGroup = checked and true or false
                    core.RequestRefresh("WARLOCK_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_WARLOCK_NAME,
            label = L.WARLOCK_OPT_WARN_AGGRO_GROUP,
            get = function()
                return (not cfg) or (cfg.warnAggressiveInGroup ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnAggressiveInGroup = checked and true or false
                    core.RequestRefresh("WARLOCK_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_WARLOCK_NAME,
            label = L.WARLOCK_OPT_WARN_PASSIVE_GROUP,
            get = function()
                return (not cfg) or (cfg.warnPassiveInGroup ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnPassiveInGroup = checked and true or false
                    core.RequestRefresh("WARLOCK_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_WARLOCK_NAME,
            label = L.WARLOCK_OPT_RC_SOULSTONE,
            get = function()
                return (not cfg) or (cfg.warnSoulstoneReadyCheck ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnSoulstoneReadyCheck = checked and true or false
                    core.RequestRefresh("WARLOCK_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_WARLOCK_NAME,
            label = L.WARLOCK_OPT_SHOW_UTILITY,
            get = function()
                return (not cfg) or (cfg.showUtilityButton ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.showUtilityButton = checked and true or false
                    core.RequestRefresh("WARLOCK_SETTINGS")
                end
            end,
        },
    }
end

function warlockModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.preferredArmor = "AUTO"
    cfg.preferredDemon = nil
    cfg.preferredSummon = "RITUAL"
    cfg.preferredUtility = nil
    cfg.preferredDrainRank = nil
    cfg.soulstoneTargetName = nil
    cfg.autoTradeEnabled = true
    cfg.allowGroupTrade = true
    cfg.allowNonGroupTrade = false
    cfg.warnTauntInGroup = true
    cfg.warnCCBreakerInGroup = true
    cfg.warnAggressiveInGroup = true
    cfg.warnPassiveInGroup = true
    cfg.warnSoulstoneReadyCheck = true
    cfg.showUtilityButton = true
    core.RequestRefresh("WARLOCK_RESET")
end

function warlockModule.GetHelpLines()
    return {
        L.HELP_WARLOCK_ARMOR,
        L.HELP_WARLOCK_DEMON,
        L.HELP_WARLOCK_SHARDS,
        L.HELP_WARLOCK_SOULSTONE,
    }
end

function warlockModule.HandleSlashCommand(core, cmd, arg)
    local cfg = GetConfig(core)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))

    if cmd == "armor" then
        if sub == "" and cfg then
            cfg.preferredArmor = (cfg.preferredArmor == "FEL") and "DEMON" or (state.armor.bestFel and "FEL" or "DEMON")
            core.RequestRefresh("WARLOCK_CMD")
            core.Print(string.format("%s: %s", L.LABEL_WARLOCK_ARMOR, cfg.preferredArmor))
            return true
        end
        local map = { auto = "AUTO", demon = "DEMON", fel = "FEL" }
        if map[sub] and cfg then
            cfg.preferredArmor = map[sub]
            core.RequestRefresh("WARLOCK_CMD")
            core.Print(string.format("%s: %s", L.LABEL_WARLOCK_ARMOR, map[sub]))
            return true
        end
        core.Print(L.HELP_WARLOCK_ARMOR)
        return true
    end

    if cmd == "demon" or cmd == "pet" then
        if sub == "taunt" or sub == "torment" then
            if core.PetManager and core.PetManager.ToggleTauntAutocast then
                core.PetManager.ToggleTauntAutocast()
            end
            return true
        end
        local map = {
            imp = "IMP",
            wichtel = "IMP",
            voidwalker = "VOIDWALKER",
            vw = "VOIDWALKER",
            leerwandler = "VOIDWALKER",
            succubus = "SUCCUBUS",
            sukkubus = "SUCCUBUS",
            felhunter = "FELHUNTER",
            fh = "FELHUNTER",
            felguard = "FELGUARD",
            fg = "FELGUARD",
        }
        if map[sub] and cfg then
            cfg.preferredDemon = map[sub]
            core.RequestRefresh("WARLOCK_CMD")
            core.Print(string.format("%s: %s", L.LABEL_WARLOCK_DEMON, L[DEMON_DEFS[map[sub]].labelKey]))
            return true
        end
        core.Print(L.HELP_WARLOCK_DEMON)
        return true
    end

    if cmd == "shards" or cmd == "shard" then
        local num = tonumber(sub)
        if num and num >= 0 and num <= 64 and core.ReagentManager and core.ReagentManager.SetItemConfig then
            local target = math.floor(num)
            local low = (target > 0) and math.max(1, math.floor(target * 0.3)) or 0
            core.ReagentManager.SetItemConfig(SOUL_SHARD_ID, low, target, 64)
            core.Print(string.format(L.WARLOCK_SHARDS_SET_TARGET, target))
            return true
        end
        core.Print(string.format("%s: %d", L.LABEL_WARLOCK_SHARDS, state.shards.count or 0))
        return true
    end

    if cmd == "soulstone" or cmd == "ss" then
        local active = state.soulstone.activeTarget
        if active then
            core.Print(active.isPlayer
                and string.format(L.WARLOCK_SS_ACTIVE_SELF, core.FormatDuration(active.remaining or 0))
                or string.format(L.WARLOCK_SS_ACTIVE_ON, active.name, core.FormatDuration(active.remaining or 0)))
        elseif (state.soulstone.cdRemaining or 0) > 0 then
            core.Print(string.format("%s: %s", L.LABEL_WARLOCK_SOULSTONE, string.format(L.WARLOCK_SS_ON_CD, core.FormatDuration(state.soulstone.cdRemaining))))
        else
            core.Print(string.format("%s: %s", L.LABEL_WARLOCK_SOULSTONE, (state.soulstone.bagCount > 0) and L.WARLOCK_SS_READY_BAG or L.WARLOCK_SS_MISSING))
        end
        return true
    end

    return false
end

ns.RegisterModule("WARLOCK", warlockModule)
