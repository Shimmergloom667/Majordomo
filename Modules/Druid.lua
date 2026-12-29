local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Druid Module
-- =============================================================================
-- Spell & item IDs verified against Forever client DB2 AND live client
-- (`/fp verify druid`, 34/34 OK, Build 1.60.1.71542, 20.12.2026):
--   - Mark of the Wild R1-R7 (1126..9885, 1h duration)
--   - Gift of the Wild R1-R2 (21849/21850; reagents 17021 Wild Berries, 17026 Wild Thornroot)
--   - Thorns R1-R6 (467..9910)
--   - Revive R1-R5 (437138 L12; 1237948-1237951 Forever L24-60)
--   - Rebirth R1-R5 (20484..20748; reagents 17034-17038 Seeds)
--   - Teleport: Moonglade (18960, L10)
--   - Note: Omen of Clarity (16864) is live-verified passive in Forever 1.60.1.71542
--     and therefore not tracked as a recastable self-buff.
-- =============================================================================

local WILD_BERRIES_ID = 17021   -- Gift of the Wild R1 reagent (DB2 1.60.1.71542)
local WILD_THORNROOT_ID = 17026 -- Gift of the Wild R2 reagent (DB2 1.60.1.71542)

local THORNS_MODE_ORDER = { "SELF", "TANK", "ALL", "OFF" }
local VALID_THORNS_MODES = {
    SELF = true,
    TANK = true,
    ALL = true,
    OFF = true,
}

local druidModule = {
    id = "DRUID",
    displayName = L.MODULE_DRUID_NAME,

    -- Spell & reagent IDs ordered from lowest rank to highest rank.
    spells = {
        mark = {
            { rank = 1, spellID = 1126 }, -- L1 (DB2)
            { rank = 2, spellID = 5232 }, -- L10 (DB2)
            { rank = 3, spellID = 6756 }, -- L20 (DB2)
            { rank = 4, spellID = 5234 }, -- L30 (live + DB2)
            { rank = 5, spellID = 8907 }, -- L40 (DB2)
            { rank = 6, spellID = 9884 }, -- L50 (DB2)
            { rank = 7, spellID = 9885 }, -- L60 (DB2)
        },
        gift = {
            { rank = 1, spellID = 21849, reagentID = WILD_BERRIES_ID },   -- L50 (DB2)
            { rank = 2, spellID = 21850, reagentID = WILD_THORNROOT_ID }, -- L60 (DB2)
        },
        thorns = {
            { rank = 1, spellID = 467 },  -- L6 (DB2)
            { rank = 2, spellID = 782 },  -- L14 (DB2)
            { rank = 3, spellID = 1075 }, -- L24 (DB2)
            { rank = 4, spellID = 8914 }, -- L34 (DB2)
            { rank = 5, spellID = 9756 }, -- L44 (DB2)
            { rank = 6, spellID = 9910 }, -- L54 (DB2)
        },
        revive = {
            { rank = 1, spellID = 437138 },  -- L12 (DB2 SoD-range; live learnability open)
            { rank = 2, spellID = 1237948 }, -- L24 (Forever DB2)
            { rank = 3, spellID = 1237949 }, -- L36 (Forever DB2)
            { rank = 4, spellID = 1237950 }, -- L48 (Forever DB2)
            { rank = 5, spellID = 1237951 }, -- L60 (Forever DB2)
        },
        rebirth = {
            { rank = 1, spellID = 20484, reagentID = 17034 }, -- L20, Maple Seed (DB2)
            { rank = 2, spellID = 20739, reagentID = 17035 }, -- L30, Stranglethorn Seed (DB2)
            { rank = 3, spellID = 20742, reagentID = 17036 }, -- L40, Ashwood Seed (DB2)
            { rank = 4, spellID = 20747, reagentID = 17037 }, -- L50, Hornbeam Seed (DB2)
            { rank = 5, spellID = 20748, reagentID = 17038 }, -- L60, Ironwood Seed (DB2)
        },
        moonglade = {
            { rank = 1, spellID = 18960 }, -- L10, Teleport: Moonglade (DB2)
        },
    },

    state = {},
}

local wildValidSet = nil
local thornsValidSet = nil

local function GetConfig(core)
    return core.db and core.db.moduleConfig and core.db.moduleConfig.DRUID
end

