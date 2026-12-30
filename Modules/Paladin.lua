local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Paladin Module
-- =============================================================================
-- Spell & item IDs verified against Forever client DB2 AND live client
-- (`/fp verify`, Build 1.60.1.71542, 20.12.2026):
--   - All 6 Auras, Blessing of Might/Wisdom/Kings (+ Greater Blessings),
--     Righteous Fury (25780), Symbol of Kings (21177), Symbol of Divinity (17033).
--   - Blessing of Salvation (1038), Blessing of Light (19977-19979), and
--     Blessing of Sanctuary (20911-20914) do not exist in Forever 1.60.1.71542
--     (`C_Spell.GetSpellInfo == nil`) and were removed.
--
-- Remaining in-game checks (live Paladin character):
--   - Verify live casting/aura IDs & Inspect behavior via ForeverProbe.
--
-- Planned next milestones (see CONTRIBUTING.md):
--   - Greater Blessings (Might: 25782/25916, Wisdom: 25894/25918, Kings: 25898)
--   - Coordinated Blessing assignments for multiple Paladins
--   - Optional Seals selection button / Paladin Announce message
-- =============================================================================

do
    local PaladinBlessings = {}
    ns.PaladinBlessings = PaladinBlessings

    local priorities = {
        WARRIOR = {
            arms = { "MIGHT", "KINGS" }, fury = { "MIGHT", "KINGS" },
            protection = { "KINGS", "MIGHT" },
        },
        PALADIN = {
            holy = { "WISDOM", "KINGS" }, protection = { "KINGS", "WISDOM" },
            retribution = { "MIGHT", "KINGS" },
        },
        HUNTER = {
            beastmastery = { "MIGHT", "KINGS" }, marksmanship = { "MIGHT", "KINGS" },
            survival = { "MIGHT", "KINGS" },
        },
        ROGUE = {
            assassination = { "MIGHT", "KINGS" }, combat = { "MIGHT", "KINGS" },
            subtlety = { "MIGHT", "KINGS" },
        },
        PRIEST = {
            discipline = { "WISDOM", "KINGS" }, holy = { "WISDOM", "KINGS" },
            shadow = { "WISDOM", "KINGS" },
        },
        SHAMAN = {
            elemental = { "WISDOM", "KINGS" }, enhancement = { "MIGHT", "KINGS" },
            restoration = { "WISDOM", "KINGS" },
        },
        MAGE = {
            arcane = { "WISDOM", "KINGS" }, fire = { "WISDOM", "KINGS" },
            frost = { "WISDOM", "KINGS" },
        },
        WARLOCK = {
            affliction = { "KINGS", "WISDOM" }, demonology = { "KINGS", "WISDOM" },
            destruction = { "KINGS", "WISDOM" },
        },
        DRUID = {
            balance = { "WISDOM", "KINGS" }, feraldps = { "MIGHT", "KINGS" },
            feraltank = { "KINGS", "MIGHT" }, restoration = { "WISDOM", "KINGS" },
        },
    }

    local roleSpecs = {
        WARRIOR = { TANK = "protection", DAMAGER = "arms" },
        PALADIN = { TANK = "protection", HEALER = "holy", DAMAGER = "retribution" },
    }

    local manualSpecAlias = {
        WARRIOR = { tank = "protection", damage = "arms" },
    }

    local function SameOrder(a, b)
        if #a ~= #b then return false end
        for i = 1, #a do
            if a[i] ~= b[i] then return false end
        end
        return true
    end

    -- Classes where every spec shares the exact same priority order need no inspect or role.
    local uniformClassOrder = {}
    for classFile, specs in pairs(priorities) do
        local first = nil
        local uniform = true
        for _, order in pairs(specs) do
            if not first then
                first = order
            elseif not SameOrder(first, order) then
                uniform = false
                break
            end
        end
        if uniform and first then
            uniformClassOrder[classFile] = first
        end
    end

    local function GetSpec(core, cfg, unit, classFile)
        local inspector = core.SpecInspector
        local guid = inspector and inspector.GetGuid(unit) or nil
        local manual = guid and cfg.blessingSpecializations[guid]
        local role = inspector and inspector.GetAssignedRole(unit) or nil
        local aliasMap = manualSpecAlias[classFile]
        local mappedManual = manual and ((aliasMap and aliasMap[manual]) or manual) or nil
        if manual == "feral" and classFile == "DRUID" then
            mappedManual = role == "TANK" and "feraltank"
                or (role == "DAMAGER" and "feraldps" or nil)
        end
        if mappedManual and priorities[classFile][mappedManual] then
            return mappedManual
        end

        if role and roleSpecs[classFile] and roleSpecs[classFile][role] then
            return roleSpecs[classFile][role]
        end

        if inspector then
            local talentSpec = inspector.GetUnitSpec(unit, classFile)
            if talentSpec == "feral" and classFile == "DRUID" then
                if role == "TANK" then
                    return "feraltank"
                elseif role == "DAMAGER" then
                    return "feraldps"
                end
                return nil
            end
            if talentSpec and priorities[classFile][talentSpec] then
                return talentSpec
            end
        end
        return nil
    end

    function PaladinBlessings.Init(core)
        if core.SpecInspector and core.SpecInspector.Init then
            core.SpecInspector.Init()
        end
    end

    function PaladinBlessings.SetSpec(core, cfg, unit, spec)
        local raidIndex = tonumber(string.match(unit, "^raid(%d+)$"))
        local raidCount = IsInRaid and IsInRaid() and GetNumGroupMembers and GetNumGroupMembers()
        if unit ~= "player" and unit ~= "target" and not string.match(unit, "^party[1-4]$")
            and not (raidIndex and type(raidCount) == "number" and raidIndex >= 1 and raidIndex <= raidCount) then
            return false
        end
        if not UnitExists or not UnitExists(unit) or not UnitClass then return false end
        if unit == "target" then
            local inParty = false
            if type(UnitIsUnit) == "function" then
                for _, member in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
                    if UnitExists(member) and UnitIsUnit(unit, member) then
                        inParty = true
                        break
                    end
                end
                if not inParty and type(raidCount) == "number" then
                    for i = 1, raidCount do
                        local raidMember = "raid" .. i
                        if UnitExists(raidMember) and UnitIsUnit(unit, raidMember) then
                            inParty = true
                            break
                        end
                    end
                end
            end
            if not inParty then return false end
        end
        local _, classFile = UnitClass(unit)
        local inspector = core.SpecInspector
        local guid = inspector and inspector.GetGuid(unit) or nil
        if not guid or not priorities[classFile] then return false end
        if spec == "auto" then
            cfg.blessingSpecializations[guid] = nil
            if inspector and inspector.InvalidateGuid then
                inspector.InvalidateGuid(guid)
            end
            return true
        end
        local aliasMap = manualSpecAlias[classFile]
        local normalized = (aliasMap and aliasMap[spec]) or spec
        if classFile == "DRUID" and spec == "feral" then
            local role = inspector and inspector.GetAssignedRole(unit) or nil
            normalized = role == "TANK" and "feraltank"
                or (role == "DAMAGER" and "feraldps" or nil)
        end
        if not normalized or not priorities[classFile][normalized] or normalized == "default" then return false end
        cfg.blessingSpecializations[guid] = normalized
        return true
    end

    function PaladinBlessings.GetOwnSpec(core)
        if core.SpecInspector and core.SpecInspector.ReadTalentTree then
            return core.SpecInspector.ReadTalentTree("PALADIN", false)
        end
        return nil
    end

    function PaladinBlessings.Scan(core, cfg, knownBlessings, blessingSets, threshold)
        if core.IsInCombat() or not (IsInGroup and IsInGroup()) then return nil end
        local result = {
            totalEligible = 0,
            missingCount = 0,
            actuallyMissingCount = 0,
            expiringCount = 0,
            missingUnits = {},
            problems = {},
            playerMissing = false,
            playerActuallyMissing = false,
            playerExpiring = false,
        }
        local units = {}
        if IsInRaid and IsInRaid() then
            local count = GetNumGroupMembers and GetNumGroupMembers()
            if type(count) ~= "number" or count < 1 then
                result.problems[1] = { name = "raid", reason = ns.L.PALADIN_BLESSING_SCAN_FAILED }
                return result
            end
            units[1] = "player"
            for i = 1, count do
                local unit = "raid" .. i
                if not (UnitIsUnit and UnitIsUnit(unit, "player")) then
                    units[#units + 1] = unit
                end
            end
        else
            local count = GetNumSubgroupMembers and GetNumSubgroupMembers()
            if type(count) ~= "number" or count < 1 or count > 4 then
                result.problems[1] = { name = "party", reason = ns.L.PALADIN_BLESSING_SCAN_FAILED }
                return result
            end
            units[1] = "player"
            for i = 1, count do units[#units + 1] = "party" .. i end
        end
        local spellKeys = {}
        for key, set in pairs(blessingSets) do
            for spellID in pairs(set) do spellKeys[spellID] = key end
        end

        for i = 1, #units do
            local unit = units[i]
            if UnitExists(unit) and (not UnitIsDeadOrGhost or not UnitIsDeadOrGhost(unit))
                and (not UnitIsConnected or UnitIsConnected(unit)) then
                local _, classFile = UnitClass(unit)
                local classPriorities = priorities[classFile]
                local name = (UnitName and UnitName(unit)) or unit
                local order = uniformClassOrder[classFile]
                if not order and classPriorities then
                    local spec = GetSpec(core, cfg, unit, classFile)
                    order = spec and classPriorities[spec]
                end
                local problem
                local key, ownAura, foreign = nil, nil, {}
                if not order then
                    problem = ns.L.PALADIN_BLESSING_UNKNOWN_SPEC
                elseif unit ~= "player" and not (UnitIsVisible and UnitIsVisible(unit)) then
                    problem = ns.L.LABEL_OUT_OF_RANGE
                else
                    local auras = core.BuffScanner.GetUnitBuffsWithSource(unit, spellKeys)
                    if not auras then
                        problem = ns.L.PALADIN_BLESSING_SCAN_FAILED
                    else
                        for _, aura in ipairs(auras) do
                            local ok, isOwn = false, nil
                            if type(UnitIsUnit) == "function" and UnitExists(aura.sourceUnit) then
                                ok, isOwn = pcall(UnitIsUnit, aura.sourceUnit, "player")
                            end
                            local isSecret = core.IsSecret and core.IsSecret(isOwn)
                            if not core.IsSecret and type(issecretvalue) == "function" then
                                local checked, secret = pcall(issecretvalue, isOwn)
                                isSecret = not checked or secret
                            end
                            if not ok or isSecret or type(isOwn) ~= "boolean" then
                                problem = ns.L.PALADIN_BLESSING_SCAN_FAILED
                                break
                            elseif isOwn then
                                local fresh = aura.remaining == math.huge
                                    or aura.remaining >= core.BuffScanner.GetEffectiveThreshold(threshold, aura.duration)
                                local previousFresh = ownAura and (ownAura.remaining == math.huge
                                    or ownAura.remaining >= core.BuffScanner.GetEffectiveThreshold(threshold, ownAura.duration))
                                if not ownAura or (fresh and not previousFresh)
                                    or (fresh == previousFresh and aura.remaining > ownAura.remaining) then
                                    ownAura = aura
                                end
                            else
                                local classOK, _, sourceClass = pcall(UnitClass, aura.sourceUnit)
                                local secretClass = core.IsSecret and core.IsSecret(sourceClass)
                                if not core.IsSecret and type(issecretvalue) == "function" then
                                    local checked, secret = pcall(issecretvalue, sourceClass)
                                    secretClass = not checked or secret
                                end
                                if not classOK or secretClass or sourceClass ~= "PALADIN" then
                                    problem = ns.L.PALADIN_BLESSING_SCAN_FAILED
                                    break
                                end
                                foreign[spellKeys[aura.spellId]] = true
                            end
                        end
                    end
                    if not problem then
                        local ownFresh = ownAura and (ownAura.remaining == math.huge
                            or ownAura.remaining >= core.BuffScanner.GetEffectiveThreshold(threshold, ownAura.duration))
                        local desired
                        for _, candidate in ipairs(order) do
                            if not foreign[candidate] then desired = candidate; break end
                        end
                        local ownMatchesDesired = ownFresh and desired
                            and spellKeys[ownAura.spellId] == desired
                        if desired and not ownMatchesDesired then
                            key = desired
                        end
                        if not desired and not ownFresh then
                            problem = ns.L.PALADIN_BLESSING_ALL_COVERED
                        elseif key and not knownBlessings[key] then
                            problem = string.format(ns.L.PALADIN_BLESSING_UNLEARNED, ns.L[ns.activeModule.spells.blessings[key].labelKey])
                        elseif key and not core.BuffScanner.IsUnitInRange(unit, knownBlessings[key].spellID, unit == "player") then
                            problem = ns.L.LABEL_OUT_OF_RANGE
                        end
                    end
                    if not problem then
                        result.totalEligible = result.totalEligible + 1
                        if key then
                            local isExpiring = ownAura ~= nil
                                and not (ownAura.remaining == math.huge
                                    or ownAura.remaining >= core.BuffScanner.GetEffectiveThreshold(
                                        threshold, ownAura.duration))
                            local entry = {
                                unit = unit,
                                name = name,
                                isVisible = true,
                                isExpiring = isExpiring,
                                remaining = (ownAura and ownAura.remaining) or 0,
                                expirationTime = (ownAura and ownAura.expirationTime) or 0,
                                blessingKey = key,
                            }
                            result.missingUnits[#result.missingUnits + 1] = entry
                            result.missingCount = result.missingCount + 1
                            if isExpiring then
                                result.expiringCount = result.expiringCount + 1
                            else
                                result.actuallyMissingCount = result.actuallyMissingCount + 1
                            end
                            if unit == "player" then
                                result.playerMissing = true
                                if isExpiring then
                                    result.playerExpiring = true
                                else
                                    result.playerActuallyMissing = true
                                end
                            end
                            if not result.nextUnit then
                                result.nextUnit, result.nextUnitName, result.nextUnitVisible = unit, name, true
                                result.nextBlessingKey = key
                            end
                        end
                    end
                end
                if problem then
                    result.problems[#result.problems + 1] = { name = name, reason = problem }
                end
            elseif not UnitExists(unit) then
                result.problems[#result.problems + 1] = { name = unit, reason = ns.L.PALADIN_BLESSING_SCAN_FAILED }
            end
        end
        return result
    end
end

local SYMBOL_OF_KINGS_ID = 21177    -- Verified in Forever DB2 (1.60.1.71542)
local SYMBOL_OF_DIVINITY_ID = 17033 -- Verified in Forever DB2 (1.60.1.71542)

local paladinModule = {
    id = "PALADIN",
    displayName = L.MODULE_PALADIN_NAME,

    -- Default Blessing preference per group class (used once per-class blessing UI is built).
    defaultClassBlessings = {
        WARRIOR = "MIGHT",
        ROGUE = "MIGHT",
        HUNTER = "MIGHT",
        PALADIN = "KINGS",
        MAGE = "WISDOM",
        PRIEST = "WISDOM",
        WARLOCK = "KINGS",
        DRUID = "WISDOM",
        SHAMAN = "WISDOM",
    },

    -- Spell IDs ordered from lowest rank to highest rank.
    -- Verified in Forever DB2 and live client (`/fp verify`, Build 1.60.1.71542).
    spells = {
        auras = {
            DEVOTION = {
                labelKey = "PALADIN_AURA_DEVOTION",
                short = "DEV",
                iconSpellID = 465,
                ranks = {
                    { rank = 1, spellID = 465 },
                    { rank = 2, spellID = 10290 },
                    { rank = 3, spellID = 643 },
                    { rank = 4, spellID = 10291 },
                    { rank = 5, spellID = 1032 },
                    { rank = 6, spellID = 10292 },
                    { rank = 7, spellID = 10293 },
                },
            },
            RETRIBUTION = {
                labelKey = "PALADIN_AURA_RETRIBUTION",
                short = "RET",
                iconSpellID = 7294,
                ranks = {
                    { rank = 1, spellID = 7294 },
                    { rank = 2, spellID = 10298 },
                    { rank = 3, spellID = 10299 },
                    { rank = 4, spellID = 10300 },
                    { rank = 5, spellID = 10301 },
                },
            },
            CONCENTRATION = {
                labelKey = "PALADIN_AURA_CONCENTRATION",
                short = "CON",
                iconSpellID = 19746,
                ranks = {
                    { rank = 1, spellID = 19746 },
                },
            },
            SHADOW = {
                labelKey = "PALADIN_AURA_SHADOW",
                short = "SHD",
                iconSpellID = 19876,
                ranks = {
                    { rank = 1, spellID = 19876 },
                    { rank = 2, spellID = 19895 },
                    { rank = 3, spellID = 19896 },
                },
            },
            FROST = {
                labelKey = "PALADIN_AURA_FROST",
                short = "FRS",
                iconSpellID = 19888,
                ranks = {
                    { rank = 1, spellID = 19888 },
                    { rank = 2, spellID = 19897 },
                    { rank = 3, spellID = 19898 },
                },
            },
            FIRE = {
                labelKey = "PALADIN_AURA_FIRE",
                short = "FIR",
                iconSpellID = 19891,
                ranks = {
                    { rank = 1, spellID = 19891 },
                    { rank = 2, spellID = 19899 },
                    { rank = 3, spellID = 19900 },
                },
            },
        },

        blessings = {
            MIGHT = {
                labelKey = "PALADIN_BLESSING_MIGHT",
                short = "MGT",
                iconSpellID = 19740,
                ranks = {
                    { rank = 1, spellID = 19740 },
                    { rank = 2, spellID = 19834 },
                    { rank = 3, spellID = 19835 },
                    { rank = 4, spellID = 19836 },
                    { rank = 5, spellID = 19837 },
                    { rank = 6, spellID = 19838 },
                    { rank = 7, spellID = 25291 },
                },
            },
            WISDOM = {
                labelKey = "PALADIN_BLESSING_WISDOM",
                short = "WIS",
                iconSpellID = 19742,
                ranks = {
                    { rank = 1, spellID = 19742 },
                    { rank = 2, spellID = 19850 },
                    { rank = 3, spellID = 19852 },
                    { rank = 4, spellID = 19853 },
                    { rank = 5, spellID = 19854 },
                    { rank = 6, spellID = 25290 },
                },
            },
            KINGS = {
                labelKey = "PALADIN_BLESSING_KINGS",
                short = "KNG",
                iconSpellID = 20217,
                ranks = {
                    { rank = 1, spellID = 20217 },
                },
            },
        },

        righteousFury = {
            { rank = 1, spellID = 25780 }, -- Verified live + DB2 (1.60.1.71542); SoD variant 407627 also exists in client
        },
        oathOfLight = {
            { rank = 1, spellID = 1328548 },
        },
    },

    state = {},
}

local AURA_ORDER = { "DEVOTION", "RETRIBUTION", "CONCENTRATION", "SHADOW", "FROST", "FIRE" }
local BLESSING_ORDER = { "MIGHT", "WISDOM", "KINGS" }

local allAurasSet = nil
local allBlessingsSet = nil
local blessingSetByKey = {}
local furyValidSet = nil
local oathValidSet = nil

local function GetConfig(core)
    return core.db and core.db.moduleConfig and core.db.moduleConfig.PALADIN
end

function paladinModule.OnInitialize(core)
    if type(core.db.moduleConfig.PALADIN) ~= "table" then
        core.db.moduleConfig.PALADIN = {}
    end
    local cfg = core.db.moduleConfig.PALADIN

    if type(cfg.preferredAura) ~= "string" or not paladinModule.spells.auras[cfg.preferredAura] then
        cfg.preferredAura = "DEVOTION"
    end
    if type(cfg.preferredBlessing) ~= "string" or not paladinModule.spells.blessings[cfg.preferredBlessing] then
        cfg.preferredBlessing = "MIGHT"
    end
    if type(cfg.classBlessings) ~= "table" then
        cfg.classBlessings = core.CopyTable(paladinModule.defaultClassBlessings)
    end
    if type(cfg.blessingSpecializations) ~= "table" then
        cfg.blessingSpecializations = {}
    end
    if cfg.trackRighteousFury == nil then
        cfg.trackRighteousFury = false
    end

    local auraLists = {}
    for i = 1, #AURA_ORDER do
        auraLists[#auraLists + 1] = paladinModule.spells.auras[AURA_ORDER[i]].ranks
    end
    allAurasSet = core.SpellUtil.BuildSpellIdSet(auraLists)

    local blessingLists = {}
    blessingSetByKey = {}
    for i = 1, #BLESSING_ORDER do
        local key = BLESSING_ORDER[i]
        local ranks = paladinModule.spells.blessings[key].ranks
        blessingLists[#blessingLists + 1] = ranks
        blessingSetByKey[key] = core.SpellUtil.BuildSpellIdSet({ ranks })
    end
    for _, spellID in ipairs({ 25782, 25916 }) do blessingSetByKey.MIGHT[spellID] = true end
    for _, spellID in ipairs({ 25894, 25918 }) do blessingSetByKey.WISDOM[spellID] = true end
    blessingSetByKey.KINGS[25898] = true
    allBlessingsSet = core.SpellUtil.BuildSpellIdSet(blessingLists)

    furyValidSet = core.SpellUtil.BuildSpellIdSet({ paladinModule.spells.righteousFury })
    oathValidSet = core.SpellUtil.BuildSpellIdSet({ paladinModule.spells.oathOfLight })
    core.PaladinBlessings.Init(core)
end

local function GroupUnits()
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
            units[#units + 1] = "raid" .. i
        end
    elseif IsInGroup and IsInGroup() then
        units[1] = "player"
        for i = 1, (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0) do
            units[#units + 1] = "party" .. i
        end
    end
    return units
end

local function ReadGroupGuid(unit)
    if type(UnitGUID) ~= "function" then return nil end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok then return nil end
    if type(issecretvalue) == "function" then
        local checked, secret = pcall(issecretvalue, guid)
        if not checked or secret then return nil end
    end
    if type(guid) ~= "string" then return nil end
    return guid
end

local function FindOathTank(cfg)
    local tanks, selected = {}, nil
    for _, unit in ipairs(GroupUnits()) do
        if UnitExists(unit) and (not UnitIsConnected or UnitIsConnected(unit))
            and (not UnitIsDeadOrGhost or not UnitIsDeadOrGhost(unit)) then
            local guid = ReadGroupGuid(unit)
            if cfg.oathTankGUID and guid == cfg.oathTankGUID then
                selected = unit
            end
            local ok, role = false, nil
            if type(UnitGroupRolesAssigned) == "function" then
                ok, role = pcall(UnitGroupRolesAssigned, unit)
            end
            local secret = false
            if ok and type(issecretvalue) == "function" then
                local checked
                checked, secret = pcall(issecretvalue, role)
                if not checked then secret = true end
            end
            if ok and not secret and role == "TANK" then
                tanks[#tanks + 1] = unit
            end
        end
    end
    if selected then return selected end
    if #tanks == 1 then return tanks[1] end
    return nil
end

function paladinModule.ToggleRighteousFuryTracking(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.trackRighteousFury = not cfg.trackRighteousFury
    core.Print(cfg.trackRighteousFury and L.PALADIN_FURY_TRACK_ON or L.PALADIN_FURY_TRACK_OFF)
    core.RequestRefresh("PALADIN_FURY_TOGGLE")
end

function paladinModule.RefreshState(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end

    local knownAuras = {}
    local firstKnownAuraKey = nil
    for i = 1, #AURA_ORDER do
        local key = AURA_ORDER[i]
        local def = paladinModule.spells.auras[key]
        local best = core.SpellUtil.GetHighestKnownSpell(def.ranks)
        knownAuras[key] = best
        if best and not firstKnownAuraKey then
            firstKnownAuraKey = key
        end
    end

    local activeAuraKey = cfg.preferredAura
    if not knownAuras[activeAuraKey] and firstKnownAuraKey then
        activeAuraKey = firstKnownAuraKey
    end

    local knownBlessings = {}
    local firstKnownBlessingKey = nil
    for i = 1, #BLESSING_ORDER do
        local key = BLESSING_ORDER[i]
        local def = paladinModule.spells.blessings[key]
        local best = core.SpellUtil.GetHighestKnownSpell(def.ranks)
        knownBlessings[key] = best
        if best and not firstKnownBlessingKey then
            firstKnownBlessingKey = key
        end
    end

    local activeBlessingKey = cfg.preferredBlessing
    if not knownBlessings[activeBlessingKey] and firstKnownBlessingKey then
        activeBlessingKey = firstKnownBlessingKey
    end

    local furySpell = core.SpellUtil.GetHighestKnownSpell(paladinModule.spells.righteousFury)
    local ownSpec = core.PaladinBlessings.GetOwnSpec(core)
    local oathSpell = core.SpellUtil.GetHighestKnownSpell(paladinModule.spells.oathOfLight)
    local oathTank = ownSpec == "holy" and FindOathTank(cfg) or nil
    local oathVisible = oathTank and (oathTank == "player" or (UnitIsVisible and UnitIsVisible(oathTank)))
    local oathInfo = oathVisible and core.BuffScanner.GetUnitBuffInfo(oathTank, oathValidSet, true) or nil

    local threshold = core.db.buffRefreshThreshold or 300
    -- Auras have no expiration timer (remaining == math.huge when active).
    local selfAura = core.BuffScanner.ScanSelf(allAurasSet, 0)
    local selfFury = core.BuffScanner.ScanSelf(furyValidSet, threshold)

    local groupBlessing = core.PaladinBlessings.Scan(core, cfg, knownBlessings, blessingSetByKey, threshold)
    local priorityMode = groupBlessing ~= nil
    if not priorityMode then
        local activeBlessingSpell = activeBlessingKey and knownBlessings[activeBlessingKey] or nil
        groupBlessing = core.BuffScanner.ScanGroup(allBlessingsSet, nil, threshold, activeBlessingSpell and activeBlessingSpell.spellID)
    end

    paladinModule.state.knownAuras = knownAuras
    paladinModule.state.activeAuraKey = activeAuraKey
    paladinModule.state.activeAuraSpell = activeAuraKey and knownAuras[activeAuraKey] or nil
    paladinModule.state.knownBlessings = knownBlessings
    paladinModule.state.activeBlessingKey = activeBlessingKey
    paladinModule.state.activeBlessingSpell = activeBlessingKey and knownBlessings[activeBlessingKey] or nil
    paladinModule.state.priorityBlessingMode = priorityMode
    paladinModule.state.furySpell = furySpell
    paladinModule.state.ownSpec = ownSpec
    paladinModule.state.oathSpell = oathSpell
    paladinModule.state.oathTank = oathTank
    paladinModule.state.oathInfo = oathInfo
    paladinModule.state.kingsSymbols = core.SpellUtil.CountItemSafe(SYMBOL_OF_KINGS_ID)
    paladinModule.state.divinitySymbols = core.SpellUtil.CountItemSafe(SYMBOL_OF_DIVINITY_ID)

    if selfAura then
        paladinModule.state.selfAura = selfAura
    end
    if selfFury then
        paladinModule.state.selfFury = selfFury
    end
    if groupBlessing then
        paladinModule.state.groupBlessing = groupBlessing
    end
end

function paladinModule.GetActionDescriptors(core)
    local st = paladinModule.state
    local cfg = GetConfig(core)
    local AU = core.ActionUtil
    local C = AU.COLORS

    -- 1. Aura button + right-click selection menu
    local auraKey = st.activeAuraKey or "DEVOTION"
    local auraDef = paladinModule.spells.auras[auraKey] or paladinModule.spells.auras.DEVOTION
    local auraSpell = st.activeAuraSpell
    local auraScan = st.selfAura
    local auraBorder = "disabled"
    local auraColor = C.disabled
    local auraStatus = L.LABEL_NOT_LEARNED
    local auraBadge = ""

    if auraSpell then
        if auraScan and auraScan.active then
            local activeMeta = core.SpellUtil.GetSpellMeta(auraScan.spellId)
            auraBorder = "ok"
            auraColor = C.ok
            auraStatus = activeMeta.name or L.LABEL_ACTIVE
            auraBadge = ""
        else
            auraBorder = "alert"
            auraColor = C.alert
            auraStatus = L.LABEL_NO_AURA
            auraBadge = "!"
        end
    end

    local auraOptions = {}
    for i = 1, #AURA_ORDER do
        local key = AURA_ORDER[i]
        local def = paladinModule.spells.auras[key]
        local known = st.knownAuras and st.knownAuras[key] or nil
        auraOptions[#auraOptions + 1] = {
            key = key,
            label = L[def.labelKey],
            shortLabel = def.short,
            spellID = known and known.spellID or nil,
            iconSpellID = def.iconSpellID,
            unit = nil,
            learned = known ~= nil,
            selected = (auraKey == key),
        }
    end

    -- 2. Blessing button + right-click selection menu
    local blessingKey = st.activeBlessingKey or "MIGHT"
    local groupScan = st.groupBlessing
    if st.priorityBlessingMode and groupScan and groupScan.nextBlessingKey then
        blessingKey = groupScan.nextBlessingKey
    end
    local blessingDef = paladinModule.spells.blessings[blessingKey] or paladinModule.spells.blessings.MIGHT
    local blessingSpell = st.priorityBlessingMode
        and (groupScan and groupScan.nextBlessingKey and st.knownBlessings[groupScan.nextBlessingKey])
        or (not st.priorityBlessingMode and st.activeBlessingSpell)

    local blessingState
    if st.priorityBlessingMode and groupScan and not blessingSpell then
        if #groupScan.problems > 0 then
            blessingState = {
                unit = "player",
                borderState = "warn",
                statusColor = C.warn,
                statusText = string.format(L.PALADIN_BLESSING_PROBLEM, groupScan.problems[1].name, groupScan.problems[1].reason),
                badge = "",
                badgeColor = nil,
            }
        elseif groupScan.totalEligible == 0 then
            blessingState = {
                unit = "player",
                borderState = "warn",
                statusColor = C.warn,
                statusText = L.PALADIN_BLESSING_NO_TARGET,
                badge = "",
                badgeColor = nil,
            }
        else
            blessingState = {
                unit = "player",
                borderState = "ok",
                statusColor = C.ok,
                statusText = L.LABEL_ALL_BUFFED,
                badge = "",
                badgeColor = nil,
            }
        end
    else
        local customNext = (st.priorityBlessingMode and groupScan and groupScan.nextUnitName)
            and string.format("%s: %s", L[blessingDef.labelKey], groupScan.nextUnitName)
            or nil
        blessingState = AU.EvaluateGroupBuff(core, blessingSpell, groupScan, {
            customNextStatus = customNext,
        })
    end

    local nextUnit = (groupScan and groupScan.nextUnit) or "player"
    local blessingOptions = {}
    for i = 1, #BLESSING_ORDER do
        local key = BLESSING_ORDER[i]
        local def = paladinModule.spells.blessings[key]
        local known = st.knownBlessings and st.knownBlessings[key] or nil
        blessingOptions[#blessingOptions + 1] = {
            key = key,
            label = L[def.labelKey],
            shortLabel = def.short,
            spellID = known and known.spellID or nil,
            iconSpellID = def.iconSpellID,
            unit = nextUnit,
            learned = known ~= nil,
            selected = (blessingKey == key),
        }
    end

    -- 3. Righteous Fury (optional tank reminder; right-click toggles alert on/off)
    local furySpell = st.furySpell
    local trackFury = st.ownSpec == "protection" and cfg and cfg.trackRighteousFury and true or false
    local furyState = AU.EvaluateSelfBuff(core, furySpell, st.selfFury, {
        optional = not trackFury,
    })

    local reminderLabel = L.LABEL_RIGHTEOUS_FURY
    local reminderSpell = furySpell
    local reminderIcon = 25780
    local reminderUnit = nil
    if st.ownSpec == "holy" then
        reminderLabel = L.PALADIN_OATH_NAME
        reminderSpell = st.oathSpell
        reminderIcon = 1328548
        reminderUnit = st.oathTank
        furyState.badge = ""
        furyState.timer = nil
        if not st.oathTank then
            furyState.statusText, furyState.borderState, furyState.statusColor = L.PALADIN_OATH_TANK_UNKNOWN, "warn", C.warn
        elseif not st.oathInfo then
            furyState.statusText, furyState.borderState, furyState.statusColor = L.PALADIN_BLESSING_SCAN_FAILED, "warn", C.warn
        elseif not st.oathSpell then
            furyState.statusText, furyState.borderState, furyState.statusColor = L.LABEL_NOT_LEARNED, "warn", C.warn
        elseif not st.oathInfo.active then
            furyState.statusText, furyState.borderState, furyState.statusColor = L.LABEL_MISSING, "alert", C.alert
            furyState.badge = "!"
        else
            furyState.statusText, furyState.borderState, furyState.statusColor = L.LABEL_ACTIVE, "ok", C.ok
        end
        if not st.oathTank or not st.oathInfo then reminderSpell = nil end
    elseif not st.ownSpec then
        reminderSpell = nil
        furyState.statusText, furyState.borderState, furyState.statusColor = L.PALADIN_SPEC_UNKNOWN, "warn", C.warn
        furyState.badge = ""
        furyState.timer = nil
    end

    return {
        {
            key = "aura",
            globalName = "MajordomoBtnPaladinAura",
            section = "auras",
            label = L.LABEL_AURA,
            menuTitle = L.LABEL_AURA,
            spellID = auraSpell and auraSpell.spellID or nil,
            iconSpellID = auraDef.iconSpellID,
            unit = nil,
            badge = auraBadge,
            topBadge = auraDef.short,
            statusText = auraStatus,
            statusColor = auraColor,
            borderState = auraBorder,
            options = auraOptions,
            onSelectOption = function(opt, didCast)
                if cfg and opt.key and paladinModule.spells.auras[opt.key] then
                    cfg.preferredAura = opt.key
                    if not didCast then
                        core.Print(string.format(L.OPTION_SELECTED, opt.label))
                    end
                end
            end,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
            end,
        },
        {
            key = "blessing",
            globalName = "MajordomoBtnPaladinBlessing",
            section = "blessings",
            label = L.LABEL_BLESSING,
            menuTitle = L.LABEL_BLESSING,
            spellID = blessingSpell and blessingSpell.spellID or nil,
            iconSpellID = blessingDef.iconSpellID,
            unit = blessingState.unit,
            badge = blessingState.badge,
            badgeColor = blessingState.badgeColor,
            topBadge = blessingDef.short,
            statusText = blessingState.statusText,
            statusColor = blessingState.statusColor,
            borderState = blessingState.borderState,
            timer = blessingState.timer,
            partyStates = blessingState.partyStates,
            options = blessingOptions,
            onSelectOption = function(opt, didCast)
                if cfg and opt.key and paladinModule.spells.blessings[opt.key] then
                    cfg.preferredBlessing = opt.key
                    if not didCast then
                        core.Print(string.format(L.OPTION_SELECTED, opt.label))
                    end
                end
            end,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                local kingsVis = core.ReagentManager and core.ReagentManager.GetVisualState
                    and core.ReagentManager.GetVisualState(SYMBOL_OF_KINGS_ID, 20) or nil
                local divVis = core.ReagentManager and core.ReagentManager.GetVisualState
                    and core.ReagentManager.GetVisualState(SYMBOL_OF_DIVINITY_ID, 2) or nil
                local sr, sg, sb = 0.85, 0.92, 1.0
                if (kingsVis and kingsVis.state == "empty") or (divVis and divVis.state == "empty") then
                    sr, sg, sb = C.alert[1], C.alert[2], C.alert[3]
                elseif (kingsVis and kingsVis.state == "low") or (divVis and divVis.state == "low") then
                    sr, sg, sb = C.warn[1], C.warn[2], C.warn[3]
                end
                tooltip:AddLine(string.format(L.LABEL_PALADIN_SYMBOLS, st.kingsSymbols or 0, st.divinitySymbols or 0), sr, sg, sb)
                local showAll = (not st.priorityBlessingMode) or (groupScan and #groupScan.problems == 0 and groupScan.totalEligible > 0)
                AU.AppendGroupMissingTooltip(tooltip, groupScan, {
                    showAllBuffed = showAll,
                    formatSuffix = function(entry, defaultSuffix)
                        if st.priorityBlessingMode and entry.blessingKey then
                            return " - " .. L[paladinModule.spells.blessings[entry.blessingKey].labelKey] .. defaultSuffix
                        end
                        return defaultSuffix
                    end,
                })
                if st.priorityBlessingMode and groupScan then
                    for i = 1, #groupScan.problems do
                        local problem = groupScan.problems[i]
                        tooltip:AddLine(string.format(L.PALADIN_BLESSING_PROBLEM, problem.name, problem.reason), 0.95, 0.78, 0.30, true)
                    end
                end
                tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
            end,
        },
        {
            key = "righteousFury",
            globalName = "MajordomoBtnPaladinFury",
            section = "buffs",
            label = reminderLabel,
            visible = st.ownSpec ~= "retribution",
            spellID = reminderSpell and reminderSpell.spellID or nil,
            iconSpellID = reminderIcon,
            unit = reminderUnit,
            badge = furyState.badge,
            topBadge = trackFury and "TANK" or "",
            statusText = furyState.statusText,
            statusColor = furyState.statusColor,
            borderState = furyState.borderState,
            timer = furyState.timer,
            onRightClick = function()
                if st.ownSpec == "protection" then
                    paladinModule.ToggleRighteousFuryTracking(core)
                end
            end,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                if reminderSpell then
                    tooltip:AddLine(L.TIP_CLICK_TO_CAST, 0.6, 0.9, 0.6)
                end
                if st.ownSpec == "holy" then
                    tooltip:AddLine(L.HELP_PALADIN_OATH, 0.75, 0.78, 0.85, true)
                elseif st.ownSpec == "protection" then
                    tooltip:AddLine(L.TIP_PALADIN_FURY_TOGGLE, 0.75, 0.78, 0.85, true)
                end
            end,
        },
    }
end

function paladinModule.GetSummaryStatus(core)
    local st = paladinModule.state
    local cfg = GetConfig(core)
    local C = core.ActionUtil.COLORS

    if st.activeAuraSpell and st.selfAura and not st.selfAura.active then
        return {
            text = L.LABEL_NO_AURA,
            color = C.summaryAlert,
        }
    end

    local missingBlessings = st.groupBlessing and st.groupBlessing.missingCount or 0
    if (st.priorityBlessingMode or st.activeBlessingSpell) and missingBlessings > 0 then
        local onlyExpiring = st.groupBlessing and st.groupBlessing.actuallyMissingCount == 0
        local countStr = string.format(onlyExpiring and L.LABEL_EXPIRING_COUNT or L.LABEL_MISSING_COUNT, missingBlessings)
        return {
            text = string.format("%s: %s", L.LABEL_BLESSING, countStr),
            color = (st.groupBlessing and st.groupBlessing.playerActuallyMissing) and C.summaryAlert or C.warn,
        }
    end
    if st.priorityBlessingMode and st.groupBlessing and #st.groupBlessing.problems > 0 then
        local problem = st.groupBlessing.problems[1]
        return {
            text = string.format(L.PALADIN_BLESSING_PROBLEM, problem.name, problem.reason),
            color = C.warn,
        }
    end
    if st.priorityBlessingMode and st.groupBlessing and st.groupBlessing.totalEligible == 0 then
        return {
            text = L.PALADIN_BLESSING_NO_TARGET,
            color = C.warn,
        }
    end

    if st.ownSpec == "protection" and cfg and cfg.trackRighteousFury and st.furySpell and st.selfFury and st.selfFury.needsRefresh then
        return {
            text = string.format("%s: %s", L.LABEL_RIGHTEOUS_FURY, L.LABEL_MISSING),
            color = C.warn,
        }
    end
    if st.ownSpec == "holy" and st.oathTank and st.oathInfo and not st.oathSpell then
        return { text = string.format("%s: %s", L.PALADIN_OATH_NAME, L.LABEL_NOT_LEARNED),
            color = { 0.95, 0.78, 0.30 } }
    end
    if st.ownSpec == "holy" and st.oathTank and st.oathInfo and not st.oathInfo.active then
        return { text = L.PALADIN_OATH_MISSING, color = { 0.95, 0.48, 0.48 } }
    end
    if not st.ownSpec then
        return { text = L.PALADIN_SPEC_UNKNOWN, color = { 0.95, 0.78, 0.30 } }
    end
    if st.ownSpec == "holy" and (not st.oathTank or not st.oathInfo) then
        return { text = st.oathTank and L.PALADIN_BLESSING_SCAN_FAILED or L.PALADIN_OATH_TANK_UNKNOWN,
            color = { 0.95, 0.78, 0.30 } }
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

function paladinModule.GetReagentSpecs(core)
    local greaterBlessingIds = { 25782, 25916, 25894, 25918, 25898 }
    local hasGreater = false
    for i = 1, #greaterBlessingIds do
        if core.SpellUtil.IsSpellKnownSafe(greaterBlessingIds[i]) then
            hasGreater = true
            break
        end
    end
    local hasDivineIntervention = core.SpellUtil.IsSpellKnownSafe(19752)

    return {
        {
            itemID = SYMBOL_OF_KINGS_ID,
            label = L.REAGENT_NAME_SYMBOL_KINGS,
            stackSize = 100,
            defaultLow = 20,
            defaultTarget = 100,
            learned = hasGreater,
            spellIDs = greaterBlessingIds,
        },
        {
            itemID = SYMBOL_OF_DIVINITY_ID,
            label = L.REAGENT_NAME_SYMBOL_DIVINITY,
            stackSize = 5,
            defaultLow = 2,
            defaultTarget = 5,
            learned = hasDivineIntervention,
            spellIDs = { 19752 },
        },
    }
end

function paladinModule.GetHelpLines()
    return {
        L.HELP_PALADIN_FURY,
        L.HELP_PALADIN_BLESSING_SPEC,
        L.HELP_PALADIN_BLESSING_UNITS,
        L.HELP_PALADIN_BLESSING_FERAL,
        L.HELP_PALADIN_OATH,
    }
end

local function PrintBlessingHelp(core)
    core.Print(L.HELP_PALADIN_BLESSING_SPEC)
    core.Print(L.HELP_PALADIN_BLESSING_UNITS)
    core.Print(L.HELP_PALADIN_BLESSING_FERAL)
end

function paladinModule.HandleSlashCommand(core, cmd, arg)
    if cmd == "oath" then
        local cfg = GetConfig(core)
        if core.IsInCombat() then
            core.Print(L.COMBAT_BLOCKED)
        elseif arg == "auto" then
            cfg.oathTankGUID = nil
            core.Print(L.PALADIN_OATH_AUTO)
            core.RequestRefresh("PALADIN_OATH_TANK")
        elseif arg == "target" and UnitExists and UnitExists("target") and UnitIsUnit and UnitGUID then
            local chosen
            for _, unit in ipairs(GroupUnits()) do
                if UnitExists(unit) and UnitIsUnit("target", unit) then chosen = unit; break end
            end
            local guid = chosen and ReadGroupGuid(chosen)
            if guid then
                cfg.oathTankGUID = guid
                core.Print(L.PALADIN_OATH_SET)
                core.RequestRefresh("PALADIN_OATH_TANK")
            else
                core.Print(L.HELP_PALADIN_OATH)
            end
        else
            core.Print(L.HELP_PALADIN_OATH)
        end
        return true
    end
    if cmd == "fury" then
        paladinModule.ToggleRighteousFuryTracking(core)
        return true
    end
    if cmd == "blessing" then
        local unit, spec = string.match(arg or "", "^(%S+)%s+(%S+)%s*$")
        local cfg = GetConfig(core)
        if core.IsInCombat() then
            core.Print(L.COMBAT_BLOCKED)
        elseif not unit or not spec or not cfg or not core.PaladinBlessings.SetSpec(core, cfg, unit, spec) then
            PrintBlessingHelp(core)
        else
            core.Print(string.format(L.PALADIN_BLESSING_SPEC_SET, unit, spec))
            core.RequestRefresh("PALADIN_BLESSING_SPEC")
        end
        return true
    end
    return false
end

function paladinModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    local auraOpts = {}
    for i = 1, #AURA_ORDER do
        local k = AURA_ORDER[i]
        auraOpts[#auraOpts + 1] = { id = k, label = L[paladinModule.spells.auras[k].labelKey] }
    end
    local blessOpts = {}
    for i = 1, #BLESSING_ORDER do
        local k = BLESSING_ORDER[i]
        blessOpts[#blessOpts + 1] = { id = k, label = L[paladinModule.spells.blessings[k].labelKey] }
    end

    return {
        {
            type = "choice",
            key = "preferredAura",
            section = L.SECTION_AURAS,
            label = L.LABEL_AURA,
            options = auraOpts,
            get = function()
                return (cfg and cfg.preferredAura) or "DEVOTION"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and paladinModule.spells.auras[val] then
                    cfg.preferredAura = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "preferredBlessing",
            section = L.SECTION_BLESSINGS,
            label = L.LABEL_BLESSING,
            options = blessOpts,
            get = function()
                return (cfg and cfg.preferredBlessing) or "MIGHT"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and paladinModule.spells.blessings[val] then
                    cfg.preferredBlessing = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            key = "trackRighteousFury",
            section = L.SECTION_BLESSINGS,
            label = L.LABEL_RIGHTEOUS_FURY,
            tooltip = L.TIP_PALADIN_FURY_TOGGLE,
            get = function()
                return cfg and cfg.trackRighteousFury and true or false
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg then
                    cfg.trackRighteousFury = val and true or false
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
        {
            type = "info",
            key = "paladinCommandsHint",
            section = L.SECTION_BLESSINGS,
            text = L.SETTINGS_PALADIN_COMMANDS_HINT,
        },
    }
end

function paladinModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.preferredAura = "DEVOTION"
    cfg.preferredBlessing = "MIGHT"
    cfg.trackRighteousFury = false
    cfg.oathTankGUID = nil
    core.RequestRefresh("MODULE_SETTINGS_RESET")
end

ns.RegisterModule("PALADIN", paladinModule)
