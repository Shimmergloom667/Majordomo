local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Warrior Module
-- =============================================================================
-- Empirically verified in WoW Forever 1.60.1 (Build 71619, 31.12.2026) via
-- ForeverProbe v0.7.0:
--   - Battle Shout R1-R7 (6673, 5242, 6192, 11549, 11550, 11551, 25289) affects
--     party AND raid in Forever; Commanding Shout (403215) is defensively
--     supported only when actually learned via IsSpellKnown.
--   - GetShapeshiftForm() / GetShapeshiftFormInfo(1..3) for Battle (2457),
--     Defensive (71) and Berserker (2458) are 100% plain even in combat.
--   - C_PaperDollInfo.OffhandHasShield(), AmmoNeeded() and GetInventoryItemCount(0)
--     are 100% plain even in combat.
--   - Weapon stones / oils & Buff Food are provided centrally via
--     Core/WeaponEnhancement.lua and Core/BuffFood.lua for all classes.
-- =============================================================================

local SHOUT_ORDER = { "BATTLE", "COMMANDING" }
local STANCE_ORDER = { "BATTLE", "DEFENSIVE", "BERSERKER" }

local STANCE_DEFS = {
    BATTLE    = { spellID = 2457, short = "BAT", labelKey = "WARRIOR_STANCE_BATTLE" },
    DEFENSIVE = { spellID = 71,   short = "DEF", labelKey = "WARRIOR_STANCE_DEFENSIVE" },
    BERSERKER = { spellID = 2458, short = "BER", labelKey = "WARRIOR_STANCE_BERSERKER" },
}

local STANCE_KEY_BY_SPELL_ID = {
    [2457] = "BATTLE",
    [71]   = "DEFENSIVE",
    [2458] = "BERSERKER",
}

local DEFAULT_AMMO_ICON = 132382
local SHIELD_ICON_ID = 132341

local warriorModule = {
    id = "WARRIOR",
    displayName = L.MODULE_WARRIOR_NAME,

    spells = {
        shouts = {
            BATTLE = {
                { rank = 1, spellID = 6673 },
                { rank = 2, spellID = 5242 },
                { rank = 3, spellID = 6192 },
                { rank = 4, spellID = 11549 },
                { rank = 5, spellID = 11550 },
                { rank = 6, spellID = 11551 },
                { rank = 7, spellID = 25289 },
            },
            COMMANDING = {
                { rank = 1, spellID = 403215 },
            },
        },
        stances = {
            BATTLE    = { { rank = 1, spellID = 2457 } },
            DEFENSIVE = { { rank = 1, spellID = 71 } },
            BERSERKER = { { rank = 1, spellID = 2458 } },
        },
    },
}

local SHOUT_SPELL_SET = {}
local SHOUT_KIND_BY_SPELL_ID = {}
for kind, ranks in pairs(warriorModule.spells.shouts) do
    for i = 1, #ranks do
        local sid = ranks[i].spellID
        SHOUT_SPELL_SET[sid] = true
        SHOUT_KIND_BY_SPELL_ID[sid] = kind
    end
end

local state = {
    shout = {
        selected = "BATTLE",
        bestByKind = {},
        knownCount = 0,
        active = false,
        activeKind = nil,
        remaining = 0,
        expirationTime = 0,
        duration = 120,
        measuredDuration = 120,
        groupScan = nil,
    },
    stance = {
        knownByKey = {},
        activeKey = nil,
        expectedKey = nil,
        isProtSpec = false,
        hasShield = false,
    },
    ammo = nil,
}

local function GetConfig(core)
    if not (core and core.db and core.db.moduleConfig) then
        return nil
    end
    if type(core.db.moduleConfig.WARRIOR) ~= "table" then
        core.db.moduleConfig.WARRIOR = {}
    end
    local cfg = core.db.moduleConfig.WARRIOR
    if cfg.shoutKind ~= "BATTLE" and cfg.shoutKind ~= "COMMANDING" then
        cfg.shoutKind = "BATTLE"
    end
    if cfg.expectedStance ~= "AUTO" and cfg.expectedStance ~= "OFF"
        and cfg.expectedStance ~= "BATTLE" and cfg.expectedStance ~= "DEFENSIVE" and cfg.expectedStance ~= "BERSERKER"
    then
        cfg.expectedStance = "AUTO"
    end
    if cfg.warnProtShield == nil then
        cfg.warnProtShield = true
    end
    return cfg
