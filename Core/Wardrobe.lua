local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Core Wardrobe Engine (Hybrid C_EquipmentSet + Accessory Layers)
-- =============================================================================
-- Empirically verified in WoW Forever 1.60.1 (Build 71619, 31.12.2026) via
-- ForeverProbe v0.8.0:
--   - C_EquipmentSet.CanUseEquipmentSets() == true (MAX_EQUIPMENT_SETS_PER_PLAYER = 10)
--   - C_EquipmentSet.CreateEquipmentSet / SaveEquipmentSet / UseEquipmentSet /
--     IgnoreSlotForSave / GetItemLocations + EquipmentManager_GetLocationData
--   - C_Item.GetItemStats(itemLink) provides RESISTANCE0..6_NAME & ITEM_MOD_*_SHORT
--   - TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)
--   - IsMounted(), IsSwimming(), IsResting(), IsInInstance() are plain
--   - Character bank tabs via C_Bank.FetchPurchasedBankTabIDs(0)
-- =============================================================================

local Wardrobe = {}
ns.Wardrobe = Wardrobe

local ALL_EQUIP_SLOTS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 }
local COMBAT_EQUIP_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local DEFAULT_WARDROBE_ICON = 132738 -- Chest / Wardrobe icon fallback
local EMPTY_TOKEN = "EMPTY"

Wardrobe.ALL_SLOTS = ALL_EQUIP_SLOTS
Wardrobe.EMPTY_TOKEN = EMPTY_TOKEN

-- Map INVTYPE_* equipLoc strings to candidate inventory slots.
local EQUIP_LOC_SLOTS = {
    INVTYPE_HEAD = { 1 },
    INVTYPE_NECK = { 2 },
    INVTYPE_SHOULDER = { 3 },
    INVTYPE_BODY = { 4 },
    INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 },
    INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 },
    INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 },
    INVTYPE_TABARD = { 19 },
}

-- Known specialty items & enchant IDs for Smart Set Generator (Riding / Fishing / Swimming).
local RIDING_ITEMS = {
    [11122] = 100, -- Carrot on a Stick
    [25653] = 140, -- Riding Crop
    [19120] = 60,  -- Rune of the Guard Captain (fallback unused)
    [32481] = 150, -- Charm of Swift Flight
}
local RIDING_ENCHANTS = {
    [464] = 90, -- Mithril Spurs (Feet)
    [930] = 80, -- Enchant Gloves - Riding Skill (Hands)
}
local FISHING_ITEMS = {
    [19970] = 140, -- Arcanite Fishing Pole
    [19022] = 120, -- Nat Pagle's Extreme Angler FC-5000
    [6367]  = 110, -- Big Iron Fishing Pole
    [12225] = 95,  -- Blump Family Fishing Pole
    [6366]  = 90,  -- Darkwood Fishing Pole
    [6365]  = 80,  -- Strong Fishing Pole
    [6256]  = 60,  -- Fishing Pole
    [19972] = 120, -- Lucky Fishing Hat
    [33820] = 125, -- Weather-Beaten Fishing Hat
    [19969] = 115, -- Nat Pagle's Extreme Angler's Boots
    [19979] = 85,  -- Hook of the Master Angler
}
local FISHING_ENCHANTS = {
    [846]  = 60, -- Fishing +2
    [2603] = 90, -- Eternium Line / Fishing +5
}
local SWIMMING_ITEMS = {
    [7052]  = 120, -- Azure Silk Belt
    [9452]  = 110, -- Hydrocane
    [10506] = 130, -- Deepdive Helmet
    [15867] = 100, -- Prismcharm / Swim helpers
}
local CASTER_CLASSES_FOR_AD = {
    MAGE = true,
    PRIEST = true,
    WARLOCK = true,
}
local ARGENT_DAWN_ITEMS = {
    [13209] = { phys = 155, caster = 145 }, -- Seal of the Dawn (+AP vs Undead)
    [19812] = { phys = 145, caster = 155 }, -- Rune of the Dawn (+Spell Power vs Undead)
    [12846] = { phys = 100, caster = 100 }, -- Argent Dawn Commission
}

-- Classic / Forever instance & zone presets for Zone-triggered Accessory Layers.
-- Users can also add ANY current Forever instance or open-world map via '+ Current Instance/Zone'.
Wardrobe.ZONE_PRESETS = {
    { kind = "instance", id = 329,  name = "Stratholme",          group = "argent" },
    { kind = "instance", id = 289,  name = "Scholomance",         group = "argent" },
    { kind = "instance", id = 533,  name = "Naxxramas",           group = "argent" },
    { kind = "map",      id = 1423, name = "Eastern Plaguelands", group = "argent" },
    { kind = "map",      id = 1422, name = "Western Plaguelands", group = "argent" },
    { kind = "instance", id = 409,  name = "Molten Core",         group = "raid" },
    { kind = "instance", id = 469,  name = "Blackwing Lair",      group = "raid" },
    { kind = "instance", id = 249,  name = "Onyxia's Lair",       group = "raid" },
    { kind = "instance", id = 309,  name = "Zul'Gurub",           group = "raid" },
    { kind = "instance", id = 509,  name = "Ruins of Ahn'Qiraj",  group = "raid" },
    { kind = "instance", id = 531,  name = "Temple of Ahn'Qiraj", group = "raid" },
    { kind = "instance", id = 230,  name = "Blackrock Depths",    group = "dungeon" },
    { kind = "instance", id = 229,  name = "Blackrock Spire",     group = "dungeon" },
    { kind = "instance", id = 429,  name = "Dire Maul",           group = "dungeon" },
}

Wardrobe.DEFAULT_ARGENT_ZONES = {
    { kind = "instance", id = 329, name = "Stratholme" },
    { kind = "instance", id = 289, name = "Scholomance" },
    { kind = "instance", id = 533, name = "Naxxramas" },
}

-- Empirically verified Level 60 WoW Forever 1.60.1 (Build 71619) combat rating conversions
-- via ForeverProbe v0.8.0 (/probe ratings). In-game we call GetCombatRatingBonusForCombatRatingValue
-- live so conversions stay exact at every player level, falling back to these L60 values in tests.
local FOREVER_RATING_INFO = {
    defense   = { crID = 2,  perUnit = 1.0  }, -- CR_DEFENSE_SKILL: 1.0 rating = 1 defense
    dodge     = { crID = 3,  perUnit = 12.0 }, -- CR_DODGE: 12.0 rating = 1% dodge
    parry     = { crID = 4,  perUnit = 15.0 }, -- CR_PARRY: 15.0 rating = 1% parry
    block     = { crID = 5,  perUnit = 5.0  }, -- CR_BLOCK: 5.0 rating = 1% block
    hit       = { crID = 6,  perUnit = 10.0 }, -- CR_HIT_MELEE / RANGED / SPELL: 10.0 rating = 1% hit
    spellHit  = { crID = 8,  perUnit = 10.0 }, -- CR_HIT_SPELL: 10.0 rating = 1% spell hit
    crit      = { crID = 9,  perUnit = 14.0 }, -- CR_CRIT_MELEE / RANGED / SPELL: 14.0 rating = 1% crit
    spellCrit = { crID = 11, perUnit = 14.0 }, -- CR_CRIT_SPELL: 14.0 rating = 1% spell crit
    haste     = { crID = 18, perUnit = 10.0 }, -- CR_HASTE_MELEE / RANGED / SPELL: 10.0 rating = 1% haste
    expertise = { crID = 24, perUnit = 10.0 }, -- CR_EXPERTISE: 10.0 rating = 1% expertise
    armorPen  = { crID = 25, perUnit = 10.0 }, -- CR_ARMOR_PENETRATION: 10.0 rating = 1% armor pen
}

Wardrobe.RATING_INFO = FOREVER_RATING_INFO
Wardrobe.WEIGHT_SOURCE_LABEL = "Forever Defaults"

-- Ordered list of editable stat weight keys shown in the Weights Editor.
Wardrobe.WEIGHT_FIELDS = {
    { key = "str",          labelKey = "WARDROBE_STAT_STR" },
    { key = "agi",          labelKey = "WARDROBE_STAT_AGI" },
    { key = "sta",          labelKey = "WARDROBE_STAT_STA" },
    { key = "int",          labelKey = "WARDROBE_STAT_INT" },
    { key = "spi",          labelKey = "WARDROBE_STAT_SPI" },
    { key = "ap",           labelKey = "WARDROBE_STAT_AP" },
    { key = "sp",           labelKey = "WARDROBE_STAT_SP" },
    { key = "heal",         labelKey = "WARDROBE_STAT_HEAL" },
    { key = "mp5",          labelKey = "WARDROBE_STAT_MP5" },
    { key = "dps",          labelKey = "WARDROBE_STAT_DPS" },
    { key = "hitPct",       labelKey = "WARDROBE_STAT_HIT_PCT" },
    { key = "critPct",      labelKey = "WARDROBE_STAT_CRIT_PCT" },
    { key = "hastePct",     labelKey = "WARDROBE_STAT_HASTE_PCT" },
    { key = "expPct",       labelKey = "WARDROBE_STAT_EXP_PCT" },
    { key = "spellHitPct",  labelKey = "WARDROBE_STAT_SHIT_PCT" },
    { key = "spellCritPct", labelKey = "WARDROBE_STAT_SCRIT_PCT" },
    { key = "arp",          labelKey = "WARDROBE_STAT_ARP" },
    { key = "armor",        labelKey = "WARDROBE_STAT_ARMOR" },
    { key = "def",          labelKey = "WARDROBE_STAT_DEF" },
    { key = "dodgePct",     labelKey = "WARDROBE_STAT_DODGE_PCT" },
    { key = "parryPct",     labelKey = "WARDROBE_STAT_PARRY_PCT" },
    { key = "blockPct",     labelKey = "WARDROBE_STAT_BLOCK_PCT" },
    { key = "blockVal",     labelKey = "WARDROBE_STAT_BLOCK_VAL" },
}

