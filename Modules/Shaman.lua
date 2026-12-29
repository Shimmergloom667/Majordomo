local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Shaman Module
-- =============================================================================
-- Empirically verified in WoW Forever 1.60.1 (Build 71619, 28.12.2026) via
-- ForeverProbe v0.6.0:
--   - Native MultiCast Totem Sets: Call of the Elements (66842, L20),
--     Call of the Ancestors (66843, L30), Call of the Spirits (66844, L40),
--     plus Totemic Recall (36936) and Forever/SoD Totemic Call (437009).
--   - MultiCast APIs (GetMultiCastBarIndex=12 -> slots 133..144,
--     GetMultiCastTotemSpells, GetActionInfo) are plain both out of & in combat.
--   - GetTotemInfo(1..4): `have` indicates slot unlocked; a totem is active only
--     when `have and duration > 0 and spellID > 0` (5m standard duration).
--     In combat all 7 GetTotemInfo returns are SECRET, while GetTotemDuration(slot)
--     remains nil vs. userdata[plain] and UNIT_SPELLCAST_SUCCEEDED("player")
--     delivers a plain spellID -> enables clean, taint-free in-combat timers.
--   - Weapon Enchants: C_Item.GetWeaponEnchantInfo(0/1) (entry with type==3)
--     and global GetWeaponEnchantInfo() are 100% plain even in combat (60m).
--   - Shields: Lightning Shield R1-R7 (324..10432), Water Shield (408510).
--   - Confirmed absent in Forever: Fire Nova Totem (1535), Tranquil Air (25908),
--     Bloodlust/Heroism, Totem of Wrath, Wrath of Air, Fire/Earth Elementals.
-- =============================================================================

local ANKH_ITEM_ID = 17030
local SHINY_FISH_SCALES_ID = 17057
local FISH_OIL_ID = 17058

local REINCARNATION_SPELL_ID = 20608
local WATER_BREATHING_SPELL_ID = 131
local WATER_WALKING_SPELL_ID = 546

local SET_ORDER = { "ELEMENTS", "ANCESTORS", "SPIRITS" }
local SET_DEFS = {
    ELEMENTS = { page = 1, spellID = 66842, short = "ELE", labelKey = "SHAMAN_SET_ELEMENTS" },
    ANCESTORS = { page = 2, spellID = 66843, short = "ANC", labelKey = "SHAMAN_SET_ANCESTORS" },
    SPIRITS = { page = 3, spellID = 66844, short = "SPR", labelKey = "SHAMAN_SET_SPIRITS" },
}
local SET_PAGE_BY_SPELL_ID = {
    [66842] = 1,
    [66843] = 2,
    [66844] = 3,
}

local RECALL_ORDER = { "RECALL", "CALL" }
local RECALL_DEFS = {
    RECALL = { spellID = 36936, short = "REC", labelKey = "SHAMAN_RECALL_NAME" },
    CALL = { spellID = 437009, short = "CAL", labelKey = "SHAMAN_CALL_NAME" },
}

local SHIELD_ORDER = { "LIGHTNING", "WATER" }
local IMBUE_ORDER = { "ROCKBITER", "FLAMETONGUE", "FROSTBRAND", "WINDFURY" }

-- Element slots in SHAMAN_TOTEM_PRIORITIES order: Earth(2), Fire(1), Water(3), Air(4).
local ELEMENT_ORDER = { "EARTH", "FIRE", "WATER", "AIR" }
local ELEMENT_DEFS = {
    EARTH = {
        slot = 2,
        key = "totemEarth",
        globalName = "MajordomoBtnShamanEarth",
        labelKey = "LABEL_SHAMAN_TOTEM_EARTH",
        short = "ERT",
        defaultIconSpellID = 8075,
        toolItemID = 5175,
    },
    FIRE = {
        slot = 1,
        key = "totemFire",
        globalName = "MajordomoBtnShamanFire",
        labelKey = "LABEL_SHAMAN_TOTEM_FIRE",
        short = "FIR",
        defaultIconSpellID = 3599,
        toolItemID = 5176,
    },
    WATER = {
        slot = 3,
        key = "totemWater",
        globalName = "MajordomoBtnShamanWater",
        labelKey = "LABEL_SHAMAN_TOTEM_WATER",
        short = "WAT",
        defaultIconSpellID = 5394,
        toolItemID = 5177,
    },
    AIR = {
        slot = 4,
        key = "totemAir",
        globalName = "MajordomoBtnShamanAir",
        labelKey = "LABEL_SHAMAN_TOTEM_AIR",
        short = "AIR",
        defaultIconSpellID = 8512,
        toolItemID = 5178,
    },
}

-- Base durations (seconds) used for in-combat cast-timer fallback when GetTotemInfo is secret.
local TOTEM_DEFAULT_DURATION = 300
local TOTEM_SHORT_DURATIONS = {
    -- Earth
    [2484] = 45, -- Earthbind Totem
    [5730] = 15, [6390] = 15, [6391] = 15, [6392] = 15, [10427] = 15, [10428] = 15, -- Stoneclaw
    -- Fire
    [3599] = 30, [6363] = 35, [6364] = 40, [6365] = 45, [10437] = 50, [10438] = 55, -- Searing
    [8190] = 20, [10585] = 20, [10586] = 20, [10587] = 20, -- Magma
    -- Water
    [16190] = 12, [17354] = 12, [17359] = 12, [1325256] = 12, -- Mana Tide
    -- Air
    [8177] = 45, -- Grounding Totem
}