local function IsSelfOrTankUnit(core, unit)
    if unit == "player" or (UnitIsUnit and UnitIsUnit(unit, "player")) then
        return true
    end
    if core.SpecInspector and type(core.SpecInspector.IsTank) == "function" then
        return core.SpecInspector.IsTank(unit)
    end
    if type(UnitGroupRolesAssigned) == "function" then
        local ok, role = pcall(UnitGroupRolesAssigned, unit)
        if ok and not core.IsSecret(role) and role == "TANK" then
            return true
        end
    end
    return false
end

local function GetThornsModeLabel(mode)
    if mode == "TANK" then
        return L.DRUID_THORNS_TANK
    elseif mode == "ALL" then
        return L.DRUID_THORNS_ALL
    elseif mode == "OFF" then
        return L.DRUID_THORNS_OFF
    end
    return L.DRUID_THORNS_SELF
end

local function GetThornsModeShort(mode)
    if mode == "TANK" then
        return "TNK"
    elseif mode == "ALL" then
        return "ALL"
    elseif mode == "OFF" then
        return "OFF"
    end
    return "SLF"
end

function druidModule.OnInitialize(core)
    if type(core.db.moduleConfig.DRUID) ~= "table" then
        core.db.moduleConfig.DRUID = {}
    end
    local cfg = core.db.moduleConfig.DRUID

    if cfg.preferredWild ~= "SINGLE" and cfg.preferredWild ~= "GROUP" then
        cfg.preferredWild = "SINGLE"
    end
    if not VALID_THORNS_MODES[cfg.thornsMode] then
        cfg.thornsMode = "SELF"
    end
    if cfg.preferredRez ~= "REVIVE" and cfg.preferredRez ~= "REBIRTH" then
        cfg.preferredRez = "REVIVE"
    end

    wildValidSet = core.SpellUtil.BuildSpellIdSet({
        druidModule.spells.mark,
        druidModule.spells.gift,
    })
    thornsValidSet = core.SpellUtil.BuildSpellIdSet({
        druidModule.spells.thorns,
    })
end