end

local function RefreshStanceState(core)
    local cfg = GetConfig(core)
    state.stance.knownByKey = {}
    for i = 1, #STANCE_ORDER do
        local key = STANCE_ORDER[i]
        local def = STANCE_DEFS[key]
        local known = core.SpellUtil and core.SpellUtil.IsSpellKnownSafe and core.SpellUtil.IsSpellKnownSafe(def.spellID) or false
        state.stance.knownByKey[key] = known
    end

    local activeKey = nil
    if type(GetShapeshiftForm) == "function" and type(GetShapeshiftFormInfo) == "function" then
        local okIdx, idx = pcall(GetShapeshiftForm)
        if okIdx and type(idx) == "number" and idx > 0 and not (core.IsSecret and core.IsSecret(idx)) then
            local okInfo, _, _, _, spellID = pcall(GetShapeshiftFormInfo, idx)
            if okInfo and type(spellID) == "number" and not (core.IsSecret and core.IsSecret(spellID)) then
                activeKey = STANCE_KEY_BY_SPELL_ID[spellID]
            end
        end
    end
    state.stance.activeKey = activeKey

    local hasShield = false
    if C_PaperDollInfo and type(C_PaperDollInfo.OffhandHasShield) == "function" then
        local okS, val = pcall(C_PaperDollInfo.OffhandHasShield)
        if okS and val and not (core.IsSecret and core.IsSecret(val)) then
            hasShield = true
        end
    end
    state.stance.hasShield = hasShield

    local isProt = false
    if core.SpecInspector and type(core.SpecInspector.IsTank) == "function" then
        local okT, tank = pcall(core.SpecInspector.IsTank, "player")
        if okT and tank then
            isProt = true
        end
    end
    state.stance.isProtSpec = isProt

    local expMode = (cfg and cfg.expectedStance) or "AUTO"
    if expMode == "OFF" then
        state.stance.expectedKey = nil
    elseif expMode == "AUTO" then
        state.stance.expectedKey = isProt and "DEFENSIVE" or nil
    else
        state.stance.expectedKey = expMode
    end
end

function warriorModule.OnInitialize(core)
    GetConfig(core)
end

function warriorModule.RefreshState(core)
    local cfg = GetConfig(core)
    local inCombat = core.IsInCombat and core.IsInCombat()

    -- 1. Stances & Shield (100% plain even in combat)
    RefreshStanceState(core)

    -- 2. Ammo status
    if core.AmmoTracker and type(core.AmmoTracker.GetPrimaryStatus) == "function" then
        state.ammo = core.AmmoTracker.GetPrimaryStatus()
    else
        state.ammo = nil
    end

    -- 3. Shouts (spellbook ranks + out-of-combat aura scan)
    state.shout.bestByKind = {}
    state.shout.knownCount = 0
    for i = 1, #SHOUT_ORDER do
        local kind = SHOUT_ORDER[i]
        local best = core.SpellUtil and core.SpellUtil.GetHighestKnownSpell
            and core.SpellUtil.GetHighestKnownSpell(warriorModule.spells.shouts[kind]) or nil
        if best then
            state.shout.bestByKind[kind] = best
            state.shout.knownCount = state.shout.knownCount + 1
        end
    end

    local selectedKind = (cfg and cfg.shoutKind) or "BATTLE"
    if not state.shout.bestByKind[selectedKind] then
        if state.shout.bestByKind.BATTLE then
            selectedKind = "BATTLE"
        elseif state.shout.bestByKind.COMMANDING then
            selectedKind = "COMMANDING"
        end
    end
    state.shout.selected = selectedKind

    if not inCombat then
        local activeAura = core.BuffScanner and core.BuffScanner.GetUnitBuffInfo
            and core.BuffScanner.GetUnitBuffInfo("player", SHOUT_SPELL_SET) or nil
        if activeAura and activeAura.active then
            state.shout.active = true
            state.shout.activeKind = SHOUT_KIND_BY_SPELL_ID[activeAura.spellId] or selectedKind
            state.shout.remaining = activeAura.remaining or 0
            state.shout.expirationTime = activeAura.expirationTime or 0
            if type(activeAura.duration) == "number" and activeAura.duration > 0 then
                state.shout.duration = activeAura.duration
                state.shout.measuredDuration = activeAura.duration
            end
        else
            state.shout.active = false
            state.shout.activeKind = nil
            state.shout.remaining = 0
            state.shout.expirationTime = 0
        end

        local activeSpell = state.shout.bestByKind[selectedKind]
        if core.BuffScanner and core.BuffScanner.ScanGroup then
            local threshold = (core.db and core.db.buffRefreshThreshold) or 300
            local effThreshold = math.min(threshold, math.max(15, (state.shout.duration or 120) * 0.20))
            state.shout.groupScan = core.BuffScanner.ScanGroup(
                SHOUT_SPELL_SET,
                nil,
                effThreshold,
                activeSpell and activeSpell.spellID or nil
            )
        end
    end
