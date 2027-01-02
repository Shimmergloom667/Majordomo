local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Priest Module
-- =============================================================================
-- Empirically verified in WoW Forever 1.60.1 (Build 71619, 02.01.2027) via
-- ForeverProbe v0.13.0 (`/probe verify priest` 97 OK / 26 MISSING / 0 ERR and
-- live `/probe priest` out-of-combat & combat snapshots):
--   - Power Word: Fortitude R1-R6 (1243..10938, live duration 3600s / 1h) &
--     Prayer of Fortitude R1-R2 (21562 -> 17028 Holy Candle, 21564 -> 17029
--     Sacred Candle; party & raid).
--   - Divine Spirit R1-R4 (14752..27841, 1h) & Prayer of Spirit R1 (27681 ->
--     17029 Sacred Candle; party & raid).
--   - Shadow Protection R1-R3 (976..10958, 10m) & Prayer of Shadow Protection
--     R1 (27683 -> 17029 Sacred Candle; party & raid).
--   - Inner Fire R1-R6 (588..10952; armor + charges) with low-charge warning.
--   - Shadowform (15473; hybrid Shapeshift + Aura + combat cast tracking).
--   - Resurrection R1-R5 (2006..20770) with dead group-member scan.
--   - Fear Ward (6346; 10m buff, 30s CD; Auto Tank / Pinned / Off).
--   - Power Infusion (10060; Forever buffs Priest AND target; 180s CD, pinned
--     caster partner via right-click menu).
--   - Utility: Levitate (1706 -> 17056 Light Feather), Lightwell R1-R3,
--     Shackle Undead, Mind Soothe, Mind Vision, Mind Control, plus Classic
--     racial priest spells (Shadowguard, Touch of Weakness, Feedback,
--     Elune's Grace single rank 2651).
--   - C_Traits talent trees live-verified: 613 Discipline, 56 Holy, 78 Shadow.
-- =============================================================================

local HOLY_CANDLE_ID = 17028
local SACRED_CANDLE_ID = 17029
local LIGHT_FEATHER_ID = 17056

local SHADOWFORM_SPELL_ID = 15473
local FEAR_WARD_SPELL_ID = 6346
local POWER_INFUSION_SPELL_ID = 10060
local LEVITATE_SPELL_ID = 1706

local INNER_FIRE_DURATION = 600   -- 10 min
local FEAR_WARD_CD_SEC = 30       -- 30 sec cooldown
local POWER_INFUSION_CD_SEC = 180 -- 3 min cooldown

local DEFAULT_FORT_ICON = 135987
local DEFAULT_SPIRIT_ICON = 135898
local DEFAULT_SHADOW_PROT_ICON = 136121
local DEFAULT_INNER_FIRE_ICON = 135926
local DEFAULT_SHADOWFORM_ICON = 136200
local DEFAULT_FEAR_WARD_ICON = 135902
local DEFAULT_PI_ICON = 135939
local DEFAULT_REZ_ICON = 135955
local DEFAULT_UTILITY_ICON = 135928

local MANA_CLASSES = {
    MAGE = true,
    PRIEST = true,
    WARLOCK = true,
    DRUID = true,
    PALADIN = true,
    SHAMAN = true,
    HUNTER = true,
}

local CASTER_PRIORITY = {
    MAGE = 1,
    WARLOCK = 2,
    PRIEST = 3,
    DRUID = 4,
    SHAMAN = 5,
    PALADIN = 6,
    HUNTER = 7,
    ROGUE = 8,
    WARRIOR = 9,
}

local SHADOW_PROT_MODES = { "OFF", "SELF", "GROUP" }
local VALID_SHADOW_PROT_MODES = { OFF = true, SELF = true, GROUP = true }
local VALID_FEAR_WARD_MODES = { AUTO = true, PIN = true, OFF = true }

local priestModule = {
    id = "PRIEST",
    displayName = L.MODULE_PRIEST_NAME,

    manaClasses = MANA_CLASSES,

    spells = {
        fortitude = {
            { rank = 1, spellID = 1243 },  -- L1
            { rank = 2, spellID = 1244 },  -- L12
            { rank = 3, spellID = 1245 },  -- L24
            { rank = 4, spellID = 2791 },  -- L36
            { rank = 5, spellID = 10937 }, -- L48
            { rank = 6, spellID = 10938 }, -- L60
        },
        prayerFortitude = {
            { rank = 1, spellID = 21562, reagentID = HOLY_CANDLE_ID },   -- L48
            { rank = 2, spellID = 21564, reagentID = SACRED_CANDLE_ID }, -- L60
        },
        spirit = {
            { rank = 1, spellID = 14752 }, -- L30
            { rank = 2, spellID = 14818 }, -- L40
            { rank = 3, spellID = 14819 }, -- L50
            { rank = 4, spellID = 27841 }, -- L60
        },
        prayerSpirit = {
            { rank = 1, spellID = 27681, reagentID = SACRED_CANDLE_ID }, -- L60
        },
        shadowProt = {
            { rank = 1, spellID = 976 },   -- L30
            { rank = 2, spellID = 10957 }, -- L42
            { rank = 3, spellID = 10958 }, -- L56
        },
        prayerShadowProt = {
            { rank = 1, spellID = 27683, reagentID = SACRED_CANDLE_ID }, -- L56
        },
        innerFire = {
            { rank = 1, spellID = 588 },   -- L12
            { rank = 2, spellID = 7128 },  -- L20
            { rank = 3, spellID = 602 },   -- L30
            { rank = 4, spellID = 1006 },  -- L40
            { rank = 5, spellID = 10951 }, -- L50
            { rank = 6, spellID = 10952 }, -- L60
        },
        shadowform = {
            { rank = 1, spellID = SHADOWFORM_SPELL_ID }, -- L40 Shadow talent
        },
        resurrection = {
            { rank = 1, spellID = 2006 },  -- L10
            { rank = 2, spellID = 2010 },  -- L22
            { rank = 3, spellID = 10880 }, -- L34
            { rank = 4, spellID = 10881 }, -- L46
            { rank = 5, spellID = 20770 }, -- L58
        },
        fearWard = {
            { rank = 1, spellID = FEAR_WARD_SPELL_ID }, -- Racial / Dwarf
        },
        powerInfusion = {
            { rank = 1, spellID = POWER_INFUSION_SPELL_ID }, -- Discipline talent
        },
        levitate = {
            { rank = 1, spellID = LEVITATE_SPELL_ID, reagentID = LIGHT_FEATHER_ID },
        },
        lightwell = {
            { rank = 1, spellID = 724 },
            { rank = 2, spellID = 27870 },
            { rank = 3, spellID = 27871 },
        },
        shackleUndead = {
            { rank = 1, spellID = 9484 },
            { rank = 2, spellID = 9485 },
            { rank = 3, spellID = 10955 },
        },
        mindSoothe = {
            { rank = 1, spellID = 453 },
            { rank = 2, spellID = 8192 },
            { rank = 3, spellID = 10953 },
        },
        mindVision = {
            { rank = 1, spellID = 2096 },
            { rank = 2, spellID = 10909 },
        },
        mindControl = {
            { rank = 1, spellID = 605 },
            { rank = 2, spellID = 10911 },
            { rank = 3, spellID = 10912 },
        },
        shadowguard = {
            { rank = 1, spellID = 18137 }, -- Troll racial
            { rank = 2, spellID = 19308 },
            { rank = 3, spellID = 19309 },
            { rank = 4, spellID = 19310 },
            { rank = 5, spellID = 19311 },
            { rank = 6, spellID = 19312 },
        },
        touchOfWeakness = {
            { rank = 1, spellID = 2652 }, -- Undead racial
            { rank = 2, spellID = 19261 },
            { rank = 3, spellID = 19262 },
            { rank = 4, spellID = 19264 },
            { rank = 5, spellID = 19265 },
            { rank = 6, spellID = 19266 },
        },
        feedback = {
            { rank = 1, spellID = 13896 }, -- Human racial
            { rank = 2, spellID = 19271 },
            { rank = 3, spellID = 19273 },
            { rank = 4, spellID = 19274 },
            { rank = 5, spellID = 19275 },
        },
        elunesGrace = {
            { rank = 1, spellID = 2651 }, -- Night Elf racial (single rank in Forever)
        },
    },

    state = {},
}

local UTILITY_DEFS = {
    { key = "LEVITATE",          listKey = "levitate",        short = "LEV", labelKey = "PRIEST_UTIL_LEVITATE",     iconID = 135928, unit = "player", reagentID = LIGHT_FEATHER_ID },
    { key = "LIGHTWELL",         listKey = "lightwell",       short = "LW",  labelKey = "PRIEST_UTIL_LIGHTWELL",    iconID = 135980 },
    { key = "SHADOWGUARD",       listKey = "shadowguard",     short = "SG",  labelKey = "PRIEST_UTIL_SHADOWGUARD",  iconID = 136051, unit = "player" },
    { key = "TOUCH_OF_WEAKNESS", listKey = "touchOfWeakness", short = "ToW", labelKey = "PRIEST_UTIL_TOUCH_WEAK",   iconID = 136143, unit = "player" },
    { key = "FEEDBACK",          listKey = "feedback",        short = "FB",  labelKey = "PRIEST_UTIL_FEEDBACK",     iconID = 136189, unit = "player" },
    { key = "ELUNES_GRACE",      listKey = "elunesGrace",     short = "EG",  labelKey = "PRIEST_UTIL_ELUNES_GRACE", iconID = 135900, unit = "player" },
    { key = "SHACKLE",           listKey = "shackleUndead",   short = "SHK", labelKey = "PRIEST_UTIL_SHACKLE",      iconID = 136091 },
    { key = "MIND_SOOTHE",       listKey = "mindSoothe",      short = "MS",  labelKey = "PRIEST_UTIL_MIND_SOOTHE",  iconID = 135933 },
    { key = "MIND_VISION",       listKey = "mindVision",      short = "MV",  labelKey = "PRIEST_UTIL_MIND_VISION",  iconID = 135934 },
    { key = "MIND_CONTROL",      listKey = "mindControl",     short = "MC",  labelKey = "PRIEST_UTIL_MIND_CONTROL", iconID = 136206 },
}

local fortValidSet = nil
local spiritValidSet = nil
local shadowProtValidSet = nil
local innerFireValidSet = nil
local shadowformValidSet = { [SHADOWFORM_SPELL_ID] = true }
local fearWardValidSet = { [FEAR_WARD_SPELL_ID] = true }
local innerFireCastSet = nil

local function Now()
    return (type(GetTime) == "function") and GetTime() or 0
end

local function GetConfig(core)
    return core.db and core.db.moduleConfig and core.db.moduleConfig.PRIEST
end

local function SafeUnitName(core, unit)
    if type(unit) ~= "string" or type(UnitName) ~= "function" then
        return nil
    end
    local ok, name = pcall(UnitName, unit)
    if ok and type(name) == "string" and name ~= "" and not core.IsSecret(name) then
        return name
    end
    return nil
end

local function CollectGroupMembers(core)
    local members = {}
    local function PushUnit(unit)
        if not (UnitExists and UnitExists(unit)) then
            return
        end
        if UnitIsConnected and not UnitIsConnected(unit) then
            return
        end
        local name = SafeUnitName(core, unit) or unit
        local _, classFile = UnitClass(unit)
        local isPlayer = (unit == "player") or (UnitIsUnit and UnitIsUnit(unit, "player")) or false
        local isDead = (UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)) and true or false
        local isTank = false
        if core.SpecInspector and type(core.SpecInspector.IsTank) == "function" then
            local okT, resT = pcall(core.SpecInspector.IsTank, unit)
            if okT and resT then
                isTank = true
            end
        elseif type(UnitGroupRolesAssigned) == "function" then
            local okR, role = pcall(UnitGroupRolesAssigned, unit)
            if okR and not core.IsSecret(role) and role == "TANK" then
                isTank = true
            end
        end
        members[#members + 1] = {
            unit = unit,
            name = name,
            classFile = classFile,
            isPlayer = isPlayer,
            isDead = isDead,
            isTank = isTank,
        }
    end

    if IsInRaid and IsInRaid() then
        local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
        for i = 1, count do
            PushUnit("raid" .. i)
        end
    elseif IsInGroup and IsInGroup() then
        PushUnit("player")
        local count = (GetNumSubgroupMembers and GetNumSubgroupMembers()) or 0
        for i = 1, count do
            PushUnit("party" .. i)
        end
    else
        PushUnit("player")
    end

    return members