function druidModule.SetThornsMode(core, mode)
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
        for i = 1, #THORNS_MODE_ORDER do
            if THORNS_MODE_ORDER[i] == cfg.thornsMode then
                nextIdx = (i % #THORNS_MODE_ORDER) + 1
                break
            end
        end
        targetMode = THORNS_MODE_ORDER[nextIdx]
    end

    if not VALID_THORNS_MODES[targetMode] then
        return false
    end

    cfg.thornsMode = targetMode
    core.Print(string.format(L.DRUID_THORNS_MODE_CHANGED, GetThornsModeLabel(targetMode)))
    core.RequestRefresh("DRUID_THORNS_MODE")
    return true
end

function druidModule.RefreshState(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end

    local markSpell = core.SpellUtil.GetHighestKnownSpell(druidModule.spells.mark)
    local giftSpell = core.SpellUtil.GetHighestKnownSpell(druidModule.spells.gift)
    local thornsSpell = core.SpellUtil.GetHighestKnownSpell(druidModule.spells.thorns)
    local reviveSpell = core.SpellUtil.GetHighestKnownSpell(druidModule.spells.revive)
    local rebirthSpell = core.SpellUtil.GetHighestKnownSpell(druidModule.spells.rebirth)
    local moongladeSpell = core.SpellUtil.GetHighestKnownSpell(druidModule.spells.moonglade)

    local activeWildSpell = markSpell
    local effectiveWildMode = "SINGLE"
    if cfg.preferredWild == "GROUP" and giftSpell then
        activeWildSpell = giftSpell
        effectiveWildMode = "GROUP"
    elseif not markSpell and giftSpell then
        activeWildSpell = giftSpell
        effectiveWildMode = "GROUP"
    end

    local activeRezSpell = reviveSpell
    local effectiveRezMode = "REVIVE"
    if cfg.preferredRez == "REBIRTH" and rebirthSpell then
        activeRezSpell = rebirthSpell
        effectiveRezMode = "REBIRTH"
    elseif not reviveSpell and rebirthSpell then
        activeRezSpell = rebirthSpell
        effectiveRezMode = "REBIRTH"
    end

    local giftReagentID = giftSpell and giftSpell.reagentID or nil
    local giftReagentCount = giftReagentID and core.SpellUtil.CountItemSafe(giftReagentID) or 0
    local rebirthSeedID = rebirthSpell and rebirthSpell.reagentID or nil
    local rebirthSeedCount = rebirthSeedID and core.SpellUtil.CountItemSafe(rebirthSeedID) or 0

    local threshold = core.db.buffRefreshThreshold or 300
    local wildRangeSpellID = (markSpell and markSpell.spellID) or (activeWildSpell and activeWildSpell.spellID)
    local groupWild = core.BuffScanner.ScanGroup(wildValidSet, nil, threshold, wildRangeSpellID)

    local thornsMode = cfg.thornsMode or "SELF"
    local thornsRangeSpellID = thornsSpell and thornsSpell.spellID or nil
    local selfThorns = nil
    local groupThorns = nil
    if thornsMode == "SELF" or thornsMode == "OFF" then
        selfThorns = core.BuffScanner.ScanSelf(thornsValidSet, threshold)
    elseif thornsMode == "TANK" then
        groupThorns = core.BuffScanner.ScanGroup(thornsValidSet, function(unit)
            return IsSelfOrTankUnit(core, unit)
        end, threshold, thornsRangeSpellID)
    else
        groupThorns = core.BuffScanner.ScanGroup(thornsValidSet, nil, threshold, thornsRangeSpellID)
    end

    local rezRangeSpellID = activeRezSpell and activeRezSpell.spellID or nil
    local deadScan = core.BuffScanner.ScanDeadGroupMembers(rezRangeSpellID)

    druidModule.state.markSpell = markSpell
    druidModule.state.giftSpell = giftSpell
    druidModule.state.activeWildSpell = activeWildSpell
    druidModule.state.effectiveWildMode = effectiveWildMode
    druidModule.state.giftReagentID = giftReagentID
    druidModule.state.giftReagentCount = giftReagentCount

    druidModule.state.thornsSpell = thornsSpell
    druidModule.state.thornsMode = thornsMode

    druidModule.state.reviveSpell = reviveSpell
    druidModule.state.rebirthSpell = rebirthSpell
    druidModule.state.activeRezSpell = activeRezSpell
    druidModule.state.effectiveRezMode = effectiveRezMode
    druidModule.state.rebirthSeedID = rebirthSeedID
    druidModule.state.rebirthSeedCount = rebirthSeedCount

    druidModule.state.moongladeSpell = moongladeSpell

    if groupWild then
        druidModule.state.groupWild = groupWild
    end
    if selfThorns then
        druidModule.state.selfThorns = selfThorns
    end
    if groupThorns then
        druidModule.state.groupThorns = groupThorns
    end
    if deadScan then
        druidModule.state.deadScan = deadScan
    end
end

function druidModule.GetActionDescriptors(core)
    local st = druidModule.state
    local cfg = GetConfig(core)
    local AU = core.ActionUtil
    local C = AU.COLORS

    -- 1. Mark / Gift of the Wild
    local wildSpell = st.activeWildSpell
    local groupWild = st.groupWild
    local wildState = AU.EvaluateGroupBuff(core, wildSpell, groupWild, {
        isGroupCast = (st.effectiveWildMode == "GROUP"),
        groupModeLabel = L.DRUID_WILD_GROUP,
    })

    local nextWildUnit = (groupWild and groupWild.nextUnit) or "player"
    local giftReagentLine = nil
    if st.giftSpell then
        local tpl = (st.giftReagentID == WILD_THORNROOT_ID) and L.DRUID_GIFT_REAGENT_THORNROOT or L.DRUID_GIFT_REAGENT_BERRIES
        giftReagentLine = string.format(tpl, st.giftReagentCount or 0)
    end

    local wildOptions = {
        {
            key = "SINGLE",
            label = L.DRUID_WILD_SINGLE,
            shortLabel = "MW",
            spellID = st.markSpell and st.markSpell.spellID or nil,
            iconSpellID = 1126,
            unit = nextWildUnit,
            learned = st.markSpell ~= nil,
            selected = (st.effectiveWildMode == "SINGLE"),
        },
        {
            key = "GROUP",
            label = L.DRUID_WILD_GROUP,
            shortLabel = "GW",
            badge = st.giftSpell and tostring(st.giftReagentCount or 0) or "",
            spellID = st.giftSpell and st.giftSpell.spellID or nil,
            iconSpellID = 21849,
            unit = "player",
            learned = st.giftSpell ~= nil,
            selected = (st.effectiveWildMode == "GROUP"),
            extraLine = giftReagentLine,
        },
    }

    -- 2. Thorns (target mode selectable via right-click menu: Self / Tank & self / All / Off)
    local thornsSpell = st.thornsSpell
    local thornsMode = st.thornsMode or "SELF"
    local thornsState
    local thornsUnit
    local thornsGroupScan = nil
    if thornsMode == "SELF" or thornsMode == "OFF" then
        thornsState = AU.EvaluateSelfBuff(core, thornsSpell, st.selfThorns, {
            optional = (thornsMode == "OFF"),
            optionalOffText = L.DRUID_THORNS_OFF,
        })
        thornsUnit = "player"
    else
        thornsGroupScan = st.groupThorns
        thornsState = AU.EvaluateGroupBuff(core, thornsSpell, thornsGroupScan)
        thornsUnit = thornsState.unit
    end

    local thornsOptions = {}
    for i = 1, #THORNS_MODE_ORDER do
        local modeKey = THORNS_MODE_ORDER[i]
        local isOff = (modeKey == "OFF")
        thornsOptions[#thornsOptions + 1] = {
            key = modeKey,
            label = GetThornsModeLabel(modeKey),
            shortLabel = GetThornsModeShort(modeKey),
            spellID = (not isOff and thornsSpell) and thornsSpell.spellID or nil,
            iconSpellID = 467,
            unit = (modeKey == "SELF") and "player" or thornsUnit,
            learned = (not isOff) and (thornsSpell ~= nil) or false,
            selectOnly = isOff,
            desaturate = isOff,
            selected = (thornsMode == modeKey),
        }
    end

    -- 3. Resurrection (Revive / Rebirth + dead group member scan + Rebirth seed stock)
    local rezSpell = st.activeRezSpell
    local deadScan = st.deadScan
    local seedCount = st.rebirthSeedCount or 0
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
        elseif st.rebirthSpell then
            rezBadge = tostring(seedCount)
            local seedVis = st.rebirthSeedID and core.ReagentManager and core.ReagentManager.GetVisualState
                and core.ReagentManager.GetVisualState(st.rebirthSeedID, 3) or nil
            if seedCount == 0 and ((not seedVis) or seedVis.state ~= "ok") then
                rezBorder = "warn"
                rezColor = C.warn
                rezStatus = L.DRUID_NO_SEEDS
            elseif seedVis and (seedVis.state == "low" or seedVis.state == "empty") then
                rezBorder = "warn"
                rezColor = C.warn
                rezStatus = (st.effectiveRezMode == "REBIRTH") and L.DRUID_REZ_REBIRTH or L.DRUID_REZ_REVIVE
            else
                rezBorder = "normal"
                rezColor = C.normal
                rezStatus = (st.effectiveRezMode == "REBIRTH") and L.DRUID_REZ_REBIRTH or L.DRUID_REZ_REVIVE
            end
        else
            rezBorder = "normal"
            rezColor = C.normal
            rezStatus = L.LABEL_READY
        end
    end

    local rezOptions = {
        {
            key = "REVIVE",
            label = L.DRUID_REZ_REVIVE,
            shortLabel = "REV",
            spellID = st.reviveSpell and st.reviveSpell.spellID or nil,
            iconSpellID = 437138,
            unit = rezUnit,
            learned = st.reviveSpell ~= nil,
            selected = (st.effectiveRezMode == "REVIVE"),
        },
        {
            key = "REBIRTH",
            label = L.DRUID_REZ_REBIRTH,
            shortLabel = "BR",
            badge = st.rebirthSpell and tostring(seedCount) or "",
            spellID = st.rebirthSpell and st.rebirthSpell.spellID or nil,
            iconSpellID = 20484,
            unit = rezUnit,
            learned = st.rebirthSpell ~= nil,
            selected = (st.effectiveRezMode == "REBIRTH"),
            extraLine = st.rebirthSpell and string.format(L.DRUID_SEEDS_COUNT, seedCount) or nil,
        },
    }

    -- 4. Teleport: Moonglade
    local moongladeSpell = st.moongladeSpell

    return {
        {
            key = "wild",
            globalName = "MajordomoBtnDruidWild",
            section = "buffs",
            label = L.LABEL_DRUID_WILD,
            menuTitle = L.LABEL_DRUID_WILD,
            spellID = wildSpell and wildSpell.spellID or nil,
            iconSpellID = (st.effectiveWildMode == "GROUP") and 21849 or 1126,
            unit = wildState.unit,
            badge = wildState.badge,
            badgeColor = wildState.badgeColor,
            topBadge = (st.effectiveWildMode == "GROUP")
                and ("GW" .. (st.giftSpell and st.giftSpell.rank or ""))
                or (wildSpell and ("R" .. wildSpell.rank) or ""),
            statusText = wildState.statusText,
            statusColor = wildState.statusColor,
            borderState = wildState.borderState,
            timer = wildState.timer,
            partyStates = wildState.partyStates,
            options = wildOptions,
            onSelectOption = function(opt, didCast)
                if cfg and (opt.key == "SINGLE" or opt.key == "GROUP") then
                    cfg.preferredWild = opt.key
                    if not didCast then
                        core.Print(string.format(L.OPTION_SELECTED, opt.label))
                    end
                end
            end,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                if giftReagentLine then
                    local r, g, b = 0.85, 0.92, 1.0
                    local giftVis = st.giftReagentID and core.ReagentManager and core.ReagentManager.GetVisualState
                        and core.ReagentManager.GetVisualState(st.giftReagentID, 5) or nil
                    if giftVis and (giftVis.state == "empty" or giftVis.state == "low") then
                        r, g, b = giftVis.color[1], giftVis.color[2], giftVis.color[3]
                    elseif (not giftVis) and (st.giftReagentCount or 0) == 0 then
                        r, g, b = C.warn[1], C.warn[2], C.warn[3]
                    end
                    tooltip:AddLine(giftReagentLine, r, g, b)
                end
                AU.AppendGroupMissingTooltip(tooltip, groupWild)
                tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
            end,
        },
        {
            key = "thorns",
            globalName = "MajordomoBtnDruidThorns",
            section = "buffs",
            label = L.LABEL_DRUID_THORNS,
            menuTitle = L.LABEL_DRUID_THORNS,
            spellID = thornsSpell and thornsSpell.spellID or nil,
            iconSpellID = 467,
            unit = thornsUnit,
            badge = thornsState.badge,
            badgeColor = thornsState.badgeColor,
            topBadge = (thornsMode == "OFF") and "OFF" or (thornsSpell and ("R" .. thornsSpell.rank) or ""),
            statusText = thornsState.statusText,
            statusColor = thornsState.statusColor,
            borderState = thornsState.borderState,
            timer = thornsState.timer,
            partyStates = thornsState.partyStates,
            options = thornsOptions,
            onSelectOption = function(opt, didCast)
                if cfg and VALID_THORNS_MODES[opt.key] then
                    cfg.thornsMode = opt.key
                    if not didCast then
                        core.Print(string.format(L.DRUID_THORNS_MODE_CHANGED, GetThornsModeLabel(opt.key)))
                    end
                end
            end,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                tooltip:AddLine(string.format(L.DRUID_TIP_THORNS_MODE, GetThornsModeLabel(thornsMode)), 0.85, 0.92, 1.0)
                if thornsGroupScan then
                    AU.AppendGroupMissingTooltip(tooltip, thornsGroupScan)
                end
                tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
            end,
        },
        {
            key = "rez",
            globalName = "MajordomoBtnDruidRez",
            section = "utility",
            sectionTitle = L.SECTION_DRUID_UTILITY,
            label = L.LABEL_DRUID_REZ,
            menuTitle = L.LABEL_DRUID_REZ,
            spellID = rezSpell and rezSpell.spellID or nil,
            iconSpellID = (st.effectiveRezMode == "REBIRTH") and 20484 or 437138,
            unit = rezUnit,
            badge = rezBadge,
            badgeColor = rezBadgeColor,
            topBadge = (st.effectiveRezMode == "REBIRTH")
                and "BR"
                or (st.reviveSpell and ("R" .. st.reviveSpell.rank) or ""),
            statusText = rezStatus,
            statusColor = rezColor,
            borderState = rezBorder,
            trackCooldown = (st.effectiveRezMode == "REBIRTH"),
            options = rezOptions,
            onSelectOption = function(opt, didCast)
                if cfg and (opt.key == "REVIVE" or opt.key == "REBIRTH") then
                    cfg.preferredRez = opt.key
                    if not didCast then
                        core.Print(string.format(L.OPTION_SELECTED, opt.label))
                    end
                end
            end,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                if st.rebirthSpell then
                    local r, g, b = 0.85, 0.92, 1.0
                    local seedVis = st.rebirthSeedID and core.ReagentManager and core.ReagentManager.GetVisualState
                        and core.ReagentManager.GetVisualState(st.rebirthSeedID, 3) or nil
                    if seedVis and (seedVis.state == "empty" or seedVis.state == "low") then
                        r, g, b = seedVis.color[1], seedVis.color[2], seedVis.color[3]
                    elseif (not seedVis) and seedCount == 0 then
                        r, g, b = C.warn[1], C.warn[2], C.warn[3]
                    end
                    tooltip:AddLine(string.format(L.DRUID_SEEDS_COUNT, seedCount), r, g, b)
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
                tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
            end,
        },
        {
            key = "moonglade",
            globalName = "MajordomoBtnDruidMoonglade",
            section = "utility",
            sectionTitle = L.SECTION_DRUID_UTILITY,
            label = L.LABEL_DRUID_MOONGLADE,
            spellID = moongladeSpell and moongladeSpell.spellID or nil,
            iconSpellID = 18960,
            unit = nil,
            badge = "",
            topBadge = moongladeSpell and "MG" or "",
            statusText = moongladeSpell and L.DRUID_MOONGLADE_READY or L.LABEL_NOT_LEARNED,
            statusColor = moongladeSpell and C.normal or C.disabled,
            borderState = moongladeSpell and "normal" or "disabled",
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                if moongladeSpell then
                    tooltip:AddLine(L.TIP_CLICK_TO_CAST, 0.6, 0.9, 0.6)
                else
                    tooltip:AddLine(L.LABEL_NOT_LEARNED, 0.9, 0.4, 0.4)
                end
            end,
        },
    }
end

function druidModule.GetSummaryStatus(core)
    local st = druidModule.state
    local C = core.ActionUtil.COLORS

    if st.activeRezSpell and st.deadScan and st.deadScan.deadCount and st.deadScan.deadCount > 0 then
        return {
            text = string.format("%s: %s", L.LABEL_DRUID_REZ, string.format(L.DRUID_DEAD_COUNT, st.deadScan.deadCount)),
            color = C.summaryAlert,
        }
    end

    local missingWild = st.groupWild and st.groupWild.missingCount or 0
    if st.activeWildSpell and missingWild > 0 then
        local onlyExpiring = st.groupWild and st.groupWild.actuallyMissingCount == 0
        local countStr = string.format(onlyExpiring and L.LABEL_EXPIRING_COUNT or L.LABEL_MISSING_COUNT, missingWild)
        return {
            text = string.format("%s: %s", L.LABEL_DRUID_WILD, countStr),
            color = (st.groupWild and st.groupWild.playerActuallyMissing) and C.summaryAlert or C.warn,
        }
    end

    if st.thornsSpell and st.thornsMode ~= "OFF" then
        if st.thornsMode == "SELF" then
            if st.selfThorns and st.selfThorns.needsRefresh then
                if st.selfThorns.active then
                    return {
                        text = string.format("%s: %s", L.LABEL_DRUID_THORNS, core.FormatDuration(st.selfThorns.remaining)),
                        color = C.warn,
                        timer = (type(st.selfThorns.expirationTime) == "number" and st.selfThorns.expirationTime > 0)
                            and { expirationTime = st.selfThorns.expirationTime, prefix = L.LABEL_DRUID_THORNS } or nil,
                    }
                end
                return {
                    text = string.format("%s: %s", L.LABEL_DRUID_THORNS, L.LABEL_MISSING),
                    color = C.summaryAlert,
                }
            end
        else
            local missingThorns = st.groupThorns and st.groupThorns.missingCount or 0
            if missingThorns > 0 then
                local onlyExpiring = st.groupThorns and st.groupThorns.actuallyMissingCount == 0
                local countStr = string.format(onlyExpiring and L.LABEL_EXPIRING_COUNT or L.LABEL_MISSING_COUNT, missingThorns)
                return {
                    text = string.format("%s: %s", L.LABEL_DRUID_THORNS, countStr),
                    color = (st.groupThorns and st.groupThorns.playerActuallyMissing) and C.summaryAlert or C.warn,
                }
            end
        end
    end

    local reagentAlert = core.ReagentManager and core.ReagentManager.GetSummaryAlert
        and core.ReagentManager.GetSummaryAlert()
    if reagentAlert then
        return reagentAlert
    end
    if st.rebirthSpell and (st.rebirthSeedCount or 0) == 0 and not core.ReagentManager then
        return {
            text = L.DRUID_NO_SEEDS,
            color = C.warn,
        }
    end

    return {
        text = L.LABEL_READY,
        color = C.summaryReady,
    }
end

function druidModule.GetReagentSpecs(core)
    local st = druidModule.state
    local giftSpell = st.giftSpell or core.SpellUtil.GetHighestKnownSpell(druidModule.spells.gift)
    local rebirthSpell = st.rebirthSpell or core.SpellUtil.GetHighestKnownSpell(druidModule.spells.rebirth)
    local specs = {}

    if giftSpell and giftSpell.reagentID then
        local isThornroot = (giftSpell.reagentID == WILD_THORNROOT_ID)
        specs[#specs + 1] = {
            itemID = giftSpell.reagentID,
            label = isThornroot and L.REAGENT_NAME_WILD_THORNROOT or L.REAGENT_NAME_WILD_BERRIES,
            stackSize = 20,
            defaultLow = 5,
            defaultTarget = 20,
            learned = true,
            spellIDs = { giftSpell.spellID },
        }
    end
    if rebirthSpell and rebirthSpell.reagentID then
        specs[#specs + 1] = {
            itemID = rebirthSpell.reagentID,
            label = L.REAGENT_NAME_REBIRTH_SEED,
            stackSize = 20,
            defaultLow = 3,
            defaultTarget = 10,
            learned = true,
            spellIDs = { 20484, 20739, 20742, 20747, 20748 },
        }
    end

    return specs
end

function druidModule.GetHelpLines()
    return { L.HELP_DRUID_THORNS }
end

function druidModule.HandleSlashCommand(core, cmd, arg)
    if cmd == "thorns" then
        if not druidModule.SetThornsMode(core, arg) then
            core.Print(L.HELP_DRUID_THORNS)
        end
        return true
    end
    return false
end

function druidModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    return {
        {
            type = "choice",
            key = "preferredWild",
            section = L.SECTION_BUFFS,
            label = L.LABEL_DRUID_WILD,
            options = {
                { id = "SINGLE", label = L.DRUID_WILD_SINGLE },
                { id = "GROUP", label = L.DRUID_WILD_GROUP },
            },
            get = function()
                return (cfg and cfg.preferredWild) or "SINGLE"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and (val == "SINGLE" or val == "GROUP") then
                    cfg.preferredWild = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "thornsMode",
            section = L.SECTION_BUFFS,
            label = L.LABEL_DRUID_THORNS,
            options = {
                { id = "SELF", label = L.DRUID_THORNS_SELF },
                { id = "TANK", label = L.DRUID_THORNS_TANK },
                { id = "ALL", label = L.DRUID_THORNS_ALL },
                { id = "OFF", label = L.DRUID_THORNS_OFF },
            },
            get = function()
                return (cfg and cfg.thornsMode) or "SELF"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and VALID_THORNS_MODES[val] then
                    cfg.thornsMode = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "preferredRez",
            section = L.SECTION_DRUID_UTILITY,
            label = L.LABEL_DRUID_REZ,
            options = {
                { id = "REVIVE", label = L.DRUID_REZ_REVIVE },
                { id = "REBIRTH", label = L.DRUID_REZ_REBIRTH },
            },
            get = function()
                return (cfg and cfg.preferredRez) or "REVIVE"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and (val == "REVIVE" or val == "REBIRTH") then
                    cfg.preferredRez = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
    }
end

function druidModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.preferredWild = "SINGLE"
    cfg.thornsMode = "SELF"
    cfg.preferredRez = "REVIVE"
    core.RequestRefresh("MODULE_SETTINGS_RESET")
end

ns.RegisterModule("DRUID", druidModule)