end

-- In-combat cast-timer update via UNIT_SPELLCAST_SUCCEEDED("player", spellID) (100% plain in Forever).
function warriorModule.OnPlayerSpellCast(core, spellID)
    if type(spellID) ~= "number" or (core.IsSecret and core.IsSecret(spellID)) then
        return false
    end
    local kind = SHOUT_KIND_BY_SPELL_ID[spellID]
    if kind then
        local now = (type(GetTime) == "function") and GetTime() or 0
        local dur = state.shout.measuredDuration or 120
        state.shout.active = true
        state.shout.activeKind = kind
        state.shout.duration = dur
        state.shout.remaining = dur
        state.shout.expirationTime = now + dur
        return true
    end
    return false
end

-- Live in-combat stance / shield updates (verified 100% plain in ForeverProbe v0.7.0).
function warriorModule.OnCombatStateChange(core, event)
    if event == "UPDATE_SHAPESHIFT_FORM" or event == "UNIT_INVENTORY_CHANGED" then
        RefreshStanceState(core)
        return true
    end
    return false
end

function warriorModule.GetReadyCheckIssues(core)
    local cfg = GetConfig(core)
    local issues = {}
    if cfg and cfg.warnProtShield ~= false and state.stance.isProtSpec and (not state.stance.hasShield) then
        issues[#issues + 1] = {
            key = "warrior:prot_shield",
            text = L.WARRIOR_RC_NO_SHIELD,
            severity = "alert",
            iconID = SHIELD_ICON_ID,
        }
    end
    if state.stance.expectedKey and state.stance.activeKey ~= state.stance.expectedKey then
        local expDef = STANCE_DEFS[state.stance.expectedKey]
        local expLabel = expDef and L[expDef.labelKey] or state.stance.expectedKey
        issues[#issues + 1] = {
            key = "warrior:stance",
            text = string.format(L.WARRIOR_RC_WRONG_STANCE, expLabel),
            severity = "warn",
            iconID = expDef and core.SpellUtil and core.SpellUtil.GetSpellMeta and core.SpellUtil.GetSpellMeta(expDef.spellID).iconID or SHIELD_ICON_ID,
        }
    end
    return issues
end