end

local function FindMemberByName(members, targetName)
    if type(targetName) ~= "string" or targetName == "" then
        return nil
    end
    local lower = string.lower(targetName)
    for i = 1, #members do
        if string.lower(members[i].name or "") == lower then
            return members[i]
        end
    end
    return nil
end

local function ReadSpellCooldownRemaining(core, spellID, lastCastAt, fallbackDuration)
    local now = Now()
    if (not core.IsInCombat()) and C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local ok, cd = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and type(cd) == "table" and not core.IsSecret(cd) then
            local start = cd.startTime
            local dur = cd.duration
            if type(start) == "number" and type(dur) == "number"
                and not core.IsSecret(start) and not core.IsSecret(dur)
            then
                if start > 0 and dur > 1.5 then
                    local rem = math.max(0, (start + dur) - now)
                    return rem, start, dur
                end
                return 0, 0, 0
            end
        end
    end
    if type(lastCastAt) == "number" and lastCastAt > 0 and type(fallbackDuration) == "number" and fallbackDuration > 0 then
        local rem = math.max(0, (lastCastAt + fallbackDuration) - now)
        if rem > 0 then
            return rem, lastCastAt, fallbackDuration
        end
    end
    return 0, 0, 0
end

local function ReadShadowformFromShapeshift(core)
    if type(GetNumShapeshiftForms) ~= "function" or type(GetShapeshiftFormInfo) ~= "function" then
        return nil
    end
    local okN, numForms = pcall(GetNumShapeshiftForms)
    if not okN or core.IsSecret(numForms) or type(numForms) ~= "number" or numForms <= 0 then
        return nil
    end
    for i = 1, numForms do
        local okI, _, active, _, spellID = pcall(GetShapeshiftFormInfo, i)
        if okI and not core.IsSecret(spellID) and spellID == SHADOWFORM_SPELL_ID and not core.IsSecret(active) then
            return active and true or false
        end
    end
    return nil
end

local function GetShadowProtModeLabel(mode)
    if mode == "SELF" then
        return L.PRIEST_SHADOW_PROT_SELF
    elseif mode == "GROUP" then
        return L.PRIEST_SHADOW_PROT_GROUP
    end
    return L.PRIEST_SHADOW_PROT_OFF
end

local function GetFearWardModeLabel(mode)
    if mode == "PIN" then
        return L.PRIEST_FEAR_WARD_MODE_PIN
    elseif mode == "OFF" then
        return L.PRIEST_FEAR_WARD_MODE_OFF
    end
    return L.PRIEST_FEAR_WARD_MODE_AUTO
end

-- =============================================================================
-- Lifecycle & State Refresh
-- =============================================================================

function priestModule.OnInitialize(core)
    if type(core.db.moduleConfig.PRIEST) ~= "table" then
        core.db.moduleConfig.PRIEST = {}
    end
    local cfg = core.db.moduleConfig.PRIEST

    if cfg.preferredFortitude ~= "SINGLE" and cfg.preferredFortitude ~= "GROUP" then
        cfg.preferredFortitude = "SINGLE"
    end
    if cfg.preferredSpirit ~= "SINGLE" and cfg.preferredSpirit ~= "GROUP" then
        cfg.preferredSpirit = "SINGLE"
    end
    if cfg.preferredShadowProt ~= "SINGLE" and cfg.preferredShadowProt ~= "GROUP" then
        cfg.preferredShadowProt = "SINGLE"
    end
    if not VALID_SHADOW_PROT_MODES[cfg.shadowProtMode] then
        cfg.shadowProtMode = "OFF"
    end
    if type(cfg.innerFireMinCharges) ~= "number" then
        cfg.innerFireMinCharges = 3
    else
        cfg.innerFireMinCharges = math.max(0, math.min(20, math.floor(cfg.innerFireMinCharges)))
    end
    if cfg.warnShadowform == nil then
        cfg.warnShadowform = true
    end
    if not VALID_FEAR_WARD_MODES[cfg.fearWardMode] then
        cfg.fearWardMode = "AUTO"
    end
    if cfg.showUtilityButton == nil then
        cfg.showUtilityButton = true
    end

    fortValidSet = core.SpellUtil.BuildSpellIdSet({
        priestModule.spells.fortitude,
        priestModule.spells.prayerFortitude,
    })
    spiritValidSet = core.SpellUtil.BuildSpellIdSet({
        priestModule.spells.spirit,
        priestModule.spells.prayerSpirit,
    })
    shadowProtValidSet = core.SpellUtil.BuildSpellIdSet({
        priestModule.spells.shadowProt,
        priestModule.spells.prayerShadowProt,
    })
    innerFireValidSet = core.SpellUtil.BuildSpellIdSet({
        priestModule.spells.innerFire,
    })
    innerFireCastSet = innerFireValidSet

    priestModule.state = {
        lastInnerFireCastAt = 0,
        lastFearWardCastAt = 0,
        lastPICastAt = 0,
        shadowformActive = false,
        shadowformViaShapeshift = false,
    }
end

