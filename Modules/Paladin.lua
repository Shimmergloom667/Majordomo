local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Paladin Module (Starter Skeleton)
-- =============================================================================
-- NOTE: All spell & item IDs below are Classic reference IDs and currently
-- UNTESTED in WoW Forever (Interface 16001).
--
-- First step in-game:
--   1. Enable ForeverProbe, log in on a Paladin, run `/probe`.
--   2. Verify learned spell IDs & ranks via `/probe cast <spellID> player`.
--   3. Document verified IDs in `../wow-forever-addons/docs/wow-forever-wissensstand.md`
--      and update the tables below (including any Forever-specific custom spells).
--
-- Planned next milestones (see CONTRIBUTING.md):
--   - Greater Blessings (15m/30m class-wide buffs + Symbol of Kings count)
--   - Per-class Blessing assignments (e.g. WARRIOR -> Might/Kings, PRIEST -> Wisdom/Kings)
--     using core.BuffScanner.ScanGroupByClass(...)
--   - Optional Seals selection button / Paladin Announce message
-- =============================================================================

local SYMBOL_OF_KINGS_ID = 21177    -- Classic ID (untested in Forever)
local SYMBOL_OF_DIVINITY_ID = 17033 -- Classic ID (untested in Forever)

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
    -- All entries below are Classic IDs and MUST be verified in WoW Forever via ForeverProbe.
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
            { rank = 1, spellID = 25780 },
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

    -- Starter behavior: checks if each group member has ANY Paladin blessing.
    -- TODO: Replace with class-specific valid sets built from cfg.classBlessings
    --       (core.BuffScanner.ScanGroupByClass is already available in Core/BuffScanner.lua).
    local groupBlessing = core.BuffScanner.ScanGroup(allBlessingsSet, nil, threshold)

    paladinModule.state.knownAuras = knownAuras
    paladinModule.state.activeAuraKey = activeAuraKey
    paladinModule.state.activeAuraSpell = activeAuraKey and knownAuras[activeAuraKey] or nil
    paladinModule.state.knownBlessings = knownBlessings
    paladinModule.state.activeBlessingKey = activeBlessingKey
    paladinModule.state.activeBlessingSpell = activeBlessingKey and knownBlessings[activeBlessingKey] or nil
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
    local blessingDef = paladinModule.spells.blessings[blessingKey] or paladinModule.spells.blessings.MIGHT
    local blessingSpell = st.activeBlessingSpell
    local groupScan = st.groupBlessing
    local blessingBorder = "disabled"
    local blessingColor = { 0.60, 0.62, 0.68 }
    local blessingStatus = L.LABEL_NOT_LEARNED
    local blessingBadge = ""
    local blessingUnit = "player"

    if blessingSpell then
        if groupScan and groupScan.missingCount and groupScan.missingCount > 0 then
            blessingUnit = groupScan.nextUnit or "player"
            blessingBadge = tostring(groupScan.missingCount)
            blessingBorder = "alert"
            blessingColor = { 0.95, 0.42, 0.42 }
            if groupScan.nextUnitName then
                if groupScan.nextUnitVisible then
                    blessingStatus = string.format("%s - %s", string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount), groupScan.nextUnitName)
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
                        tooltip:AddLine("  - " .. tostring(entry.name) .. suffix, 0.9, 0.9, 0.9)
                    end
                    if groupScan.nextUnitName then
                        tooltip:AddLine(string.format(L.TIP_CLICK_TO_BUFF, groupScan.nextUnitName), 0.6, 0.9, 0.6)
                    end
                else
                    tooltip:AddLine(L.LABEL_ALL_BUFFED, 0.6, 0.9, 0.6)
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
    if st.activeBlessingSpell and missingBlessings > 0 then
        return {
            text = string.format("%s: %s", L.LABEL_BLESSING, string.format(L.LABEL_MISSING_COUNT, missingBlessings)),
            color = { 0.95, 0.48, 0.48 },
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
    return { L.HELP_PALADIN_FURY }
end

function paladinModule.HandleSlashCommand(core, cmd)
    if cmd == "fury" then
        paladinModule.ToggleRighteousFuryTracking(core)
        return true
    end
    return false
end

ns.RegisterModule("PALADIN", paladinModule)