function warriorModule.GetSummaryStatus(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)

    if cfg and cfg.warnProtShield ~= false and state.stance.isProtSpec and (not state.stance.hasShield) then
        return { text = L.WARRIOR_RC_NO_SHIELD, color = C.summaryAlert }
    end

    if state.shout.bestByKind[state.shout.selected] then
        local thresh = math.min((core.db and core.db.buffRefreshThreshold) or 300, math.max(15, (state.shout.duration or 120) * 0.20))
        if not state.shout.active then
            return { text = L.WARRIOR_SUMMARY_SHOUT_MISSING, color = C.summaryAlert }
        elseif state.shout.remaining <= thresh then
            return {
                text = string.format(L.WARRIOR_SUMMARY_SHOUT_EXPIRING, core.FormatDuration(state.shout.remaining)),
                color = C.warn,
                timer = (state.shout.expirationTime > 0) and {
                    expirationTime = state.shout.expirationTime,
                    prefix = L.WARRIOR_SHOUT_SHORT .. ": ",
                } or nil,
            }
        end
    end

    if core.WeaponEnhancement and type(core.WeaponEnhancement.GetState) == "function" then
        local ws = core.WeaponEnhancement.GetState()
        if ws and ws.selectedItemID and ws.selectedCount > 0 and ws.selectedKind ~= "lure" then
            local mhActive = ws.mh and ws.mh.active
            local ohNeeds = ws.isDualWield and (not (ws.oh and ws.oh.active))
            if (not mhActive) or ohNeeds then
                return { text = L.WARRIOR_SUMMARY_STONE_MISSING, color = C.warn }
            end
        end
    end

    if core.ReagentManager and core.ReagentManager.GetSummaryAlert then
        local alert = core.ReagentManager.GetSummaryAlert()
        if alert then
            return alert
        end
    end

    return { text = L.LABEL_READY, color = C.ok }
end

local function BuildShoutDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local selectedKind = state.shout.selected
    local best = state.shout.bestByKind[selectedKind]
    local fallbackSpellID = (selectedKind == "COMMANDING") and 403215 or 6673
    local label = (selectedKind == "COMMANDING") and L.WARRIOR_CMD_SHOUT or L.WARRIOR_BATTLE_SHOUT

    local threshold = math.min((core.db and core.db.buffRefreshThreshold) or 300, math.max(15, (state.shout.duration or 120) * 0.20))
    local borderState, statusText, statusColor, badge, badgeColor = "normal", L.LABEL_NOT_LEARNED, C.muted, "", nil
    local timer = nil
    local partyStates = nil

    if best then
        local scan = state.shout.groupScan
        local ev
        if scan and (scan.totalEligible or 0) > 1 then
            ev = core.ActionUtil.EvaluateGroupBuff(core, best, scan, { isGroupCast = true })
            partyStates = scan.partyStates
        else
            local selfScan = {
                active = state.shout.active,
                remaining = state.shout.remaining,
                expirationTime = state.shout.expirationTime,
                duration = state.shout.duration or 120,
                needsRefresh = state.shout.active and (state.shout.remaining <= threshold),
            }
            ev = core.ActionUtil.EvaluateSelfBuff(core, best, selfScan)
        end
        borderState = ev.borderState
        statusText = ev.statusText
        statusColor = ev.statusColor
        badge = ev.badge
        badgeColor = ev.badgeColor
        if state.shout.active and state.shout.expirationTime > 0 then
            timer = {
                expirationTime = state.shout.expirationTime,
                duration = state.shout.duration or 120,
                keepBadge = (scan and (scan.totalEligible or 0) > 1) and true or false,
            }
        end
    end

    local options = nil
    if state.shout.knownCount > 1 then
        options = {}
        for i = 1, #SHOUT_ORDER do
            local kind = SHOUT_ORDER[i]
            local sp = state.shout.bestByKind[kind]
            if sp then
                options[#options + 1] = {
                    key = "shout_" .. kind,
                    spellID = sp.spellID,
                    label = (kind == "COMMANDING") and L.WARRIOR_CMD_SHOUT or L.WARRIOR_BATTLE_SHOUT,
                    shortLabel = (kind == "COMMANDING") and "CMD" or "AP",
                    selected = (selectedKind == kind),
                    shoutKind = kind,
                }
            end
        end
    end

    return {
        key = "shout",
        globalName = "MajordomoBtnWarriorShout",
        section = "buffs",
        label = label,
        spellID = best and best.spellID or nil,
        iconSpellID = fallbackSpellID,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = best and ("R" .. best.rank) or "",
        timer = timer,
        partyStates = partyStates,
        options = options,
        menuTitle = L.MENU_WARRIOR_SHOUT,
        onSelectOption = function(opt)
            if cfg and opt.shoutKind then
                cfg.shoutKind = opt.shoutKind
                core.RequestRefresh("WARRIOR_SHOUT_SELECT")
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", label, statusText), statusColor[1], statusColor[2], statusColor[3])
            if state.shout.groupScan and (state.shout.groupScan.totalEligible or 0) > 1 and core.ActionUtil.AppendGroupMissingTooltip then
                core.ActionUtil.AppendGroupMissingTooltip(tooltip, state.shout.groupScan)
            end
        end,
    }