-- Default Level 60 WoW Forever spec stat weights sourced from:
--   https://naowh.gg/forever/stat-weights (Updated 2 December 2026)
-- Per-point stats (str, agi, sta, int, spi, ap, sp, heal, mp5, dps, arp, def, blockVal, armor)
-- and per-1% stats (hitPct, critPct, hastePct, expPct, spellHitPct, spellCritPct, dodgePct, parryPct, blockPct).
-- Note: Tank parryPct defaults equal to dodgePct since WoW Forever items carry Parry Rating (CR_PARRY=15/1%)
-- and every weight can be customized or replaced via Pawn string import in the UI.
Wardrobe.SPEC_PRESETS = {
    -- Warrior
    warrior_prot = {
        id = "warrior_prot", class = "WARRIOR", labelKey = "WARDROBE_SPEC_WARR_PROT",
        icon = 132341, weaponMode = "shield",
        weights = {
            str = 0.65, agi = 0.33, sta = 1.0, ap = 0.28, dps = 4.0, arp = 0.13,
            def = 1.5, blockVal = 0.52, armor = 0.06,
            hitPct = 8.0, critPct = 7.2, hastePct = 3.5, expPct = 22.6,
            dodgePct = 10.0, parryPct = 10.0, blockPct = 4.0,
        },
    },
    warrior_fury = {
        id = "warrior_fury", class = "WARRIOR", labelKey = "WARDROBE_SPEC_WARR_FURY",
        icon = 132155, weaponMode = "dual_or_2h", ohDpsFactor = 0.5,
        weights = {
            str = 1.0, agi = 0.74, sta = 0.1, ap = 0.45, dps = 7.5, arp = 0.2, armor = 0.005,
            hitPct = 13.3, critPct = 14.0, hastePct = 8.8, expPct = 13.6,
        },
    },
    warrior_arms = {
        id = "warrior_arms", class = "WARRIOR", labelKey = "WARDROBE_SPEC_WARR_ARMS",
        icon = 132355, weaponMode = "2h",
        weights = {
            str = 1.0, agi = 0.84, sta = 0.1, ap = 0.45, dps = 8.0, arp = 0.2, armor = 0.005,
            hitPct = 11.2, critPct = 15.1, hastePct = 8.3, expPct = 10.4,
        },
    },
    -- Mage
    mage_frost = {
        id = "mage_frost", class = "MAGE", labelKey = "WARDROBE_SPEC_MAGE_FROST",
        icon = 135846, weaponMode = "caster",
        weights = {
            sta = 0.05, int = 0.16, spi = 0.01, sp = 1.0, mp5 = 0.02, armor = 0.005,
            hastePct = 12.4, spellHitPct = 16.8, spellCritPct = 8.3,
        },
    },
    mage_fire = {
        id = "mage_fire", class = "MAGE", labelKey = "WARDROBE_SPEC_MAGE_FIRE",
        icon = 135812, weaponMode = "caster",
        weights = {
            sta = 0.05, int = 0.35, spi = 0.02, sp = 1.0, mp5 = 0.04, armor = 0.005,
            hastePct = 8.4, spellHitPct = 14.7, spellCritPct = 11.2,
        },
    },
    mage_arcane = {
        id = "mage_arcane", class = "MAGE", labelKey = "WARDROBE_SPEC_MAGE_ARCANE",
        icon = 135932, weaponMode = "caster",
        weights = {
            sta = 0.05, int = 1.0, spi = 0.3, sp = 1.0, mp5 = 0.42, armor = 0.005,
            hastePct = 6.4, spellHitPct = 18.8, spellCritPct = 9.9,
        },
    },
    -- Paladin
    paladin_holy = {
        id = "paladin_holy", class = "PALADIN", labelKey = "WARDROBE_SPEC_PAL_HOLY",
        icon = 135913, weaponMode = "caster_shield",
        weights = {
            sta = 0.05, int = 3.07, spi = 0.86, heal = 1.0, mp5 = 4.09, armor = 0.005,
            hastePct = 19.0, spellCritPct = 23.5,
        },
    },
    paladin_prot = {
        id = "paladin_prot", class = "PALADIN", labelKey = "WARDROBE_SPEC_PAL_PROT",
        icon = 135893, weaponMode = "shield",
        weights = {
            str = 0.45, agi = 0.33, sta = 1.0, int = 0.01, ap = 0.2, dps = 3.0, arp = 0.03,
            sp = 0.79, mp5 = 0.6, def = 1.5, armor = 0.06,
            hitPct = 10.2, critPct = 7.2, hastePct = 3.2, expPct = 15.5,
            spellHitPct = 3.8, spellCritPct = 0.8, dodgePct = 10.0, parryPct = 10.0, blockPct = 2.7,
        },
    },
    paladin_ret = {
        id = "paladin_ret", class = "PALADIN", labelKey = "WARDROBE_SPEC_PAL_RET",
        icon = 135873, weaponMode = "2h",
        weights = {
            str = 1.0, agi = 1.15, sta = 0.1, int = 0.97, ap = 0.42, dps = 8.0, arp = 0.12,
            sp = 1.3, mp5 = 0.3, armor = 0.005,
            hitPct = 12.0, critPct = 20.5, hastePct = 15.3, expPct = 23.8, spellHitPct = 2.0,
        },
    },
    -- Shaman
    shaman_elem = {
        id = "shaman_elem", class = "SHAMAN", labelKey = "WARDROBE_SPEC_SHA_ELEM",
        icon = 136048, weaponMode = "caster_shield",
        weights = {
            sta = 0.05, int = 0.2, spi = 0.1, sp = 1.0, armor = 0.005,
            hastePct = 15.1, spellHitPct = 14.5, spellCritPct = 10.3,
        },
    },
    shaman_enh = {
        id = "shaman_enh", class = "SHAMAN", labelKey = "WARDROBE_SPEC_SHA_ENH",
        icon = 136051, weaponMode = "dual_or_2h", ohDpsFactor = 0.5,
        weights = {
            str = 1.0, agi = 1.0, sta = 0.1, int = 0.92, ap = 0.45, dps = 8.0, arp = 0.22,
            sp = 0.73, mp5 = 0.3, armor = 0.005,
            hitPct = 21.7, critPct = 17.7, hastePct = 11.2, expPct = 21.7,
            spellHitPct = 12.4, spellCritPct = 7.1,
        },
    },
    shaman_resto = {
        id = "shaman_resto", class = "SHAMAN", labelKey = "WARDROBE_SPEC_SHA_RESTO",
        icon = 136052, weaponMode = "caster_shield",
        weights = {
            sta = 0.05, int = 2.02, spi = 0.76, heal = 1.0, mp5 = 2.45, armor = 0.005,
            hastePct = 17.0, spellCritPct = 29.5,
        },
    },
    -- Druid
    druid_balance = {
        id = "druid_balance", class = "DRUID", labelKey = "WARDROBE_SPEC_DRU_BAL",
        icon = 136096, weaponMode = "caster",
        weights = {
            sta = 0.05, int = 0.15, sp = 1.0, mp5 = 0.14, armor = 0.005,
            hastePct = 10.7, spellHitPct = 11.3, spellCritPct = 8.5,
        },
    },
    druid_feral_dps = {
        id = "druid_feral_dps", class = "DRUID", labelKey = "WARDROBE_SPEC_DRU_CAT",
        icon = 132115, weaponMode = "2h",
        weights = {
            str = 0.87, agi = 1.0, sta = 0.1, ap = 0.36, dps = 8.6, arp = 0.12, armor = 0.005,
            hitPct = 7.1, critPct = 11.0, hastePct = 2.7, expPct = 6.8,
        },
    },
    druid_feral_tank = {
        id = "druid_feral_tank", class = "DRUID", labelKey = "WARDROBE_SPEC_DRU_BEAR",
        icon = 132276, weaponMode = "2h",
        weights = {
            str = 1.12, agi = 0.7, sta = 1.0, ap = 0.51, dps = 10.2, arp = 0.19,
            def = 1.2, armor = 0.12,
            hitPct = 19.3, critPct = 13.0, hastePct = 7.9, expPct = 38.2, dodgePct = 12.0,
        },
    },
    druid_resto = {
        id = "druid_resto", class = "DRUID", labelKey = "WARDROBE_SPEC_DRU_RESTO",
        icon = 136041, weaponMode = "caster",
        weights = {
            sta = 0.05, int = 1.74, spi = 0.99, heal = 1.0, mp5 = 2.35, armor = 0.005,
            hastePct = 12.8, spellCritPct = 9.8,
        },
    },
    -- Rogue (Level 60 Forever baseline; editable & Pawn-importable in Weights Editor)
    rogue_assassination = {
        id = "rogue_assassination", class = "ROGUE", labelKey = "WARDROBE_SPEC_ROG_ASSA",
        icon = 132292, weaponMode = "dual_or_2h", ohDpsFactor = 0.5,
        weights = {
            str = 0.48, agi = 1.0, sta = 0.1, ap = 0.48, dps = 7.2, arp = 0.16, armor = 0.005,
            hitPct = 15.0, critPct = 14.5, hastePct = 11.0, expPct = 14.5,
        },
    },
    rogue_combat = {
        id = "rogue_combat", class = "ROGUE", labelKey = "WARDROBE_SPEC_ROG_COMB",
        icon = 132090, weaponMode = "dual_or_2h", ohDpsFactor = 0.5,
        weights = {
            str = 0.5, agi = 1.0, sta = 0.1, ap = 0.48, dps = 8.0, arp = 0.22, armor = 0.005,
            hitPct = 14.5, critPct = 13.5, hastePct = 10.5, expPct = 15.0,
        },
    },
    rogue_subtlety = {
        id = "rogue_subtlety", class = "ROGUE", labelKey = "WARDROBE_SPEC_ROG_SUB",
        icon = 132320, weaponMode = "dual_or_2h", ohDpsFactor = 0.5,
        weights = {
            str = 0.48, agi = 1.0, sta = 0.1, ap = 0.46, dps = 7.6, arp = 0.2, armor = 0.005,
            hitPct = 13.8, critPct = 14.2, hastePct = 9.8, expPct = 14.0,
        },
    },
    -- Hunter (Level 60 Forever baseline; editable & Pawn-importable in Weights Editor)
    hunter_bm = {
        id = "hunter_bm", class = "HUNTER", labelKey = "WARDROBE_SPEC_HNT_BM",
        icon = 132164, weaponMode = "dual_or_2h", ohDpsFactor = 0.25,
        weights = {
            agi = 1.0, sta = 0.1, int = 0.22, ap = 0.44, dps = 6.5, arp = 0.16, mp5 = 0.25, armor = 0.005,
            hitPct = 13.5, critPct = 13.0, hastePct = 10.5,
        },
    },
    hunter_mm = {
        id = "hunter_mm", class = "HUNTER", labelKey = "WARDROBE_SPEC_HNT_MM",
        icon = 132222, weaponMode = "dual_or_2h", ohDpsFactor = 0.25,
        weights = {
            agi = 1.0, sta = 0.1, int = 0.18, ap = 0.45, dps = 7.8, arp = 0.22, mp5 = 0.2, armor = 0.005,
            hitPct = 14.2, critPct = 14.8, hastePct = 9.8,
        },
    },
    hunter_sv = {
        id = "hunter_sv", class = "HUNTER", labelKey = "WARDROBE_SPEC_HNT_SV",
        icon = 132215, weaponMode = "dual_or_2h", ohDpsFactor = 0.35,
        weights = {
            str = 0.25, agi = 1.15, sta = 0.15, int = 0.18, ap = 0.42, dps = 7.2, arp = 0.18, mp5 = 0.2, armor = 0.005,
            hitPct = 13.8, critPct = 14.5, hastePct = 9.5,
        },
    },
    -- Warlock (Level 60 Forever baseline; editable & Pawn-importable in Weights Editor)
    warlock_affliction = {
        id = "warlock_affliction", class = "WARLOCK", labelKey = "WARDROBE_SPEC_WLK_AFF",
        icon = 136145, weaponMode = "caster",
        weights = {
            sta = 0.32, int = 0.30, spi = 0.10, sp = 1.0, shadowSp = 1.0, fireSp = 0.15, mp5 = 0.25, armor = 0.005,
            spellHitPct = 14.0, spellCritPct = 9.2, hastePct = 11.5,
        },
    },
    warlock_demonology = {
        id = "warlock_demonology", class = "WARLOCK", labelKey = "WARDROBE_SPEC_WLK_DEMO",
        icon = 136172, weaponMode = "caster",
        weights = {
            sta = 0.42, int = 0.35, spi = 0.12, sp = 1.0, shadowSp = 0.85, fireSp = 0.35, mp5 = 0.25, armor = 0.005,
            spellHitPct = 13.5, spellCritPct = 10.5, hastePct = 10.8,
        },
    },
    warlock_destruction = {
        id = "warlock_destruction", class = "WARLOCK", labelKey = "WARDROBE_SPEC_WLK_DESTRO",
        icon = 136186, weaponMode = "caster",
        weights = {
            sta = 0.28, int = 0.30, spi = 0.08, sp = 1.0, shadowSp = 0.80, fireSp = 0.80, mp5 = 0.20, armor = 0.005,
            spellHitPct = 14.5, spellCritPct = 12.8, hastePct = 10.5,
        },
    },
    -- Priest (Level 60 Forever baseline; editable & Pawn-importable in Weights Editor)
    priest_discipline = {
        id = "priest_discipline", class = "PRIEST", labelKey = "WARDROBE_SPEC_PRI_DISC",
        icon = 135940, weaponMode = "caster",
        weights = {
            sta = 0.08, int = 2.0, spi = 1.45, heal = 1.0, mp5 = 2.6, armor = 0.005,
            hastePct = 13.5, spellCritPct = 11.5,
        },
    },
    priest_holy = {
        id = "priest_holy", class = "PRIEST", labelKey = "WARDROBE_SPEC_PRI_HOLY",
        icon = 135920, weaponMode = "caster",
        weights = {
            sta = 0.05, int = 1.85, spi = 1.65, heal = 1.0, mp5 = 2.45, armor = 0.005,
            hastePct = 13.0, spellCritPct = 10.8,
        },
    },
    priest_shadow = {
        id = "priest_shadow", class = "PRIEST", labelKey = "WARDROBE_SPEC_PRI_SHADOW",
        icon = 136200, weaponMode = "caster",
        weights = {
            sta = 0.15, int = 0.32, spi = 0.18, sp = 1.0, shadowSp = 1.0, mp5 = 0.35, armor = 0.005,
            spellHitPct = 14.5, spellCritPct = 9.5, hastePct = 11.5,
        },
    },
}

local CLASS_SPEC_ORDER = {
    WARRIOR = { "warrior_prot", "warrior_fury", "warrior_arms" },
    MAGE    = { "mage_frost", "mage_fire", "mage_arcane" },
    PALADIN = { "paladin_holy", "paladin_prot", "paladin_ret" },
    SHAMAN  = { "shaman_elem", "shaman_enh", "shaman_resto" },
    DRUID   = { "druid_feral_tank", "druid_feral_dps", "druid_balance", "druid_resto" },
    ROGUE   = { "rogue_assassination", "rogue_combat", "rogue_subtlety" },
    HUNTER  = { "hunter_bm", "hunter_mm", "hunter_sv" },
    WARLOCK = { "warlock_affliction", "warlock_demonology", "warlock_destruction" },
    PRIEST  = { "priest_discipline", "priest_holy", "priest_shadow" },
}

-- Backward-compatible aliases so generic criterion keys still resolve cleanly.
local LEGACY_CRITERION_ALIAS = {
    tank   = "warrior_prot",
    melee  = "warrior_fury",
    caster = "mage_fire",
    heal   = "paladin_holy",
}

Wardrobe.UTILITY_CRITERIA = {
    { id = "fire_res",    labelKey = "WARDROBE_CRIT_FIRE_RES",   defaultTrigger = "none",  icon = 135824 },
    { id = "nature_res",  labelKey = "WARDROBE_CRIT_NATURE_RES", defaultTrigger = "none",  icon = 136074 },
    { id = "frost_res",   labelKey = "WARDROBE_CRIT_FROST_RES",  defaultTrigger = "none",  icon = 135866 },
    { id = "shadow_res",  labelKey = "WARDROBE_CRIT_SHADOW_RES", defaultTrigger = "none",  icon = 136121 },
    { id = "argent_dawn", labelKey = "WARDROBE_CRIT_ARGENT",     defaultTrigger = "zone",  icon = 133440 },
    { id = "riding",      labelKey = "WARDROBE_CRIT_RIDING",     defaultTrigger = "mount", icon = 132261 },
    { id = "fishing",     labelKey = "WARDROBE_CRIT_FISHING",    defaultTrigger = "none",  icon = 136245 },
    { id = "swimming",    labelKey = "WARDROBE_CRIT_SWIMMING",   defaultTrigger = "swim",  icon = 136112 },
    { id = "ilvl",        labelKey = "WARDROBE_CRIT_ILVL",       defaultTrigger = "none",  icon = 133784 },
}

-- Kept for backward compatibility; UI uses Wardrobe.GetAvailableCriteria().
Wardrobe.CRITERIA = Wardrobe.UTILITY_CRITERIA

Wardrobe.TRIGGERS = { "none", "mount", "swim", "city", "zone" }

local initialized = false
local tooltipHooked = false
local pendingBaseSetID = nil
local pendingLayerOps = {} -- list of { action = "activate"|"deactivate", id = string }
local activeBankJob = nil
local activeSaveJob = nil
local lastMountState = false
local lastSwimState = false
local swimLeftAt = nil
local SWIM_RESTORE_DELAY = 1.0
local lastCityState = false
local lastZoneMatchByLayer = {}
local lastSpecKey = nil
local listeners = {}

local function NotifyChanged(reason)
    for i = 1, #listeners do
        pcall(listeners[i], reason)
    end
    if ns.RequestRefresh then
        ns.RequestRefresh(reason or "WARDROBE")
    end
end