local shamanModule = {
    id = "SHAMAN",
    displayName = L.MODULE_SHAMAN_NAME,

    -- All IDs verified against live Forever client 1.60.1 (Build 71619, 28.12.2026).
    spells = {
        sets = {
            ELEMENTS = { { rank = 1, spellID = 66842 } },
            ANCESTORS = { { rank = 1, spellID = 66843 } },
            SPIRITS = { { rank = 1, spellID = 66844 } },
        },
        recalls = {
            RECALL = { { rank = 1, spellID = 36936 } },
            CALL = { { rank = 1, spellID = 437009 } },
        },
        totems = {
            EARTH = {
                {
                    key = "STONESKIN",
                    ranks = {
                        { rank = 1, spellID = 8071 },
                        { rank = 2, spellID = 8154 },
                        { rank = 3, spellID = 8155 },
                        { rank = 4, spellID = 10406 },
                        { rank = 5, spellID = 10407 },
                        { rank = 6, spellID = 10408 },
                    },
                },
                {
                    key = "STRENGTH",
                    ranks = {
                        { rank = 1, spellID = 8075 },
                        { rank = 2, spellID = 8160 },
                        { rank = 3, spellID = 8161 },
                        { rank = 4, spellID = 10442 },
                        { rank = 5, spellID = 25361 },
                    },
                },
                {
                    key = "EARTHBIND",
                    ranks = { { rank = 1, spellID = 2484 } },
                },
                {
                    key = "STONECLAW",
                    ranks = {
                        { rank = 1, spellID = 5730 },
                        { rank = 2, spellID = 6390 },
                        { rank = 3, spellID = 6391 },
                        { rank = 4, spellID = 6392 },
                        { rank = 5, spellID = 10427 },
                        { rank = 6, spellID = 10428 },
                    },
                },
                {
                    key = "TREMOR",
                    ranks = { { rank = 1, spellID = 8143 } },
                },
            },
            FIRE = {
                {
                    key = "SEARING",
                    ranks = {
                        { rank = 1, spellID = 3599 },
                        { rank = 2, spellID = 6363 },
                        { rank = 3, spellID = 6364 },
                        { rank = 4, spellID = 6365 },
                        { rank = 5, spellID = 10437 },
                        { rank = 6, spellID = 10438 },
                    },
                },
                {
                    key = "MAGMA",
                    ranks = {
                        { rank = 1, spellID = 8190 },
                        { rank = 2, spellID = 10585 },
                        { rank = 3, spellID = 10586 },
                        { rank = 4, spellID = 10587 },
                    },
                },
                {
                    key = "FLAMETONGUE",
                    ranks = {
                        { rank = 1, spellID = 8227 },
                        { rank = 2, spellID = 8249 },
                        { rank = 3, spellID = 10526 },
                        { rank = 4, spellID = 16387 },
                    },
                },
                {
                    key = "FROST_RES",
                    ranks = {
                        { rank = 1, spellID = 8181 },
                        { rank = 2, spellID = 10478 },
                        { rank = 3, spellID = 10479 },
                    },
                },
            },
            WATER = {
                {
                    key = "HEALING_STREAM",
                    ranks = {
                        { rank = 1, spellID = 5394 },
                        { rank = 2, spellID = 6375 },
                        { rank = 3, spellID = 6377 },
                        { rank = 4, spellID = 10462 },
                        { rank = 5, spellID = 10463 },
                    },
                },
                {
                    key = "MANA_SPRING",
                    ranks = {
                        { rank = 1, spellID = 5675 },
                        { rank = 2, spellID = 10495 },
                        { rank = 3, spellID = 10496 },
                        { rank = 4, spellID = 10497 },
                    },
                },
                {
                    key = "FIRE_RES",
                    ranks = {
                        { rank = 1, spellID = 8184 },
                        { rank = 2, spellID = 10537 },
                        { rank = 3, spellID = 10538 },
                    },
                },
                {
                    key = "POISON_CLEANSING",
                    ranks = { { rank = 1, spellID = 8166 } },
                },
                {
                    key = "DISEASE_CLEANSING",
                    ranks = { { rank = 1, spellID = 8170 } },
                },
                {
                    key = "MANA_TIDE",
                    ranks = {
                        { rank = 1, spellID = 16190 },
                        { rank = 2, spellID = 17354 },
                        { rank = 3, spellID = 17359 },
                        { rank = 4, spellID = 1325256 },
                    },
                },
            },
            AIR = {
                {
                    key = "WINDFURY",
                    ranks = {
                        { rank = 1, spellID = 8512 },
                        { rank = 2, spellID = 10613 },
                        { rank = 3, spellID = 10614 },
                    },
                },
                {
                    key = "GRACE_OF_AIR",
                    ranks = {
                        { rank = 1, spellID = 8835 },
                        { rank = 2, spellID = 10627 },
                        { rank = 3, spellID = 25359 },
                    },
                },
                {
                    key = "GROUNDING",
                    ranks = { { rank = 1, spellID = 8177 } },
                },
                {
                    key = "NATURE_RES",
                    ranks = {
                        { rank = 1, spellID = 10595 },
                        { rank = 2, spellID = 10600 },
                        { rank = 3, spellID = 10601 },
                    },
                },
                {
                    key = "WINDWALL",
                    ranks = {
                        { rank = 1, spellID = 15107 },
                        { rank = 2, spellID = 15111 },
                        { rank = 3, spellID = 15112 },
                    },
                },
                {
                    key = "SENTRY",
                    ranks = { { rank = 1, spellID = 6495 } },
                },
            },
        },
        shields = {
            LIGHTNING = {
                labelKey = "SHAMAN_SHIELD_LIGHTNING",
                short = "LS",
                iconSpellID = 324,
                ranks = {
                    { rank = 1, spellID = 324 },
                    { rank = 2, spellID = 325 },
                    { rank = 3, spellID = 905 },
                    { rank = 4, spellID = 945 },
                    { rank = 5, spellID = 8134 },
                    { rank = 6, spellID = 10431 },
                    { rank = 7, spellID = 10432 },
                },
            },
            WATER = {
                labelKey = "SHAMAN_SHIELD_WATER",
                short = "WS",
                iconSpellID = 408510,
                ranks = {
                    { rank = 1, spellID = 408510 },
                },
            },
        },
        imbues = {
            ROCKBITER = {
                labelKey = "SHAMAN_IMBUE_ROCKBITER",
                short = "RB",
                iconSpellID = 8017,
                ranks = {
                    { rank = 1, spellID = 8017 },
                    { rank = 2, spellID = 8018 },
                    { rank = 3, spellID = 8019 },
                    { rank = 4, spellID = 10399 },
                    { rank = 5, spellID = 16314 },
                    { rank = 6, spellID = 16315 },
                    { rank = 7, spellID = 16316 },
                },
            },
            FLAMETONGUE = {
                labelKey = "SHAMAN_IMBUE_FLAMETONGUE",
                short = "FT",
                iconSpellID = 8024,
                ranks = {
                    { rank = 1, spellID = 8024 },
                    { rank = 2, spellID = 8027 },
                    { rank = 3, spellID = 8030 },
                    { rank = 4, spellID = 16339 },
                    { rank = 5, spellID = 16341 },
                    { rank = 6, spellID = 16342 },
                },
            },
            FROSTBRAND = {
                labelKey = "SHAMAN_IMBUE_FROSTBRAND",
                short = "FB",
                iconSpellID = 8033,
                ranks = {
                    { rank = 1, spellID = 8033 },
                    { rank = 2, spellID = 8038 },
                    { rank = 3, spellID = 10456 },
                    { rank = 4, spellID = 16355 },
                    { rank = 5, spellID = 16356 },
                },
            },
            WINDFURY = {
                labelKey = "SHAMAN_IMBUE_WINDFURY",
                short = "WF",
                iconSpellID = 8232,
                ranks = {
                    { rank = 1, spellID = 8232 },
                    { rank = 2, spellID = 8235 },
                    { rank = 3, spellID = 10486 },
                    { rank = 4, spellID = 16362 },
                },
            },
        },
        rez = {
            { rank = 1, spellID = 2008 },
            { rank = 2, spellID = 20609 },
            { rank = 3, spellID = 20610 },
            { rank = 4, spellID = 20776 },
            { rank = 5, spellID = 20777 },
        },
    },

    state = {},
}

local shieldValidSet = nil
local totemSlotBySpellID = {}

local function GetConfig(core)
    return core.db and core.db.moduleConfig and core.db.moduleConfig.SHAMAN
end

local function GetMultiCastBase()
    if type(GetMultiCastBarIndex) == "function" then
        local ok, idx = pcall(GetMultiCastBarIndex)
        if ok and type(idx) == "number" and idx > 0 then
            return (idx - 1) * 12
        end
    end
    return 132
end

local function GetMultiCastActionSlot(page, totemSlot)
    return GetMultiCastBase() + ((page - 1) * 4) + totemSlot
end

local function ReadMultiCastActionSpell(page, totemSlot)
    if type(GetActionInfo) ~= "function" then
        return nil
    end
    local actionSlot = GetMultiCastActionSlot(page, totemSlot)
    local ok, actionType, id = pcall(GetActionInfo, actionSlot)
    if ok and actionType == "spell" and type(id) == "number" and id > 0 then
        return id
    end
    return nil
end

local function SyncMultiCastSlot(core, page, totemSlot, spellID)
    if core.IsInCombat() or type(SetMultiCastSpell) ~= "function" then
        return false
    end
    if type(page) ~= "number" or type(totemSlot) ~= "number" or type(spellID) ~= "number" then
        return false
    end
    local actionSlot = GetMultiCastActionSlot(page, totemSlot)
    local ok = pcall(SetMultiCastSpell, actionSlot, spellID)
    return ok and true or false
end

local function DiscoverElementTotems(core, elemKey, totemSlot)
    local list = {}
    local seen = {}

    -- Prefer Blizzard's native GetMultiCastTotemSpells(slot) which returns the
    -- highest learned rank of every totem for this element in WoW Forever.
    if type(GetMultiCastTotemSpells) == "function" then
        local ok, s1, s2, s3, s4, s5, s6, s7, s8, s9, s10 = pcall(GetMultiCastTotemSpells, totemSlot)
        if ok then
            local raw = { s1, s2, s3, s4, s5, s6, s7, s8, s9, s10 }
            for i = 1, #raw do
                local sid = raw[i]
                if type(sid) == "number" and sid > 0 and not seen[sid] then
                    seen[sid] = true
                    totemSlotBySpellID[sid] = totemSlot
                    local meta = core.SpellUtil.GetSpellMeta(sid)
                    list[#list + 1] = {
                        spellID = sid,
                        name = meta.name or tostring(sid),
                        iconID = meta.iconID,
                    }
                end
            end
        end
    end

    -- Fallback for low levels (<20) or headless tests without MultiCast API.
    if #list == 0 then
        local families = shamanModule.spells.totems[elemKey] or {}
        for i = 1, #families do
            local best = core.SpellUtil.GetHighestKnownSpell(families[i].ranks)
            if best and not seen[best.spellID] then
                seen[best.spellID] = true
                totemSlotBySpellID[best.spellID] = totemSlot
                local meta = core.SpellUtil.GetSpellMeta(best.spellID)
                list[#list + 1] = {
                    spellID = best.spellID,
                    name = meta.name or families[i].key,
                    iconID = meta.iconID,
                }
            end
        end
    end

    return list
end