function priestModule.SetShadowProtMode(core, mode)
    if core.IsInCombat() then
        core.Print(L.COMBAT_BLOCKED)
        return false
    end
    local cfg = GetConfig(core)
    if not cfg then
        return false
    end

    local targetMode = mode and string.upper(mode) or nil
    if not targetMode or targetMode == "" then
        local nextIdx = 1
        for i = 1, #SHADOW_PROT_MODES do
            if SHADOW_PROT_MODES[i] == cfg.shadowProtMode then
                nextIdx = (i % #SHADOW_PROT_MODES) + 1
                break
            end
        end
        targetMode = SHADOW_PROT_MODES[nextIdx]
    end
    if not VALID_SHADOW_PROT_MODES[targetMode] then
        return false
    end

    cfg.shadowProtMode = targetMode
    core.Print(string.format(L.PRIEST_SHADOW_PROT_MODE_CHANGED, GetShadowProtModeLabel(targetMode)))
    core.RequestRefresh("PRIEST_SHADOW_PROT_MODE")
    return true
end

function priestModule.OnPlayerSpellCast(core, spellID)
    if type(spellID) ~= "number" or core.IsSecret(spellID) then
        return false
    end
    local st = priestModule.state
    local now = Now()

    if innerFireCastSet and innerFireCastSet[spellID] then
        st.lastInnerFireCastAt = now
        if st.selfInnerFire then
            st.selfInnerFire = {
                active = true,
                needsRefresh = false,
                remaining = INNER_FIRE_DURATION,
                duration = INNER_FIRE_DURATION,
                expirationTime = now + INNER_FIRE_DURATION,
                applications = st.selfInnerFire.applications or 0,
                spellId = spellID,
            }
        end
        return true
    end

    if spellID == SHADOWFORM_SPELL_ID then
        local sfShift = ReadShadowformFromShapeshift(core)
        if sfShift ~= nil then
            st.shadowformActive = sfShift
            st.shadowformViaShapeshift = true
        else
            st.shadowformActive = not st.shadowformActive
        end
        return true
    end

    if spellID == FEAR_WARD_SPELL_ID then
        st.lastFearWardCastAt = now
        st.fearWardCdRemaining = FEAR_WARD_CD_SEC
        st.fearWardCdStart = now
        st.fearWardCdDuration = FEAR_WARD_CD_SEC
        return true
    end

    if spellID == POWER_INFUSION_SPELL_ID then
        st.lastPICastAt = now
        st.piCdRemaining = POWER_INFUSION_CD_SEC
        st.piCdStart = now
        st.piCdDuration = POWER_INFUSION_CD_SEC
        return true
    end

    return false
end

function priestModule.OnCombatStateChange(core, event)
    if event == "UPDATE_SHAPESHIFT_FORM" then
        local sfShift = ReadShadowformFromShapeshift(core)
        if sfShift ~= nil then
            local st = priestModule.state
            local changed = (st.shadowformActive ~= sfShift)
            st.shadowformActive = sfShift
            st.shadowformViaShapeshift = true
            return changed
        end
    end
    return false
end

function priestModule.RefreshState(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    local st = priestModule.state

    -- 1. Learned spells
    local fortSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.fortitude)
    local prayerFortSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.prayerFortitude)
    local spiritSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.spirit)
    local prayerSpiritSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.prayerSpirit)
    local shadowProtSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.shadowProt)
    local prayerShadowProtSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.prayerShadowProt)
    local innerFireSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.innerFire)
    local shadowformSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.shadowform)
    local rezSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.resurrection)
    local fearWardSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.fearWard)
    local piSpell = core.SpellUtil.GetHighestKnownSpell(priestModule.spells.powerInfusion)

    -- Active Single vs. Prayer modes
    local activeFortSpell = fortSpell
    local effectiveFortMode = "SINGLE"
    if cfg.preferredFortitude == "GROUP" and prayerFortSpell then
        activeFortSpell = prayerFortSpell
        effectiveFortMode = "GROUP"
    elseif not fortSpell and prayerFortSpell then
        activeFortSpell = prayerFortSpell
        effectiveFortMode = "GROUP"
    end

    local activeSpiritSpell = spiritSpell
    local effectiveSpiritMode = "SINGLE"
    if cfg.preferredSpirit == "GROUP" and prayerSpiritSpell then
        activeSpiritSpell = prayerSpiritSpell
        effectiveSpiritMode = "GROUP"
    elseif not spiritSpell and prayerSpiritSpell then
        activeSpiritSpell = prayerSpiritSpell
        effectiveSpiritMode = "GROUP"
    end

    local activeShadowProtSpell = shadowProtSpell
    local effectiveShadowProtMode = "SINGLE"
    if cfg.preferredShadowProt == "GROUP" and prayerShadowProtSpell then
        activeShadowProtSpell = prayerShadowProtSpell
        effectiveShadowProtMode = "GROUP"
    elseif not shadowProtSpell and prayerShadowProtSpell then
        activeShadowProtSpell = prayerShadowProtSpell
        effectiveShadowProtMode = "GROUP"
    end

    -- 2. Reagents
    local holyCandleCount = core.SpellUtil.CountItemSafe(HOLY_CANDLE_ID)
    local sacredCandleCount = core.SpellUtil.CountItemSafe(SACRED_CANDLE_ID)
    local lightFeatherCount = core.SpellUtil.CountItemSafe(LIGHT_FEATHER_ID)

    -- 3. Buff & Dead Scans (out of combat)
    local threshold = core.db.buffRefreshThreshold or 300
    local fortRangeSpellID = (fortSpell and fortSpell.spellID) or (activeFortSpell and activeFortSpell.spellID)
    local groupFort = core.BuffScanner.ScanGroup(fortValidSet, nil, threshold, fortRangeSpellID)

    local spiritRangeSpellID = (spiritSpell and spiritSpell.spellID) or (activeSpiritSpell and activeSpiritSpell.spellID)
    local groupSpirit = (spiritSpell or prayerSpiritSpell)
        and core.BuffScanner.ScanGroup(spiritValidSet, MANA_CLASSES, threshold, spiritRangeSpellID)
        or nil

    local shadowProtMode = cfg.shadowProtMode or "OFF"
    local selfShadowProt = nil
    local groupShadowProt = nil
    if shadowProtSpell or prayerShadowProtSpell then
        if shadowProtMode == "SELF" or shadowProtMode == "OFF" then
            selfShadowProt = core.BuffScanner.ScanSelf(shadowProtValidSet, threshold)
        elseif shadowProtMode == "GROUP" then
            local spRange = (shadowProtSpell and shadowProtSpell.spellID) or (activeShadowProtSpell and activeShadowProtSpell.spellID)
            groupShadowProt = core.BuffScanner.ScanGroup(shadowProtValidSet, nil, threshold, spRange)
        end
    end

    local selfInnerFire = innerFireSpell and core.BuffScanner.ScanSelf(innerFireValidSet, threshold) or nil

    -- Shadowform (hybrid Shapeshift + Aura)
    local sfShift = ReadShadowformFromShapeshift(core)
    if sfShift ~= nil then
        st.shadowformActive = sfShift
        st.shadowformViaShapeshift = true
    elseif shadowformSpell and (not core.IsInCombat()) then
        local sfScan = core.BuffScanner.ScanSelf(shadowformValidSet, 0)
        if sfScan then
            st.shadowformActive = sfScan.active and true or false
            st.shadowformViaShapeshift = false
        end
    end

    -- Spec detection (for Shadowform warning hint)
    local playerSpec = nil
    if core.SpecInspector and type(core.SpecInspector.GetSpec) == "function" then
        local okS, sp = pcall(core.SpecInspector.GetSpec, "player")
        if okS and type(sp) == "string" then
            playerSpec = sp
        end
    end

    -- Dead members for Resurrection
    local deadScan = rezSpell and core.BuffScanner.ScanDeadGroupMembers(rezSpell.spellID) or nil

    -- Group members for Fear Ward & Power Infusion
    local members = CollectGroupMembers(core)

    -- 4. Fear Ward target & buff check
    local fearWardMode = cfg.fearWardMode or "AUTO"
    local fwTargetUnit = "player"
    local fwTargetName = SafeUnitName(core, "player") or "player"
    local fwIsPinned = false
    if fearWardMode == "PIN" and cfg.fearWardTargetName then
        local pinned = FindMemberByName(members, cfg.fearWardTargetName)
        if pinned and not pinned.isDead then
            fwTargetUnit = pinned.unit
            fwTargetName = pinned.name
            fwIsPinned = true
        end
    end
    if (not fwIsPinned) and fearWardMode ~= "OFF" then
        local foundTank = nil
        for i = 1, #members do
            local m = members[i]
            if m.isTank and not m.isDead then
                foundTank = m
                break
            end
        end
        if foundTank then
            fwTargetUnit = foundTank.unit
            fwTargetName = foundTank.name
        end
    end

    local fwBuff = nil
    if fearWardSpell and (not core.IsInCombat()) then
        fwBuff = core.BuffScanner.GetUnitBuffInfo(fwTargetUnit, fearWardValidSet)
    end
    local fwCdRem, fwCdStart, fwCdDur = 0, 0, 0
    if fearWardSpell then
        fwCdRem, fwCdStart, fwCdDur = ReadSpellCooldownRemaining(core, FEAR_WARD_SPELL_ID, st.lastFearWardCastAt, FEAR_WARD_CD_SEC)
    end

    -- 5. Power Infusion target & cooldown
    local piTargetUnit = "player"
    local piTargetName = SafeUnitName(core, "player") or "player"
    local piIsPinned = false
    if cfg.piTargetName and cfg.piTargetName ~= "" then
        local pinned = FindMemberByName(members, cfg.piTargetName)
        if pinned then
            piTargetUnit = pinned.unit
            piTargetName = pinned.name
            piIsPinned = true
        end
    end
    local piCdRem, piCdStart, piCdDur = 0, 0, 0
    if piSpell then
        piCdRem, piCdStart, piCdDur = ReadSpellCooldownRemaining(core, POWER_INFUSION_SPELL_ID, st.lastPICastAt, POWER_INFUSION_CD_SEC)
    end

    -- 6. Utility & Racial self-buffs
    local knownUtilities = {}
    for i = 1, #UTILITY_DEFS do
        local def = UTILITY_DEFS[i]
        local sp = core.SpellUtil.GetHighestKnownSpell(priestModule.spells[def.listKey])
        if sp then
            local meta = core.SpellUtil.GetSpellMeta(sp.spellID)
            knownUtilities[#knownUtilities + 1] = {
                key = def.key,
                short = def.short,
                label = (meta and meta.name) or L[def.labelKey],
                spellID = sp.spellID,
                iconID = (meta and meta.iconID) or def.iconID,
                unit = def.unit,
                reagentID = def.reagentID,
            }
        end
    end

    local selectedUtility = nil
    if #knownUtilities > 0 then
        for i = 1, #knownUtilities do
            if cfg.preferredUtility and knownUtilities[i].key == cfg.preferredUtility then
                selectedUtility = knownUtilities[i]
                break
            end
        end
        if not selectedUtility then
            selectedUtility = knownUtilities[1]
            cfg.preferredUtility = selectedUtility.key
        end
    end

    -- Commit state
    st.fortSpell = fortSpell
    st.prayerFortSpell = prayerFortSpell
    st.activeFortSpell = activeFortSpell
    st.effectiveFortMode = effectiveFortMode

    st.spiritSpell = spiritSpell
    st.prayerSpiritSpell = prayerSpiritSpell
    st.activeSpiritSpell = activeSpiritSpell
    st.effectiveSpiritMode = effectiveSpiritMode

    st.shadowProtSpell = shadowProtSpell
    st.prayerShadowProtSpell = prayerShadowProtSpell
    st.activeShadowProtSpell = activeShadowProtSpell
    st.effectiveShadowProtMode = effectiveShadowProtMode
    st.shadowProtMode = shadowProtMode

    st.innerFireSpell = innerFireSpell
    st.shadowformSpell = shadowformSpell
    st.playerSpec = playerSpec
    st.rezSpell = rezSpell
    st.fearWardSpell = fearWardSpell
    st.piSpell = piSpell

    st.holyCandleCount = holyCandleCount
    st.sacredCandleCount = sacredCandleCount
    st.lightFeatherCount = lightFeatherCount

    st.members = members
    st.fearWardMode = fearWardMode
    st.fwTargetUnit = fwTargetUnit
    st.fwTargetName = fwTargetName
    st.fwIsPinned = fwIsPinned
    st.fearWardCdRemaining = fwCdRem
    st.fearWardCdStart = fwCdStart
    st.fearWardCdDuration = fwCdDur
    if fwBuff then
        st.fwBuff = fwBuff
    end

    st.piTargetUnit = piTargetUnit
    st.piTargetName = piTargetName
    st.piIsPinned = piIsPinned
    st.piCdRemaining = piCdRem
    st.piCdStart = piCdStart
    st.piCdDuration = piCdDur

    st.knownUtilities = knownUtilities
    st.selectedUtility = selectedUtility
    st.knowsLevitate = core.SpellUtil.IsSpellKnownSafe(LEVITATE_SPELL_ID)

    if groupFort then
        st.groupFort = groupFort
    end
    if groupSpirit then
        st.groupSpirit = groupSpirit
    end
    if selfShadowProt then
        st.selfShadowProt = selfShadowProt
    end
    if groupShadowProt then
        st.groupShadowProt = groupShadowProt
    end
    if selfInnerFire then
        st.selfInnerFire = selfInnerFire
    end
    if deadScan then
        st.deadScan = deadScan
    end
end

-- =============================================================================
-- Action Descriptors
-- =============================================================================

local function CandleCountForSpell(st, spell)
    if not spell or not spell.reagentID then
        return nil, nil
    end
    if spell.reagentID == HOLY_CANDLE_ID then
        return st.holyCandleCount or 0, L.REAGENT_NAME_HOLY_CANDLE
    end
    if spell.reagentID == SACRED_CANDLE_ID then
        return st.sacredCandleCount or 0, L.REAGENT_NAME_SACRED_CANDLE
    end
    return nil, nil