function Wardrobe.RegisterListener(fn)
    if type(fn) == "function" then
        listeners[#listeners + 1] = fn
    end
end

local function GetCharKey()
    local name = (type(UnitName) == "function" and UnitName("player")) or "Player"
    local realm = (type(GetRealmName) == "function" and GetRealmName()) or ""
    if realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

local function GetDB()
    if not ns.db then
        return nil
    end
    if type(ns.db.wardrobe) ~= "table" then
        ns.db.wardrobe = {}
    end
    local wdb = ns.db.wardrobe
    if wdb.enabled == nil then wdb.enabled = true end
    if wdb.showTooltipTags == nil then wdb.showTooltipTags = true end
    if wdb.autoEnabled == nil then wdb.autoEnabled = true end
    if wdb.frozen == nil then wdb.frozen = false end
    if wdb.disableAutoInInstance == nil then wdb.disableAutoInInstance = true end
    if wdb.autoSpecSwitch == nil then wdb.autoSpecSwitch = false end
    if wdb.warnReadyCheck == nil then wdb.warnReadyCheck = true end
    if wdb.protectOnUseTrinkets == nil then wdb.protectOnUseTrinkets = true end
    if type(wdb.perChar) ~= "table" then wdb.perChar = {} end
    if type(wdb.customWeights) ~= "table" then wdb.customWeights = {} end
    return wdb
end

local function GetCharDB()
    local wdb = GetDB()
    if not wdb then
        return nil
    end
    local key = GetCharKey()
    if type(wdb.perChar[key]) ~= "table" then
        wdb.perChar[key] = {
            baseMeta = {},
            layers = {},
            layerOrder = {},
            activeLayers = {},
            autoActivated = {},
            savedSlots = {},
            appliedSlots = {},
            lastBaseSetID = nil,
        }
    end
    local cdb = wdb.perChar[key]
    if type(cdb.baseMeta) ~= "table" then cdb.baseMeta = {} end
    if type(cdb.layers) ~= "table" then cdb.layers = {} end
    if type(cdb.layerOrder) ~= "table" then cdb.layerOrder = {} end
    if type(cdb.activeLayers) ~= "table" then cdb.activeLayers = {} end
    if type(cdb.autoActivated) ~= "table" then cdb.autoActivated = {} end
    if type(cdb.savedSlots) ~= "table" then cdb.savedSlots = {} end
    if type(cdb.appliedSlots) ~= "table" then cdb.appliedSlots = {} end
    return cdb
end

function Wardrobe.GetDB()
    return GetDB()
end

function Wardrobe.GetCharDB()
    return GetCharDB()
end

function Wardrobe.IsEnabled()
    local wdb = GetDB()
    return (not wdb) or (wdb.enabled ~= false)
end

function Wardrobe.SetEnabled(enabled)
    local wdb = GetDB()
    if not wdb then return end
    wdb.enabled = enabled and true or false
    NotifyChanged("WARDROBE_CONFIG")
end

function Wardrobe.IsFrozen()
    local wdb = GetDB()
    return (wdb and wdb.frozen) and true or false
end

function Wardrobe.SetFrozen(frozen)
    local wdb = GetDB()
    if not wdb then return end
    wdb.frozen = frozen and true or false
    NotifyChanged("WARDROBE_FREEZE")
end

function Wardrobe.GetPendingBaseSetID()
    return pendingBaseSetID
end

-- =============================================================================
-- Native C_EquipmentSet Reading & Metadata
-- =============================================================================

function Wardrobe.CanUseBlizzardSets()
    if C_EquipmentSet and type(C_EquipmentSet.CanUseEquipmentSets) == "function" then
        local ok, can = pcall(C_EquipmentSet.CanUseEquipmentSets)
        return ok and can and true or false
    end
    return false
end

function Wardrobe.GetBaseSets()
    local sets = {}
    if not (C_EquipmentSet and type(C_EquipmentSet.GetEquipmentSetIDs) == "function"
        and type(C_EquipmentSet.GetEquipmentSetInfo) == "function")
    then
        return sets
    end

    local cdb = GetCharDB()
    local okIds, ids = pcall(C_EquipmentSet.GetEquipmentSetIDs)
    if not okIds or type(ids) ~= "table" then
        return sets
    end

    for i = 1, #ids do
        local sid = ids[i]
        local okInfo, name, iconFileID, setID, isEquipped, numItems, numEquipped, numInInventory, numLost, numIgnored =
            pcall(C_EquipmentSet.GetEquipmentSetInfo, sid)
        if okInfo and name then
            local inBank = 0
            local itemIDs = {}
            local locations = {}
            if type(C_EquipmentSet.GetItemIDs) == "function" then
                local okIt, rawIds = pcall(C_EquipmentSet.GetItemIDs, sid)
                if okIt and type(rawIds) == "table" then
                    itemIDs = rawIds
                end
            end
            if type(C_EquipmentSet.GetItemLocations) == "function" then
                local okLoc, rawLocs = pcall(C_EquipmentSet.GetItemLocations, sid)
                if okLoc and type(rawLocs) == "table" then
                    locations = rawLocs
                    for slot = 0, 19 do
                        local loc = rawLocs[slot]
                        if type(loc) == "number" and loc >= 0 and type(EquipmentManager_GetLocationData) == "function" then
                            local okU, ld = pcall(EquipmentManager_GetLocationData, loc)
                            if okU and type(ld) == "table" and ld.isBank then
                                inBank = inBank + 1
                            end
                        end
                    end
                end
            end
            -- Also count items cached in our ShoppingList bank cache if lost while bank closed
            if inBank == 0 and (numLost or 0) > 0 and ns.ShoppingList and type(ns.ShoppingList.GetBankCount) == "function" then
                for _, iid in pairs(itemIDs) do
                    if type(iid) == "number" and iid > 0 then
                        local bagCnt = (ns.SpellUtil and ns.SpellUtil.CountItemSafe and ns.SpellUtil.CountItemSafe(iid)) or 0
                        if bagCnt <= 0 and ns.ShoppingList.GetBankCount(iid) > 0 then
                            inBank = inBank + 1
                        end
                    end
                end
            end

            local meta = cdb and cdb.baseMeta and cdb.baseMeta[setID] or nil
            sets[#sets + 1] = {
                setID = setID,
                name = name,
                icon = iconFileID or DEFAULT_WARDROBE_ICON,
                isEquipped = isEquipped and true or false,
                numItems = numItems or 0,
                numEquipped = numEquipped or 0,
                numInBags = numInInventory or 0,
                numInBank = inBank,
                numLost = numLost or 0,
                numIgnored = numIgnored or 0,
                itemIDs = itemIDs,
                locations = locations,
                specKey = meta and meta.specKey or nil,
            }
        end
    end

    table.sort(sets, function(a, b)
        return (a.setID or 0) < (b.setID or 0)
    end)

    return sets
end

function Wardrobe.GetActiveBaseSet()
    local sets = Wardrobe.GetBaseSets()
    for i = 1, #sets do
        if sets[i].isEquipped then
            return sets[i]
        end
    end
    local cdb = GetCharDB()
    if cdb and cdb.lastBaseSetID ~= nil then
        for i = 1, #sets do
            if sets[i].setID == cdb.lastBaseSetID then
                return sets[i]
            end
        end
    end
    return sets[1]
end

function Wardrobe.SetBaseSetSpec(setID, specKey)
    local cdb = GetCharDB()
    if not cdb or type(setID) ~= "number" then
        return
    end
    if type(cdb.baseMeta[setID]) ~= "table" then
        cdb.baseMeta[setID] = {}
    end
    cdb.baseMeta[setID].specKey = (type(specKey) == "string" and specKey ~= "") and specKey or nil
    NotifyChanged("WARDROBE_META")
end

function Wardrobe.DeleteBaseSet(setID)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if type(setID) ~= "number" or not (C_EquipmentSet and type(C_EquipmentSet.DeleteEquipmentSet) == "function") then
        return false
    end
    local setName = tostring(setID)
    local sets = Wardrobe.GetBaseSets()
    for i = 1, #sets do
        if sets[i].setID == setID then
            setName = sets[i].name
            break
        end
    end
    local ok = pcall(C_EquipmentSet.DeleteEquipmentSet, setID)
    if not ok then
        return false
    end
    local cdb = GetCharDB()
    if cdb then
        if cdb.baseMeta then cdb.baseMeta[setID] = nil end
        if cdb.lastBaseSetID == setID then cdb.lastBaseSetID = nil end
    end
    ns.Print(string.format(L.WARDROBE_DELETED_BLIZZ, setName))
    NotifyChanged("WARDROBE_DELETE")
    return true
end

-- Curated WoW icon FileIDs (no copied assets) for the Wardrobe Icon Picker.
Wardrobe.ICON_CATALOG = {
    132341, -- Defensive Shield
    132155, -- Dual Blades / Fury
    132355, -- Arms / Sword
    1322724, -- Protection Shield
    135349, -- 1H Sword
    135328, -- 2H Greatsword
    134955, -- Bastion Shield
    135812, -- Fire
    135846, -- Frost
    135932, -- Arcane
    135913, -- Holy Light
    135893, -- Paladin Shield
    135873, -- Retribution
    136048, -- Lightning / Elemental
    136051, -- Enhancement
    136052, -- Water / Resto
    136096, -- Moon / Balance
    132115, -- Cat / Feral DPS
    132276, -- Bear / Feral Tank
    136041, -- Nature Heal
    135824, -- Fire Res
    136074, -- Nature Res
    135866, -- Frost Res
    136121, -- Shadow Res
    132261, -- Riding / Mount
    136245, -- Fishing
    136112, -- Swimming
    133784, -- Max iLvl / Gear
    132738, -- Wardrobe Chest
    133633, -- Bag / Travel
}

-- Returns unique icon FileIDs starting with icons from the given slot map (or worn gear) + curated catalog.
function Wardrobe.GetIconChoices(slotItems)
    local out = {}
    local seen = {}
    local function Push(iconId)
        if type(iconId) == "number" and iconId > 0 and not seen[iconId] then
            seen[iconId] = true
            out[#out + 1] = iconId
        end
    end

    if type(slotItems) == "table" and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        for i = 1, #ALL_EQUIP_SLOTS do
            local s = ALL_EQUIP_SLOTS[i]
            local iid = slotItems[s]
            if type(iid) == "number" and iid > 0 then
                local ok, _, _, _, _, icon = pcall(C_Item.GetItemInfoInstant, iid)
                if ok then Push(icon) end
            end
        end
    elseif type(GetInventoryItemTexture) == "function" then
        for i = 1, #COMBAT_EQUIP_SLOTS do
            local ok, tex = pcall(GetInventoryItemTexture, "player", COMBAT_EQUIP_SLOTS[i])
            if ok and type(tex) == "number" then Push(tex) end
        end
    end

    for i = 1, #Wardrobe.ICON_CATALOG do
        Push(Wardrobe.ICON_CATALOG[i])
    end
    return out
end

-- =============================================================================
-- Equipping Base Sets & Combat Queue
-- =============================================================================

local function FindFreeSlotInBags(bagList)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
        return nil, nil
    end
    for i = 1, #bagList do
        local bag = bagList[i]
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        local okF, freeSlots, bagType = pcall(C_Container.GetContainerNumFreeSlots or function() return 1, 0 end, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 and okF and (freeSlots or 0) > 0
            and (bagType == nil or bagType == 0)
        then
            for slot = 1, numSlots do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and info == nil then
                    return bag, slot
                end
            end
        end
    end
    return nil, nil
end

local function EquipSingleSlotItem(slot, itemID)
    if itemID == EMPTY_TOKEN then
        if type(PickupInventoryItem) == "function" then
            if type(ClearCursor) == "function" then pcall(ClearCursor) end
            local playerBags = {}
            for b = 0, (NUM_BAG_SLOTS or 4) do
                playerBags[#playerBags + 1] = b
            end
            local freeBag, freeSlot = FindFreeSlotInBags(playerBags)
            if freeBag ~= nil and freeSlot ~= nil and C_Container and type(C_Container.PickupContainerItem) == "function" then
                pcall(PickupInventoryItem, slot)
                pcall(C_Container.PickupContainerItem, freeBag, freeSlot)
                return true
            elseif type(PutItemInBackpack) == "function" then
                pcall(PickupInventoryItem, slot)
                pcall(PutItemInBackpack)
                return true
            end
        end
        return false
    end
    if type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    local curID = (type(GetInventoryItemID) == "function") and GetInventoryItemID("player", slot) or nil
    if curID == itemID then
        return true
    end

    -- Prefer locating the exact bag slot and equipping into the explicit inventory slot (safe for dual rings/trinkets/1H).
    if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo
        and C_Container.PickupContainerItem and type(EquipCursorItem) == "function"
    then
        local maxBag = NUM_BAG_SLOTS or 4
        for bag = 0, maxBag do
            local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
            if okS and type(numSlots) == "number" and numSlots > 0 then
                for bSlot = 1, numSlots do
                    local okI, info = pcall(C_Container.GetContainerItemInfo, bag, bSlot)
                    if okI and type(info) == "table" and info.itemID == itemID and not info.isLocked then
                        if type(ClearCursor) == "function" then pcall(ClearCursor) end
                        local okP = pcall(C_Container.PickupContainerItem, bag, bSlot)
                        if okP then
                            pcall(EquipCursorItem, slot)
                            return true
                        end
                    end
                end
            end
        end
    end

    -- Check sibling paired slot first if the item is already equipped in the opposite hand/ring/trinket slot.
    local siblingSlot = (slot == 16 and 17) or (slot == 17 and 16)
        or (slot == 11 and 12) or (slot == 12 and 11)
        or (slot == 13 and 14) or (slot == 14 and 13) or nil
    if siblingSlot and type(GetInventoryItemID) == "function"
        and type(PickupInventoryItem) == "function" and type(EquipCursorItem) == "function"
    then
        if GetInventoryItemID("player", siblingSlot) == itemID then
            if type(ClearCursor) == "function" then pcall(ClearCursor) end
            pcall(PickupInventoryItem, siblingSlot)
            pcall(EquipCursorItem, slot)
            return true
        end
    end

    if C_Item and type(C_Item.EquipItemByName) == "function" then
        pcall(C_Item.EquipItemByName, itemID, slot)
        return true
    elseif type(EquipItemByName) == "function" then
        pcall(EquipItemByName, itemID, slot)
        return true
    end
    return false
end

local ammoSyncSeq = 0

local function SyncAmmoForEquippedRanged()
    if ns.IsInCombat and ns.IsInCombat() then
        return true
    end
    if ns.AmmoTracker and type(ns.AmmoTracker.GetPrimaryStatus) == "function" then
        local ammo = ns.AmmoTracker.GetPrimaryStatus()
        if not ammo or not ammo.itemID or (ammo.count or 0) <= 0 then
            return true
        end
        if ammo.isEquipped then
            return true
        end
        ns.AmmoTracker.EquipAmmoItem(ammo.itemID)
        return false
    end
    return true
end

local function ScheduleAmmoSync(reason)
    ammoSyncSeq = ammoSyncSeq + 1
    local seq = ammoSyncSeq
    if not (C_Timer and type(C_Timer.After) == "function") then
        SyncAmmoForEquippedRanged()
        NotifyChanged(reason)
        return
    end
    local delays = { 0.15, 0.45, 0.90 }
    local function TryStep(idx)
        C_Timer.After(delays[idx], function()
            if seq ~= ammoSyncSeq then
                return
            end
            local done = SyncAmmoForEquippedRanged()
            NotifyChanged(reason)
            if (not done) and idx < #delays then
                TryStep(idx + 1)
            end
        end)
    end
    TryStep(1)
end

function Wardrobe.EquipBaseSet(setID)
    if type(setID) ~= "number" then
        return false
    end
    if ns.IsInCombat and ns.IsInCombat() then
        pendingBaseSetID = setID
        local sets = Wardrobe.GetBaseSets()
        local setName = tostring(setID)
        for i = 1, #sets do
            if sets[i].setID == setID then
                setName = sets[i].name
                break
            end
        end
        ns.Print(string.format(L.WARDROBE_QUEUED_COMBAT, setName))
        NotifyChanged("WARDROBE_QUEUE")
        return true
    end

    if not (C_EquipmentSet and type(C_EquipmentSet.UseEquipmentSet) == "function") then
        return false
    end

    local cdb = GetCharDB()
    if cdb then
        cdb.activeLayers = {}
        cdb.autoActivated = {}
        cdb.savedSlots = {}
        cdb.appliedSlots = {}
        cdb.lastBaseSetID = setID
    end
    pendingBaseSetID = nil

    local ok, equipped = pcall(C_EquipmentSet.UseEquipmentSet, setID)
    if ok and equipped then
        -- Ammo sync runs asynchronously once the server swaps slot 18 (verified retry sequence).
        ScheduleAmmoSync("WARDROBE_EQUIP")
        NotifyChanged("WARDROBE_EQUIP")
        return true
    end
    return false
end

-- =============================================================================
-- Accessory Layers (with True Undo Stack)
-- =============================================================================

function Wardrobe.GetLayers()
    local cdb = GetCharDB()
    if not cdb then
        return {}
    end
    local out = {}
    local activeSet = {}
    for i = 1, #cdb.activeLayers do
        activeSet[cdb.activeLayers[i]] = true
    end
    for i = 1, #cdb.layerOrder do
        local id = cdb.layerOrder[i]
        local layer = cdb.layers[id]
        if type(layer) == "table" then
            local inBank = 0
            if ns.ShoppingList and type(ns.ShoppingList.GetBankCount) == "function" then
                for slot, iid in pairs(layer.slots or {}) do
                    if type(iid) == "number" and iid > 0 then
                        local wornId = (type(GetInventoryItemID) == "function") and GetInventoryItemID("player", slot) or nil
                        local bagCnt = (ns.SpellUtil and ns.SpellUtil.CountItemSafe and ns.SpellUtil.CountItemSafe(iid)) or 0
                        if wornId ~= iid and bagCnt <= 0 and ns.ShoppingList.GetBankCount(iid) > 0 then
                            inBank = inBank + 1
                        end
                    end
                end
            end
            out[#out + 1] = {
                id = layer.id,
                name = layer.name,
                icon = layer.icon or DEFAULT_WARDROBE_ICON,
                trigger = layer.trigger or "none",
                zones = layer.zones or {},
                slots = layer.slots or {},
                active = activeSet[id] and true or false,
                numInBank = inBank,
            }
        end
    end
    return out
end

function Wardrobe.IsLayerActive(layerId)
    local cdb = GetCharDB()
    if not cdb then return false end
    for i = 1, #cdb.activeLayers do
        if cdb.activeLayers[i] == layerId then
            return true
        end
    end
    return false
end

function Wardrobe.SaveLayer(layerDef)
    local cdb = GetCharDB()
    if not cdb or type(layerDef) ~= "table" or type(layerDef.name) ~= "string" or layerDef.name == "" then
        return nil
    end
    local id = layerDef.id
    if type(id) ~= "string" or id == "" then
        -- Reuse existing layer ID if a layer with the same name already exists (updates cleanly instead of duplicating).
        local targetLower = string.lower(layerDef.name)
        for i = 1, #cdb.layerOrder do
            local existing = cdb.layers[cdb.layerOrder[i]]
            if existing and type(existing.name) == "string" and string.lower(existing.name) == targetLower then
                id = existing.id
                break
            end
        end
    end
    if type(id) ~= "string" or id == "" then
        id = "layer_" .. tostring((type(time) == "function" and time()) or (#cdb.layerOrder + 1)) .. "_" .. tostring(#cdb.layerOrder + 1)
    end
    local prevLayer = cdb.layers[id]
    local cleanSlots = {}
    if type(layerDef.slots) == "table" then
        for slot, val in pairs(layerDef.slots) do
            if type(slot) == "number" and (type(val) == "number" or val == EMPTY_TOKEN) then
                cleanSlots[slot] = val
            end
        end
    end
    local isNew = (prevLayer == nil)
    local cleanZones
    if type(layerDef.zones) == "table" then
        cleanZones = {}
        for i = 1, #layerDef.zones do
            local z = layerDef.zones[i]
            if type(z) == "table" and (z.kind == "instance" or z.kind == "map") and type(z.id) == "number" and z.id > 0 then
                cleanZones[#cleanZones + 1] = { kind = z.kind, id = z.id, name = z.name or tostring(z.id) }
            end
        end
    elseif prevLayer and type(prevLayer.zones) == "table" then
        cleanZones = prevLayer.zones
    else
        cleanZones = {}
    end
    cdb.layers[id] = {
        id = id,
        name = layerDef.name,
        icon = layerDef.icon or (prevLayer and prevLayer.icon) or DEFAULT_WARDROBE_ICON,
        trigger = layerDef.trigger or (prevLayer and prevLayer.trigger) or "none",
        zones = cleanZones,
        slots = cleanSlots,
    }
    if isNew then
        cdb.layerOrder[#cdb.layerOrder + 1] = id
    end
    NotifyChanged("WARDROBE_LAYER_SAVE")
    return id
end

function Wardrobe.SetLayerTrigger(layerId, trigger)
    local cdb = GetCharDB()
    if not cdb or not cdb.layers[layerId] then return end
    cdb.layers[layerId].trigger = trigger or "none"
    NotifyChanged("WARDROBE_LAYER_TRIGGER")
end

function Wardrobe.SetLayerZones(layerId, zones)
    local cdb = GetCharDB()
    if not cdb or not cdb.layers[layerId] then return false end
    local clean = {}
    if type(zones) == "table" then
        for i = 1, #zones do
            local z = zones[i]
            if type(z) == "table" and (z.kind == "instance" or z.kind == "map") and type(z.id) == "number" and z.id > 0 then
                clean[#clean + 1] = { kind = z.kind, id = z.id, name = z.name or tostring(z.id) }
            end
        end
    end
    cdb.layers[layerId].zones = clean
    NotifyChanged("WARDROBE_LAYER_ZONES")
    Wardrobe.EvaluateAutoTriggers()
    return true
end

function Wardrobe.ToggleLayerZone(layerId, zoneRef)
    local cdb = GetCharDB()
    local layer = cdb and cdb.layers[layerId]
    if not (layer and type(zoneRef) == "table" and type(zoneRef.id) == "number") then
        return false
    end
    if type(layer.zones) ~= "table" then
        layer.zones = {}
    end
    for i = #layer.zones, 1, -1 do
        local z = layer.zones[i]
        if z.kind == zoneRef.kind and z.id == zoneRef.id then
            table.remove(layer.zones, i)
            NotifyChanged("WARDROBE_LAYER_ZONES")
            Wardrobe.EvaluateAutoTriggers()
            return false -- removed
        end
    end
    layer.zones[#layer.zones + 1] = {
        kind = zoneRef.kind,
        id = zoneRef.id,
        name = zoneRef.name or tostring(zoneRef.id),
    }
    NotifyChanged("WARDROBE_LAYER_ZONES")
    Wardrobe.EvaluateAutoTriggers()
    return true -- added
end

-- Returns the player's current instance (when inside a dungeon/raid/BG) or open-world uiMapID.
function Wardrobe.GetCurrentZoneRef()
    if type(GetInstanceInfo) == "function" then
        local ok, name, instType, _, _, _, _, _, instID = pcall(GetInstanceInfo)
        if ok and instType and instType ~= "none" and type(instID) == "number" and instID > 0 then
            return {
                kind = "instance",
                id = instID,
                name = (type(name) == "string" and name ~= "") and name or ("Instance #" .. tostring(instID)),
            }
        end
    end
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and type(mapID) == "number" and mapID > 0 then
            local mapName = "Map #" .. tostring(mapID)
            if type(C_Map.GetMapInfo) == "function" then
                local okI, info = pcall(C_Map.GetMapInfo, mapID)
                if okI and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
                    mapName = info.name
                end
            end
            return { kind = "map", id = mapID, name = mapName }
        end
    end
    return nil
end

function Wardrobe.IsZoneListMatched(zones)
    if type(zones) ~= "table" or #zones == 0 then
        return false
    end
    local curInstID = nil
    if type(GetInstanceInfo) == "function" then
        local ok, _, instType, _, _, _, _, _, instID = pcall(GetInstanceInfo)
        if ok and instType and instType ~= "none" and type(instID) == "number" and instID > 0 then
            curInstID = instID
        end
    end
    local curMapID, parentMapID = nil, nil
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local okM, mId = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and type(mId) == "number" and mId > 0 then
            curMapID = mId
            if type(C_Map.GetMapInfo) == "function" then
                local okI, info = pcall(C_Map.GetMapInfo, mId)
                if okI and type(info) == "table" and type(info.parentMapID) == "number" then
                    parentMapID = info.parentMapID
                end
            end
        end
    end

    for i = 1, #zones do
        local z = zones[i]
        if type(z) == "table" then
            if z.kind == "instance" and curInstID and z.id == curInstID then
                return true
            elseif z.kind == "map" and (not curInstID) and curMapID and (z.id == curMapID or z.id == parentMapID) then
                return true
            end
        end
    end
    return false
end

function Wardrobe.DeleteLayer(layerId)
    local cdb = GetCharDB()
    if not cdb or not cdb.layers[layerId] then return false end
    if Wardrobe.IsLayerActive(layerId) and not (ns.IsInCombat and ns.IsInCombat()) then
        Wardrobe.DeactivateLayer(layerId)
    end
    cdb.layers[layerId] = nil
    for i = #cdb.layerOrder, 1, -1 do
        if cdb.layerOrder[i] == layerId then
            table.remove(cdb.layerOrder, i)
        end
    end
    for i = #cdb.activeLayers, 1, -1 do
        if cdb.activeLayers[i] == layerId then
            table.remove(cdb.activeLayers, i)
        end
    end
    NotifyChanged("WARDROBE_LAYER_DELETE")
    return true
end

local function IsItemOnUse(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    if C_Item and type(C_Item.GetItemSpell) == "function" then
        local ok, spellName, spellID = pcall(C_Item.GetItemSpell, itemID)
        if ok and ((type(spellName) == "string" and spellName ~= "") or (type(spellID) == "number" and spellID > 0)) then
            return true
        end
    end
    return false
end

local function IsTwoHandItem(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local ok, _, _, _, equipLoc = pcall(C_Item.GetItemInfoInstant, itemID)
        return ok and equipLoc == "INVTYPE_2HWEAPON"
    end
    return false
end

function Wardrobe.ActivateLayer(layerId, isAuto)
    local wdb = GetDB()
    local cdb = GetCharDB()
    local layer = cdb and cdb.layers[layerId]
    if not layer then
        return false
    end
    if Wardrobe.IsLayerActive(layerId) then
        return true
    end
    if ns.IsInCombat and ns.IsInCombat() then
        pendingLayerOps[#pendingLayerOps + 1] = { action = "activate", id = layerId, isAuto = isAuto and true or false }
        NotifyChanged("WARDROBE_QUEUE")
        return true
    end

    -- On-Use trinket protection guards transient auto-layers (mount/swim/city) against 30s equip CDs.
    -- Explicit dungeon/zone layers (e.g. Argent Dawn in Scholomance/Stratholme) always honor their chosen slot.
    local protectOnUse = isAuto and (layer.trigger ~= "zone") and wdb and (wdb.protectOnUseTrinkets ~= false)
    local rawSlots = layer.slots or {}
    local effectiveSlots = {}

    -- Resolve effective slot targets (with optional On-Use trinket protection on transient auto-swaps).
    for slot, desired in pairs(rawSlots) do
        local targetSlot = slot
        local skip = false
        if protectOnUse and (slot == 13 or slot == 14) and type(desired) == "number" then
            local curID = (type(GetInventoryItemID) == "function") and GetInventoryItemID("player", slot) or nil
            if curID and curID ~= desired and IsItemOnUse(curID) then
                local otherSlot = (slot == 13) and 14 or 13
                if rawSlots[otherSlot] == nil and effectiveSlots[otherSlot] == nil then
                    local otherID = (type(GetInventoryItemID) == "function") and GetInventoryItemID("player", otherSlot) or nil
                    if (not otherID) or (not IsItemOnUse(otherID)) then
                        targetSlot = otherSlot -- smartly dodge On-Use trinket into the passive trinket slot
                    else
                        skip = true -- both trinket slots hold On-Use trinkets -> skip to avoid 30s equip CD
                    end
                else
                    skip = true
                end
            end
        end
        if not skip then
            effectiveSlots[targetSlot] = desired
        end
    end

    -- Never silently mark a layer as active if zero slots can be applied (e.g. all slots skipped by protection).
    if next(effectiveSlots) == nil then
        return false
    end

    -- Snapshot previous worn items only for slots not already saved in the undo stack.
    -- If equipping a 2H weapon (e.g. Fishing Pole / Hydrocane) in slot 16, also snapshot slot 17 (Shield/OH)
    -- so DeactivateLayer restores BOTH mainhand and shield/offhand!
    local applied = {}
    local appliedCount = 0
    if effectiveSlots[16] ~= nil and effectiveSlots[17] == nil and IsTwoHandItem(effectiveSlots[16]) then
        local curOH = (type(GetInventoryItemID) == "function") and GetInventoryItemID("player", 17) or nil
        if curOH then
            if cdb.savedSlots[17] == nil then
                cdb.savedSlots[17] = curOH
            end
            applied[17] = EMPTY_TOKEN
        end
    end

    -- Apply in deterministic slot order (1..19).
    for i = 1, #ALL_EQUIP_SLOTS do
        local slot = ALL_EQUIP_SLOTS[i]
        local desired = effectiveSlots[slot]
        if desired ~= nil then
            local prevItem = (type(GetInventoryItemID) == "function") and GetInventoryItemID("player", slot) or nil
            if EquipSingleSlotItem(slot, desired) then
                if cdb.savedSlots[slot] == nil then
                    cdb.savedSlots[slot] = prevItem or EMPTY_TOKEN
                end
                applied[slot] = desired
                appliedCount = appliedCount + 1
            end
        end
    end

    if appliedCount == 0 then
        return false
    end

    cdb.appliedSlots[layerId] = applied
    cdb.autoActivated[layerId] = isAuto and true or nil
    cdb.activeLayers[#cdb.activeLayers + 1] = layerId

    -- Post-equip verification retry (guards against transient server drops right after instance portals).
    if C_Timer and type(C_Timer.After) == "function" then
        local checkLayerId = layerId
        C_Timer.After(0.35, function()
            if ns.IsInCombat and ns.IsInCombat() then
                return
            end
            if not Wardrobe.IsLayerActive(checkLayerId) then
                return
            end
            local curCdb = GetCharDB()
            local curApplied = curCdb and curCdb.appliedSlots and curCdb.appliedSlots[checkLayerId]
            if type(curApplied) ~= "table" then
                return
            end
            for sIdx = 1, #ALL_EQUIP_SLOTS do
                local s = ALL_EQUIP_SLOTS[sIdx]
                local want = curApplied[s]
                if type(want) == "number" and want > 0 then
                    local curId = (type(GetInventoryItemID) == "function") and GetInventoryItemID("player", s) or nil
                    if curId ~= want then
                        EquipSingleSlotItem(s, want)
                    end
                end
            end
        end)
    end

    NotifyChanged("WARDROBE_LAYER_ON")
    return true
end

function Wardrobe.DeactivateLayer(layerId)
    local cdb = GetCharDB()
    local layer = cdb and cdb.layers[layerId]
    if not layer then
        return false
    end
    if not Wardrobe.IsLayerActive(layerId) then
        return true
    end
    if ns.IsInCombat and ns.IsInCombat() then
        pendingLayerOps[#pendingLayerOps + 1] = { action = "deactivate", id = layerId }
        NotifyChanged("WARDROBE_QUEUE")
        return true
    end

    for i = #cdb.activeLayers, 1, -1 do
        if cdb.activeLayers[i] == layerId then
            table.remove(cdb.activeLayers, i)
        end
    end

    local touched = cdb.appliedSlots[layerId] or layer.slots or {}
    cdb.appliedSlots[layerId] = nil
    cdb.autoActivated[layerId] = nil

    -- Restore in ascending slot order (1..19) so slot 16 (1H weapon) is always equipped BEFORE slot 17 (Shield/OH).
    for sIdx = 1, #ALL_EQUIP_SLOTS do
        local slot = ALL_EQUIP_SLOTS[sIdx]
        if touched[slot] ~= nil then
            local overrideItem = nil
            for i = #cdb.activeLayers, 1, -1 do
                local otherId = cdb.activeLayers[i]
                local otherApplied = cdb.appliedSlots[otherId]
                local otherLayer = cdb.layers[otherId]
                local val = (otherApplied and otherApplied[slot]) or (otherLayer and otherLayer.slots and otherLayer.slots[slot])
                if val ~= nil then
                    overrideItem = val
                    break
                end
            end
            if overrideItem ~= nil then
                EquipSingleSlotItem(slot, overrideItem)
            elseif cdb.savedSlots[slot] ~= nil then
                EquipSingleSlotItem(slot, cdb.savedSlots[slot])
                cdb.savedSlots[slot] = nil
            end
        end
    end

    if #cdb.activeLayers == 0 then
        cdb.savedSlots = {}
        cdb.appliedSlots = {}
        cdb.autoActivated = {}
    end
    NotifyChanged("WARDROBE_LAYER_OFF")
    return true
end

function Wardrobe.ToggleLayer(layerId)
    if Wardrobe.IsLayerActive(layerId) then
        return Wardrobe.DeactivateLayer(layerId)
    end
    return Wardrobe.ActivateLayer(layerId)
end

-- =============================================================================
-- Smart Set Generator (Criteria-Based Auto-Selection)
-- =============================================================================

local function ExtractEnchantID(link)
    if type(link) ~= "string" then
        return 0
    end
    local ench = string.match(link, "item:%d+:(%d*):")
    return tonumber(ench) or 0
end

local function ReadItemStatsSafe(link)
    if type(link) ~= "string" then
        return {}
    end
    if C_Item and type(C_Item.GetItemStats) == "function" then
        local ok, stats = pcall(C_Item.GetItemStats, link)
        if ok and type(stats) == "table" then
            return stats
        end
    end
    return {}
end

local function RatingToPercent(kind, ratingVal)
    if type(ratingVal) ~= "number" or ratingVal == 0 then
        return 0
    end
    local info = FOREVER_RATING_INFO[kind]
    if not info then
        return ratingVal
    end
    if type(GetCombatRatingBonusForCombatRatingValue) == "function" then
        local ok, bonus = pcall(GetCombatRatingBonusForCombatRatingValue, info.crID, ratingVal)
        if ok and type(bonus) == "number" then
            return bonus
        end
    end
    return ratingVal / info.perUnit
end

local function GetRatingPerPercent(kind)
    local info = FOREVER_RATING_INFO[kind]
    if not info then
        return 1.0
    end
    if type(GetCombatRatingBonusForCombatRatingValue) == "function" then
        local ok, bon100 = pcall(GetCombatRatingBonusForCombatRatingValue, info.crID, 100)
        if ok and type(bon100) == "number" and bon100 > 0 then
            return 100 / bon100
        end
    end
    return info.perUnit
end

function Wardrobe.RatingToPercent(kind, ratingVal)
    return RatingToPercent(kind, ratingVal)
end

local function ResolvePreset(criterionId)
    local cid = LEGACY_CRITERION_ALIAS[criterionId] or criterionId
    return Wardrobe.SPEC_PRESETS[cid], cid
end

function Wardrobe.GetAvailableCriteria()
    local list = {}
    local classFile = nil
    if type(UnitClass) == "function" then
        local _, cf = UnitClass("player")
        classFile = cf
    end
    local specIds = (classFile and CLASS_SPEC_ORDER[classFile]) or { "warrior_prot", "warrior_fury", "mage_fire", "paladin_holy" }
    for i = 1, #specIds do
        local p = Wardrobe.SPEC_PRESETS[specIds[i]]
        if p then
            list[#list + 1] = {
                id = p.id,
                labelKey = p.labelKey,
                defaultTrigger = "none",
                icon = p.icon,
                isSpec = true,
            }
        end
    end
    for i = 1, #Wardrobe.UTILITY_CRITERIA do
        list[#list + 1] = Wardrobe.UTILITY_CRITERIA[i]
    end
    return list
end

function Wardrobe.GetCriterionMeta(criterionId)
    local preset = ResolvePreset(criterionId)
    if preset then
        return {
            id = preset.id,
            labelKey = preset.labelKey,
            defaultTrigger = "none",
            icon = preset.icon,
            isSpec = true,
            weaponMode = preset.weaponMode,
        }
    end
    for i = 1, #Wardrobe.UTILITY_CRITERIA do
        if Wardrobe.UTILITY_CRITERIA[i].id == criterionId then
            return Wardrobe.UTILITY_CRITERIA[i]
        end
    end
    return nil
end

function Wardrobe.GetEffectiveWeights(criterionId)
    local preset, resolvedId = ResolvePreset(criterionId)
    if not preset then
        return nil
    end
    local wdb = GetDB()
    local custom = wdb and wdb.customWeights and wdb.customWeights[resolvedId]
    local merged = {}
    for k, v in pairs(preset.weights) do
        merged[k] = v
    end
    local isCustom = false
    if type(custom) == "table" then
        for k, v in pairs(custom) do
            if type(v) == "number" then
                merged[k] = v
                if preset.weights[k] ~= v then
                    isCustom = true
                end
            end
        end
    end
    return {
        id = resolvedId,
        weights = merged,
        defaults = preset.weights,
        isCustom = isCustom,
        source = isCustom and "custom" or Wardrobe.WEIGHT_SOURCE_LABEL,
        preset = preset,
    }
end

function Wardrobe.SetCustomWeight(criterionId, statKey, value)
    local preset, resolvedId = ResolvePreset(criterionId)
    local wdb = GetDB()
    if not (preset and wdb and type(statKey) == "string") then
        return false
    end
    local num = tonumber(value)
    if not num or num < 0 then
        return false
    end
    if type(wdb.customWeights[resolvedId]) ~= "table" then
        wdb.customWeights[resolvedId] = {}
    end
    wdb.customWeights[resolvedId][statKey] = num
    NotifyChanged("WARDROBE_WEIGHTS")
    return true
end

function Wardrobe.ResetCustomWeights(criterionId)
    local preset, resolvedId = ResolvePreset(criterionId)
    local wdb = GetDB()
    if not (preset and wdb) then
        return false
    end
    wdb.customWeights[resolvedId] = nil
    NotifyChanged("WARDROBE_WEIGHTS")
    return true
end

-- Pawn string key mapping -> { targetKey, convertRatingKind (nil = per point; string = multiply by ratingPer1Pct) }.
local PAWN_KEY_MAP = {
    Strength           = { key = "str" },
    Agility            = { key = "agi" },
    Stamina            = { key = "sta" },
    Intellect          = { key = "int" },
    Spirit             = { key = "spi" },
    Ap                 = { key = "ap" },
    AttackPower        = { key = "ap" },
    SpellPower         = { key = "sp" },
    SpellDamage        = { key = "sp" },
    Healing            = { key = "heal" },
    Mp5                = { key = "mp5" },
    Dps                = { key = "dps" },
    MainHandDps        = { key = "dps" },
    ArmorPenetration   = { key = "arp" },
    Armor              = { key = "armor" },
    DefenseRating      = { key = "def" },
    Defense            = { key = "def" },
    BlockValue         = { key = "blockVal" },
    -- Rating-based Pawn keys (per 1 rating -> converted to per 1% using Forever's live rating conversion)
    HitRating          = { key = "hitPct",       ratingKind = "hit" },
    CritRating         = { key = "critPct",      ratingKind = "crit" },
    HasteRating        = { key = "hastePct",     ratingKind = "haste" },
    ExpertiseRating    = { key = "expPct",       ratingKind = "expertise" },
    SpellHitRating     = { key = "spellHitPct",  ratingKind = "spellHit" },
    SpellCritRating    = { key = "spellCritPct", ratingKind = "spellCrit" },
    DodgeRating        = { key = "dodgePct",     ratingKind = "dodge" },
    ParryRating        = { key = "parryPct",     ratingKind = "parry" },
    BlockRating        = { key = "blockPct",     ratingKind = "block" },
    -- Direct percent aliases (e.g. manual shorthand)
    Hit                = { key = "hitPct" },
    Crit               = { key = "critPct" },
    Haste              = { key = "hastePct" },
    Expertise          = { key = "expPct" },
    SpellHit           = { key = "spellHitPct" },
    SpellCrit          = { key = "spellCritPct" },
    Dodge              = { key = "dodgePct" },
    Parry              = { key = "parryPct" },
    Block              = { key = "blockPct" },
}

-- Imports a Pawn v1 string like: ( Pawn: v1: "Fury": Strength=1, HitRating=1.33, CritRating=1.0, ... )
function Wardrobe.ImportPawnString(criterionId, pawnStr)
    local preset, resolvedId = ResolvePreset(criterionId)
    local wdb = GetDB()
    if not (preset and wdb and type(pawnStr) == "string") then
        return false, 0
    end
    local parsed = {}
    local count = 0
    for rawKey, rawVal in string.gmatch(pawnStr, "([%a][%w_]*)%s*=%s*([%-]?%d+%.?%d*)") do
        local mapping = PAWN_KEY_MAP[rawKey]
        local num = tonumber(rawVal)
        if mapping and num and num >= 0 then
            local finalVal = num
            if mapping.ratingKind then
                finalVal = num * GetRatingPerPercent(mapping.ratingKind)
            end
            parsed[mapping.key] = math.floor(finalVal * 1000 + 0.5) / 1000
            count = count + 1
        end
    end
    if count == 0 then
        return false, 0
    end
    -- Zero out unmentioned stats from the default preset so the imported Pawn scale is authoritative.
    local overrides = {}
    for i = 1, #Wardrobe.WEIGHT_FIELDS do
        local fk = Wardrobe.WEIGHT_FIELDS[i].key
        overrides[fk] = parsed[fk] or 0
    end
    wdb.customWeights[resolvedId] = overrides
    NotifyChanged("WARDROBE_WEIGHTS")
    return true, count
end

local function ScoreWithWeights(weights, item, slotHint, ohDpsFactor)
    local stats = item.stats or {}
    local s = 0

    -- Per-point base & power stats
    s = s + (stats.ITEM_MOD_STRENGTH_SHORT or 0) * (weights.str or 0)
    s = s + (stats.ITEM_MOD_AGILITY_SHORT or 0) * (weights.agi or 0)
    s = s + (stats.ITEM_MOD_STAMINA_SHORT or 0) * (weights.sta or 0)
    s = s + (stats.ITEM_MOD_INTELLECT_SHORT or 0) * (weights.int or 0)
    s = s + (stats.ITEM_MOD_SPIRIT_SHORT or 0) * (weights.spi or 0)
    s = s + (stats.ITEM_MOD_ATTACK_POWER_SHORT or 0) * (weights.ap or 0)
    s = s + (stats.RESISTANCE0_NAME or 0) * (weights.armor or 0)
    s = s + (stats.ITEM_MOD_MANA_REGENERATION_SHORT or 0) * (weights.mp5 or 0)
    s = s + (stats.ITEM_MOD_BLOCK_VALUE_SHORT or 0) * (weights.blockVal or 0)
    s = s + (stats.ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT or 0) * (weights.arp or 0)

    -- Defense (CR_DEFENSE_SKILL is 1:1 in Forever)
    local defVal = RatingToPercent("defense", stats.ITEM_MOD_DEFENSE_SKILL_RATING_SHORT or 0)
    s = s + defVal * (weights.def or 0)

    -- Unified Spell Power / Healing without double-counting when both keys exist
    local spVal = stats.ITEM_MOD_SPELL_POWER_SHORT or stats.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT or 0
    local healVal = stats.ITEM_MOD_SPELL_HEALING_DONE_SHORT or stats.ITEM_MOD_SPELL_POWER_SHORT or 0
    s = s + spVal * (weights.sp or 0)
    s = s + healVal * (weights.heal or 0)

    -- Weapon DPS applies only to melee slots (16/17), not ranged stat-sticks (slot 18) for melee/tanks.
    local dpsVal = stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT or 0
    if dpsVal > 0 and (weights.dps or 0) > 0 then
        if slotHint == 16 then
            s = s + dpsVal * weights.dps
        elseif slotHint == 17 then
            s = s + dpsVal * weights.dps * (ohDpsFactor or 0.5)
        end
    end

    -- Combat ratings -> live percent conversion (unified Forever ratings + spell-specific fallback keys)
    local hitRating = (stats.ITEM_MOD_HIT_RATING_SHORT or 0) + (stats.ITEM_MOD_HIT_MELEE_RATING_SHORT or 0)
    local spellHitRating = (stats.ITEM_MOD_HIT_SPELL_RATING_SHORT or 0)
    if spellHitRating == 0 then
        spellHitRating = stats.ITEM_MOD_HIT_RATING_SHORT or 0
    end
    local critRating = (stats.ITEM_MOD_CRIT_RATING_SHORT or 0) + (stats.ITEM_MOD_CRIT_MELEE_RATING_SHORT or 0)
    local spellCritRating = (stats.ITEM_MOD_CRIT_SPELL_RATING_SHORT or 0)
    if spellCritRating == 0 then
        spellCritRating = stats.ITEM_MOD_CRIT_RATING_SHORT or 0
    end
    local hasteRating = (stats.ITEM_MOD_HASTE_RATING_SHORT or 0)
        + (stats.ITEM_MOD_HASTE_MELEE_RATING_SHORT or 0)
        + (stats.ITEM_MOD_HASTE_SPELL_RATING_SHORT or 0)

    s = s + RatingToPercent("hit", hitRating) * (weights.hitPct or 0)
    s = s + RatingToPercent("spellHit", spellHitRating) * (weights.spellHitPct or 0)
    s = s + RatingToPercent("crit", critRating) * (weights.critPct or 0)
    s = s + RatingToPercent("spellCrit", spellCritRating) * (weights.spellCritPct or 0)
    s = s + RatingToPercent("haste", hasteRating) * (weights.hastePct or 0)
    s = s + RatingToPercent("expertise", stats.ITEM_MOD_EXPERTISE_RATING_SHORT or 0) * (weights.expPct or 0)
    s = s + RatingToPercent("dodge", stats.ITEM_MOD_DODGE_RATING_SHORT or 0) * (weights.dodgePct or 0)
    s = s + RatingToPercent("parry", stats.ITEM_MOD_PARRY_RATING_SHORT or 0) * (weights.parryPct or 0)
    s = s + RatingToPercent("block", stats.ITEM_MOD_BLOCK_RATING_SHORT or 0) * (weights.blockPct or 0)

    return s
end

local function ScoreItemForCriterion(criterion, item, slotHint, effectiveWeightInfo)
    local stats = item.stats or {}
    local id = item.itemID
    local ench = item.enchantID or 0

    if criterion == "fire_res" then
        return (stats.RESISTANCE2_NAME or stats.ITEM_MOD_FIRE_RESISTANCE_SHORT or 0)
    elseif criterion == "nature_res" then
        return (stats.RESISTANCE3_NAME or stats.ITEM_MOD_NATURE_RESISTANCE_SHORT or 0)
    elseif criterion == "frost_res" then
        return (stats.RESISTANCE4_NAME or stats.ITEM_MOD_FROST_RESISTANCE_SHORT or 0)
    elseif criterion == "shadow_res" then
        return (stats.RESISTANCE5_NAME or stats.ITEM_MOD_SHADOW_RESISTANCE_SHORT or 0)
    elseif criterion == "riding" then
        return (RIDING_ITEMS[id] or 0) + (RIDING_ENCHANTS[ench] or 0)
    elseif criterion == "fishing" then
        local s = (FISHING_ITEMS[id] or 0) + (FISHING_ENCHANTS[ench] or 0)
        if item.classID == 2 and item.subClassID == 20 then
            s = s + 80 + (item.iLvl or 0)
        end
        return s
    elseif criterion == "swimming" then
        return SWIMMING_ITEMS[id] or 0
    elseif criterion == "argent_dawn" then
        local ad = ARGENT_DAWN_ITEMS[id]
        if not ad then return 0 end
        local classFile = nil
        if type(UnitClass) == "function" then
            local _, cf = UnitClass("player")
            classFile = cf
        end
        return (classFile and CASTER_CLASSES_FOR_AD[classFile]) and ad.caster or ad.phys
    elseif criterion == "ilvl" then
        return item.iLvl or 0
    elseif effectiveWeightInfo then
        return ScoreWithWeights(
            effectiveWeightInfo.weights,
            item,
            slotHint,
            effectiveWeightInfo.preset and effectiveWeightInfo.preset.ohDpsFactor or 0.5
        )
    end
    return 0
end

local function CollectEquippableCandidates()
    local candidates = {}
    local equippedBySlot = {}

    local function AddCandidate(itemID, link, sourceLabel, wornSlot)
        if type(itemID) ~= "number" or itemID <= 0 then
            return nil
        end
        local equipLoc, iconID, classID, subClassID
        if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
            local ok, _, _, _, eq, icon, cId, scId = pcall(C_Item.GetItemInfoInstant, itemID)
            if ok then
                equipLoc, iconID, classID, subClassID = eq, icon, cId, scId
            end
        end
        local targetSlots = equipLoc and EQUIP_LOC_SLOTS[equipLoc] or nil
        if not targetSlots then
            return nil
        end

        local name, iLvl = tostring(itemID), 0
        if C_Item and type(C_Item.GetItemInfo) == "function" then
            local okInfo, itemName, _, _, itemLevel, _, _, _, _, _, infoIcon = pcall(C_Item.GetItemInfo, link or itemID)
            if okInfo then
                if type(itemName) == "string" and itemName ~= "" then name = itemName end
                if type(itemLevel) == "number" then iLvl = itemLevel end
                if infoIcon then iconID = infoIcon end
            end
        end

        local rec = {
            itemID = itemID,
            link = link,
            name = name,
            icon = iconID or DEFAULT_WARDROBE_ICON,
            iLvl = iLvl,
            equipLoc = equipLoc,
            classID = classID,
            subClassID = subClassID,
            targetSlots = targetSlots,
            enchantID = ExtractEnchantID(link),
            stats = ReadItemStatsSafe(link),
            source = sourceLabel,
            wornSlot = wornSlot,
        }
        candidates[#candidates + 1] = rec
        if wornSlot then
            equippedBySlot[wornSlot] = rec
        end
        return rec
    end

    -- 1. Currently equipped items
    if type(GetInventoryItemID) == "function" then
        for i = 1, #COMBAT_EQUIP_SLOTS do
            local slot = COMBAT_EQUIP_SLOTS[i]
            local id = GetInventoryItemID("player", slot)
            local link = (type(GetInventoryItemLink) == "function") and GetInventoryItemLink("player", slot) or nil
            if id then
                AddCandidate(id, link, "equipped", slot)
            end
        end
    end

    -- 2. Bag items
    if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo then
        local maxBag = NUM_BAG_SLOTS or 4
        for bag = 0, maxBag do
            local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
            if okS and type(numSlots) == "number" and numSlots > 0 then
                for slot = 1, numSlots do
                    local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                    if okI and type(info) == "table" and type(info.itemID) == "number" then
                        AddCandidate(info.itemID, info.hyperlink, "bag", nil)
                    end
                end
            end
        end
    end

    return candidates, equippedBySlot
end

-- Generates a ranked equipment proposal for a given criterion without equipping anything yet.
-- Evaluates MH + OH as a combined pair according to the spec's weaponMode (shield / 2h / dual_or_2h / caster).
-- Optional opts.trinketSlot (13 or 14) targets a single trinket slot for single-trinket presets like argent_dawn.
function Wardrobe.BuildProposal(criterion, opts)
    opts = opts or {}
    local effectiveWeights = Wardrobe.GetEffectiveWeights(criterion)
    local weaponMode = (effectiveWeights and effectiveWeights.preset and effectiveWeights.preset.weaponMode) or nil
    local candidates, equippedBySlot = CollectEquippableCandidates()
    local scoredBySlot = {}

    local function CandidateKey(item, idx)
        return item.source .. ":" .. tostring(item.itemID) .. ":" .. tostring(item.link or idx)
    end

    local targetTrinketSlot = (criterion == "argent_dawn")
        and ((opts.trinketSlot == 13) and 13 or 14) or nil

    for i = 1, #candidates do
        local item = candidates[i]
        -- Never propose fishing poles in combat spec presets
        local skipFishing = (effectiveWeights ~= nil) and (item.classID == 2 and item.subClassID == 20)
        if not skipFishing then
            for sIdx = 1, #item.targetSlots do
                local slot = item.targetSlots[sIdx]
                if (not targetTrinketSlot) or (slot == targetTrinketSlot) then
                    local score = ScoreItemForCriterion(criterion, item, slot, effectiveWeights)
                    if score > 0 then
                        if not scoredBySlot[slot] then
                            scoredBySlot[slot] = {}
                        end
                        scoredBySlot[slot][#scoredBySlot[slot] + 1] = {
                            item = item,
                            score = score,
                            key = CandidateKey(item, i),
                        }
                    end
                end
            end
        end
    end

    for _, list in pairs(scoredBySlot) do
        table.sort(list, function(a, b)
            if math.abs(a.score - b.score) > 0.0001 then
                return a.score > b.score
            end
            if a.item.source ~= b.item.source then
                return a.item.source == "equipped"
            end
            return (a.item.iLvl or 0) > (b.item.iLvl or 0)
        end)
    end

    local chosenSlots = {}
    local usedKey = {}
    local totalScore = 0
    local count = 0
    local swapCount = 0

    local function AssignSlot(slot, rec)
        if not rec then return end
        usedKey[rec.key] = true
        local wornItem = equippedBySlot[slot]
        local alreadyEquipped = (wornItem ~= nil and wornItem.itemID == rec.item.itemID)
        local equippedScore = wornItem and ScoreItemForCriterion(criterion, wornItem, slot, effectiveWeights) or 0
        local delta = rec.score - equippedScore
        if not alreadyEquipped then
            swapCount = swapCount + 1
        end
        chosenSlots[slot] = {
            slot = slot,
            itemID = rec.item.itemID,
            link = rec.item.link,
            name = rec.item.name,
            icon = rec.item.icon,
            score = rec.score,
            equippedScore = equippedScore,
            equippedItemID = wornItem and wornItem.itemID or nil,
            delta = delta,
            isEquipped = alreadyEquipped,
            source = rec.item.source,
            wornSlot = rec.item.wornSlot,
            equipLoc = rec.item.equipLoc,
            included = true,
        }
        totalScore = totalScore + rec.score
        count = count + 1
    end

    local function PickBestForSlot(slot, filterFn)
        local list = scoredBySlot[slot]
        if not list then return nil end
        for i = 1, #list do
            local rec = list[i]
            if (not usedKey[rec.key]) and ((not filterFn) or filterFn(rec.item)) then
                return rec
            end
        end
        return nil
    end

    -- Assign symmetric slot pairs (Rings 11/12, Trinkets 13/14) without zero-sum swaps
    -- when the chosen items are already equipped in the opposite slot of the pair.
    local function AssignSymmetricPair(slotA, slotB)
        local first = PickBestForSlot(slotA)
        if first then usedKey[first.key] = true end
        local second = PickBestForSlot(slotB)
        if first then usedKey[first.key] = nil end
        if not first and not second then return end
        if first and not second then
            local wornB = equippedBySlot[slotB]
            if wornB and wornB.itemID == first.item.itemID then
                AssignSlot(slotB, first)
            else
                AssignSlot(slotA, first)
            end
            return
        end
        if second and not first then
            AssignSlot(slotB, second)
            return
        end
        local wornA = equippedBySlot[slotA]
        local wornB = equippedBySlot[slotB]
        local keepDirect = ((wornA and wornA.itemID == first.item.itemID) and 1 or 0)
            + ((wornB and wornB.itemID == second.item.itemID) and 1 or 0)
        local keepSwapped = ((wornA and wornA.itemID == second.item.itemID) and 1 or 0)
            + ((wornB and wornB.itemID == first.item.itemID) and 1 or 0)
        if keepSwapped > keepDirect then
            AssignSlot(slotA, second)
            AssignSlot(slotB, first)
        else
            AssignSlot(slotA, first)
            AssignSlot(slotB, second)
        end
    end

    -- 1. All non-weapon slots (armor, jewelry, trinkets, cloak, ranged)
    for i = 1, #COMBAT_EQUIP_SLOTS do
        local slot = COMBAT_EQUIP_SLOTS[i]
        if slot == 11 then
            AssignSymmetricPair(11, 12)
        elseif slot == 13 then
            if targetTrinketSlot then
                AssignSlot(targetTrinketSlot, PickBestForSlot(targetTrinketSlot))
            else
                AssignSymmetricPair(13, 14)
            end
        elseif slot ~= 12 and slot ~= 14 and slot ~= 16 and slot ~= 17 then
            AssignSlot(slot, PickBestForSlot(slot))
        end
    end

    -- 2. Weapon pair selection (Slots 16 + 17 evaluated together!)
    local mhList = scoredBySlot[16] or {}
    local ohList = scoredBySlot[17] or {}

    local function BestMatching(list, pred, excludeKey)
        for i = 1, #list do
            local rec = list[i]
            if rec.key ~= excludeKey and pred(rec.item) then
                return rec
            end
        end
        return nil
    end

    local function IsOneHandMH(it) return it.equipLoc == "INVTYPE_WEAPON" or it.equipLoc == "INVTYPE_WEAPONMAINHAND" end
    local function IsOneHandOH(it) return it.equipLoc == "INVTYPE_WEAPON" or it.equipLoc == "INVTYPE_WEAPONOFFHAND" end
    local function IsTwoHand(it) return it.equipLoc == "INVTYPE_2HWEAPON" end
    local function IsShield(it) return it.equipLoc == "INVTYPE_SHIELD" end
    local function IsHoldable(it) return it.equipLoc == "INVTYPE_HOLDABLE" end

    if weaponMode == "shield" then
        local mh1h = BestMatching(mhList, IsOneHandMH)
        local shield = BestMatching(ohList, IsShield, mh1h and mh1h.key)
        if mh1h then AssignSlot(16, mh1h) end
        if shield then AssignSlot(17, shield) end
    elseif weaponMode == "2h" then
        local twoH = BestMatching(mhList, IsTwoHand)
        if twoH then
            AssignSlot(16, twoH)
        else
            local mh1h = BestMatching(mhList, IsOneHandMH)
            local oh1h = BestMatching(ohList, IsOneHandOH, mh1h and mh1h.key)
            if mh1h then AssignSlot(16, mh1h) end
            if oh1h then AssignSlot(17, oh1h) end
        end
    elseif weaponMode == "dual_or_2h" then
        local twoH = BestMatching(mhList, IsTwoHand)
        local twoHScore = twoH and twoH.score or -1

        local bestMH, bestOH, bestDWScore = nil, nil, -1
        for i = 1, #mhList do
            local mh = mhList[i]
            if IsOneHandMH(mh.item) then
                local oh = BestMatching(ohList, IsOneHandOH, mh.key)
                local pairScore = mh.score + (oh and oh.score or 0)
                if pairScore > bestDWScore then
                    bestDWScore = pairScore
                    bestMH, bestOH = mh, oh
                end
            end
        end

        if twoH and twoHScore >= bestDWScore then
            AssignSlot(16, twoH)
        else
            if bestMH then AssignSlot(16, bestMH) end
            if bestOH then AssignSlot(17, bestOH) end
        end
    elseif weaponMode == "caster" or weaponMode == "caster_shield" then
        local allowShield = (weaponMode == "caster_shield")
        local twoH = BestMatching(mhList, IsTwoHand)
        local twoHScore = twoH and twoH.score or -1
        local mh1h = BestMatching(mhList, IsOneHandMH)
        local ohCaster = BestMatching(ohList, function(it)
            return IsHoldable(it) or (allowShield and IsShield(it))
        end, mh1h and mh1h.key)
        local pairScore = (mh1h and mh1h.score or 0) + (ohCaster and ohCaster.score or 0)
        if twoH and twoHScore >= pairScore then
            AssignSlot(16, twoH)
        else
            if mh1h then AssignSlot(16, mh1h) end
            if ohCaster then AssignSlot(17, ohCaster) end
        end
    else
        -- Utility criteria (e.g. Fire Res, Fishing, iLvl): pick best MH, then OH unless MH is 2H
        local mh = PickBestForSlot(16)
        if mh then AssignSlot(16, mh) end
        if not (chosenSlots[16] and chosenSlots[16].equipLoc == "INVTYPE_2HWEAPON") then
            AssignSlot(17, PickBestForSlot(17))
        end
    end

    return {
        criterion = criterion,
        slots = chosenSlots,
        totalScore = math.floor(totalScore + 0.5),
        itemCount = count,
        swapCount = swapCount,
        weightInfo = effectiveWeights,
    }
end

-- Saves a chosen slot map (e.g. from Smart Generator or Slot Editor) as a NATIVE Blizzard C_EquipmentSet!
-- Temporarily equips selected items out of combat, marks omitted slots as ignored, saves natively,
-- and optionally restores the previously active Blizzard set.
function Wardrobe.SaveAsBlizzardSet(name, icon, slotItems, restorePrevious, onDone)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not (C_EquipmentSet and type(C_EquipmentSet.CreateEquipmentSet) == "function") then
        return false
    end
    if type(name) ~= "string" or name == "" then
        return false
    end
    if activeSaveJob then
        return false
    end

    local prevSet = Wardrobe.GetActiveBaseSet()
    local prevSetID = prevSet and prevSet.setID or nil
    local existingID = (type(C_EquipmentSet.GetEquipmentSetID) == "function")
        and C_EquipmentSet.GetEquipmentSetID(name) or nil

    -- Check Blizzard set limit for new sets
    local maxSets = (type(MAX_EQUIPMENT_SETS_PER_PLAYER) == "number") and MAX_EQUIPMENT_SETS_PER_PLAYER or 10
    if (not existingID) and type(C_EquipmentSet.GetNumEquipmentSets) == "function" then
        local okN, curN = pcall(C_EquipmentSet.GetNumEquipmentSets)
        if okN and type(curN) == "number" and curN >= maxSets then
            ns.Print(string.format(L.WARDROBE_BLIZZ_LIMIT, maxSets))
            return false
        end
    end

    activeSaveJob = true

    -- 1. Equip chosen slot items in deterministic slot order (16 before 17 for OH->MH moves)
    if type(slotItems) == "table" then
        for i = 1, #ALL_EQUIP_SLOTS do
            local slot = ALL_EQUIP_SLOTS[i]
            local itemID = slotItems[slot]
            if itemID ~= nil then
                EquipSingleSlotItem(slot, itemID)
            end
        end
    end

    local function FinalizeSave()
        activeSaveJob = nil
        if ns.IsInCombat and ns.IsInCombat() then
            ns.Print(L.COMBAT_BLOCKED)
            return
        end
        if type(C_EquipmentSet.ClearIgnoredSlotsForSave) == "function" then
            pcall(C_EquipmentSet.ClearIgnoredSlotsForSave)
        end
        if type(C_EquipmentSet.IgnoreSlotForSave) == "function" then
            for i = 1, #ALL_EQUIP_SLOTS do
                local s = ALL_EQUIP_SLOTS[i]
                if slotItems[s] == nil then
                    pcall(C_EquipmentSet.IgnoreSlotForSave, s)
                end
            end
        end

        local iconArg = icon or DEFAULT_WARDROBE_ICON
        if existingID and type(C_EquipmentSet.SaveEquipmentSet) == "function" then
            pcall(C_EquipmentSet.SaveEquipmentSet, existingID, iconArg)
        else
            pcall(C_EquipmentSet.CreateEquipmentSet, name, iconArg)
        end
        if type(C_EquipmentSet.ClearIgnoredSlotsForSave) == "function" then
            pcall(C_EquipmentSet.ClearIgnoredSlotsForSave)
        end

        ns.Print(string.format(L.WARDROBE_SAVED_BLIZZ, name))

        if restorePrevious and prevSetID ~= nil and prevSetID ~= existingID then
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.25, function()
                    if not (ns.IsInCombat and ns.IsInCombat()) then
                        pcall(C_EquipmentSet.UseEquipmentSet, prevSetID)
                    end
                    NotifyChanged("WARDROBE_SAVE_DONE")
                    if type(onDone) == "function" then onDone(true) end
                end)
                return
            else
                pcall(C_EquipmentSet.UseEquipmentSet, prevSetID)
            end
        end

        NotifyChanged("WARDROBE_SAVE_DONE")
        if type(onDone) == "function" then onDone(true) end
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.25, FinalizeSave)
    else
        FinalizeSave()
    end
    return true
end

-- =============================================================================
-- Upgrade Assistant & Ready-Check Guard
-- =============================================================================

-- Detects if the player manually swapped 1-3 items compared to their last active Blizzard base set.
function Wardrobe.DetectUpgradeDiff()
    local cdb = GetCharDB()
    if not cdb or #cdb.activeLayers > 0 then
        return nil -- ignore while accessory layers are active
    end
    local sets = Wardrobe.GetBaseSets()
    if #sets == 0 then return nil end

    local target = nil
    if cdb.lastBaseSetID ~= nil then
        for i = 1, #sets do
            if sets[i].setID == cdb.lastBaseSetID then
                target = sets[i]
                break
            end
        end
    end
    if not target or target.isEquipped then
        return nil
    end

    -- Count slot differences between currently equipped gear and target set
    local changedSlots = {}
    if type(GetInventoryItemID) == "function" then
        for slot, savedID in pairs(target.itemIDs or {}) do
            if type(slot) == "number" and slot >= 1 and slot <= 18 and type(savedID) == "number" and savedID > 0 then
                local curID = GetInventoryItemID("player", slot)
                if curID and curID ~= savedID then
                    changedSlots[#changedSlots + 1] = { slot = slot, oldID = savedID, newID = curID }
                end
            end
        end
    end

    if #changedSlots >= 1 and #changedSlots <= 3 then
        return {
            setID = target.setID,
            setName = target.name,
            icon = target.icon,
            changedCount = #changedSlots,
            changes = changedSlots,
        }
    end
    return nil
end

function Wardrobe.AcceptUpgradeIntoBaseSet(setID)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not (C_EquipmentSet and type(C_EquipmentSet.SaveEquipmentSet) == "function") then
        return false
    end
    local ok = pcall(C_EquipmentSet.SaveEquipmentSet, setID)
    if ok then
        NotifyChanged("WARDROBE_UPGRADE_SAVED")
        return true
    end
    return false
end

local function GetPlayerSpecState()
    local specKey = nil
    if ns.SpecInspector and type(ns.SpecInspector.GetUnitSpec) == "function" then
        local okS, sp = pcall(ns.SpecInspector.GetUnitSpec, "player")
        if okS then
            if type(sp) == "string" and sp ~= "" then
                specKey = sp
            elseif type(sp) == "table" and type(sp.specKey) == "string" and sp.specKey ~= "" then
                specKey = sp.specKey
            end
        end
    end
    local groupKey = nil
    if C_SpecializationInfo and type(C_SpecializationInfo.GetActiveSpecGroup) == "function" then
        local okG, grp = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if okG and type(grp) == "number" and grp >= 1 then
            groupKey = "spec" .. tostring(grp)
        end
    end
    return specKey, groupKey
end

local function DoesSetMatchPlayerSpec(setSpecKey, playerSpecKey, playerGroupKey)
    if type(setSpecKey) ~= "string" or setSpecKey == "" then
        return false
    end
    if setSpecKey == "spec1" or setSpecKey == "spec2" then
        return playerGroupKey ~= nil and setSpecKey == playerGroupKey
    end
    return playerSpecKey ~= nil and setSpecKey == playerSpecKey
end

function Wardrobe.GetReadyCheckIssues()
    local wdb = GetDB()
    if not (wdb and wdb.warnReadyCheck ~= false) then
        return {}
    end
    local issues = {}

    -- 1. Active non-combat accessory layer warning ("Carrot on a Stick" / Fishing Pole guard!)
    -- Targeted Zone/Instance layers (e.g. Argent Dawn in Stratholme/Scholomance) are intentional when matched.
    local layers = Wardrobe.GetLayers()
    for i = 1, #layers do
        local l = layers[i]
        if l.active then
            local intentionalZone = (l.trigger == "zone") and Wardrobe.IsZoneListMatched(l.zones)
            if not intentionalZone then
                issues[#issues + 1] = {
                    key = "wardrobe:layer:" .. l.id,
                    text = string.format(L.WARDROBE_RC_LAYER_ACTIVE, l.name),
                    severity = "alert",
                    iconID = l.icon,
                }
            end
        end
    end

    -- 2. Talent spec / Dual-Spec slot vs. equipped base set mismatch
    local activeSpec, activeGroup = GetPlayerSpecState()
    if activeSpec or activeGroup then
        local sets = Wardrobe.GetBaseSets()
        local expectedSet = nil
        for i = 1, #sets do
            if DoesSetMatchPlayerSpec(sets[i].specKey, activeSpec, activeGroup) then
                expectedSet = sets[i]
                break
            end
        end
        if expectedSet and (not expectedSet.isEquipped) then
            issues[#issues + 1] = {
                key = "wardrobe:spec_mismatch",
                text = string.format(L.WARDROBE_RC_SPEC_MISMATCH, expectedSet.name),
                severity = "warn",
                iconID = expectedSet.icon,
            }
        end
    end

    return issues
end

-- =============================================================================
-- Context Auto-Triggers (Mount / Swim / City / Dual-Spec — NO Stance Swaps!)
-- =============================================================================

local function IsInventoryReady()
    if type(GetInventoryItemID) ~= "function" then
        return true
    end
    for i = 1, #COMBAT_EQUIP_SLOTS do
        if GetInventoryItemID("player", COMBAT_EQUIP_SLOTS[i]) ~= nil then
            return true
        end
    end
    return false
end

function Wardrobe.EvaluateAutoTriggers()
    local wdb = GetDB()
    if not (wdb and wdb.autoEnabled and (not wdb.frozen)) then
        return
    end
    if ns.IsInCombat and ns.IsInCombat() then
        return
    end
    -- Skip during loading-screen frames where inventory slots are not populated yet
    -- (prevents saving bogus EMPTY_TOKEN undo entries and dropped swaps on instance entry).
    if not IsInventoryReady() then
        return
    end

    local cdb = GetCharDB()
    local autoMap = (cdb and cdb.autoActivated) or {}

    local inInstance = false
    if type(IsInInstance) == "function" then
        local okI, inst = pcall(IsInInstance)
        inInstance = (okI and inst) and true or false
    end
    local allowWorldLayers = (not wdb.disableAutoInInstance) or (not inInstance)

    local now = (type(GetTime) == "function") and GetTime() or 0
    local mounted = (type(IsMounted) == "function" and IsMounted()) and true or false
    local swimming = (type(IsSwimming) == "function" and IsSwimming()) and true or false
    local inCity = (type(IsResting) == "function" and IsResting()) and true or false

    if swimming then
        swimLeftAt = nil
    elseif (lastSwimState or swimLeftAt ~= nil) and (not mounted) and allowWorldLayers then
        if not swimLeftAt then
            swimLeftAt = now
        end
    else
        swimLeftAt = nil
    end
    local swimDeactivateReady = (not swimming)
        and (mounted or (not allowWorldLayers) or (swimLeftAt ~= nil and (now - swimLeftAt) >= SWIM_RESTORE_DELAY))

    local layers = Wardrobe.GetLayers()
    local zoneMatched = {}
    for i = 1, #layers do
        if layers[i].trigger == "zone" then
            zoneMatched[layers[i].id] = Wardrobe.IsZoneListMatched(layers[i].zones)
        end
    end

    -- Phase 1: Deactivate expired layers FIRST (e.g. dismounting Riding on instance entry before activating Argent Dawn).
    local anySwimDeactivated = false
    for i = 1, #layers do
        local l = layers[i]
        if l.active then
            local wasAuto = autoMap[l.id] and true or false
            if l.trigger == "mount" then
                if ((not mounted) or (not allowWorldLayers)) and (lastMountState or wasAuto or (not allowWorldLayers)) then
                    Wardrobe.DeactivateLayer(l.id)
                end
            elseif l.trigger == "swim" then
                if swimDeactivateReady and (lastSwimState or swimLeftAt ~= nil or wasAuto or (not allowWorldLayers)) then
                    Wardrobe.DeactivateLayer(l.id)
                    anySwimDeactivated = true
                end
            elseif l.trigger == "city" then
                if ((not inCity) or (not allowWorldLayers)) and (lastCityState or wasAuto or (not allowWorldLayers)) then
                    Wardrobe.DeactivateLayer(l.id)
                end
            elseif l.trigger == "zone" then
                if (not zoneMatched[l.id]) and (lastZoneMatchByLayer[l.id] or wasAuto) then
                    Wardrobe.DeactivateLayer(l.id)
                end
            end
        end
    end
    if anySwimDeactivated then
        swimLeftAt = nil
    end

    -- Phase 2: Activate newly matched layers AFTER old slots have been cleanly restored.
    for i = 1, #layers do
        local l = layers[i]
        if not l.active then
            if l.trigger == "mount" and allowWorldLayers and mounted then
                Wardrobe.ActivateLayer(l.id, true)
            elseif l.trigger == "swim" and allowWorldLayers and swimming and (not mounted) then
                Wardrobe.ActivateLayer(l.id, true)
            elseif l.trigger == "city" and allowWorldLayers and inCity and (not mounted) then
                Wardrobe.ActivateLayer(l.id, true)
            elseif l.trigger == "zone" and zoneMatched[l.id] then
                -- Targeted dungeon/zone layers intentionally ignore disableAutoInInstance so e.g. Argent Dawn
                -- activates inside Stratholme/Scholomance and restores previous gear on exit!
                Wardrobe.ActivateLayer(l.id, true)
            end
        end
        if l.trigger == "zone" then
            lastZoneMatchByLayer[l.id] = zoneMatched[l.id]
        end
    end

    lastMountState = mounted
    lastSwimState = swimming
    lastCityState = inCity

    -- Optional Dual-Spec auto-switch (supports both talent-tree spec keys like "fury"/"protection"
    -- AND Dual-Spec slot keys "spec1" (Primary) / "spec2" (Secondary)!).
    local curSpecKey, curGroupKey = GetPlayerSpecState()
    local curSig = (curSpecKey or "") .. "|" .. (curGroupKey or "")
    if curSig ~= "|" then
        if wdb.autoSpecSwitch and lastSpecKey and curSig ~= lastSpecKey then
            local sets = Wardrobe.GetBaseSets()
            -- Prefer exact Primary/Secondary slot match if configured, otherwise talent-tree spec match.
            local matchedSet = nil
            for i = 1, #sets do
                if sets[i].specKey == curGroupKey and curGroupKey ~= nil then
                    matchedSet = sets[i]
                    break
                end
            end
            if not matchedSet then
                for i = 1, #sets do
                    if DoesSetMatchPlayerSpec(sets[i].specKey, curSpecKey, curGroupKey) then
                        matchedSet = sets[i]
                        break
                    end
                end
            end
            if matchedSet and (not matchedSet.isEquipped) then
                Wardrobe.EquipBaseSet(matchedSet.setID)
            end
        end
        lastSpecKey = curSig
    end
end

-- =============================================================================
-- Bank Butler (Withdraw a Set / Deposit Unused Sets Safely)
-- =============================================================================

local function RunBankMoveOps(ops, doneMsgFmt)
    if activeBankJob or #ops == 0 then
        return false
    end
    local job = { index = 1, ops = ops, moved = 0 }
    activeBankJob = job

    local function Finish()
        activeBankJob = nil
        if job.moved > 0 then
            ns.Print(string.format(doneMsgFmt, job.moved))
        end
        if ns.ShoppingList and ns.ShoppingList.ScanOpenBank then
            ns.ShoppingList.ScanOpenBank()
        end
        NotifyChanged("WARDROBE_BANK_DONE")
    end

    local function Step()
        if activeBankJob ~= job or (ns.IsInCombat and ns.IsInCombat())
            or not (ns.ShoppingList and ns.ShoppingList.IsBankOpen and ns.ShoppingList.IsBankOpen())
        then
            Finish()
            return
        end
        local op = job.ops[job.index]
        if not op then
            Finish()
            return
        end
        if type(ClearCursor) == "function" then pcall(ClearCursor) end
        local dstBag, dstSlot = FindFreeSlotInBags(op.targetBags)
        if dstBag ~= nil and dstSlot ~= nil then
            local okP = pcall(C_Container.PickupContainerItem, op.srcBag, op.srcSlot)
            if okP then
                local okPut = pcall(C_Container.PickupContainerItem, dstBag, dstSlot)
                if okPut then
                    job.moved = job.moved + 1
                end
            end
        end
        job.index = job.index + 1
        if job.index <= #job.ops then
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.14, Step)
            else
                Step()
            end
        else
            Finish()
        end
    end

    Step()
    return true
end

local function WithdrawItemsFromBank(itemIDs)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not (ns.ShoppingList and ns.ShoppingList.IsBankOpen and ns.ShoppingList.IsBankOpen()) then
        ns.Print(L.SHOP_BANK_NOT_OPEN)
        return false
    end

    local wanted = {}
    for _, iid in pairs(itemIDs or {}) do
        if type(iid) == "number" and iid > 0 then
            wanted[iid] = (wanted[iid] or 0) + 1
        end
    end

    local bankBags = ns.ShoppingList.GetCharacterBankBagIDs()
    local playerBags = {}
    for b = 0, (NUM_BAG_SLOTS or 4) do playerBags[#playerBags + 1] = b end

    local ops = {}
    for bi = 1, #bankBags do
        local bag = bankBags[bi]
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and type(info) == "table" and info.itemID and (wanted[info.itemID] or 0) > 0 and not info.isLocked then
                    ops[#ops + 1] = { srcBag = bag, srcSlot = slot, targetBags = playerBags }
                    wanted[info.itemID] = wanted[info.itemID] - 1
                end
            end
        end
    end

    if #ops == 0 then
        ns.Print(L.WARDROBE_BANK_NONE_FOUND)
        return false
    end
    return RunBankMoveOps(ops, L.WARDROBE_BANK_WITHDREW)
end

function Wardrobe.WithdrawSetFromBank(setID)
    local sets = Wardrobe.GetBaseSets()
    for i = 1, #sets do
        if sets[i].setID == setID then
            return WithdrawItemsFromBank(sets[i].itemIDs)
        end
    end
    return false
end

function Wardrobe.WithdrawLayerFromBank(layerId)
    local cdb = GetCharDB()
    local layer = cdb and cdb.layers and cdb.layers[layerId]
    if not layer then
        return false
    end
    return WithdrawItemsFromBank(layer.slots)
end

-- Deposits items belonging to INACTIVE sets into Bank, keeping shared items used by the active set/layers safe!
function Wardrobe.DepositUnusedSetsToBank()
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not (ns.ShoppingList and ns.ShoppingList.IsBankOpen and ns.ShoppingList.IsBankOpen()) then
        ns.Print(L.SHOP_BANK_NOT_OPEN)
        return false
    end

    local sets = Wardrobe.GetBaseSets()
    local activeBase = Wardrobe.GetActiveBaseSet()
    local protectedIDs = {}
    local inactiveIDs = {}

    if activeBase then
        for _, iid in pairs(activeBase.itemIDs or {}) do
            if type(iid) == "number" and iid > 0 then
                protectedIDs[iid] = true
            end
        end
    end
    local layers = Wardrobe.GetLayers()
    for i = 1, #layers do
        local l = layers[i]
        for _, iid in pairs(l.slots or {}) do
            if type(iid) == "number" and iid > 0 then
                if l.active or l.trigger ~= "none" then
                    protectedIDs[iid] = true -- keep auto-triggered & active layer items in bags
                else
                    inactiveIDs[iid] = true
                end
            end
        end
    end
    for i = 1, #sets do
        local s = sets[i]
        if (not activeBase) or (s.setID ~= activeBase.setID) then
            for _, iid in pairs(s.itemIDs or {}) do
                if type(iid) == "number" and iid > 0 then
                    inactiveIDs[iid] = true
                end
            end
        end
    end

    local bankBags = ns.ShoppingList.GetCharacterBankBagIDs()
    local ops = {}
    local maxBag = NUM_BAG_SLOTS or 4
    for bag = 0, maxBag do
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and type(info) == "table" and info.itemID
                    and inactiveIDs[info.itemID] and (not protectedIDs[info.itemID]) and not info.isLocked
                then
                    ops[#ops + 1] = { srcBag = bag, srcSlot = slot, targetBags = bankBags }
                end
            end
        end
    end

    if #ops == 0 then
        ns.Print(L.WARDROBE_BANK_NONE_DEPOSIT)
        return false
    end
    return RunBankMoveOps(ops, L.WARDROBE_BANK_DEPOSITED)
end

-- =============================================================================
-- Item Tooltip Tags ("Majordomo: Prot, Fire Res")
-- =============================================================================

function Wardrobe.GetSetNamesForItem(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return {}
    end
    local names = {}
    local seen = {}

    local sets = Wardrobe.GetBaseSets()
    for i = 1, #sets do
        local s = sets[i]
        for _, iid in pairs(s.itemIDs or {}) do
            if iid == itemID and not seen[s.name] then
                seen[s.name] = true
                names[#names + 1] = s.name
                break
            end
        end
    end

    local layers = Wardrobe.GetLayers()
    for i = 1, #layers do
        local l = layers[i]
        for _, iid in pairs(l.slots or {}) do
            if iid == itemID and not seen[l.name] then
                seen[l.name] = true
                names[#names + 1] = l.name
                break
            end
        end
    end

    return names
end

local function InstallTooltipTags()
    if tooltipHooked then
        return
    end
    if not (TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item ~= nil)
    then
        return
    end
    tooltipHooked = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        local wdb = GetDB()
        if not (wdb and wdb.showTooltipTags ~= false) then
            return
        end
        if type(data) ~= "table" or type(data.id) ~= "number" then
            return
        end
        if ns.IsSecret and ns.IsSecret(data.id) then
            return
        end
        local names = Wardrobe.GetSetNamesForItem(data.id)
        if #names > 0 and tooltip and tooltip.AddLine then
            tooltip:AddLine(string.format(L.WARDROBE_TOOLTIP_SETS, table.concat(names, ", ")), 0.42, 0.78, 1.00)
        end
    end)
end

-- =============================================================================
-- Combat-End Queue Flush & Lifecycle
-- =============================================================================

function Wardrobe.OnCombatEnd()
    if pendingBaseSetID ~= nil then
        local sid = pendingBaseSetID
        pendingBaseSetID = nil
        Wardrobe.EquipBaseSet(sid)
    end
    if #pendingLayerOps > 0 then
        local ops = pendingLayerOps
        pendingLayerOps = {}
        for i = 1, #ops do
            if ops[i].action == "activate" then
                Wardrobe.ActivateLayer(ops[i].id, ops[i].isAuto)
            else
                Wardrobe.DeactivateLayer(ops[i].id)
            end
        end
    end
    Wardrobe.EvaluateAutoTriggers()
end

function Wardrobe.Init()
    if initialized then
        return
    end
    initialized = true
    GetCharDB()
    InstallTooltipTags()

    local frame = CreateFrame("Frame")
    frame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
    frame:RegisterEvent("EQUIPMENT_SWAP_FINISHED")
    frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    frame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    frame:RegisterEvent("PLAYER_UPDATE_RESTING")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    frame:RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED")
    frame:RegisterEvent("TRAIT_CONFIG_UPDATED")
    frame:RegisterEvent("PLAYER_TALENT_UPDATE")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_REGEN_ENABLED" then
            Wardrobe.OnCombatEnd()
        elseif event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "ACTIVE_COMBAT_CONFIG_CHANGED"
            or event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_TALENT_UPDATE"
        then
            -- Wait briefly so C_Traits / C_SpecializationInfo settle after Dual-Spec cast finishes.
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.35, function()
                    Wardrobe.EvaluateAutoTriggers()
                end)
            else
                Wardrobe.EvaluateAutoTriggers()
            end
        elseif event == "EQUIPMENT_SWAP_FINISHED"
            or (event == "PLAYER_EQUIPMENT_CHANGED" and arg1 == 18)
        then
            ScheduleAmmoSync(event)
        elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            -- Delay briefly after loading screens / instance portals so inventory & bags settle before swapping.
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.8, function()
                    Wardrobe.EvaluateAutoTriggers()
                end)
            else
                Wardrobe.EvaluateAutoTriggers()
            end
        elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" or event == "PLAYER_UPDATE_RESTING" then
            Wardrobe.EvaluateAutoTriggers()
        else
            NotifyChanged(event)
        end
    end)

    -- Lightweight 0.6s poller for IsSwimming() / IsMounted() edge transitions (zero aura scans, 100% plain).
    if C_Timer and type(C_Timer.NewTicker) == "function" then
        C_Timer.NewTicker(0.6, function()
            if not (ns.IsInCombat and ns.IsInCombat()) then
                Wardrobe.EvaluateAutoTriggers()
            end
        end)
    end
end
