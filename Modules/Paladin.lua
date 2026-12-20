local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Paladin Module
-- =============================================================================
-- Spell & item IDs verified against Forever client DB2 (1.60.1.71542, `wowf`):
--   - All 6 Auras, Blessing of Might/Wisdom/Kings (+ Greater Blessings),
--     Righteous Fury (25780), Symbol of Kings (21177), Symbol of Divinity (17033).
--   - NOTE: Blessing of Salvation (1038), Blessing of Light (19977-19979), and
--     Blessing of Sanctuary (20911-20914) are ABSENT from Forever 1.60.1.71542
--     SpellName DB2 (kept commented/marked below until confirmed live via
--     `/probe verify paladin`).
--
-- Remaining in-game checks (live client):
--   - Verify live casting/aura IDs & Inspect behavior on a Paladin via ForeverProbe.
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
        WARRIOR = { tank = "KINGS", damage = "MIGHT" },
        PALADIN = { holy = "WISDOM", protection = "KINGS", retribution = "KINGS" },
        HUNTER = { default = "KINGS" },
        ROGUE = { default = "MIGHT" },
        PRIEST = { default = "WISDOM" },
        SHAMAN = { restoration = "WISDOM", elemental = "WISDOM", enhancement = "MIGHT" },
        MAGE = { default = "WISDOM" },
        WARLOCK = { default = "KINGS" },
        DRUID = { restoration = "WISDOM", balance = "WISDOM", feral = "KINGS" },
    }

    local roleSpecs = {
        WARRIOR = { TANK = "tank", DAMAGER = "damage" },
        PALADIN = { TANK = "protection", HEALER = "holy", DAMAGER = "retribution" },
        SHAMAN = { HEALER = "restoration" },
        DRUID = { TANK = "feral", HEALER = "restoration" },
    }

    local treeNames = {
        PALADIN = { Holy = "holy", Heilig = "holy", Protection = "protection", Schutz = "protection",
            Retribution = "retribution", Vergeltung = "retribution" },
        SHAMAN = { Elemental = "elemental", Elementar = "elemental", Enhancement = "enhancement",
            ["Verstärkung"] = "enhancement", Restoration = "restoration", Wiederherstellung = "restoration" },
        DRUID = { Balance = "balance", Gleichgewicht = "balance", Feral = "feral",
            ["Feral Combat"] = "feral", Wildheit = "feral", Restoration = "restoration",
            Wiederherstellung = "restoration" },
    }

    local cachedSpecs = {}
    local nextInspectAt = {}
    local pendingInspect = nil
    local lastInspectAt = 0
    local initialized = false

    local function IsSecret(value)
        if type(issecretvalue) ~= "function" then
            return false
        end
        local ok, secret = pcall(issecretvalue, value)
        return not ok or secret
    end

    local function GetGuid(unit)
        if type(UnitGUID) ~= "function" then return nil end
        local ok, guid = pcall(UnitGUID, unit)
        if not ok or IsSecret(guid) or type(guid) ~= "string" then return nil end
        return guid
    end

    local function ReadTalentTree(unit, classFile, isInspect)
        if not treeNames[classFile] or not (C_SpecializationInfo
            and type(C_SpecializationInfo.GetSpecializationInfo) == "function") then
            return nil
        end

        local best, bestPoints, tied = nil, 0, false
        for index = 1, 3 do
            local ok, _, name, _, _, _, _, points = pcall(
                C_SpecializationInfo.GetSpecializationInfo, index, isInspect, false, isInspect and unit or nil
            )
            if not ok or IsSecret(name) or IsSecret(points)
                or type(name) ~= "string" or type(points) ~= "number" then
                return nil
            end
            local spec = treeNames[classFile][name]
            if not spec then return nil end
            if points > bestPoints then
                best, bestPoints, tied = spec, points, false
            elseif points > 0 and points == bestPoints then
                tied = true
            end
        end
        if tied then return nil end
        return best
    end

    local function RequestInspect(core, unit, guid)
        if pendingInspect or not guid or not C_Timer or not C_Timer.After
            or type(GetTime) ~= "function" or type(NotifyInspect) ~= "function"
            or type(CanInspect) ~= "function" or type(CheckInteractDistance) ~= "function" then
            return
        end
        local now = GetTime()
        if (lastInspectAt > 0 and now - lastInspectAt < 5)
            or (nextInspectAt[guid] and now < nextInspectAt[guid]) then return end
        if InspectFrame and InspectFrame.IsShown and InspectFrame:IsShown() then return end
        local okInspect, canInspect = pcall(CanInspect, unit)
        local okRange, inRange = pcall(CheckInteractDistance, unit, 1)
        if not okInspect or IsSecret(canInspect) or not canInspect
            or not okRange or IsSecret(inRange) or not inRange then
            return
        end

        local request = { guid = guid, unit = unit }
        pendingInspect = request
        lastInspectAt = now
        nextInspectAt[guid] = now + 60
        local ok = pcall(NotifyInspect, unit)
        if not ok then
            pendingInspect = nil
            return
        end
        C_Timer.After(6, function()
            if pendingInspect == request then
                pendingInspect = nil
                core.RequestRefresh("PALADIN_INSPECT_TIMEOUT")
            end
        end)
    end

    local function GetSpec(core, cfg, unit, classFile)
        local guid = GetGuid(unit)
        local manual = guid and cfg.blessingSpecializations[guid]
        if manual and priorities[classFile][manual] then return manual end

        if type(UnitGroupRolesAssigned) == "function" then
            local ok, role = pcall(UnitGroupRolesAssigned, unit)
            if ok and not IsSecret(role) and roleSpecs[classFile] and roleSpecs[classFile][role] then
                return roleSpecs[classFile][role]
            end
        end
        if not treeNames[classFile] then return nil end
        if unit == "player" then return ReadTalentTree(unit, classFile, false) end
        if guid and cachedSpecs[guid] and cachedSpecs[guid].expires > GetTime() then
            return cachedSpecs[guid].spec
        end
        RequestInspect(core, unit, guid)
        return nil
    end

    function PaladinBlessings.Init(core)
        if initialized then return end
        initialized = true
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("INSPECT_READY")
        frame:RegisterEvent("GROUP_ROSTER_UPDATE")
        frame:SetScript("OnEvent", function(_, event, guid)
            if event == "GROUP_ROSTER_UPDATE" then
                cachedSpecs = {}
                nextInspectAt = {}
                pendingInspect = nil
            elseif pendingInspect and not IsSecret(guid) and guid == pendingInspect.guid then
                if core.IsInCombat() then
                    pendingInspect = nil
                    return
                end
                local unit = pendingInspect.unit
                if GetGuid(unit) == guid then
                    local _, classFile = UnitClass(unit)
                    local spec = ReadTalentTree(unit, classFile, true)
                    if spec and type(GetTime) == "function" then
                        cachedSpecs[guid] = { spec = spec, expires = GetTime() + 60 }
                    end
                end
                pendingInspect = nil
                core.RequestRefresh("PALADIN_INSPECT_READY")
            end
        end)
    end

    function PaladinBlessings.SetSpec(core, cfg, unit, spec)
        if unit ~= "player" and unit ~= "target" and not string.match(unit, "^party[1-4]$") then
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
            end
            if not inParty then return false end
        end
        local _, classFile = UnitClass(unit)
        local guid = GetGuid(unit)
        if not guid or not priorities[classFile] then return false end
        if spec == "auto" then
            cfg.blessingSpecializations[guid] = nil
            cachedSpecs[guid] = nil
            nextInspectAt[guid] = nil
            return true
        end
        if not priorities[classFile][spec] or spec == "default" then return false end
        cfg.blessingSpecializations[guid] = spec
        return true
    end

    function PaladinBlessings.Scan(core, cfg, knownBlessings, blessingSets, threshold)
        if core.IsInCombat() or not (IsInGroup and IsInGroup())
            or (IsInRaid and IsInRaid()) or not GetNumSubgroupMembers then
            return nil
        end
        local count = GetNumSubgroupMembers()
        if type(count) ~= "number" or count < 1 or count > 4 then return nil end

        local units = { "player" }
        for i = 1, count do units[#units + 1] = "party" .. i end
        local paladins = 0
        for i = 1, #units do
            if not UnitExists(units[i]) then return nil end
            local _, classFile = UnitClass(units[i])
            if not classFile then return nil end
            if classFile == "PALADIN" then paladins = paladins + 1 end
        end
        if paladins ~= 1 then return nil end

        local result = { totalEligible = 0, missingCount = 0, missingUnits = {}, problems = {} }
        for i = 1, #units do
            local unit = units[i]
            if (not UnitIsDeadOrGhost or not UnitIsDeadOrGhost(unit))
                and (not UnitIsConnected or UnitIsConnected(unit)) then
                local _, classFile = UnitClass(unit)
                local classPriorities = priorities[classFile]
                local name = (UnitName and UnitName(unit)) or unit
                local visible = unit == "player" or (UnitIsVisible and UnitIsVisible(unit))
                local spec = classPriorities and not classPriorities.default and GetSpec(core, cfg, unit, classFile)
                local key = classPriorities and (classPriorities.default or (spec and classPriorities[spec]))
                local problem
                if not key then
                    problem = ns.L.PALADIN_BLESSING_UNKNOWN_SPEC
                elseif not knownBlessings[key] then
                    problem = string.format(ns.L.PALADIN_BLESSING_UNLEARNED, ns.L[ns.activeModule.spells.blessings[key].labelKey])
                elseif not visible then
                    problem = ns.L.LABEL_OUT_OF_RANGE
                else
                    local info = core.BuffScanner.GetUnitBuffInfo(unit, blessingSets[key], true)
                    if not info then
                        problem = ns.L.PALADIN_BLESSING_SCAN_FAILED
                    else
                        result.totalEligible = result.totalEligible + 1
                        if not info.active or (info.remaining ~= math.huge and info.remaining < threshold) then
                            local entry = { unit = unit, name = name, isVisible = true, blessingKey = key }
                            result.missingUnits[#result.missingUnits + 1] = entry
                            result.missingCount = result.missingCount + 1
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
        WARLOCK = "WISDOM",
        DRUID = "WISDOM",
        SHAMAN = "WISDOM",
    },

    -- Spell IDs ordered from lowest rank to highest rank.
    -- Verified against Forever client DB2 (1.60.1.71542, `wowf`), except where noted.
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
            -- Absent from Forever 1.60.1.71542 SpellName DB2 (verify via `/probe verify paladin`):
            SALVATION = {
                labelKey = "PALADIN_BLESSING_SALVATION",
                short = "SLV",
                iconSpellID = 1038,
                ranks = {
                    { rank = 1, spellID = 1038 },
                },
            },
            LIGHT = {
                labelKey = "PALADIN_BLESSING_LIGHT",
                short = "LGT",
                iconSpellID = 19977,
                ranks = {
                    { rank = 1, spellID = 19977 },
                    { rank = 2, spellID = 19978 },
                    { rank = 3, spellID = 19979 },
                },
            },
            SANCTUARY = {
                labelKey = "PALADIN_BLESSING_SANCTUARY",
                short = "SNC",
                iconSpellID = 20911,
                ranks = {
                    { rank = 1, spellID = 20911 },
                    { rank = 2, spellID = 20912 },
                    { rank = 3, spellID = 20913 },
                    { rank = 4, spellID = 20914 },
                },
            },
        },

        righteousFury = {
            { rank = 1, spellID = 25780 }, -- Verified in Forever DB2 (1.60.1.71542); SoD variant 407627 also in DB2 (Acq=3)
        },
    },

    state = {},
}