end

local function BuildStanceDescriptor(core)
    local C = core.ActionUtil.COLORS
    local cfg = GetConfig(core)
    local st = state.stance

    local activeDef = st.activeKey and STANCE_DEFS[st.activeKey] or nil
    local expDef = st.expectedKey and STANCE_DEFS[st.expectedKey] or nil
    local targetDef = expDef or activeDef or STANCE_DEFS.BATTLE

    local shieldMissing = (cfg and cfg.warnProtShield ~= false) and st.isProtSpec and (not st.hasShield)
    local stanceMismatch = (st.expectedKey ~= nil) and (st.activeKey ~= st.expectedKey)

    local borderState, statusText, statusColor
    if shieldMissing then
        borderState = "alert"
        statusColor = C.alert
        statusText = L.WARRIOR_NO_SHIELD_SHORT
    elseif stanceMismatch then
        borderState = "warn"
        statusColor = C.warn
        statusText = string.format(L.WARRIOR_STANCE_SWITCH, L[expDef.labelKey])
    elseif activeDef then
        borderState = "ok"
        statusColor = C.ok
        statusText = L[activeDef.labelKey]
    else
        borderState = "normal"
        statusColor = C.muted
        statusText = L.LABEL_NONE
    end

    local options = {}
    for i = 1, #STANCE_ORDER do
        local key = STANCE_ORDER[i]
        local def = STANCE_DEFS[key]
        if st.knownByKey[key] then
            options[#options + 1] = {
                key = "stance_" .. key,
                spellID = def.spellID,
                label = L[def.labelKey],
                shortLabel = def.short,
                selected = (st.activeKey == key),
                stanceKey = key,
            }
        end
    end

    local castSpellID = (stanceMismatch and expDef and st.knownByKey[st.expectedKey])
        and expDef.spellID
        or (activeDef and activeDef.spellID or STANCE_DEFS.BATTLE.spellID)

    return {
        key = "stance",
        globalName = "MajordomoBtnWarriorStance",
        section = "utility",
        label = L.LABEL_WARRIOR_STANCE,
        spellID = castSpellID,
        iconSpellID = (activeDef and activeDef.spellID) or targetDef.spellID,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        topBadge = activeDef and activeDef.short or "",
        badge = shieldMissing and "!" or "",
        badgeColor = shieldMissing and C.alert or nil,
        options = (#options > 0) and options or nil,
        menuTitle = L.MENU_WARRIOR_STANCE,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_WARRIOR_STANCE, statusText), statusColor[1], statusColor[2], statusColor[3])
            if st.isProtSpec then
                local shLine = st.hasShield and L.WARRIOR_SHIELD_OK or L.WARRIOR_RC_NO_SHIELD
                local sc = st.hasShield and C.ok or C.alert
                tooltip:AddLine(shLine, sc[1], sc[2], sc[3])
            end
        end,
    }
end