local function ReadTotemStatesOutOfCombat(core)
    local result = {}
    if core.IsInCombat() or type(GetTotemInfo) ~= "function" then
        return nil
    end

    local now = GetTime and GetTime() or 0
    for slot = 1, 4 do
        local ok, have, name, startTime, duration, icon, _, spellID = pcall(GetTotemInfo, slot)
        if ok and not core.IsSecret(have) and not core.IsSecret(duration) and not core.IsSecret(startTime) then
            local isActive = (have == true)
                and type(duration) == "number" and duration > 0
                and type(startTime) == "number" and startTime > 0
            if isActive then
                local expTime = startTime + duration
                local rem = math.max(0, expTime - now)
                local safeId = (type(spellID) == "number" and not core.IsSecret(spellID) and spellID > 0) and spellID or nil
                local safeName = (type(name) == "string" and not core.IsSecret(name) and name ~= "") and name or nil
                local safeIcon = (not core.IsSecret(icon) and icon) or nil
                if safeId and not safeName then
                    safeName = core.SpellUtil.GetSpellMeta(safeId).name
                end
                result[slot] = {
                    active = true,
                    spellID = safeId,
                    name = safeName,
                    icon = safeIcon,
                    duration = duration,
                    expirationTime = expTime,
                    remaining = rem,
                }
            else
                result[slot] = { active = false }
            end
        else
            result[slot] = { active = false }
        end
    end
    return result
end

local function IsOffHandWeaponEquipped()
    if type(GetInventoryItemID) ~= "function" then
        return false
    end
    local okId, itemID = pcall(GetInventoryItemID, "player", 17)
    if not okId or type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local okInst, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, itemID)
        if okInst and classID == 2 then
            return true
        end
    end
    return false
end

local function ReadWeaponEnchantSlot(core, slotIndex)
    -- Prefer Forever's C_Item.GetWeaponEnchantInfo(slotIndex) (0=MH, 1=OH),
    -- which is plain even in combat and includes enchantIconID.
    if C_Item and type(C_Item.GetWeaponEnchantInfo) == "function" then
        local ok, list = pcall(C_Item.GetWeaponEnchantInfo, slotIndex)
        if ok and type(list) == "table" then
            for i = 1, #list do
                local e = list[i]
                if type(e) == "table" and not core.IsSecret(e.hasEnchant) and e.hasEnchant == true then
                    local ms = (type(e.timeLeft) == "number" and not core.IsSecret(e.timeLeft)) and e.timeLeft or 0
                    local sec = ms / 1000
                    local icon = (type(e.enchantIconID) == "number" and not core.IsSecret(e.enchantIconID) and e.enchantIconID > 0)
                        and e.enchantIconID or nil
                    local eid = (type(e.enchantID) == "number" and not core.IsSecret(e.enchantID)) and e.enchantID or nil
                    return {
                        active = sec > 0,
                        remaining = sec,
                        icon = icon,
                        enchantID = eid,
                    }
                end
            end
            return { active = false, remaining = 0 }
        end
    end

    -- Fallback to classic global GetWeaponEnchantInfo().
    if type(GetWeaponEnchantInfo) == "function" then
        local ok, mhHas, mhExp, _, mhId, ohHas, ohExp, _, ohId = pcall(GetWeaponEnchantInfo)
        if ok then
            local has = (slotIndex == 0) and mhHas or ohHas
            local expMs = (slotIndex == 0) and mhExp or ohExp
            local eid = (slotIndex == 0) and mhId or ohId
            if not core.IsSecret(has) and has == true then
                local sec = (type(expMs) == "number" and not core.IsSecret(expMs)) and (expMs / 1000) or 0
                return {
                    active = sec > 0,
                    remaining = sec,
                    enchantID = (type(eid) == "number" and not core.IsSecret(eid)) and eid or nil,
                }
            end
        end
    end

    return { active = false, remaining = 0 }
end

local function ScanWeaponEnchants(core, threshold)
    local now = GetTime and GetTime() or 0
    local isDualWield = IsOffHandWeaponEquipped()
    local mh = ReadWeaponEnchantSlot(core, 0)
    mh.expirationTime = mh.active and (now + mh.remaining) or 0
    mh.needsRefresh = (not mh.active) or (mh.remaining < threshold)

    local oh = nil
    if isDualWield then
        oh = ReadWeaponEnchantSlot(core, 1)
        oh.expirationTime = oh.active and (now + oh.remaining) or 0
        oh.needsRefresh = (not oh.active) or (oh.remaining < threshold)
    end

    return {
        isDualWield = isDualWield,
        mh = mh,
        oh = oh,
    }
end

function shamanModule.OnInitialize(core)
    if type(core.db.moduleConfig.SHAMAN) ~= "table" then
        core.db.moduleConfig.SHAMAN = {}
    end
    local cfg = core.db.moduleConfig.SHAMAN

    if not SET_DEFS[cfg.preferredSet] then
        cfg.preferredSet = "ELEMENTS"
    end
    if not RECALL_DEFS[cfg.preferredRecall] then
        cfg.preferredRecall = "RECALL"
    end
    if not shamanModule.spells.shields[cfg.preferredShield] then
        cfg.preferredShield = "LIGHTNING"
    end
    if not shamanModule.spells.imbues[cfg.preferredImbue] then
        cfg.preferredImbue = "ROCKBITER"
    end
    if type(cfg.preferredTotems) ~= "table" then
        cfg.preferredTotems = {}
    end

    shieldValidSet = core.SpellUtil.BuildSpellIdSet({
        shamanModule.spells.shields.LIGHTNING.ranks,
        shamanModule.spells.shields.WATER.ranks,
    })

    for elemKey, families in pairs(shamanModule.spells.totems) do
        local def = ELEMENT_DEFS[elemKey]
        if def then
            for i = 1, #families do
                local ranks = families[i].ranks
                for r = 1, #ranks do
                    totemSlotBySpellID[ranks[r].spellID] = def.slot
                end
            end
        end
    end

    shamanModule.state.activeTotems = {
        [1] = { active = false },
        [2] = { active = false },
        [3] = { active = false },
        [4] = { active = false },
    }
end

function shamanModule.OnPlayerSpellCast(core, spellID)
    if type(spellID) ~= "number" or core.IsSecret(spellID) then
        return false
    end

    local now = GetTime and GetTime() or 0
    local activeTotems = shamanModule.state.activeTotems
    if type(activeTotems) ~= "table" then
        activeTotems = { [1] = { active = false }, [2] = { active = false }, [3] = { active = false }, [4] = { active = false } }
        shamanModule.state.activeTotems = activeTotems
    end

    -- Totemic Recall dismisses all active totems immediately.
    if spellID == RECALL_DEFS.RECALL.spellID then
        for slot = 1, 4 do
            activeTotems[slot] = { active = false }
        end
        return true
    end

    -- MultiCast Totem Set (Call of the Elements / Ancestors / Spirits):
    -- Read the 4 plain MultiCast slots for that page and start local timers.
    local setPage = SET_PAGE_BY_SPELL_ID[spellID]
    if setPage then
        local anyStarted = false
        for slot = 1, 4 do
            local slotSpellID = ReadMultiCastActionSpell(setPage, slot)
            if slotSpellID then
                local dur = TOTEM_SHORT_DURATIONS[slotSpellID] or TOTEM_DEFAULT_DURATION
                local meta = core.SpellUtil.GetSpellMeta(slotSpellID)
                activeTotems[slot] = {
                    active = true,
                    spellID = slotSpellID,
                    name = meta.name,
                    icon = meta.iconID,
                    duration = dur,
                    expirationTime = now + dur,
                    remaining = dur,
                }
                anyStarted = true
            end
        end
        return anyStarted
    end

    -- Single totem cast.
    local slot = totemSlotBySpellID[spellID]
    if slot then
        local dur = TOTEM_SHORT_DURATIONS[spellID] or TOTEM_DEFAULT_DURATION
        local meta = core.SpellUtil.GetSpellMeta(spellID)
        activeTotems[slot] = {
            active = true,
            spellID = spellID,
            name = meta.name,
            icon = meta.iconID,
            duration = dur,
            expirationTime = now + dur,
            remaining = dur,
        }
        return true
    end

    -- Weapon imbue cast (refresh weapon enchant state immediately, even in combat).
    for _, key in ipairs(IMBUE_ORDER) do
        local ranks = shamanModule.spells.imbues[key].ranks
        for r = 1, #ranks do
            if ranks[r].spellID == spellID then
                local threshold = (core.db and core.db.buffRefreshThreshold) or 300
                shamanModule.state.weaponEnchants = ScanWeaponEnchants(core, threshold)
                return true
            end
        end
    end

    return false