local AURA_ORDER = { "DEVOTION", "RETRIBUTION", "CONCENTRATION", "SHADOW", "FROST", "FIRE" }
local BLESSING_ORDER = { "MIGHT", "WISDOM", "KINGS", "SALVATION", "LIGHT", "SANCTUARY" }

local allAurasSet = nil
local allBlessingsSet = nil
local blessingSetByKey = {}
local furyValidSet = nil

local function GetConfig(core)
    return core.db and core.db.moduleConfig and core.db.moduleConfig.PALADIN
end

local function CountItemSafe(itemID)
    if C_Item and C_Item.GetItemCount then
        local ok, count = pcall(C_Item.GetItemCount, itemID, false, false, false)
        if ok and type(count) == "number" then
            return count
        end
    end
    return 0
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
    allBlessingsSet = core.SpellUtil.BuildSpellIdSet(blessingLists)

    furyValidSet = core.SpellUtil.BuildSpellIdSet({ paladinModule.spells.righteousFury })
    core.PaladinBlessings.Init(core)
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

    local threshold = core.db.buffRefreshThreshold or 300
    -- Auras have no expiration timer (remaining == math.huge when active).
    local selfAura = core.BuffScanner.ScanSelf(allAurasSet, 0)
    local selfFury = core.BuffScanner.ScanSelf(furyValidSet, threshold)

    local groupBlessing = core.PaladinBlessings.Scan(core, cfg, knownBlessings, blessingSetByKey, threshold)
    local priorityMode = groupBlessing ~= nil
    if not priorityMode then
        groupBlessing = core.BuffScanner.ScanGroup(allBlessingsSet, nil, threshold)
    end

    paladinModule.state.knownAuras = knownAuras
    paladinModule.state.activeAuraKey = activeAuraKey
    paladinModule.state.activeAuraSpell = activeAuraKey and knownAuras[activeAuraKey] or nil
    paladinModule.state.knownBlessings = knownBlessings
    paladinModule.state.activeBlessingKey = activeBlessingKey
    paladinModule.state.activeBlessingSpell = activeBlessingKey and knownBlessings[activeBlessingKey] or nil
    paladinModule.state.priorityBlessingMode = priorityMode
    paladinModule.state.furySpell = furySpell
    paladinModule.state.kingsSymbols = CountItemSafe(SYMBOL_OF_KINGS_ID)
    paladinModule.state.divinitySymbols = CountItemSafe(SYMBOL_OF_DIVINITY_ID)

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

    -- 1. Aura button + right-click selection menu
    local auraKey = st.activeAuraKey or "DEVOTION"
    local auraDef = paladinModule.spells.auras[auraKey] or paladinModule.spells.auras.DEVOTION
    local auraSpell = st.activeAuraSpell
    local auraScan = st.selfAura
    local auraBorder = "disabled"
    local auraColor = { 0.60, 0.62, 0.68 }
    local auraStatus = L.LABEL_NOT_LEARNED
    local auraBadge = ""

    if auraSpell then
        if auraScan and auraScan.active then
            local activeMeta = core.SpellUtil.GetSpellMeta(auraScan.spellId)
            auraBorder = "ok"
            auraColor = { 0.65, 0.90, 0.72 }
            auraStatus = activeMeta.name or L.LABEL_ACTIVE
            auraBadge = ""
        else
            auraBorder = "alert"
            auraColor = { 0.95, 0.42, 0.42 }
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
    local blessingBorder = "disabled"
    local blessingColor = { 0.60, 0.62, 0.68 }
    local blessingStatus = L.LABEL_NOT_LEARNED
    local blessingBadge = ""
    local blessingUnit = "player"

    if st.priorityBlessingMode and groupScan and not blessingSpell then
        if #groupScan.problems > 0 then
            blessingStatus = string.format(L.PALADIN_BLESSING_PROBLEM, groupScan.problems[1].name, groupScan.problems[1].reason)
            blessingBorder = "warn"
            blessingColor = { 0.95, 0.78, 0.30 }
        elseif groupScan.totalEligible == 0 then
            blessingStatus = L.PALADIN_BLESSING_NO_TARGET
            blessingBorder = "warn"
            blessingColor = { 0.95, 0.78, 0.30 }
        else
            blessingStatus = L.LABEL_ALL_BUFFED
            blessingBorder = "ok"
            blessingColor = { 0.65, 0.90, 0.72 }
        end
    elseif blessingSpell then
        if groupScan and groupScan.missingCount and groupScan.missingCount > 0 then
            blessingUnit = groupScan.nextUnit or "player"
            blessingBadge = tostring(groupScan.missingCount)
            blessingBorder = "alert"
            blessingColor = { 0.95, 0.42, 0.42 }
            if groupScan.nextUnitName then
                if groupScan.nextUnitVisible then
                    if st.priorityBlessingMode then
                        blessingStatus = string.format("%s: %s", L[blessingDef.labelKey], groupScan.nextUnitName)
                    else
                        blessingStatus = string.format("%s - %s", string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount), groupScan.nextUnitName)
                    end
                else
                    blessingStatus = string.format("%s (%s)", string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount), L.LABEL_OUT_OF_RANGE)
                end
            else
                blessingStatus = string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount)
            end
        else
            blessingUnit = "player"
            blessingBorder = "ok"
            blessingColor = { 0.65, 0.90, 0.72 }
            local rem = groupScan and (groupScan.playerRemaining or groupScan.minRemaining) or nil
            local dur = rem and core.FormatDuration(rem) or ""
            blessingBadge = dur
            local isSolo = (not groupScan) or ((groupScan.totalEligible or 1) <= 1)
            if dur ~= "" then
                blessingStatus = string.format("%s (%s)", isSolo and L.LABEL_ACTIVE or L.LABEL_ALL_BUFFED, dur)
            else
                blessingStatus = isSolo and L.LABEL_ACTIVE or L.LABEL_ALL_BUFFED
            end
        end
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
    local furyScan = st.selfFury
    local trackFury = cfg and cfg.trackRighteousFury and true or false
    local furyBorder = "disabled"
    local furyColor = { 0.60, 0.62, 0.68 }
    local furyStatus = L.LABEL_NOT_LEARNED
    local furyBadge = ""

    if furySpell then
        if furyScan and furyScan.active then
            local dur = core.FormatDuration(furyScan.remaining)
            furyStatus = string.format("%s (%s)", L.LABEL_ACTIVE, dur)
            furyBadge = dur
            if furyScan.needsRefresh then
                furyBorder = "warn"
                furyColor = { 0.95, 0.78, 0.30 }
            else
                furyBorder = "ok"
                furyColor = { 0.65, 0.90, 0.72 }
            end
        elseif trackFury then
            furyStatus = L.LABEL_MISSING
            furyBadge = "!"
            furyBorder = "alert"
            furyColor = { 0.95, 0.42, 0.42 }
        else
            furyStatus = L.LABEL_OPTIONAL_OFF
            furyBorder = "normal"
            furyColor = { 0.72, 0.76, 0.84 }
        end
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
            unit = blessingUnit,
            badge = blessingBadge,
            badgeColor = (groupScan and groupScan.missingCount and groupScan.missingCount > 0) and { 1.0, 0.35, 0.35 } or nil,
            topBadge = blessingDef.short,
            statusText = blessingStatus,
            statusColor = blessingColor,
            borderState = blessingBorder,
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
                tooltip:AddLine(string.format(L.LABEL_PALADIN_SYMBOLS, st.kingsSymbols or 0, st.divinitySymbols or 0), 0.85, 0.92, 1.0)
                if groupScan and groupScan.missingCount and groupScan.missingCount > 0 then
                    tooltip:AddLine(string.format(L.TIP_GROUP_MISSING_HEADER, groupScan.missingCount), 1.0, 0.45, 0.45)
                    local limit = math.min(#groupScan.missingUnits, 10)
                    for idx = 1, limit do
                        local entry = groupScan.missingUnits[idx]
                        local suffix = entry.isVisible and "" or (" (" .. L.LABEL_OUT_OF_RANGE .. ")")
                        if st.priorityBlessingMode and entry.blessingKey then
                            suffix = " - " .. L[paladinModule.spells.blessings[entry.blessingKey].labelKey] .. suffix
                        end
                        tooltip:AddLine("  - " .. tostring(entry.name) .. suffix, 0.9, 0.9, 0.9)
                    end
                    if groupScan.nextUnitName then
                        tooltip:AddLine(string.format(L.TIP_CLICK_TO_BUFF, groupScan.nextUnitName), 0.6, 0.9, 0.6)
                    end
                elseif not st.priorityBlessingMode or (groupScan and #groupScan.problems == 0 and groupScan.totalEligible > 0) then
                    tooltip:AddLine(L.LABEL_ALL_BUFFED, 0.6, 0.9, 0.6)
                end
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
            label = L.LABEL_RIGHTEOUS_FURY,
            spellID = furySpell and furySpell.spellID or nil,
            iconSpellID = 25780,
            unit = nil,
            badge = furyBadge,
            topBadge = trackFury and "TANK" or "",
            statusText = furyStatus,
            statusColor = furyColor,
            borderState = furyBorder,
            onRightClick = function()
                paladinModule.ToggleRighteousFuryTracking(core)
            end,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                if furySpell then
                    tooltip:AddLine(L.TIP_CLICK_TO_CAST, 0.6, 0.9, 0.6)
                end
                tooltip:AddLine(L.TIP_PALADIN_FURY_TOGGLE, 0.75, 0.78, 0.85, true)
            end,
        },
    }