end

function priestModule.GetActionDescriptors(core)
    local st = priestModule.state
    local cfg = GetConfig(core)
    local AU = core.ActionUtil
    local C = AU.COLORS

    -- -------------------------------------------------------------------------
    -- 1. Power Word: Fortitude / Prayer of Fortitude
    -- -------------------------------------------------------------------------
    local fortSpell = st.activeFortSpell
    local groupFort = st.groupFort
    local fortIsGroup = (st.effectiveFortMode == "GROUP")
    local fortState = AU.EvaluateGroupBuff(core, fortSpell, groupFort, {
        isGroupCast = fortIsGroup,
        groupModeLabel = L.PRIEST_FORT_GROUP,
    })
    local fortCandleCnt, fortCandleName = CandleCountForSpell(st, st.prayerFortSpell)
    if fortIsGroup and fortCandleCnt == 0 and fortState.borderState == "ok" then
        fortState.statusText = string.format("%s · %s: 0", fortState.statusText, fortCandleName or L.REAGENT_NAME_SACRED_CANDLE)
    end
    local nextFortUnit = (groupFort and groupFort.nextUnit) or "player"

    local fortOptions = {
        {
            key = "SINGLE",
            label = L.PRIEST_FORT_SINGLE,
            shortLabel = "FW",
            spellID = st.fortSpell and st.fortSpell.spellID or nil,
            iconSpellID = 1243,
            unit = nextFortUnit,
            selected = (st.effectiveFortMode == "SINGLE"),
            learned = (st.fortSpell ~= nil),
        },
        {
            key = "GROUP",
            label = L.PRIEST_FORT_GROUP,
            shortLabel = "PF",
            spellID = st.prayerFortSpell and st.prayerFortSpell.spellID or nil,
            iconSpellID = 21562,
            unit = "player",
            selected = (st.effectiveFortMode == "GROUP"),
            learned = (st.prayerFortSpell ~= nil),
        },
    }

    local fortDesc = {
        key = "fortitude",
        globalName = "MajordomoBtnPriestFortitude",
        section = "buffs",
        label = L.LABEL_PRIEST_FORT,
        topBadge = fortIsGroup and ("PF" .. (st.prayerFortSpell and st.prayerFortSpell.rank or "")) or (fortSpell and ("R" .. fortSpell.rank) or ""),
        actionType = "spell",
        spellID = fortSpell and fortSpell.spellID or nil,
        iconSpellID = fortIsGroup and 21562 or 1243,
        iconTexture = DEFAULT_FORT_ICON,
        unit = fortState.unit,
        borderState = fortState.borderState,
        statusText = fortState.statusText,
        statusColor = fortState.statusColor,
        badge = fortState.badge,
        badgeColor = fortState.badgeColor,
        timer = fortState.timer,
        partyStates = fortState.partyStates,
        visible = (st.fortSpell ~= nil or st.prayerFortSpell ~= nil),
        menuTitle = L.MENU_PRIEST_FORT,
        options = fortOptions,
        onSelectOption = function(opt)
            if cfg and opt and (opt.key == "SINGLE" or opt.key == "GROUP") then
                cfg.preferredFortitude = opt.key
                core.RequestRefresh("PRIEST_FORT_MENU")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if fortSpell then
                local meta = core.SpellUtil.GetSpellMeta(fortSpell.spellID)
                tooltip:AddLine(meta.name .. (meta.subtext ~= "" and (" (" .. meta.subtext .. ")") or ""), 0.85, 0.9, 1.0)
            end
            AU.AppendGroupMissingTooltip(tooltip, groupFort)
            if fortCandleCnt ~= nil then
                tooltip:AddLine(string.format("%s: %d", fortCandleName, fortCandleCnt),
                    fortCandleCnt > 0 and 0.8 or 1.0, fortCandleCnt > 0 and 0.85 or 0.4, fortCandleCnt > 0 and 0.95 or 0.4)
            end
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.7, 0.7, 0.7, true)
        end,
    }

    -- -------------------------------------------------------------------------
    -- 2. Divine Spirit / Prayer of Spirit (Mana classes)
    -- -------------------------------------------------------------------------
    local spiritSpell = st.activeSpiritSpell
    local groupSpirit = st.groupSpirit
    local spiritIsGroup = (st.effectiveSpiritMode == "GROUP")
    local spiritState = AU.EvaluateGroupBuff(core, spiritSpell, groupSpirit, {
        isGroupCast = spiritIsGroup,
        groupModeLabel = L.PRIEST_SPIRIT_GROUP,
    })
    local nextSpiritUnit = (groupSpirit and groupSpirit.nextUnit) or "player"

    local spiritOptions = {
        {
            key = "SINGLE",
            label = L.PRIEST_SPIRIT_SINGLE,
            shortLabel = "DS",
            spellID = st.spiritSpell and st.spiritSpell.spellID or nil,
            iconSpellID = 14752,
            unit = nextSpiritUnit,
            selected = (st.effectiveSpiritMode == "SINGLE"),
            learned = (st.spiritSpell ~= nil),
        },
        {
            key = "GROUP",
            label = L.PRIEST_SPIRIT_GROUP,
            shortLabel = "PS",
            spellID = st.prayerSpiritSpell and st.prayerSpiritSpell.spellID or nil,
            iconSpellID = 27681,
            unit = "player",
            selected = (st.effectiveSpiritMode == "GROUP"),
            learned = (st.prayerSpiritSpell ~= nil),
        },
    }

    local spiritDesc = {
        key = "spirit",
        globalName = "MajordomoBtnPriestSpirit",
        section = "buffs",
        label = L.LABEL_PRIEST_SPIRIT,
        topBadge = spiritIsGroup and "PS" or (spiritSpell and ("R" .. spiritSpell.rank) or ""),
        actionType = "spell",
        spellID = spiritSpell and spiritSpell.spellID or nil,
        iconSpellID = spiritIsGroup and 27681 or 14752,
        iconTexture = DEFAULT_SPIRIT_ICON,
        unit = spiritState.unit,
        borderState = spiritState.borderState,
        statusText = spiritState.statusText,
        statusColor = spiritState.statusColor,
        badge = spiritState.badge,
        badgeColor = spiritState.badgeColor,
        timer = spiritState.timer,
        partyStates = spiritState.partyStates,
        visible = (st.spiritSpell ~= nil or st.prayerSpiritSpell ~= nil),
        menuTitle = L.MENU_PRIEST_SPIRIT,
        options = spiritOptions,
        onSelectOption = function(opt)
            if cfg and opt and (opt.key == "SINGLE" or opt.key == "GROUP") then
                cfg.preferredSpirit = opt.key
                core.RequestRefresh("PRIEST_SPIRIT_MENU")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if spiritSpell then
                local meta = core.SpellUtil.GetSpellMeta(spiritSpell.spellID)
                tooltip:AddLine(meta.name .. (meta.subtext ~= "" and (" (" .. meta.subtext .. ")") or ""), 0.85, 0.9, 1.0)
            end
            AU.AppendGroupMissingTooltip(tooltip, groupSpirit)
            if st.prayerSpiritSpell then
                local sc = st.sacredCandleCount or 0
                tooltip:AddLine(string.format("%s: %d", L.REAGENT_NAME_SACRED_CANDLE, sc),
                    sc > 0 and 0.8 or 1.0, sc > 0 and 0.85 or 0.4, sc > 0 and 0.95 or 0.4)
            end
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.7, 0.7, 0.7, true)
        end,
    }

    -- -------------------------------------------------------------------------
    -- 3. Shadow Protection / Prayer of Shadow Protection (Situational: OFF / SELF / GROUP)
    -- -------------------------------------------------------------------------
    local spSpell = st.activeShadowProtSpell
    local spMode = st.shadowProtMode or "OFF"
    local spIsGroupCast = (st.effectiveShadowProtMode == "GROUP")
    local spState
    if spMode == "OFF" then
        spState = AU.EvaluateSelfBuff(core, spSpell, st.selfShadowProt, {
            optional = true,
            optionalOffText = L.PRIEST_SHADOW_PROT_OFF_STATUS,
        })
        spState.unit = "player"
    elseif spMode == "SELF" then
        spState = AU.EvaluateSelfBuff(core, spSpell, st.selfShadowProt, {
            missingText = L.LABEL_MISSING,
        })
        spState.unit = "player"
    else
        spState = AU.EvaluateGroupBuff(core, spSpell, st.groupShadowProt, {
            isGroupCast = spIsGroupCast,
            groupModeLabel = L.PRIEST_SHADOW_PROT_PRAYER,
        })
    end

    local nextSpUnit = (st.groupShadowProt and st.groupShadowProt.nextUnit) or "player"
    local spMenuOptions = {
        {
            key = "MODE_OFF",
            label = L.PRIEST_SHADOW_PROT_MODE_PREFIX .. L.PRIEST_SHADOW_PROT_OFF,
            shortLabel = "OFF",
            selectOnly = true,
            desaturate = true,
            iconSpellID = 976,
            selected = (spMode == "OFF"),
            learned = false,
        },
        {
            key = "MODE_SELF",
            label = L.PRIEST_SHADOW_PROT_MODE_PREFIX .. L.PRIEST_SHADOW_PROT_SELF,
            shortLabel = "SLF",
            selectOnly = true,
            iconSpellID = 976,
            selected = (spMode == "SELF"),
            learned = true,
        },
        {
            key = "MODE_GROUP",
            label = L.PRIEST_SHADOW_PROT_MODE_PREFIX .. L.PRIEST_SHADOW_PROT_GROUP,
            shortLabel = "GRP",
            selectOnly = true,
            iconSpellID = st.prayerShadowProtSpell and 27683 or 976,
            selected = (spMode == "GROUP"),
            learned = true,
        },
        {
            key = "CAST_SINGLE",
            label = L.PRIEST_SHADOW_PROT_SINGLE,
            shortLabel = "SP",
            spellID = st.shadowProtSpell and st.shadowProtSpell.spellID or nil,
            iconSpellID = 976,
            unit = (spMode == "GROUP") and nextSpUnit or "player",
            selected = (not spIsGroupCast),
            learned = (st.shadowProtSpell ~= nil),
        },
        {
            key = "CAST_GROUP",
            label = L.PRIEST_SHADOW_PROT_PRAYER,
            shortLabel = "PSP",
            spellID = st.prayerShadowProtSpell and st.prayerShadowProtSpell.spellID or nil,
            iconSpellID = 27683,
            unit = "player",
            selected = spIsGroupCast,
            learned = (st.prayerShadowProtSpell ~= nil),
        },
    }

    local shadowProtDesc = {
        key = "shadowProt",
        globalName = "MajordomoBtnPriestShadowProt",
        section = "buffs",
        label = L.LABEL_PRIEST_SHADOW_PROT,
        topBadge = (spMode == "OFF") and "OFF" or (spIsGroupCast and "PSP" or (spSpell and ("R" .. spSpell.rank) or "")),
        actionType = "spell",
        spellID = spSpell and spSpell.spellID or nil,
        iconSpellID = spIsGroupCast and 27683 or 976,
        iconTexture = DEFAULT_SHADOW_PROT_ICON,
        unit = spState.unit or "player",
        borderState = spState.borderState,
        statusText = spState.statusText,
        statusColor = spState.statusColor,
        badge = spState.badge,
        badgeColor = spState.badgeColor,
        timer = spState.timer,
        partyStates = spState.partyStates,
        visible = (st.shadowProtSpell ~= nil or st.prayerShadowProtSpell ~= nil),
        menuTitle = L.MENU_PRIEST_SHADOW_PROT,
        options = spMenuOptions,
        onSelectOption = function(opt)
            if not (cfg and opt) then
                return
            end
            local optionKey = opt.key
            if optionKey == "MODE_OFF" then
                cfg.shadowProtMode = "OFF"
            elseif optionKey == "MODE_SELF" then
                cfg.shadowProtMode = "SELF"
            elseif optionKey == "MODE_GROUP" then
                cfg.shadowProtMode = "GROUP"
            elseif optionKey == "CAST_SINGLE" then
                cfg.preferredShadowProt = "SINGLE"
            elseif optionKey == "CAST_GROUP" then
                cfg.preferredShadowProt = "GROUP"
            end
            core.RequestRefresh("PRIEST_SHADOW_PROT_MENU")
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format(L.PRIEST_SHADOW_PROT_TIP_MODE, GetShadowProtModeLabel(spMode)), 0.85, 0.9, 1.0)
            if spMode == "GROUP" then
                AU.AppendGroupMissingTooltip(tooltip, st.groupShadowProt)
            elseif spMode == "OFF" then
                tooltip:AddLine(L.PRIEST_SHADOW_PROT_TIP_OFF, 0.75, 0.78, 0.85, true)
            end
            if st.prayerShadowProtSpell then
                local sc = st.sacredCandleCount or 0
                tooltip:AddLine(string.format("%s: %d", L.REAGENT_NAME_SACRED_CANDLE, sc),
                    sc > 0 and 0.8 or 1.0, sc > 0 and 0.85 or 0.4, sc > 0 and 0.95 or 0.4)
            end
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.7, 0.7, 0.7, true)
        end,
    }

    -- -------------------------------------------------------------------------
    -- 4. Inner Fire (Self-Buff with Charges Badge)
    -- -------------------------------------------------------------------------
    local innerFireSpell = st.innerFireSpell
    local ifScan = st.selfInnerFire
    local ifState = AU.EvaluateSelfBuff(core, innerFireSpell, ifScan, {
        missingText = L.LABEL_MISSING,
    })
    local minCharges = (cfg and cfg.innerFireMinCharges) or 3
    if innerFireSpell and ifScan and ifScan.active then
        local apps = ifScan.applications or 0
        if apps > 0 then
            local dur = core.FormatDuration(ifScan.remaining)
            local hasDur = (dur ~= "" and dur ~= "--")
            ifState.statusText = hasDur
                and string.format(L.PRIEST_INNER_FIRE_CHARGES_DUR, apps, dur)
                or string.format(L.PRIEST_INNER_FIRE_CHARGES, apps)
            ifState.badge = tostring(apps)
            if minCharges > 0 and apps <= minCharges then
                ifState.borderState = "warn"
                ifState.statusColor = C.warn
                ifState.badgeColor = C.warn
            else
                ifState.badgeColor = nil
            end
        end
    end

    local ifMenuOptions = {
        {
            key = "CAST_IF",
            label = L.LABEL_PRIEST_INNER_FIRE,
            shortLabel = "IF",
            spellID = innerFireSpell and innerFireSpell.spellID or nil,
            iconSpellID = 588,
            unit = "player",
            selected = true,
            learned = (innerFireSpell ~= nil),
        },
        {
            key = "MIN_0",
            label = L.PRIEST_IF_WARN_OFF,
            shortLabel = "0",
            selectOnly = true,
            iconSpellID = 588,
            selected = (minCharges == 0),
            learned = true,
        },
        {
            key = "MIN_3",
            label = string.format(L.PRIEST_IF_WARN_CHARGES, 3),
            shortLabel = "3",
            selectOnly = true,
            iconSpellID = 588,
            selected = (minCharges == 3),
            learned = true,
        },
        {
            key = "MIN_5",
            label = string.format(L.PRIEST_IF_WARN_CHARGES, 5),
            shortLabel = "5",
            selectOnly = true,
            iconSpellID = 588,
            selected = (minCharges == 5),
            learned = true,
        },
        {
            key = "MIN_8",
            label = string.format(L.PRIEST_IF_WARN_CHARGES, 8),
            shortLabel = "8",
            selectOnly = true,
            iconSpellID = 588,
            selected = (minCharges == 8),
            learned = true,
        },
    }

    local innerFireDesc = {
        key = "innerFire",
        globalName = "MajordomoBtnPriestInnerFire",
        section = "buffs",
        label = L.LABEL_PRIEST_INNER_FIRE,
        topBadge = innerFireSpell and ("R" .. innerFireSpell.rank) or "",
        actionType = "spell",
        spellID = innerFireSpell and innerFireSpell.spellID or nil,
        iconSpellID = 588,
        iconTexture = DEFAULT_INNER_FIRE_ICON,
        unit = "player",
        borderState = ifState.borderState,
        statusText = ifState.statusText,
        statusColor = ifState.statusColor,
        badge = ifState.badge,
        badgeColor = ifState.badgeColor,
        timer = ifState.timer,
        visible = (innerFireSpell ~= nil),
        menuTitle = L.MENU_PRIEST_INNER_FIRE,
        options = ifMenuOptions,
        onSelectOption = function(opt)
            if not (cfg and opt) then
                return
            end
            local n = tonumber(string.match(opt.key or "", "^MIN_(%d+)$"))
            if n ~= nil then
                cfg.innerFireMinCharges = n
                core.RequestRefresh("PRIEST_IF_CHARGES")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if innerFireSpell then
                local meta = core.SpellUtil.GetSpellMeta(innerFireSpell.spellID)
                tooltip:AddLine(meta.name .. (meta.subtext ~= "" and (" (" .. meta.subtext .. ")") or ""), 0.85, 0.9, 1.0)
            end
            if ifScan and ifScan.active and (ifScan.applications or 0) > 0 then
                tooltip:AddLine(string.format(L.PRIEST_INNER_FIRE_TIP_CHARGES, ifScan.applications), 0.75, 0.95, 0.75)
            end
            tooltip:AddLine(minCharges > 0 and string.format(L.PRIEST_IF_WARN_CHARGES, minCharges) or L.PRIEST_IF_WARN_OFF, 0.75, 0.8, 0.88)
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.7, 0.7, 0.7, true)
        end,
    }

    -- -------------------------------------------------------------------------
    -- 5. Shadowform (L40+ Shadow Priest)
    -- -------------------------------------------------------------------------
    local sfSpell = st.shadowformSpell
    local sfActive = st.shadowformActive and true or false
    local sfWarn = (not cfg) or (cfg.warnShadowform ~= false)
    local sfBorder, sfColor, sfStatus, sfBadge, sfBadgeColor
    if not sfSpell then
        sfBorder, sfColor, sfStatus, sfBadge = "disabled", C.disabled, L.LABEL_NOT_LEARNED, ""
    elseif sfActive then
        sfBorder, sfColor, sfStatus, sfBadge = "ok", C.ok, L.LABEL_ACTIVE, ""
    elseif sfWarn then
        sfBorder, sfColor, sfStatus, sfBadge, sfBadgeColor = "alert", C.alert, L.PRIEST_SHADOWFORM_OFF, "!", C.badgeAlert
    else
        sfBorder, sfColor, sfStatus, sfBadge = "normal", C.muted, L.PRIEST_SHADOWFORM_OFF_SILENT, ""
    end

    local sfOptions = {
        {
            key = "TOGGLE_SF",
            label = L.LABEL_PRIEST_SHADOWFORM,
            shortLabel = "SF",
            spellID = sfSpell and sfSpell.spellID or nil,
            iconSpellID = SHADOWFORM_SPELL_ID,
            unit = "player",
            selected = sfActive,
            learned = (sfSpell ~= nil),
        },
        {
            key = "WARN_ON",
            label = L.PRIEST_SF_WARN_ON,
            shortLabel = "ON",
            selectOnly = true,
            iconSpellID = SHADOWFORM_SPELL_ID,
            selected = sfWarn,
            learned = true,
        },
        {
            key = "WARN_OFF",
            label = L.PRIEST_SF_WARN_OFF,
            shortLabel = "OFF",
            selectOnly = true,
            desaturate = true,
            iconSpellID = SHADOWFORM_SPELL_ID,
            selected = not sfWarn,
            learned = true,
        },
    }

    local shadowformDesc = {
        key = "shadowform",
        globalName = "MajordomoBtnPriestShadowform",
        section = "buffs",
        label = L.LABEL_PRIEST_SHADOWFORM,
        topBadge = sfActive and "ON" or (sfWarn and "" or "OFF"),
        actionType = "spell",
        spellID = sfSpell and sfSpell.spellID or nil,
        iconSpellID = SHADOWFORM_SPELL_ID,
        iconTexture = DEFAULT_SHADOWFORM_ICON,
        unit = "player",
        borderState = sfBorder,
        statusText = sfStatus,
        statusColor = sfColor,
        badge = sfBadge,
        badgeColor = sfBadgeColor,
        visible = (sfSpell ~= nil),
        menuTitle = L.MENU_PRIEST_SHADOWFORM,
        options = sfOptions,
        onSelectOption = function(opt)
            if not (cfg and opt) then
                return
            end
            if opt.key == "WARN_ON" then
                cfg.warnShadowform = true
                core.RequestRefresh("PRIEST_SF_WARN")
            elseif opt.key == "WARN_OFF" then
                cfg.warnShadowform = false
                core.RequestRefresh("PRIEST_SF_WARN")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(sfActive and L.LABEL_ACTIVE or L.PRIEST_SHADOWFORM_OFF, sfActive and 0.6 or 1.0, sfActive and 0.9 or 0.45, sfActive and 0.6 or 0.45)
            tooltip:AddLine(sfWarn and L.PRIEST_SF_WARN_ON or L.PRIEST_SF_WARN_OFF, 0.75, 0.8, 0.88)
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.7, 0.7, 0.7, true)
        end,
    }

    -- -------------------------------------------------------------------------
    -- 6. Fear Ward (Auto Tank / Pinned / Off)
    -- -------------------------------------------------------------------------
    local fwSpell = st.fearWardSpell
    local fwMode = st.fearWardMode or "AUTO"
    local fwBuff = st.fwBuff
    local fwCdRem = st.fearWardCdRemaining or 0
    local fwBorder, fwColor, fwStatus, fwBadge, fwBadgeColor, fwTimer
    if not fwSpell then
        fwBorder, fwColor, fwStatus, fwBadge = "disabled", C.disabled, L.LABEL_NOT_LEARNED, ""
    elseif fwMode == "OFF" then
        fwBorder, fwColor, fwStatus, fwBadge = "normal", C.muted, L.PRIEST_FEAR_WARD_OFF_STATUS, ""
    elseif fwBuff and fwBuff.active then
        local dur = core.FormatDuration(fwBuff.remaining)
        local hasDur = (dur ~= "" and dur ~= "--")
        fwStatus = hasDur
            and string.format(L.PRIEST_FEAR_WARD_ACTIVE_ON, st.fwTargetName or "player", dur)
            or string.format(L.PRIEST_FEAR_WARD_ON_TARGET, st.fwTargetName or "player")
        local effThr = core.BuffScanner.GetEffectiveThreshold(core.db.buffRefreshThreshold or 300, fwBuff.duration)
        local needsRef = (fwBuff.remaining ~= math.huge and fwBuff.remaining < effThr)
        fwBorder = needsRef and "warn" or "ok"
        fwColor = needsRef and C.warn or C.ok
        fwBadge = hasDur and dur or ""
        if hasDur and type(fwBuff.expirationTime) == "number" and fwBuff.expirationTime > 0 then
            fwTimer = {
                expirationTime = fwBuff.expirationTime,
                duration = fwBuff.duration or 600,
                statusBase = st.fwTargetName or L.LABEL_ACTIVE,
            }
        end
    elseif fwCdRem > 0 then
        fwBorder, fwColor = "normal", C.muted
        fwStatus = string.format(L.PRIEST_ON_CD, core.FormatDuration(fwCdRem))
        fwBadge = core.FormatDuration(fwCdRem)
    else
        fwBorder, fwColor, fwBadge, fwBadgeColor = "warn", C.warn, "!", C.warn
        fwStatus = string.format(L.PRIEST_FEAR_WARD_MISSING_ON, st.fwTargetName or "player")
    end

    local fwMenuOptions = {
        {
            key = "MODE_AUTO",
            label = L.PRIEST_FEAR_WARD_MODE_AUTO,
            shortLabel = "AUT",
            selectOnly = true,
            iconSpellID = FEAR_WARD_SPELL_ID,
            selected = (fwMode == "AUTO"),
            learned = true,
        },
        {
            key = "MODE_OFF",
            label = L.PRIEST_FEAR_WARD_MODE_OFF,
            shortLabel = "OFF",
            selectOnly = true,
            desaturate = true,
            iconSpellID = FEAR_WARD_SPELL_ID,
            selected = (fwMode == "OFF"),
            learned = true,
        },
    }
    if fwSpell and type(st.members) == "table" then
        local sorted = {}
        for i = 1, #st.members do
            if not st.members[i].isDead then
                sorted[#sorted + 1] = st.members[i]
            end
        end
        table.sort(sorted, function(a, b)
            if a.isTank ~= b.isTank then
                return a.isTank
            end
            if a.isPlayer ~= b.isPlayer then
                return a.isPlayer
            end
            return (a.name or "") < (b.name or "")
        end)
        local limit = math.min(#sorted, 8)
        for i = 1, limit do
            local m = sorted[i]
            local label = m.isTank and (m.name .. " (Tank)") or m.name
            fwMenuOptions[#fwMenuOptions + 1] = {
                key = "PIN:" .. m.name,
                label = label,
                shortLabel = string.upper(string.sub(m.name or "?", 1, 3)),
                spellID = FEAR_WARD_SPELL_ID,
                iconSpellID = FEAR_WARD_SPELL_ID,
                unit = m.unit,
                selected = (fwMode == "PIN" and st.fwIsPinned and st.fwTargetName == m.name),
                learned = true,
            }
        end
    end

    local fearWardDesc = {
        key = "fearWard",
        globalName = "MajordomoBtnPriestFearWard",
        section = "support",
        sectionTitle = L.SECTION_PRIEST_SUPPORT,
        label = L.LABEL_PRIEST_FEAR_WARD,
        topBadge = (fwMode == "OFF") and "OFF" or "FWd",
        actionType = "spell",
        spellID = fwSpell and fwSpell.spellID or nil,
        iconSpellID = FEAR_WARD_SPELL_ID,
        iconTexture = DEFAULT_FEAR_WARD_ICON,
        unit = (fwMode == "OFF") and "player" or (st.fwTargetUnit or "player"),
        trackCooldown = true,
        borderState = fwBorder,
        statusText = fwStatus,
        statusColor = fwColor,
        badge = fwBadge,
        badgeColor = fwBadgeColor,
        timer = fwTimer,
        visible = (fwSpell ~= nil),
        menuTitle = L.MENU_PRIEST_FEAR_WARD,
        options = fwMenuOptions,
        onSelectOption = function(opt)
            if not (cfg and opt) then
                return
            end
            local optionKey = opt.key
            if optionKey == "MODE_AUTO" then
                cfg.fearWardMode = "AUTO"
                cfg.fearWardTargetName = nil
            elseif optionKey == "MODE_OFF" then
                cfg.fearWardMode = "OFF"
            else
                local pinName = string.match(optionKey or "", "^PIN:(.+)$")
                if pinName then
                    cfg.fearWardMode = "PIN"
                    cfg.fearWardTargetName = pinName
                end
            end
            core.RequestRefresh("PRIEST_FEAR_WARD_MENU")
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format(L.PRIEST_FEAR_WARD_TIP_TARGET, st.fwTargetName or "player", GetFearWardModeLabel(fwMode)), 0.85, 0.9, 1.0)
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.7, 0.7, 0.7, true)
        end,
    }

    -- -------------------------------------------------------------------------
    -- 7. Power Infusion (Forever: buffs Priest AND target; pinned caster partner)
    -- -------------------------------------------------------------------------
    local piSpell = st.piSpell
    local piCdRem = st.piCdRemaining or 0
    local piBorder, piColor, piStatus, piBadge
    if not piSpell then
        piBorder, piColor, piStatus, piBadge = "disabled", C.disabled, L.LABEL_NOT_LEARNED, ""
    elseif piCdRem > 0 then
        piBorder, piColor = "normal", C.muted
        piStatus = string.format(L.PRIEST_ON_CD, core.FormatDuration(piCdRem))
        piBadge = core.FormatDuration(piCdRem)
    else
        piBorder, piColor = "ok", C.ok
        piStatus = st.piIsPinned
            and string.format(L.PRIEST_PI_READY_ON, st.piTargetName)
            or L.PRIEST_PI_READY_SELF
        piBadge = st.piIsPinned and string.upper(string.sub(st.piTargetName or "", 1, 3)) or ""
    end

    local piMenuOptions = {}
    if piSpell and type(st.members) == "table" then
        local sorted = {}
        for i = 1, #st.members do
            sorted[#sorted + 1] = st.members[i]
        end
        table.sort(sorted, function(a, b)
            if a.isPlayer ~= b.isPlayer then
                return a.isPlayer
            end
            local pa = CASTER_PRIORITY[a.classFile] or 99
            local pb = CASTER_PRIORITY[b.classFile] or 99
            if pa ~= pb then
                return pa < pb
            end
            return (a.name or "") < (b.name or "")
        end)
        local limit = math.min(#sorted, 10)
        for i = 1, limit do
            local m = sorted[i]
            piMenuOptions[#piMenuOptions + 1] = {
                key = m.isPlayer and "PI_SELF" or ("PI:" .. m.name),
                label = m.isPlayer and L.PRIEST_PI_SELF or m.name,
                shortLabel = m.isPlayer and "SLF" or string.upper(string.sub(m.name or "?", 1, 3)),
                spellID = POWER_INFUSION_SPELL_ID,
                iconSpellID = POWER_INFUSION_SPELL_ID,
                unit = m.unit,
                selected = m.isPlayer and (not st.piIsPinned) or (st.piIsPinned and st.piTargetName == m.name),
                learned = true,
            }
        end
    end

    local piDesc = {
        key = "powerInfusion",
        globalName = "MajordomoBtnPriestPowerInfusion",
        section = "support",
        sectionTitle = L.SECTION_PRIEST_SUPPORT,
        label = L.LABEL_PRIEST_PI,
        topBadge = "PI",
        actionType = "spell",
        spellID = piSpell and piSpell.spellID or nil,
        iconSpellID = POWER_INFUSION_SPELL_ID,
        iconTexture = DEFAULT_PI_ICON,
        unit = st.piTargetUnit or "player",
        trackCooldown = true,
        borderState = piBorder,
        statusText = piStatus,
        statusColor = piColor,
        badge = piBadge,
        visible = (piSpell ~= nil),
        menuTitle = L.MENU_PRIEST_PI,
        options = (#piMenuOptions > 0) and piMenuOptions or nil,
        onSelectOption = function(opt)
            if not (cfg and opt) then
                return
            end
            if opt.key == "PI_SELF" then
                cfg.piTargetName = nil
            else
                local pinName = string.match(opt.key or "", "^PI:(.+)$")
                if pinName then
                    cfg.piTargetName = pinName
                end
            end
            core.RequestRefresh("PRIEST_PI_MENU")
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(L.PRIEST_PI_TIP_FOREVER, 0.85, 0.9, 1.0, true)
            tooltip:AddLine(st.piIsPinned
                and string.format(L.PRIEST_PI_READY_ON, st.piTargetName)
                or L.PRIEST_PI_READY_SELF, 0.65, 0.9, 0.72)
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.7, 0.7, 0.7, true)
        end,
    }

    -- -------------------------------------------------------------------------
    -- 8. Resurrection (Dead Group-Member Scan)
    -- -------------------------------------------------------------------------
    local rezSpell = st.rezSpell
    local deadScan = st.deadScan
    local deadCount = (deadScan and deadScan.deadCount) or 0
    local rezBorder, rezColor, rezStatus, rezBadge, rezBadgeColor
    local rezUnit = "target"
    if not rezSpell then
        rezBorder, rezColor, rezStatus, rezBadge = "disabled", C.disabled, L.LABEL_NOT_LEARNED, ""
    elseif deadCount > 0 then
        rezBorder, rezColor = "alert", C.alert
        rezBadge, rezBadgeColor = tostring(deadCount), C.badgeAlert
        rezUnit = (deadScan and deadScan.nextUnit) or "target"
        if deadScan and deadScan.nextUnitName then
            if deadScan.nextUnitVisible then
                rezStatus = string.format(L.PRIEST_REZ_DEAD_NEXT, deadCount, deadScan.nextUnitName)
            else
                rezStatus = string.format("%d (%s)", deadCount, L.LABEL_OUT_OF_RANGE)
            end
        else
            rezStatus = string.format(L.PRIEST_REZ_DEAD_COUNT, deadCount)
        end
    else
        rezBorder, rezColor, rezStatus, rezBadge = "normal", C.muted, L.PRIEST_REZ_NONE_DEAD, ""
    end

    local rezMenuOptions = nil
    if rezSpell and deadScan and type(deadScan.deadUnits) == "table" and #deadScan.deadUnits > 0 then
        rezMenuOptions = {}
        local limit = math.min(#deadScan.deadUnits, 10)
        for i = 1, limit do
            local du = deadScan.deadUnits[i]
            local lbl = du.isVisible and du.name or (du.name .. " (" .. L.LABEL_OUT_OF_RANGE .. ")")
            rezMenuOptions[#rezMenuOptions + 1] = {
                key = "DEAD:" .. tostring(du.unit),
                label = lbl,
                shortLabel = string.upper(string.sub(du.name or "?", 1, 3)),
                spellID = rezSpell.spellID,
                iconSpellID = 2006,
                unit = du.unit,
                selected = (du.unit == rezUnit),
                learned = true,
            }
        end
    end

    local rezDesc = {
        key = "resurrection",
        globalName = "MajordomoBtnPriestRez",
        section = "utility",
        sectionTitle = L.SECTION_PRIEST_UTILITY,
        label = L.LABEL_PRIEST_REZ,
        topBadge = rezSpell and ("R" .. rezSpell.rank) or "",
        actionType = "spell",
        spellID = rezSpell and rezSpell.spellID or nil,
        iconSpellID = 2006,
        iconTexture = DEFAULT_REZ_ICON,
        unit = rezUnit,
        borderState = rezBorder,
        statusText = rezStatus,
        statusColor = rezColor,
        badge = rezBadge,
        badgeColor = rezBadgeColor,
        visible = (rezSpell ~= nil),
        menuTitle = L.MENU_PRIEST_REZ,
        options = rezMenuOptions,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if deadCount > 0 and deadScan and type(deadScan.deadUnits) == "table" then
                tooltip:AddLine(string.format(L.PRIEST_REZ_DEAD_COUNT, deadCount), 1.0, 0.45, 0.45)
                for i = 1, math.min(#deadScan.deadUnits, 8) do
                    local du = deadScan.deadUnits[i]
                    local suffix = du.isVisible and "" or (" (" .. L.LABEL_OUT_OF_RANGE .. ")")
                    tooltip:AddLine("  - " .. tostring(du.name) .. suffix, 0.9, 0.9, 0.9)
                end
            else
                tooltip:AddLine(L.PRIEST_REZ_NONE_DEAD, 0.65, 0.9, 0.72)
            end
        end,
    }

    -- -------------------------------------------------------------------------
    -- 9. Priest Utility (Levitate, Lightwell, Racial Self-Buffs, CC)
    -- -------------------------------------------------------------------------
    local selUtil = st.selectedUtility
    local utilMenuOptions = {}
    local knownUtils = st.knownUtilities or {}
    for i = 1, #knownUtils do
        local u = knownUtils[i]
        utilMenuOptions[#utilMenuOptions + 1] = {
            key = u.key,
            label = u.label,
            shortLabel = u.short,
            spellID = u.spellID,
            iconSpellID = u.spellID,
            unit = u.unit,
            selected = (selUtil and selUtil.key == u.key) and true or false,
            learned = true,
        }
    end

    local utilStatus = selUtil and selUtil.label or L.LABEL_NOT_LEARNED
    local utilBadge = ""
    local utilBorder = selUtil and "normal" or "disabled"
    local utilColor = selUtil and C.normal or C.disabled
    if selUtil and selUtil.reagentID == LIGHT_FEATHER_ID then
        local fc = st.lightFeatherCount or 0
        utilBadge = tostring(fc)
        utilStatus = string.format("%s (%d)", selUtil.label, fc)
        if fc <= 0 then
            utilColor = C.warn
        end
    end

    local utilityDesc = {
        key = "utility",
        globalName = "MajordomoBtnPriestUtility",
        section = "utility",
        sectionTitle = L.SECTION_PRIEST_UTILITY,
        label = L.LABEL_PRIEST_UTILITY,
        topBadge = selUtil and selUtil.short or "",
        actionType = "spell",
        spellID = selUtil and selUtil.spellID or nil,
        iconSpellID = selUtil and selUtil.spellID or LEVITATE_SPELL_ID,
        iconTexture = (selUtil and selUtil.iconID) or DEFAULT_UTILITY_ICON,
        unit = selUtil and selUtil.unit or nil,
        borderState = utilBorder,
        statusText = utilStatus,
        statusColor = utilColor,
        badge = utilBadge,
        visible = ((not cfg) or (cfg.showUtilityButton ~= false)) and (#knownUtils > 0),
        menuTitle = L.MENU_PRIEST_UTILITY,
        options = (#utilMenuOptions > 0) and utilMenuOptions or nil,
        onSelectOption = function(opt)
            if cfg and opt and opt.key then
                cfg.preferredUtility = opt.key
                core.RequestRefresh("PRIEST_UTILITY_MENU")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            if selUtil then
                tooltip:AddLine(selUtil.label, 0.85, 0.9, 1.0)
            end
            if st.knowsLevitate then
                local fc = st.lightFeatherCount or 0
                tooltip:AddLine(string.format("%s: %d", L.REAGENT_NAME_LIGHT_FEATHER, fc),
                    fc > 0 and 0.8 or 1.0, fc > 0 and 0.85 or 0.4, fc > 0 and 0.95 or 0.4)
            end
            tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.7, 0.7, 0.7, true)
        end,
    }

    return {
        fortDesc,
        spiritDesc,
        shadowProtDesc,
        innerFireDesc,
        shadowformDesc,
        fearWardDesc,
        piDesc,
        rezDesc,
        utilityDesc,
    }
end

-- =============================================================================
-- Summary, Ready Check & Reagents
-- =============================================================================

function priestModule.GetSummaryStatus(core)
    local st = priestModule.state
    local cfg = GetConfig(core)
    local C = core.ActionUtil.COLORS

    if st.rezSpell and st.deadScan and (st.deadScan.deadCount or 0) > 0 then
        return {
            text = string.format("%s: %d", L.LABEL_PRIEST_REZ, st.deadScan.deadCount),
            color = C.summaryAlert,
        }
    end

    if st.shadowformSpell and ((not cfg) or (cfg.warnShadowform ~= false)) and not st.shadowformActive then
        return {
            text = string.format("%s: %s", L.LABEL_PRIEST_SHADOWFORM, L.PRIEST_SHADOWFORM_OFF),
            color = C.summaryAlert,
        }
    end

    if st.activeFortSpell and st.groupFort and (st.groupFort.missingCount or 0) > 0 then
        local onlyExp = (st.groupFort.actuallyMissingCount == 0)
        local cntStr = string.format(onlyExp and L.LABEL_EXPIRING_COUNT or L.LABEL_MISSING_COUNT, st.groupFort.missingCount)
        return {
            text = string.format("%s: %s", L.LABEL_PRIEST_FORT, cntStr),
            color = st.groupFort.playerActuallyMissing and C.summaryAlert or C.warn,
        }
    end

    if st.activeSpiritSpell and st.groupSpirit and (st.groupSpirit.missingCount or 0) > 0 then
        local onlyExp = (st.groupSpirit.actuallyMissingCount == 0)
        local cntStr = string.format(onlyExp and L.LABEL_EXPIRING_COUNT or L.LABEL_MISSING_COUNT, st.groupSpirit.missingCount)
        return {
            text = string.format("%s: %s", L.LABEL_PRIEST_SPIRIT, cntStr),
            color = st.groupSpirit.playerActuallyMissing and C.summaryAlert or C.warn,
        }
    end

    if st.innerFireSpell and st.selfInnerFire then
        local minCharges = (cfg and cfg.innerFireMinCharges) or 3
        local lowCharges = st.selfInnerFire.active and minCharges > 0
            and (st.selfInnerFire.applications or 0) > 0
            and st.selfInnerFire.applications <= minCharges
        if (not st.selfInnerFire.active) or st.selfInnerFire.needsRefresh or lowCharges then
            return {
                text = string.format("%s: %s", L.LABEL_PRIEST_INNER_FIRE,
                    st.selfInnerFire.active and (lowCharges and string.format(L.PRIEST_INNER_FIRE_CHARGES, st.selfInnerFire.applications) or core.FormatDuration(st.selfInnerFire.remaining)) or L.LABEL_MISSING),
                color = st.selfInnerFire.active and C.warn or C.summaryAlert,
            }
        end
    end

    if st.shadowProtMode == "GROUP" and st.groupShadowProt and (st.groupShadowProt.missingCount or 0) > 0 then
        local cntStr = string.format(L.LABEL_MISSING_COUNT, st.groupShadowProt.missingCount)
        return {
            text = string.format("%s: %s", L.LABEL_PRIEST_SHADOW_PROT, cntStr),
            color = st.groupShadowProt.playerActuallyMissing and C.summaryAlert or C.warn,
        }
    end

    if st.fearWardSpell and st.fearWardMode ~= "OFF"
        and (not (st.fwBuff and st.fwBuff.active))
        and ((st.fearWardCdRemaining or 0) <= 0)
    then
        return {
            text = string.format("%s: %s", L.LABEL_PRIEST_FEAR_WARD, st.fwTargetName or L.LABEL_MISSING),
            color = C.warn,
        }
    end

    local reagentAlert = core.ReagentManager and core.ReagentManager.GetSummaryAlert
        and core.ReagentManager.GetSummaryAlert()
    if reagentAlert then
        return reagentAlert
    end

    return { text = L.LABEL_READY, color = C.summaryReady }
end

function priestModule.GetReadyCheckIssues()
    local st = priestModule.state
    local issues = {}

    -- Warn explicitly if a Prayer group-buff mode is selected with 0 matching candles
    local needsHoly = (st.effectiveFortMode == "GROUP" and st.prayerFortSpell and st.prayerFortSpell.reagentID == HOLY_CANDLE_ID)
    if needsHoly and (st.holyCandleCount or 0) <= 0 then
        issues[#issues + 1] = {
            key = "reagent:" .. tostring(HOLY_CANDLE_ID),
            text = string.format("%s (0)", L.REAGENT_NAME_HOLY_CANDLE),
            severity = "alert",
            iconID = 133752,
        }
    end

    local needsSacred = (st.effectiveFortMode == "GROUP" and st.prayerFortSpell and st.prayerFortSpell.reagentID == SACRED_CANDLE_ID)
        or (st.effectiveSpiritMode == "GROUP" and st.prayerSpiritSpell ~= nil)
        or (st.shadowProtMode == "GROUP" and st.effectiveShadowProtMode == "GROUP" and st.prayerShadowProtSpell ~= nil)
    if needsSacred and (st.sacredCandleCount or 0) <= 0 then
        issues[#issues + 1] = {
            key = "reagent:" .. tostring(SACRED_CANDLE_ID),
            text = string.format("%s (0)", L.REAGENT_NAME_SACRED_CANDLE),
            severity = "alert",
            iconID = 133751,
        }
    end

    return issues
end

function priestModule.GetReagentSpecs(core)
    local knowsPrayerFortR1 = core.SpellUtil.IsSpellKnownSafe(21562)
    local knowsPrayerFortR2 = core.SpellUtil.IsSpellKnownSafe(21564)
    local knowsPrayerSpirit = core.SpellUtil.IsSpellKnownSafe(27681)
    local knowsPrayerShadow = core.SpellUtil.IsSpellKnownSafe(27683)
    local knowsLevitate = core.SpellUtil.IsSpellKnownSafe(LEVITATE_SPELL_ID)

    local specs = {}
    if knowsPrayerFortR1 and not knowsPrayerFortR2 then
        specs[#specs + 1] = {
            itemID = HOLY_CANDLE_ID,
            label = L.REAGENT_NAME_HOLY_CANDLE,
            stackSize = 20,
            defaultLow = 5,
            defaultTarget = 20,
            learned = true,
            spellIDs = { 21562 },
        }
    end
    if knowsPrayerFortR2 or knowsPrayerSpirit or knowsPrayerShadow then
        specs[#specs + 1] = {
            itemID = SACRED_CANDLE_ID,
            label = L.REAGENT_NAME_SACRED_CANDLE,
            stackSize = 20,
            defaultLow = 10,
            defaultTarget = 40,
            learned = true,
            spellIDs = { 21564, 27681, 27683 },
        }
    end
    if knowsLevitate then
        specs[#specs + 1] = {
            itemID = LIGHT_FEATHER_ID,
            label = L.REAGENT_NAME_LIGHT_FEATHER,
            stackSize = 20,
            defaultLow = 3,
            defaultTarget = 10,
            learned = true,
            spellIDs = { LEVITATE_SPELL_ID },
        }
    end

    return specs
end

-- =============================================================================
-- Settings Controls & Slash Commands
-- =============================================================================

function priestModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    return {
        {
            type = "choice",
            key = "preferredFortitude",
            section = L.MODULE_PRIEST_NAME,
            label = L.LABEL_PRIEST_FORT,
            options = {
                { id = "SINGLE", label = L.PRIEST_FORT_SINGLE },
                { id = "GROUP",  label = L.PRIEST_FORT_GROUP },
            },
            get = function()
                return (cfg and cfg.preferredFortitude) or "SINGLE"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and (val == "SINGLE" or val == "GROUP") then
                    cfg.preferredFortitude = val
                    core.RequestRefresh("PRIEST_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "preferredSpirit",
            section = L.MODULE_PRIEST_NAME,
            label = L.LABEL_PRIEST_SPIRIT,
            options = {
                { id = "SINGLE", label = L.PRIEST_SPIRIT_SINGLE },
                { id = "GROUP",  label = L.PRIEST_SPIRIT_GROUP },
            },
            get = function()
                return (cfg and cfg.preferredSpirit) or "SINGLE"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and (val == "SINGLE" or val == "GROUP") then
                    cfg.preferredSpirit = val
                    core.RequestRefresh("PRIEST_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "shadowProtMode",
            section = L.MODULE_PRIEST_NAME,
            label = L.LABEL_PRIEST_SHADOW_PROT,
            options = {
                { id = "OFF",   label = L.PRIEST_SHADOW_PROT_OFF },
                { id = "SELF",  label = L.PRIEST_SHADOW_PROT_SELF },
                { id = "GROUP", label = L.PRIEST_SHADOW_PROT_GROUP },
            },
            get = function()
                return (cfg and cfg.shadowProtMode) or "OFF"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and VALID_SHADOW_PROT_MODES[val] then
                    cfg.shadowProtMode = val
                    core.RequestRefresh("PRIEST_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "fearWardMode",
            section = L.MODULE_PRIEST_NAME,
            label = L.LABEL_PRIEST_FEAR_WARD,
            options = {
                { id = "AUTO", label = L.PRIEST_FEAR_WARD_MODE_AUTO },
                { id = "OFF",  label = L.PRIEST_FEAR_WARD_MODE_OFF },
            },
            get = function()
                local m = (cfg and cfg.fearWardMode) or "AUTO"
                return (m == "OFF") and "OFF" or "AUTO"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and (val == "AUTO" or val == "OFF") then
                    cfg.fearWardMode = val
                    if val == "AUTO" then
                        cfg.fearWardTargetName = nil
                    end
                    core.RequestRefresh("PRIEST_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            key = "warnShadowform",
            section = L.MODULE_PRIEST_NAME,
            label = L.PRIEST_OPT_WARN_SHADOWFORM,
            get = function()
                return (not cfg) or (cfg.warnShadowform ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnShadowform = checked and true or false
                    core.RequestRefresh("PRIEST_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            key = "showUtilityButton",
            section = L.MODULE_PRIEST_NAME,
            label = L.PRIEST_OPT_SHOW_UTILITY,
            get = function()
                return (not cfg) or (cfg.showUtilityButton ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.showUtilityButton = checked and true or false
                    core.RequestRefresh("PRIEST_SETTINGS")
                end
            end,
        },
    }
end

function priestModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.preferredFortitude = "SINGLE"
    cfg.preferredSpirit = "SINGLE"
    cfg.preferredShadowProt = "SINGLE"
    cfg.shadowProtMode = "OFF"
    cfg.innerFireMinCharges = 3
    cfg.warnShadowform = true
    cfg.fearWardMode = "AUTO"
    cfg.fearWardTargetName = nil
    cfg.piTargetName = nil
    cfg.preferredUtility = nil
    cfg.showUtilityButton = true
    core.RequestRefresh("PRIEST_RESET")
end

function priestModule.GetHelpLines()
    return {
        L.HELP_PRIEST_SHADOWPROT,
        L.HELP_PRIEST_SHADOWFORM,
        L.HELP_PRIEST_FEARWARD,
        L.HELP_PRIEST_PI,
    }
end

function priestModule.HandleSlashCommand(core, cmd, arg)
    local cfg = GetConfig(core)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))

    if cmd == "shadowprot" or cmd == "sp" then
        if not priestModule.SetShadowProtMode(core, sub) then
            core.Print(L.HELP_PRIEST_SHADOWPROT)
        end
        return true
    end

    if cmd == "shadowform" or cmd == "sf" then
        if not cfg then
            return true
        end
        if sub == "on" or sub == "warn" then
            cfg.warnShadowform = true
        elseif sub == "off" or sub == "heal" then
            cfg.warnShadowform = false
        elseif sub == "" then
            cfg.warnShadowform = (cfg.warnShadowform == false)
        else
            core.Print(L.HELP_PRIEST_SHADOWFORM)
            return true
        end
        core.Print(cfg.warnShadowform and L.PRIEST_SF_WARN_ON or L.PRIEST_SF_WARN_OFF)
        core.RequestRefresh("PRIEST_CMD")
        return true
    end

    if cmd == "fearward" or cmd == "fw" then
        if not cfg then
            return true
        end
        if sub == "auto" then
            cfg.fearWardMode = "AUTO"
            cfg.fearWardTargetName = nil
            core.Print(string.format(L.PRIEST_FEAR_WARD_SET, L.PRIEST_FEAR_WARD_MODE_AUTO))
            core.RequestRefresh("PRIEST_CMD")
            return true
        elseif sub == "off" then
            cfg.fearWardMode = "OFF"
            core.Print(string.format(L.PRIEST_FEAR_WARD_SET, L.PRIEST_FEAR_WARD_MODE_OFF))
            core.RequestRefresh("PRIEST_CMD")
            return true
        elseif sub == "target" then
            if UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target") then
                local tName = SafeUnitName(core, "target")
                if tName then
                    cfg.fearWardMode = "PIN"
                    cfg.fearWardTargetName = tName
                    core.Print(string.format(L.PRIEST_FEAR_WARD_SET, tName))
                    core.RequestRefresh("PRIEST_CMD")
                    return true
                end
            end
            core.Print(L.PRIEST_TARGET_PLAYER_REQUIRED)
            return true
        end
        core.Print(L.HELP_PRIEST_FEARWARD)
        return true
    end

    if cmd == "pi" or cmd == "infusion" then
        if not cfg then
            return true
        end
        if sub == "self" or sub == "auto" or sub == "reset" then
            cfg.piTargetName = nil
            core.Print(string.format(L.PRIEST_PI_SET, L.PRIEST_PI_SELF))
            core.RequestRefresh("PRIEST_CMD")
            return true
        elseif sub == "target" then
            if UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target") then
                local tName = SafeUnitName(core, "target")
                if tName then
                    cfg.piTargetName = tName
                    core.Print(string.format(L.PRIEST_PI_SET, tName))
                    core.RequestRefresh("PRIEST_CMD")
                    return true
                end
            end
            core.Print(L.PRIEST_TARGET_PLAYER_REQUIRED)
            return true
        end
        core.Print(L.HELP_PRIEST_PI)
        return true
    end

    return false
end

ns.RegisterModule("PRIEST", priestModule)