local function BuildAmmoDescriptor(core)
    local C = core.ActionUtil.COLORS
    local ammo = state.ammo
    local visible = (ammo ~= nil)

    local borderState, statusText, statusColor = "normal", L.LABEL_NONE, C.muted
    local badge, badgeColor = "", nil
    local isThrown = (ammo and ammo.kind == "thrown")
    if ammo then
        borderState = ammo.borderState or "normal"
        if isThrown then
            if ammo.state == "empty" then
                statusColor = C.alert
                statusText = L.THROWN_BROKEN
                badgeColor = C.alert
            elseif ammo.state == "low" then
                statusColor = C.warn
                statusText = (ammo.maxCount and ammo.maxCount > 0)
                    and string.format(L.THROWN_DURABILITY_LOW, ammo.count, ammo.maxCount)
                    or string.format(L.WARRIOR_AMMO_LOW, ammo.count)
                badgeColor = C.warn
            else
                statusColor = C.ok
                statusText = (ammo.maxCount and ammo.maxCount > 0)
                    and string.format(L.THROWN_DURABILITY_OK, ammo.count, ammo.maxCount)
                    or L.LABEL_READY
            end
            badge = (ammo.maxCount and ammo.maxCount > 0) and tostring(ammo.count) or ""
        else
            if ammo.state == "empty" then
                statusColor = C.alert
                statusText = L.WARRIOR_AMMO_EMPTY
                badgeColor = C.alert
            elseif ammo.state == "low" then
                statusColor = C.warn
                statusText = string.format(L.WARRIOR_AMMO_LOW, ammo.count)
                badgeColor = C.warn
            else
                statusColor = C.ok
                statusText = string.format(L.WARRIOR_AMMO_OK, ammo.count)
            end
            badge = tostring(ammo.count)
        end
    end

    local options = {}
    if ammo and isThrown and core.AmmoTracker and type(core.AmmoTracker.ScanBagThrown) == "function" then
        local bagThrown = core.AmmoTracker.ScanBagThrown()
        for i = 1, #bagThrown do
            local t = bagThrown[i]
            options[#options + 1] = {
                key = "thrown_" .. tostring(t.itemID),
                itemID = t.itemID,
                iconTexture = t.iconID,
                label = t.name,
                selected = (ammo.itemID == t.itemID),
                selectOnly = true,
                thrownItemID = t.itemID,
            }
        end
    elseif ammo and core.AmmoTracker and type(core.AmmoTracker.ScanBagAmmo) == "function" then
        local bagAmmo = core.AmmoTracker.ScanBagAmmo(ammo.subClassID)
        for i = 1, #bagAmmo do
            local a = bagAmmo[i]
            options[#options + 1] = {
                key = "ammo_" .. tostring(a.itemID),
                itemID = a.itemID,
                iconTexture = a.iconID,
                label = string.format("%s (%d)", a.name, a.count),
                badge = tostring(a.count),
                selected = (ammo.itemID == a.itemID),
                selectOnly = true,
                ammoItemID = a.itemID,
                ammoKind = ammo.kind,
            }
        end
        if ammo.isManualPin then
            options[#options + 1] = {
                key = "ammo_auto",
                label = L.BUFF_FOOD_AUTO_SELECT,
                iconTexture = DEFAULT_AMMO_ICON,
                shortLabel = "AUTO",
                selectOnly = true,
                ammoItemID = false,
                ammoKind = ammo.kind,
            }
        end
    end

    return {
        key = "ammo",
        globalName = "MajordomoBtnWarriorAmmo",
        section = "utility",
        label = (ammo and ammo.name) or L.LABEL_AMMO,
        actionType = isThrown and "spell" or "item",
        spellID = isThrown and 2764 or nil,
        itemID = (not isThrown and ammo and ammo.count > 0) and ammo.itemID or nil,
        iconTexture = (ammo and ammo.iconID) or DEFAULT_AMMO_ICON,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        options = (#options > 0) and options or nil,
        menuTitle = isThrown and L.MENU_THROWN_SELECT or L.MENU_AMMO_SELECT,
        onSelectOption = function(opt)
            if not core.AmmoTracker then
                return
            end
            if type(opt.thrownItemID) == "number" then
                core.AmmoTracker.EquipThrownItem(opt.thrownItemID)
            elseif opt.ammoKind then
                if opt.ammoItemID == false then
                    core.AmmoTracker.SetManualPin(opt.ammoKind, nil)
                elseif type(opt.ammoItemID) == "number" then
                    core.AmmoTracker.SetManualPin(opt.ammoKind, opt.ammoItemID)
                    core.AmmoTracker.EquipAmmoItem(opt.ammoItemID)
                end
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", isThrown and L.LABEL_THROWN or L.LABEL_AMMO, statusText), statusColor[1], statusColor[2], statusColor[3])
            if isThrown then
                tooltip:AddLine(L.TIP_THROWN_REPAIR, 0.65, 0.78, 0.95)
            else
                tooltip:AddLine(L.TIP_AMMO_RIGHTCLICK, 0.65, 0.78, 0.95)
            end
        end,
    }
end

function warriorModule.GetActionDescriptors(core)
    return {
        BuildShoutDescriptor(core),
        BuildStanceDescriptor(core),
        BuildAmmoDescriptor(core),
    }
end

function warriorModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    return {
        {
            type = "choice",
            section = L.MODULE_WARRIOR_NAME,
            label = L.WARRIOR_OPT_STANCE_LABEL,
            options = {
                { id = "AUTO", label = L.WARRIOR_OPT_STANCE_AUTO },
                { id = "DEFENSIVE", label = L.WARRIOR_STANCE_DEFENSIVE },
                { id = "BATTLE", label = L.WARRIOR_STANCE_BATTLE },
                { id = "BERSERKER", label = L.WARRIOR_STANCE_BERSERKER },
                { id = "OFF", label = L.OFF },
            },
            get = function()
                return (cfg and cfg.expectedStance) or "AUTO"
            end,
            set = function(val)
                if cfg then
                    cfg.expectedStance = val
                    core.RequestRefresh("WARRIOR_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_WARRIOR_NAME,
            label = L.WARRIOR_OPT_PROT_SHIELD,
            get = function()
                return (not cfg) or (cfg.warnProtShield ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.warnProtShield = checked and true or false
                    core.RequestRefresh("WARRIOR_SETTINGS")
                end
            end,
        },
    }
end

function warriorModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.shoutKind = "BATTLE"
    cfg.expectedStance = "AUTO"
    cfg.warnProtShield = true
    core.RequestRefresh("WARRIOR_RESET")
end

function warriorModule.GetHelpLines()
    return {
        L.HELP_WARRIOR_SHOUT,
        L.HELP_WARRIOR_STANCE,
        L.HELP_WARRIOR_STONE,
    }
end

function warriorModule.HandleSlashCommand(core, cmd, arg)
    local cfg = GetConfig(core)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))

    if cmd == "shout" then
        if sub == "battle" or sub == "ap" then
            if cfg then cfg.shoutKind = "BATTLE" end
            core.RequestRefresh("WARRIOR_CMD")
            core.Print(L.WARRIOR_BATTLE_SHOUT)
            return true
        elseif sub == "commanding" or sub == "cmd" or sub == "hp" then
            if state.shout.bestByKind.COMMANDING then
                if cfg then cfg.shoutKind = "COMMANDING" end
                core.RequestRefresh("WARRIOR_CMD")
                core.Print(L.WARRIOR_CMD_SHOUT)
            else
                core.Print(L.LABEL_NOT_LEARNED)
            end
            return true
        end
        core.Print(L.HELP_WARRIOR_SHOUT)
        return true
    end

    if cmd == "stance" then
        local map = {
            auto = "AUTO",
            off = "OFF",
            battle = "BATTLE",
            def = "DEFENSIVE",
            defensive = "DEFENSIVE",
            zerk = "BERSERKER",
            berserker = "BERSERKER",
        }
        if map[sub] and cfg then
            cfg.expectedStance = map[sub]
            core.RequestRefresh("WARRIOR_CMD")
            core.Print(string.format("%s: %s", L.LABEL_WARRIOR_STANCE, map[sub]))
            return true
        end
        core.Print(L.HELP_WARRIOR_STANCE)
        return true
    end

    return false
end

ns.RegisterModule("WARRIOR", warriorModule)