end

function paladinModule.GetSummaryStatus(core)
    local st = paladinModule.state
    local cfg = GetConfig(core)

    if st.activeAuraSpell and st.selfAura and not st.selfAura.active then
        return {
            text = L.LABEL_NO_AURA,
            color = { 0.95, 0.48, 0.48 },
        }
    end

    local missingBlessings = st.groupBlessing and st.groupBlessing.missingCount or 0
    if (st.priorityBlessingMode or st.activeBlessingSpell) and missingBlessings > 0 then
        return {
            text = string.format("%s: %s", L.LABEL_BLESSING, string.format(L.LABEL_MISSING_COUNT, missingBlessings)),
            color = { 0.95, 0.48, 0.48 },
        }
    end
    if st.priorityBlessingMode and st.groupBlessing and #st.groupBlessing.problems > 0 then
        local problem = st.groupBlessing.problems[1]
        return {
            text = string.format(L.PALADIN_BLESSING_PROBLEM, problem.name, problem.reason),
            color = { 0.95, 0.78, 0.30 },
        }
    end
    if st.priorityBlessingMode and st.groupBlessing and st.groupBlessing.totalEligible == 0 then
        return {
            text = L.PALADIN_BLESSING_NO_TARGET,
            color = { 0.95, 0.78, 0.30 },
        }
    end

    if cfg and cfg.trackRighteousFury and st.furySpell and st.selfFury and st.selfFury.needsRefresh then
        return {
            text = string.format("%s: %s", L.LABEL_RIGHTEOUS_FURY, L.LABEL_MISSING),
            color = { 0.95, 0.78, 0.30 },
        }
    end

    return {
        text = L.LABEL_READY,
        color = { 0.55, 0.85, 0.65 },
    }
end

function paladinModule.GetHelpLines()
    return { L.HELP_PALADIN_FURY, L.HELP_PALADIN_BLESSING_SPEC }
end

function paladinModule.HandleSlashCommand(core, cmd, arg)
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
            core.Print(L.HELP_PALADIN_BLESSING_SPEC)
        else
            core.Print(string.format(L.PALADIN_BLESSING_SPEC_SET, unit, spec))
            core.RequestRefresh("PALADIN_BLESSING_SPEC")
        end
        return true
    end
    return false
end

ns.RegisterModule("PALADIN", paladinModule)