end

function shamanModule.OnTotemUpdate(core, slot)
    if type(slot) ~= "number" or slot < 1 or slot > 4 then
        return false
    end
    if not core.IsInCombat() then
        return true
    end

    -- In combat, GetTotemDuration(slot) is nil when empty and userdata[plain] when active.
    if type(GetTotemDuration) == "function" then
        local ok, durObj = pcall(GetTotemDuration, slot)
        if ok and durObj == nil then
            local activeTotems = shamanModule.state.activeTotems
            if activeTotems and activeTotems[slot] and activeTotems[slot].active then
                activeTotems[slot] = { active = false }
                return true
            end
        end
    end
    return false
end

function shamanModule.RefreshState(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end

    -- 1. Totem Sets (Call of the Elements / Ancestors / Spirits)
    local knownSets = {}
    local firstKnownSetKey = nil
    for i = 1, #SET_ORDER do
        local key = SET_ORDER[i]
        local best = core.SpellUtil.GetHighestKnownSpell(shamanModule.spells.sets[key])
        knownSets[key] = best
        if best and not firstKnownSetKey then
            firstKnownSetKey = key
        end
    end
    local activeSetKey = cfg.preferredSet
    if not knownSets[activeSetKey] and firstKnownSetKey then
        activeSetKey = firstKnownSetKey
    end
    local activeSetDef = SET_DEFS[activeSetKey] or SET_DEFS.ELEMENTS

    -- 2. Totemic Recall & Totemic Call
    local knownRecalls = {}
    local firstKnownRecallKey = nil
    for i = 1, #RECALL_ORDER do
        local key = RECALL_ORDER[i]
        local best = core.SpellUtil.GetHighestKnownSpell(shamanModule.spells.recalls[key])
        knownRecalls[key] = best
        if best and not firstKnownRecallKey then
            firstKnownRecallKey = key
        end
    end
    local activeRecallKey = cfg.preferredRecall
    if not knownRecalls[activeRecallKey] and firstKnownRecallKey then
        activeRecallKey = firstKnownRecallKey
    end

    -- 3. Learned totems per element + assigned standard (synced with active Blizzard MultiCast page)
    local knownTotems = {}
    local assignedTotems = {}
    local missingTools = {}
    for i = 1, #ELEMENT_ORDER do
        local elemKey = ELEMENT_ORDER[i]
        local def = ELEMENT_DEFS[elemKey]
        local list = DiscoverElementTotems(core, elemKey, def.slot)
        knownTotems[elemKey] = list

        local chosenID = nil
        -- Prefer Blizzard's active MultiCast page slot if it matches a learned totem.
        if knownSets[activeSetKey] then
            local mcSpellID = ReadMultiCastActionSpell(activeSetDef.page, def.slot)
            if mcSpellID then
                for j = 1, #list do
                    if list[j].spellID == mcSpellID then
                        chosenID = mcSpellID
                        break
                    end
                end
            end
        end
        if not chosenID and cfg.preferredTotems[elemKey] then
            for j = 1, #list do
                if list[j].spellID == cfg.preferredTotems[elemKey] then
                    chosenID = cfg.preferredTotems[elemKey]
                    break
                end
            end
        end
        if not chosenID and list[1] then
            chosenID = list[1].spellID
        end
        assignedTotems[elemKey] = chosenID
        if chosenID then
            cfg.preferredTotems[elemKey] = chosenID
        end

        if #list > 0 and core.SpellUtil.CountItemSafe(def.toolItemID) == 0 then
            missingTools[elemKey] = true
        end
    end

    -- 4. Active totems (plain out of combat; preserve combat timers during combat)
    local totemStates = ReadTotemStatesOutOfCombat(core)
    if totemStates then
        shamanModule.state.activeTotems = totemStates
    end

    -- 5. Shields (Lightning / Water)
    local knownShields = {}
    local firstKnownShieldKey = nil
    for i = 1, #SHIELD_ORDER do
        local key = SHIELD_ORDER[i]
        local best = core.SpellUtil.GetHighestKnownSpell(shamanModule.spells.shields[key].ranks)
        knownShields[key] = best
        if best and not firstKnownShieldKey then
            firstKnownShieldKey = key
        end
    end
    local activeShieldKey = cfg.preferredShield
    if not knownShields[activeShieldKey] and firstKnownShieldKey then
        activeShieldKey = firstKnownShieldKey
    end

    -- 6. Weapon Imbues (Rockbiter / Flametongue / Frostbrand / Windfury)
    local knownImbues = {}
    local firstKnownImbueKey = nil
    for i = 1, #IMBUE_ORDER do
        local key = IMBUE_ORDER[i]
        local best = core.SpellUtil.GetHighestKnownSpell(shamanModule.spells.imbues[key].ranks)
        knownImbues[key] = best
        if best and not firstKnownImbueKey then
            firstKnownImbueKey = key
        end
    end
    local activeImbueKey = cfg.preferredImbue
    if not knownImbues[activeImbueKey] and firstKnownImbueKey then
        activeImbueKey = firstKnownImbueKey
    end

    -- 7. Resurrection (Ancestral Spirit) & Reagents
    local rezSpell = core.SpellUtil.GetHighestKnownSpell(shamanModule.spells.rez)
    local hasReincarnation = core.SpellUtil.IsSpellKnownSafe(REINCARNATION_SPELL_ID)
    local ankhCount = core.SpellUtil.CountItemSafe(ANKH_ITEM_ID)

    local threshold = (core.db and core.db.buffRefreshThreshold) or 300
    local selfShield = core.BuffScanner.ScanSelf(shieldValidSet, threshold)
    local deadScan = core.BuffScanner.ScanDeadGroupMembers(rezSpell and rezSpell.spellID or nil)
    local weaponEnchants = ScanWeaponEnchants(core, threshold)

    shamanModule.state.knownSets = knownSets
    shamanModule.state.activeSetKey = activeSetKey
    shamanModule.state.activeSetSpell = activeSetKey and knownSets[activeSetKey] or nil
    shamanModule.state.knownRecalls = knownRecalls
    shamanModule.state.activeRecallKey = activeRecallKey
    shamanModule.state.activeRecallSpell = activeRecallKey and knownRecalls[activeRecallKey] or nil
    shamanModule.state.knownTotems = knownTotems
    shamanModule.state.assignedTotems = assignedTotems
    shamanModule.state.missingTools = missingTools
    shamanModule.state.knownShields = knownShields
    shamanModule.state.activeShieldKey = activeShieldKey
    shamanModule.state.activeShieldSpell = activeShieldKey and knownShields[activeShieldKey] or nil
    shamanModule.state.knownImbues = knownImbues
    shamanModule.state.activeImbueKey = activeImbueKey
    shamanModule.state.activeImbueSpell = activeImbueKey and knownImbues[activeImbueKey] or nil
    shamanModule.state.rezSpell = rezSpell
    shamanModule.state.hasReincarnation = hasReincarnation
    shamanModule.state.ankhCount = ankhCount
    shamanModule.state.weaponEnchants = weaponEnchants

    if selfShield then
        shamanModule.state.selfShield = selfShield
    end
    if deadScan then
        shamanModule.state.deadScan = deadScan
    end
end

local ELEMENT_BAR_COLORS = {
    EARTH = { 0.72, 0.52, 0.28 },
    FIRE = { 0.95, 0.36, 0.20 },
    WATER = { 0.28, 0.66, 0.96 },
    AIR = { 0.80, 0.88, 0.96 },
}

local function BuildTotemPartyStates(core)
    if core.IsInCombat() then
        return nil
    end
    if not (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then
        return nil
    end
    local count = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
    if type(count) ~= "number" or count <= 0 then
        return nil
    end
    local states = {}
    for i = 1, math.min(4, count) do
        local unit = "party" .. i
        if UnitExists and UnitExists(unit)
            and (not UnitIsDeadOrGhost or not UnitIsDeadOrGhost(unit))
            and (not UnitIsConnected or UnitIsConnected(unit))
        then
            local _, classFile = UnitClass(unit)
            local inRange = core.BuffScanner and core.BuffScanner.IsUnitInRange
                and core.BuffScanner.IsUnitInRange(unit, nil, false) or false
            states[i] = {
                index = i,
                unit = unit,
                classFile = classFile,
                covered = inRange,
            }
        end
    end
    return states
end

local function BuildElementDescriptor(core, st, cfg, elemKey)
    local def = ELEMENT_DEFS[elemKey]
    local C = core.ActionUtil.COLORS
    local list = (st.knownTotems and st.knownTotems[elemKey]) or {}
    local assignedID = st.assignedTotems and st.assignedTotems[elemKey] or nil
    local active = st.activeTotems and st.activeTotems[def.slot] or nil
    local now = GetTime and GetTime() or 0
    local isActive = active and active.active and (not active.expirationTime or active.expirationTime > now)

    local assignedMeta = assignedID and core.SpellUtil.GetSpellMeta(assignedID) or nil
    local assignedName = (assignedMeta and assignedMeta.name) or L[def.labelKey]

    local borderState = "disabled"
    local statusColor = C.disabled
    local statusText = L.LABEL_NOT_LEARNED
    local badge = ""
    local badgeColor = nil
    local topBadge = def.short
    local timer = nil
    local iconTexture = nil

    if assignedID then
        if isActive then
            local rem = math.max(0, (active.expirationTime or 0) - now)
            local durStr = core.FormatDuration(rem)
            local isAlt = active.spellID and (active.spellID ~= assignedID)
            local activeName = active.name or (active.spellID and core.SpellUtil.GetSpellMeta(active.spellID).name) or assignedName
            local baseText = isAlt and string.format(L.SHAMAN_TOTEM_ACTIVE_ALT, activeName) or activeName
            statusText = (durStr ~= "") and string.format("%s (%s)", baseText, durStr) or baseText
            badge = durStr
            if rem > 0 and rem <= 15 then
                borderState = "warn"
                statusColor = C.warn
                badgeColor = C.warn
            elseif isAlt then
                borderState = "selected"
                statusColor = C.normal
                iconTexture = active.icon
                topBadge = "ALT"
            else
                borderState = "ok"
                statusColor = C.ok
            end
            if active.expirationTime and active.expirationTime > 0 then
                local durTotal = (type(active.duration) == "number" and active.duration > 0)
                    and active.duration or TOTEM_DEFAULT_DURATION
                timer = {
                    expirationTime = active.expirationTime,
                    duration = durTotal,
                    statusBase = baseText,
                }
            end
        elseif st.missingTools and st.missingTools[elemKey] then
            borderState = "warn"
            statusColor = C.warn
            statusText = string.format(L.SHAMAN_TIP_MISSING_TOOL, L[def.labelKey])
            badge = "!"
            badgeColor = C.warn
        else
            borderState = "normal"
            statusColor = C.muted
            statusText = assignedName
        end
    end

    local options = {}
    for i = 1, #list do
        local entry = list[i]
        options[#options + 1] = {
            key = tostring(entry.spellID),
            label = entry.name,
            shortLabel = def.short,
            spellID = entry.spellID,
            iconSpellID = entry.spellID,
            unit = nil,
            learned = true,
            selected = (entry.spellID == assignedID),
        }
    end

    local activeSetKey = st.activeSetKey or "ELEMENTS"
    local activeSetDef = SET_DEFS[activeSetKey] or SET_DEFS.ELEMENTS

    return {
        key = def.key,
        globalName = def.globalName,
        section = "totems",
        label = L[def.labelKey],
        menuTitle = L[def.labelKey],
        visible = (#list > 0),
        spellID = assignedID,
        iconSpellID = assignedID or def.defaultIconSpellID,
        iconTexture = iconTexture,
        unit = nil,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = topBadge,
        statusText = statusText,
        statusColor = statusColor,
        borderState = borderState,
        barColor = ELEMENT_BAR_COLORS[elemKey],
        partyStates = isActive and BuildTotemPartyStates(core) or nil,
        trackCooldown = true,
        timer = timer,
        options = options,
        onSelectOption = function(opt, didCast)
            if cfg and opt and opt.spellID then
                cfg.preferredTotems[elemKey] = opt.spellID
                local synced = false
                if st.activeSetSpell then
                    synced = SyncMultiCastSlot(core, activeSetDef.page, def.slot, opt.spellID)
                end
                if not didCast then
                    if synced then
                        core.Print(string.format(L.SHAMAN_TOTEM_SET_SYNCED, opt.label))
                    else
                        core.Print(string.format(L.OPTION_SELECTED, opt.label))
                    end
                end
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if assignedID then
                tooltip:AddLine(string.format(L.SHAMAN_TOTEM_TIP_ASSIGNED, assignedName), 0.85, 0.92, 1.0)
            end
            if isActive and active.name then
                tooltip:AddLine(string.format(L.SHAMAN_TOTEM_TIP_ACTIVE, active.name), 0.65, 0.90, 0.72)
            end
            if st.missingTools and st.missingTools[elemKey] then
                tooltip:AddLine(string.format(L.SHAMAN_TIP_MISSING_TOOL, L[def.labelKey]), C.warn[1], C.warn[2], C.warn[3])
            end
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
        end,
    }
end

function shamanModule.GetActionDescriptors(core)
    local st = shamanModule.state
    local cfg = GetConfig(core)
    local C = core.ActionUtil.COLORS
    local now = GetTime and GetTime() or 0

    -- 1. Totem Set button (Call of the Elements / Ancestors / Spirits)
    local activeSetKey = st.activeSetKey or "ELEMENTS"
    local activeSetDef = SET_DEFS[activeSetKey] or SET_DEFS.ELEMENTS
    local activeSetSpell = st.activeSetSpell
    local activeTotemCount = 0
    for slot = 1, 4 do
        local t = st.activeTotems and st.activeTotems[slot]
        if t and t.active and (not t.expirationTime or t.expirationTime > now) then
            activeTotemCount = activeTotemCount + 1
        end
    end

    local setOptions = {}
    for i = 1, #SET_ORDER do
        local key = SET_ORDER[i]
        local def = SET_DEFS[key]
        local known = st.knownSets and st.knownSets[key] or nil
        setOptions[#setOptions + 1] = {
            key = key,
            label = L[def.labelKey],
            shortLabel = def.short,
            spellID = known and known.spellID or nil,
            iconSpellID = def.spellID,
            unit = nil,
            learned = known ~= nil,
            selected = (key == activeSetKey),
        }
    end

    local setDesc = {
        key = "totemSet",
        globalName = "MajordomoBtnShamanSet",
        section = "totems",
        label = L.LABEL_SHAMAN_TOTEM_SET,
        menuTitle = L.LABEL_SHAMAN_TOTEM_SET,
        visible = activeSetSpell ~= nil,
        spellID = activeSetSpell and activeSetSpell.spellID or nil,
        iconSpellID = activeSetDef.spellID,
        unit = nil,
        badge = activeTotemCount > 0 and tostring(activeTotemCount) or "",
        badgeColor = activeTotemCount > 0 and C.ok or nil,
        topBadge = activeSetDef.short,
        statusText = activeSetSpell
            and ((activeTotemCount > 0) and string.format(L.SHAMAN_TOTEM_SET_COUNT, activeTotemCount) or L[activeSetDef.labelKey])
            or L.LABEL_NOT_LEARNED,
        statusColor = activeSetSpell and (activeTotemCount > 0 and C.ok or C.normal) or C.disabled,
        borderState = activeSetSpell and (activeTotemCount > 0 and "ok" or "normal") or "disabled",
        options = setOptions,
        onSelectOption = function(opt, didCast)
            if cfg and opt and SET_DEFS[opt.key] then
                cfg.preferredSet = opt.key
                if not didCast then
                    core.Print(string.format(L.OPTION_SELECTED, opt.label))
                end
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            for i = 1, #ELEMENT_ORDER do
                local elemKey = ELEMENT_ORDER[i]
                local elemDef = ELEMENT_DEFS[elemKey]
                local sid = st.assignedTotems and st.assignedTotems[elemKey]
                if sid then
                    local meta = core.SpellUtil.GetSpellMeta(sid)
                    tooltip:AddLine(string.format("  %s: %s", L[elemDef.labelKey], meta.name or tostring(sid)), 0.85, 0.92, 1.0)
                end
            end
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
        end,
    }

    -- 2. Totemic Recall / Totemic Call
    local activeRecallKey = st.activeRecallKey or "RECALL"
    local activeRecallDef = RECALL_DEFS[activeRecallKey] or RECALL_DEFS.RECALL
    local activeRecallSpell = st.activeRecallSpell
    local recallOptions = {}
    for i = 1, #RECALL_ORDER do
        local key = RECALL_ORDER[i]
        local def = RECALL_DEFS[key]
        local known = st.knownRecalls and st.knownRecalls[key] or nil
        recallOptions[#recallOptions + 1] = {
            key = key,
            label = L[def.labelKey],
            shortLabel = def.short,
            spellID = known and known.spellID or nil,
            iconSpellID = def.spellID,
            unit = nil,
            learned = known ~= nil,
            selected = (key == activeRecallKey),
        }
    end

    local recallDesc = {
        key = "totemRecall",
        globalName = "MajordomoBtnShamanRecall",
        section = "totems",
        label = L.LABEL_SHAMAN_RECALL,
        menuTitle = L.LABEL_SHAMAN_RECALL,
        visible = activeRecallSpell ~= nil,
        spellID = activeRecallSpell and activeRecallSpell.spellID or nil,
        iconSpellID = activeRecallDef.spellID,
        unit = nil,
        badge = "",
        topBadge = activeRecallDef.short,
        statusText = activeRecallSpell and L[activeRecallDef.labelKey] or L.LABEL_NOT_LEARNED,
        statusColor = activeRecallSpell and C.normal or C.disabled,
        borderState = activeRecallSpell and "normal" or "disabled",
        options = recallOptions,
        onSelectOption = function(opt, didCast)
            if cfg and opt and RECALL_DEFS[opt.key] then
                cfg.preferredRecall = opt.key
                if not didCast then
                    core.Print(string.format(L.OPTION_SELECTED, opt.label))
                end
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if activeRecallSpell then
                tooltip:AddLine(L.TIP_CLICK_TO_CAST, 0.6, 0.9, 0.6)
            end
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
        end,
    }

    -- 3. Shield (Lightning Shield / Water Shield with color-coded charge badge)
    local shieldKey = st.activeShieldKey or "LIGHTNING"
    local shieldDef = shamanModule.spells.shields[shieldKey] or shamanModule.spells.shields.LIGHTNING
    local shieldSpell = st.activeShieldSpell
    local shieldScan = st.selfShield

    local shieldBorder = "disabled"
    local shieldColor = C.disabled
    local shieldStatus = L.LABEL_NOT_LEARNED
    local shieldBadge = ""
    local shieldBadgeColor = nil
    local shieldTimer = nil

    if shieldSpell then
        if shieldScan and shieldScan.active then
            local apps = type(shieldScan.applications) == "number" and shieldScan.applications or 0
            local dur = core.FormatDuration(shieldScan.remaining)
            local hasTimed = (dur ~= "" and dur ~= "--")
            local baseText = (apps > 0) and string.format(L.SHAMAN_SHIELD_CHARGES, L.LABEL_ACTIVE, apps) or L.LABEL_ACTIVE
            shieldStatus = hasTimed and string.format("%s (%s)", baseText, dur) or baseText

            if apps > 0 then
                shieldBadge = tostring(apps)
                if apps <= 1 then
                    shieldBadgeColor = C.badgeAlert
                    shieldBorder = "alert"
                    shieldColor = C.alert
                elseif apps == 2 or shieldScan.needsRefresh then
                    shieldBadgeColor = C.warn
                    shieldBorder = "warn"
                    shieldColor = C.warn
                else
                    shieldBadgeColor = { 0.45, 0.85, 1.0 }
                    shieldBorder = "ok"
                    shieldColor = C.ok
                end
                if hasTimed and shieldScan.expirationTime and shieldScan.expirationTime > 0 then
                    shieldTimer = {
                        expirationTime = shieldScan.expirationTime,
                        duration = shieldScan.duration or 600,
                        statusBase = baseText,
                        keepBadge = true,
                    }
                end
            else
                shieldBadge = hasTimed and dur or ""
                shieldBorder = shieldScan.needsRefresh and "warn" or "ok"
                shieldColor = shieldScan.needsRefresh and C.warn or C.ok
                if hasTimed and shieldScan.expirationTime and shieldScan.expirationTime > 0 then
                    shieldTimer = {
                        expirationTime = shieldScan.expirationTime,
                        duration = shieldScan.duration or 600,
                        statusBase = baseText,
                    }
                end
            end
        else
            shieldBorder = "alert"
            shieldColor = C.alert
            shieldStatus = L.LABEL_MISSING
            shieldBadge = "!"
            shieldBadgeColor = C.badgeAlert
        end
    end

    local shieldOptions = {}
    for i = 1, #SHIELD_ORDER do
        local key = SHIELD_ORDER[i]
        local def = shamanModule.spells.shields[key]
        local known = st.knownShields and st.knownShields[key] or nil
        shieldOptions[#shieldOptions + 1] = {
            key = key,
            label = L[def.labelKey],
            shortLabel = def.short,
            spellID = known and known.spellID or nil,
            iconSpellID = def.iconSpellID,
            unit = "player",
            learned = known ~= nil,
            selected = (key == shieldKey),
        }
    end

    local shieldDesc = {
        key = "shield",
        globalName = "MajordomoBtnShamanShield",
        section = "buffs",
        label = L.LABEL_SHAMAN_SHIELD,
        menuTitle = L.LABEL_SHAMAN_SHIELD,
        spellID = shieldSpell and shieldSpell.spellID or nil,
        iconSpellID = shieldDef.iconSpellID,
        unit = "player",
        badge = shieldBadge,
        badgeColor = shieldBadgeColor,
        topBadge = shieldDef.short,
        statusText = shieldStatus,
        statusColor = shieldColor,
        borderState = shieldBorder,
        timer = shieldTimer,
        options = shieldOptions,
        onSelectOption = function(opt, didCast)
            if cfg and opt and shamanModule.spells.shields[opt.key] then
                cfg.preferredShield = opt.key
                if not didCast then
                    core.Print(string.format(L.OPTION_SELECTED, opt.label))
                end
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
        end,
    }

    -- 4. Weapon Imbue (Rockbiter / Flametongue / Frostbrand / Windfury; combat-safe via C_Item.GetWeaponEnchantInfo)
    local imbueKey = st.activeImbueKey or "ROCKBITER"
    local imbueDef = shamanModule.spells.imbues[imbueKey] or shamanModule.spells.imbues.ROCKBITER
    local imbueSpell = st.activeImbueSpell
    local we = st.weaponEnchants

    local imbueBorder = "disabled"
    local imbueColor = C.disabled
    local imbueStatus = L.LABEL_NOT_LEARNED
    local imbueBadge = ""
    local imbueBadgeColor = nil
    local imbueTimer = nil
    local imbueIconTexture = nil

    if imbueSpell then
        local mh = we and we.mh or { active = false, remaining = 0 }
        local oh = we and we.oh or nil
        if we and we.isDualWield and oh then
            if mh.active and oh.active then
                local minRem = math.min(mh.remaining, oh.remaining)
                local minExp = (mh.remaining <= oh.remaining) and mh.expirationTime or oh.expirationTime
                local dur = core.FormatDuration(minRem)
                local needsRefresh = mh.needsRefresh or oh.needsRefresh
                imbueBorder = needsRefresh and "warn" or "ok"
                imbueColor = needsRefresh and C.warn or C.ok
                imbueStatus = (dur ~= "") and string.format("%s (%s)", L.LABEL_ACTIVE, dur) or L.LABEL_ACTIVE
                imbueBadge = dur
                imbueIconTexture = mh.icon or oh.icon
                if minExp and minExp > 0 then
                    imbueTimer = {
                        expirationTime = minExp,
                        duration = math.max(3600, minRem),
                        statusBase = L.LABEL_ACTIVE,
                    }
                end
            elseif (not mh.active) and (not oh.active) then
                imbueBorder = "alert"
                imbueColor = C.alert
                imbueStatus = L.SHAMAN_IMBUE_BOTH_MISSING
                imbueBadge = "!"
                imbueBadgeColor = C.badgeAlert
            elseif not mh.active then
                imbueBorder = "alert"
                imbueColor = C.alert
                imbueStatus = L.SHAMAN_IMBUE_MH_MISSING
                imbueBadge = "MH"
                imbueBadgeColor = C.badgeAlert
                imbueIconTexture = oh.icon
            else
                imbueBorder = "warn"
                imbueColor = C.warn
                imbueStatus = L.SHAMAN_IMBUE_OH_MISSING
                imbueBadge = "OH"
                imbueBadgeColor = C.warn
                imbueIconTexture = mh.icon
            end
        else
            if mh.active then
                local dur = core.FormatDuration(mh.remaining)
                imbueBorder = mh.needsRefresh and "warn" or "ok"
                imbueColor = mh.needsRefresh and C.warn or C.ok
                imbueStatus = (dur ~= "") and string.format("%s (%s)", L.LABEL_ACTIVE, dur) or L.LABEL_ACTIVE
                imbueBadge = dur
                imbueIconTexture = mh.icon
                if mh.expirationTime and mh.expirationTime > 0 then
                    imbueTimer = {
                        expirationTime = mh.expirationTime,
                        duration = math.max(3600, mh.remaining or 0),
                        statusBase = L.LABEL_ACTIVE,
                    }
                end
            else
                imbueBorder = "alert"
                imbueColor = C.alert
                imbueStatus = L.LABEL_MISSING
                imbueBadge = "!"
                imbueBadgeColor = C.badgeAlert
            end
        end
    end

    local imbueOptions = {}
    for i = 1, #IMBUE_ORDER do
        local key = IMBUE_ORDER[i]
        local def = shamanModule.spells.imbues[key]
        local known = st.knownImbues and st.knownImbues[key] or nil
        imbueOptions[#imbueOptions + 1] = {
            key = key,
            label = L[def.labelKey],
            shortLabel = def.short,
            spellID = known and known.spellID or nil,
            iconSpellID = def.iconSpellID,
            unit = nil,
            learned = known ~= nil,
            selected = (key == imbueKey),
        }
    end

    local imbueDesc = {
        key = "imbue",
        globalName = "MajordomoBtnShamanImbue",
        section = "buffs",
        label = L.LABEL_SHAMAN_IMBUE,
        menuTitle = L.LABEL_SHAMAN_IMBUE,
        spellID = imbueSpell and imbueSpell.spellID or nil,
        iconSpellID = imbueDef.iconSpellID,
        iconTexture = imbueIconTexture,
        unit = nil,
        badge = imbueBadge,
        badgeColor = imbueBadgeColor,
        topBadge = imbueDef.short,
        statusText = imbueStatus,
        statusColor = imbueColor,
        borderState = imbueBorder,
        timer = imbueTimer,
        options = imbueOptions,
        onSelectOption = function(opt, didCast)
            if cfg and opt and shamanModule.spells.imbues[opt.key] then
                cfg.preferredImbue = opt.key
                if not didCast then
                    core.Print(string.format(L.OPTION_SELECTED, opt.label))
                end
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            local mh = we and we.mh
            local mhText = (mh and mh.active) and core.FormatDuration(mh.remaining) or L.LABEL_MISSING
            tooltip:AddLine(string.format(L.SHAMAN_IMBUE_TIP_MH, mhText),
                (mh and mh.active) and C.ok[1] or C.alert[1],
                (mh and mh.active) and C.ok[2] or C.alert[2],
                (mh and mh.active) and C.ok[3] or C.alert[3])
            if we and we.isDualWield and we.oh then
                local ohText = we.oh.active and core.FormatDuration(we.oh.remaining) or L.LABEL_MISSING
                tooltip:AddLine(string.format(L.SHAMAN_IMBUE_TIP_OH, ohText),
                    we.oh.active and C.ok[1] or C.warn[1],
                    we.oh.active and C.ok[2] or C.warn[2],
                    we.oh.active and C.ok[3] or C.warn[3])
            end
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
        end,
    }

    -- 5. Resurrection (Ancestral Spirit + dead group scan + Ankh count when Reincarnation known)
    local rezSpell = st.rezSpell
    local deadScan = st.deadScan
    local rezUnit = nil
    local rezBorder = "disabled"
    local rezColor = C.disabled
    local rezStatus = L.LABEL_NOT_LEARNED
    local rezBadge = ""
    local rezBadgeColor = nil

    if rezSpell then
        if deadScan and deadScan.deadCount and deadScan.deadCount > 0 then
            rezUnit = deadScan.nextUnit
            rezBorder = "alert"
            rezColor = C.alert
            rezBadge = tostring(deadScan.deadCount)
            rezBadgeColor = C.badgeAlert
            local deadLabel = string.format(L.DRUID_DEAD_COUNT, deadScan.deadCount)
            if deadScan.nextUnitName then
                if deadScan.nextUnitIsGhost then
                    rezStatus = string.format("%s (%s)", deadLabel, L.DRUID_DEAD_GHOST)
                elseif deadScan.nextUnitVisible then
                    rezStatus = string.format("%s - %s", deadLabel, deadScan.nextUnitName)
                else
                    rezStatus = string.format("%s (%s)", deadLabel, L.LABEL_OUT_OF_RANGE)
                end
            else
                rezStatus = deadLabel
            end
        elseif st.hasReincarnation then
            local ankhCount = st.ankhCount or 0
            rezBadge = tostring(ankhCount)
            local ankhVis = core.ReagentManager and core.ReagentManager.GetVisualState
                and core.ReagentManager.GetVisualState(ANKH_ITEM_ID, 2) or nil
            if ankhVis and (ankhVis.state == "empty" or ankhVis.state == "low") then
                rezBorder = (ankhVis.state == "empty") and "alert" or "warn"
                rezColor = ankhVis.color
                rezStatus = string.format(L.SHAMAN_ANKH_COUNT, ankhCount)
            else
                rezBorder = "normal"
                rezColor = C.normal
                rezStatus = L.SHAMAN_REZ_NAME
            end
        else
            rezBorder = "normal"
            rezColor = C.normal
            rezStatus = L.SHAMAN_REZ_NAME
        end
    end

    local rezDesc = {
        key = "rez",
        globalName = "MajordomoBtnShamanRez",
        section = "utility",
        sectionTitle = L.SECTION_SHAMAN_UTILITY,
        label = L.LABEL_SHAMAN_REZ,
        visible = rezSpell ~= nil,
        spellID = rezSpell and rezSpell.spellID or nil,
        iconSpellID = 2008,
        unit = rezUnit,
        badge = rezBadge,
        badgeColor = rezBadgeColor,
        topBadge = rezSpell and ("R" .. rezSpell.rank) or "",
        statusText = rezStatus,
        statusColor = rezColor,
        borderState = rezBorder,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if st.hasReincarnation then
                local ankhCount = st.ankhCount or 0
                local r, g, b = 0.85, 0.92, 1.0
                if ankhCount == 0 then
                    r, g, b = C.alert[1], C.alert[2], C.alert[3]
                elseif ankhCount < 2 then
                    r, g, b = C.warn[1], C.warn[2], C.warn[3]
                end
                tooltip:AddLine(string.format(L.SHAMAN_ANKH_COUNT, ankhCount), r, g, b)
            end
            if deadScan and deadScan.deadCount and deadScan.deadCount > 0 then
                tooltip:AddLine(string.format(L.DRUID_TIP_DEAD_HEADER, deadScan.deadCount), 1.0, 0.45, 0.45)
                local limit = math.min(#deadScan.deadUnits, 10)
                for idx = 1, limit do
                    local entry = deadScan.deadUnits[idx]
                    local suffix = ""
                    if entry.isGhost then
                        suffix = " (" .. L.DRUID_DEAD_GHOST .. ")"
                    elseif not entry.isVisible then
                        suffix = " (" .. L.LABEL_OUT_OF_RANGE .. ")"
                    end
                    tooltip:AddLine("  - " .. tostring(entry.name) .. suffix, 0.9, 0.9, 0.9)
                end
                if deadScan.nextUnitName then
                    tooltip:AddLine(string.format(L.DRUID_TIP_CLICK_TO_REZ, deadScan.nextUnitName), 0.6, 0.9, 0.6)
                end
            elseif rezSpell then
                tooltip:AddLine(L.TIP_CLICK_TO_CAST, 0.6, 0.9, 0.6)
            end
        end,
    }

    return {
        setDesc,
        BuildElementDescriptor(core, st, cfg, "EARTH"),
        BuildElementDescriptor(core, st, cfg, "FIRE"),
        BuildElementDescriptor(core, st, cfg, "WATER"),
        BuildElementDescriptor(core, st, cfg, "AIR"),
        recallDesc,
        shieldDesc,
        imbueDesc,
        rezDesc,
    }
end

function shamanModule.GetSummaryStatus(core)
    local st = shamanModule.state
    local C = core.ActionUtil.COLORS

    if st.rezSpell and st.deadScan and st.deadScan.deadCount and st.deadScan.deadCount > 0 then
        return {
            text = string.format("%s: %s", L.LABEL_SHAMAN_REZ, string.format(L.DRUID_DEAD_COUNT, st.deadScan.deadCount)),
            color = C.summaryAlert,
        }
    end

    if st.activeImbueSpell and st.weaponEnchants then
        local we = st.weaponEnchants
        if not we.mh.active then
            return {
                text = string.format("%s: %s", L.LABEL_SHAMAN_IMBUE, L.LABEL_MISSING),
                color = C.summaryAlert,
            }
        end
        if we.isDualWield and we.oh and not we.oh.active then
            return {
                text = string.format("%s: %s", L.LABEL_SHAMAN_IMBUE, L.SHAMAN_IMBUE_OH_MISSING),
                color = C.warn,
            }
        end
        if we.mh.needsRefresh or (we.isDualWield and we.oh and we.oh.needsRefresh) then
            local rem = (we.isDualWield and we.oh) and math.min(we.mh.remaining, we.oh.remaining) or we.mh.remaining
            local exp = (we.isDualWield and we.oh and we.oh.remaining < we.mh.remaining) and we.oh.expirationTime or we.mh.expirationTime
            return {
                text = string.format("%s: %s", L.LABEL_SHAMAN_IMBUE, core.FormatDuration(rem)),
                color = C.warn,
                timer = (exp and exp > 0) and { expirationTime = exp, prefix = L.LABEL_SHAMAN_IMBUE } or nil,
            }
        end
    end

    if st.activeShieldSpell and st.selfShield then
        if not st.selfShield.active then
            return {
                text = string.format("%s: %s", L.LABEL_SHAMAN_SHIELD, L.LABEL_MISSING),
                color = C.summaryAlert,
            }
        end
        if (st.selfShield.applications or 0) == 1 then
            return {
                text = string.format("%s: %s", L.LABEL_SHAMAN_SHIELD, string.format(L.SHAMAN_SHIELD_CHARGES, L.LABEL_ACTIVE, 1)),
                color = C.summaryAlert,
            }
        end
        if st.selfShield.needsRefresh or (st.selfShield.applications or 0) == 2 then
            return {
                text = string.format("%s: %s", L.LABEL_SHAMAN_SHIELD, core.FormatDuration(st.selfShield.remaining)),
                color = C.warn,
                timer = (st.selfShield.expirationTime and st.selfShield.expirationTime > 0)
                    and { expirationTime = st.selfShield.expirationTime, prefix = L.LABEL_SHAMAN_SHIELD } or nil,
            }
        end
    end

    local reagentAlert = core.ReagentManager and core.ReagentManager.GetSummaryAlert
        and core.ReagentManager.GetSummaryAlert()
    if reagentAlert then
        return reagentAlert
    end

    return {
        text = L.LABEL_READY,
        color = C.summaryReady,
    }
end

function shamanModule.GetReagentSpecs(core)
    local hasReincarnation = core.SpellUtil.IsSpellKnownSafe(REINCARNATION_SPELL_ID)
    local hasWaterBreathing = core.SpellUtil.IsSpellKnownSafe(WATER_BREATHING_SPELL_ID)
    local hasWaterWalking = core.SpellUtil.IsSpellKnownSafe(WATER_WALKING_SPELL_ID)

    return {
        {
            itemID = ANKH_ITEM_ID,
            label = L.REAGENT_NAME_ANKH,
            stackSize = 5,
            defaultLow = 2,
            defaultTarget = 5,
            learned = hasReincarnation,
            spellIDs = { REINCARNATION_SPELL_ID },
        },
        {
            itemID = SHINY_FISH_SCALES_ID,
            label = L.REAGENT_NAME_FISH_SCALES,
            stackSize = 20,
            defaultLow = 5,
            defaultTarget = 20,
            learned = hasWaterBreathing,
            spellIDs = { WATER_BREATHING_SPELL_ID },
        },
        {
            itemID = FISH_OIL_ID,
            label = L.REAGENT_NAME_FISH_OIL,
            stackSize = 20,
            defaultLow = 5,
            defaultTarget = 20,
            learned = hasWaterWalking,
            spellIDs = { WATER_WALKING_SPELL_ID },
        },
    }
end

function shamanModule.GetHelpLines()
    return { L.HELP_SHAMAN_SHIELD, L.HELP_SHAMAN_IMBUE, L.HELP_SHAMAN_TOTEMSET }
end

function shamanModule.HandleSlashCommand(core, cmd, arg)
    local cfg = GetConfig(core)
    if not cfg then
        return false
    end

    if cmd == "shield" then
        if core.IsInCombat() then
            core.Print(L.COMBAT_BLOCKED)
            return true
        end
        cfg.preferredShield = (cfg.preferredShield == "WATER") and "LIGHTNING" or "WATER"
        local def = shamanModule.spells.shields[cfg.preferredShield]
        core.Print(string.format(L.OPTION_SELECTED, L[def.labelKey]))
        core.RequestRefresh("SHAMAN_SHIELD_CMD")
        return true
    end

    if cmd == "imbue" then
        if core.IsInCombat() then
            core.Print(L.COMBAT_BLOCKED)
            return true
        end
        local key = arg and string.upper(arg) or ""
        if key == "" then
            local nextIdx = 1
            for i = 1, #IMBUE_ORDER do
                if IMBUE_ORDER[i] == cfg.preferredImbue then
                    nextIdx = (i % #IMBUE_ORDER) + 1
                    break
                end
            end
            key = IMBUE_ORDER[nextIdx]
        end
        if not shamanModule.spells.imbues[key] then
            core.Print(L.HELP_SHAMAN_IMBUE)
            return true
        end
        cfg.preferredImbue = key
        core.Print(string.format(L.OPTION_SELECTED, L[shamanModule.spells.imbues[key].labelKey]))
        core.RequestRefresh("SHAMAN_IMBUE_CMD")
        return true
    end

    if cmd == "totemset" then
        if core.IsInCombat() then
            core.Print(L.COMBAT_BLOCKED)
            return true
        end
        local key = arg and string.upper(arg) or ""
        if key == "" then
            local nextIdx = 1
            for i = 1, #SET_ORDER do
                if SET_ORDER[i] == cfg.preferredSet then
                    nextIdx = (i % #SET_ORDER) + 1
                    break
                end
            end
            key = SET_ORDER[nextIdx]
        end
        if not SET_DEFS[key] then
            core.Print(L.HELP_SHAMAN_TOTEMSET)
            return true
        end
        cfg.preferredSet = key
        core.Print(string.format(L.OPTION_SELECTED, L[SET_DEFS[key].labelKey]))
        core.RequestRefresh("SHAMAN_TOTEMSET_CMD")
        return true
    end

    return false
end

function shamanModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    local setOpts = {}
    for i = 1, #SET_ORDER do
        local k = SET_ORDER[i]
        setOpts[#setOpts + 1] = { id = k, label = L[SET_DEFS[k].labelKey] }
    end
    local imbueOpts = {}
    for i = 1, #IMBUE_ORDER do
        local k = IMBUE_ORDER[i]
        imbueOpts[#imbueOpts + 1] = { id = k, label = L[shamanModule.spells.imbues[k].labelKey] }
    end

    return {
        {
            type = "choice",
            key = "preferredSet",
            section = L.SECTION_TOTEMS,
            label = L.LABEL_SHAMAN_TOTEM_SET,
            options = setOpts,
            get = function()
                return (cfg and cfg.preferredSet) or "ELEMENTS"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and SET_DEFS[val] then
                    cfg.preferredSet = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "preferredShield",
            section = L.SECTION_BUFFS,
            label = L.LABEL_SHAMAN_SHIELD,
            options = {
                { id = "LIGHTNING", label = L.SHAMAN_SHIELD_LIGHTNING },
                { id = "WATER", label = L.SHAMAN_SHIELD_WATER },
            },
            get = function()
                return (cfg and cfg.preferredShield) or "LIGHTNING"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and shamanModule.spells.shields[val] then
                    cfg.preferredShield = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "preferredImbue",
            section = L.SECTION_BUFFS,
            label = L.LABEL_SHAMAN_IMBUE,
            options = imbueOpts,
            get = function()
                return (cfg and cfg.preferredImbue) or "ROCKBITER"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and shamanModule.spells.imbues[val] then
                    cfg.preferredImbue = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
    }
end

function shamanModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.preferredSet = "ELEMENTS"
    cfg.preferredRecall = "RECALL"
    cfg.preferredShield = "LIGHTNING"
    cfg.preferredImbue = "ROCKBITER"
    core.RequestRefresh("MODULE_SETTINGS_RESET")
end

ns.RegisterModule("SHAMAN", shamanModule)
