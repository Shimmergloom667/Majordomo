local _, ns = ...
local L = ns.L

local RUNE_OF_TELEPORTATION_ID = 17031 -- Verified in Forever DB2 (1.60.1.71542)
local RUNE_OF_PORTALS_ID = 17032       -- Verified in Forever DB2 (1.60.1.71542)
local ARCANE_POWDER_ID = 17020         -- Verified in Forever DB2 + Merchant Probe (1.60.1.71542)

local mageModule = {
    id = "MAGE",
    displayName = L.MODULE_MAGE_NAME,

    -- Default trade quantities per receiving class (water / food).
    defaultTradePresets = {
        WARRIOR = { water = 0, food = 20 },
        ROGUE = { water = 0, food = 20 },
        MAGE = { water = 40, food = 20 },
        PRIEST = { water = 40, food = 20 },
        WARLOCK = { water = 40, food = 20 },
        DRUID = { water = 20, food = 20 },
        PALADIN = { water = 20, food = 20 },
        SHAMAN = { water = 20, food = 20 },
        HUNTER = { water = 20, food = 20 },
    },

    manaClasses = {
        MAGE = true,
        PRIEST = true,
        WARLOCK = true,
        DRUID = true,
        PALADIN = true,
        SHAMAN = true,
        HUNTER = true,
    },

    -- Spell & item IDs ordered from lowest rank to highest rank.
    -- All Classic Mage IDs below and Teleport: Dalaran (1297659) are verified against
    -- Forever client DB2 (1.60.1.71542, product `wowf`); Water R1-R3 (items R1/R3),
    -- Food R1-R2 (item R2), Arcane Intellect R1-R2, and Frost Armor R1-R3 are also
    -- verified live in-game via ForeverProbe.
    spells = {
        water = {
            { rank = 1, spellID = 5504, itemID = 5350 },    -- Conjured Water (live + DB2)
            { rank = 2, spellID = 5505, itemID = 2288 },    -- Conjured Fresh Water (DB2)
            { rank = 3, spellID = 5506, itemID = 2136 },    -- Conjured Purified Water (live + DB2)
            { rank = 4, spellID = 6127, itemID = 3772 },    -- Conjured Spring Water (DB2)
            { rank = 5, spellID = 10138, itemID = 8077 },   -- Conjured Mineral Water (DB2)
            { rank = 6, spellID = 10139, itemID = 8078 },   -- Conjured Sparkling Water (DB2)
            { rank = 7, spellID = 10140, itemID = 8079 },   -- Conjured Crystal Water (DB2)
            { rank = 8, spellID = 468766, itemID = 231778 }, -- Mountain Spring Water (DB2 1.60.1.71542 SoD-range; live learnability open)
        },
        food = {
            { rank = 1, spellID = 587, itemID = 5349 },   -- Conjured Muffin (DB2)
            { rank = 2, spellID = 597, itemID = 1113 },   -- Conjured Bread (live + DB2)
            { rank = 3, spellID = 990, itemID = 1114 },   -- Conjured Rye (DB2)
            { rank = 4, spellID = 6129, itemID = 1487 },  -- Conjured Pumpernickel (DB2)
            { rank = 5, spellID = 10144, itemID = 8075 }, -- Conjured Sourdough (DB2)
            { rank = 6, spellID = 10145, itemID = 8076 }, -- Conjured Sweet Roll (DB2)
            { rank = 7, spellID = 28612, itemID = 22895 }, -- Conjured Cinnamon Roll (DB2)
        },
        intellect = {
            { rank = 1, spellID = 1459 },  -- Live + DB2
            { rank = 2, spellID = 1460 },  -- Live + DB2
            { rank = 3, spellID = 1461 },  -- DB2
            { rank = 4, spellID = 10156 }, -- DB2
            { rank = 5, spellID = 10157 }, -- DB2
        },
        brilliance = {
            { rank = 1, spellID = 23028 }, -- DB2 (reagent: 17020 Arcane Powder)
        },
        frostArmor = {
            { rank = 1, spellID = 168 },   -- Frost Armor R1 (live + DB2)
            { rank = 2, spellID = 7300 },  -- Frost Armor R2 (live + DB2)
            { rank = 3, spellID = 7301 },  -- Frost Armor R3 (live + DB2)
            { rank = 4, spellID = 7302 },  -- Ice Armor R1 (DB2)
            { rank = 5, spellID = 7320 },  -- Ice Armor R2 (DB2)
            { rank = 6, spellID = 10219 }, -- Ice Armor R3 (DB2)
            { rank = 7, spellID = 10220 }, -- Ice Armor R4 (DB2)
        },
        mageArmor = {
            { rank = 1, spellID = 6117 },  -- DB2
            { rank = 2, spellID = 22782 }, -- DB2
            { rank = 3, spellID = 22783 }, -- DB2
        },
        travel = {
            -- Horde Teleports (verified in Forever DB2 1.60.1.71542)
            { spellID = 3567, kind = "teleport", short = "T:OG" },
            { spellID = 3563, kind = "teleport", short = "T:UC" },
            { spellID = 3566, kind = "teleport", short = "T:TB" },
            -- Alliance Teleports (verified in Forever DB2 1.60.1.71542)
            { spellID = 3561, kind = "teleport", short = "T:SW" },
            { spellID = 3562, kind = "teleport", short = "T:IF" },
            { spellID = 3565, kind = "teleport", short = "T:DA" },
            -- Neutral / Forever Teleports (verified in Forever DB2 1.60.1.71542)
            { spellID = 1297659, kind = "teleport", short = "T:DL" }, -- Teleport: Dalaran (Lvl 50)
            -- Horde Portals (verified in Forever DB2 1.60.1.71542)
            { spellID = 11417, kind = "portal", short = "P:OG" },
            { spellID = 11418, kind = "portal", short = "P:UC" },
            { spellID = 11420, kind = "portal", short = "P:TB" },
            -- Alliance Portals (verified in Forever DB2 1.60.1.71542)
            { spellID = 10059, kind = "portal", short = "P:SW" },
            { spellID = 11416, kind = "portal", short = "P:IF" },
            { spellID = 11419, kind = "portal", short = "P:DA" },
        },
    },

    state = {},
}

local armorValidSet = nil
local intellectValidSet = nil

local function GetConfig(core)
    return core.db and core.db.moduleConfig and core.db.moduleConfig.MAGE
end

local function MakeTravelShortLabel(spellName, isPortal)
    local tag = isPortal and "P:" or "T:"
    local city = string.match(spellName or "", ":%s*(.+)$") or spellName or "?"
    city = strtrim and strtrim(city) or city
    return tag .. string.upper(string.sub(city, 1, 2))
end

local function CollectKnownTravelSpells(core)
    local result = {}
    local seen = {}

    for i = 1, #mageModule.spells.travel do
        local entry = mageModule.spells.travel[i]
        if core.SpellUtil.IsSpellKnownSafe(entry.spellID) then
            local meta = core.SpellUtil.GetSpellMeta(entry.spellID)
            seen[entry.spellID] = true
            result[#result + 1] = {
                spellID = entry.spellID,
                kind = entry.kind,
                short = entry.short,
                name = meta.name,
            }
        end
    end

    -- Auto-discover any extra Forever-specific Teleports/Portals from C_SpellBook.
    local dynamic = core.SpellUtil.ScanSpellBookByPrefixes({ "Teleport:", "Portal:", "Teleportieren:" })
    for i = 1, #dynamic do
        local item = dynamic[i]
        if not seen[item.spellID] then
            local lowerPref = string.lower(item.prefix or "")
            local isPortal = (lowerPref == "portal:")
            seen[item.spellID] = true
            result[#result + 1] = {
                spellID = item.spellID,
                kind = isPortal and "portal" or "teleport",
                short = MakeTravelShortLabel(item.name, isPortal),
                name = item.name,
            }
        end
    end

    return result
end

function mageModule.OnInitialize(core)
    if type(core.db.moduleConfig.MAGE) ~= "table" then
        core.db.moduleConfig.MAGE = {}
    end
    local cfg = core.db.moduleConfig.MAGE
    if type(cfg.tradePresets) ~= "table" then
        cfg.tradePresets = core.CopyTable(mageModule.defaultTradePresets)
    end
    if type(cfg.whisperTriggers) ~= "table" then
        cfg.whisperTriggers = { "!water", "!bread", "!wasser", "!brot" }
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
    if cfg.preferredArmor ~= "FROST" and cfg.preferredArmor ~= "MAGE" then
        cfg.preferredArmor = "FROST"
    end
    if cfg.preferredIntellect ~= "SINGLE" and cfg.preferredIntellect ~= "GROUP" then
        cfg.preferredIntellect = "SINGLE"
    end

    armorValidSet = core.SpellUtil.BuildSpellIdSet({
        mageModule.spells.frostArmor,
        mageModule.spells.mageArmor,
    })
    intellectValidSet = core.SpellUtil.BuildSpellIdSet({
        mageModule.spells.intellect,
        mageModule.spells.brilliance,
    })
end

function mageModule.ToggleArmor(core)
    if core.IsInCombat() then
        core.Print(L.COMBAT_BLOCKED)
        return
    end
    local cfg = GetConfig(core)
    if not cfg then
        return
    end

    if cfg.preferredArmor == "FROST" then
        cfg.preferredArmor = "MAGE"
        local mageArmor = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.mageArmor)
        if not mageArmor then
            core.Print(L.ARMOR_MAGE_NOT_LEARNED)
        else
            core.Print(string.format(L.ARMOR_SWITCHED, L.ARMOR_MODE_MAGE))
        end
    else
        cfg.preferredArmor = "FROST"
        core.Print(string.format(L.ARMOR_SWITCHED, L.ARMOR_MODE_FROST))
    end

    core.RequestRefresh("ARMOR_TOGGLE")
end

function mageModule.RefreshState(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end

    local waterSpell = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.water)
    local foodSpell = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.food)
    local intSpell = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.intellect)
    local brillianceSpell = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.brilliance)
    local frostArmorSpell = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.frostArmor)
    local mageArmorSpell = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.mageArmor)

    local activeArmorSpell = frostArmorSpell
    local effectiveArmorMode = "FROST"
    if cfg.preferredArmor == "MAGE" and mageArmorSpell then
        activeArmorSpell = mageArmorSpell
        effectiveArmorMode = "MAGE"
    end

    local activeIntSpell = intSpell
    local effectiveIntMode = "SINGLE"
    if cfg.preferredIntellect == "GROUP" and brillianceSpell then
        activeIntSpell = brillianceSpell
        effectiveIntMode = "GROUP"
    end

    local knownTravel = CollectKnownTravelSpells(core)
    local selectedTravel = nil
    if #knownTravel > 0 then
        for i = 1, #knownTravel do
            if cfg.selectedTravelSpellID and knownTravel[i].spellID == cfg.selectedTravelSpellID then
                selectedTravel = knownTravel[i]
                break
            end
        end
        if not selectedTravel then
            selectedTravel = knownTravel[1]
            cfg.selectedTravelSpellID = selectedTravel.spellID
        end
    end

    local waterTotal = core.SpellUtil.CountConjuredItems(mageModule.spells.water)
    local foodTotal = core.SpellUtil.CountConjuredItems(mageModule.spells.food)
    local tpRunes = core.SpellUtil.CountItemSafe(RUNE_OF_TELEPORTATION_ID)
    local portalRunes = core.SpellUtil.CountItemSafe(RUNE_OF_PORTALS_ID)
    local arcanePowder = core.SpellUtil.CountItemSafe(ARCANE_POWDER_ID)

    local threshold = core.db.buffRefreshThreshold or 300
    local selfArmor = core.BuffScanner.ScanSelf(armorValidSet, threshold)
    local intRangeSpellID = (intSpell and intSpell.spellID) or (activeIntSpell and activeIntSpell.spellID)
    local groupInt = core.BuffScanner.ScanGroup(intellectValidSet, mageModule.manaClasses, threshold, intRangeSpellID)

    mageModule.state.waterSpell = waterSpell
    mageModule.state.foodSpell = foodSpell
    mageModule.state.intSpell = intSpell
    mageModule.state.brillianceSpell = brillianceSpell
    mageModule.state.activeIntSpell = activeIntSpell
    mageModule.state.effectiveIntMode = effectiveIntMode
    mageModule.state.frostArmorSpell = frostArmorSpell
    mageModule.state.mageArmorSpell = mageArmorSpell
    mageModule.state.activeArmorSpell = activeArmorSpell
    mageModule.state.effectiveArmorMode = effectiveArmorMode
    mageModule.state.knownTravel = knownTravel
    mageModule.state.selectedTravel = selectedTravel
    mageModule.state.tpRunes = tpRunes
    mageModule.state.portalRunes = portalRunes
    mageModule.state.arcanePowder = arcanePowder
    mageModule.state.waterTotal = waterTotal
    mageModule.state.foodTotal = foodTotal
    if selfArmor then
        mageModule.state.selfArmor = selfArmor
    end
    if groupInt then
        mageModule.state.groupInt = groupInt
    end
end

function mageModule.GetActionDescriptors(core)
    local st = mageModule.state
    local cfg = GetConfig(core)
    local AU = core.ActionUtil
    local C = AU.COLORS

    -- Water & Food descriptors
    local waterCount = st.waterTotal or 0
    local waterState = AU.EvaluateItemStock(st.waterSpell, waterCount, 20)

    local foodCount = st.foodTotal or 0
    local foodState = AU.EvaluateItemStock(st.foodSpell, foodCount, 20)

    -- Armor descriptor + selection menu options
    local armorSpell = st.activeArmorSpell
    local armorState = AU.EvaluateSelfBuff(core, armorSpell, st.selfArmor)

    local armorOptions = {
        {
            key = "FROST",
            label = L.ARMOR_MODE_FROST,
            shortLabel = "F",
            spellID = st.frostArmorSpell and st.frostArmorSpell.spellID or nil,
            iconSpellID = 168,
            unit = "player",
            learned = st.frostArmorSpell ~= nil,
            selected = (st.effectiveArmorMode == "FROST"),
        },
        {
            key = "MAGE",
            label = L.ARMOR_MODE_MAGE,
            shortLabel = "M",
            spellID = st.mageArmorSpell and st.mageArmorSpell.spellID or nil,
            iconSpellID = 6117,
            unit = "player",
            learned = st.mageArmorSpell ~= nil,
            selected = (st.effectiveArmorMode == "MAGE"),
        },
    }

    -- Group Intellect descriptor + selection menu options
    local intSpell = st.activeIntSpell
    local groupScan = st.groupInt
    local intState = AU.EvaluateGroupBuff(core, intSpell, groupScan, {
        isGroupCast = (st.effectiveIntMode == "GROUP"),
        groupModeLabel = L.INT_MODE_GROUP,
    })

    local nextSingleUnit = (groupScan and groupScan.nextUnit) or "player"
    local intOptions = {
        {
            key = "SINGLE",
            label = L.INT_MODE_SINGLE,
            shortLabel = "AI",
            spellID = st.intSpell and st.intSpell.spellID or nil,
            iconSpellID = 1459,
            unit = nextSingleUnit,
            learned = st.intSpell ~= nil,
            selected = (st.effectiveIntMode == "SINGLE"),
        },
        {
            key = "GROUP",
            label = L.INT_MODE_GROUP,
            shortLabel = "AB",
            badge = st.brillianceSpell and tostring(st.arcanePowder or 0) or "",
            spellID = st.brillianceSpell and st.brillianceSpell.spellID or nil,
            iconSpellID = 23028,
            unit = "player",
            learned = st.brillianceSpell ~= nil,
            selected = (st.effectiveIntMode == "GROUP"),
            extraLine = st.brillianceSpell and string.format(L.LABEL_ARCANE_POWDER_COUNT, st.arcanePowder or 0) or nil,
        },
    }

    -- Travel (Teleports & Portals) descriptor + selection menu options
    local selectedTravel = st.selectedTravel
    local knownTravel = st.knownTravel or {}
    local tpRunes = st.tpRunes or 0
    local portalRunes = st.portalRunes or 0
    local travelOptions = {}
    for i = 1, #knownTravel do
        local tr = knownTravel[i]
        local runeCount = (tr.kind == "portal") and portalRunes or tpRunes
        travelOptions[#travelOptions + 1] = {
            key = tostring(tr.spellID),
            spellID = tr.spellID,
            iconSpellID = tr.spellID,
            label = tr.name,
            shortLabel = tr.short,
            badge = tostring(runeCount),
            unit = nil,
            learned = true,
            selected = (selectedTravel and selectedTravel.spellID == tr.spellID) or false,
            extraLine = string.format(L.LABEL_RUNES_COUNT, tpRunes, portalRunes),
        }
    end

    local travelBorder = "disabled"
    local travelColor = C.disabled
    local travelStatus = L.LABEL_NOT_LEARNED
    local travelBadge = ""
    local tpVis = core.ReagentManager and core.ReagentManager.GetVisualState
        and core.ReagentManager.GetVisualState(RUNE_OF_TELEPORTATION_ID, 3) or nil
    local portalVis = core.ReagentManager and core.ReagentManager.GetVisualState
        and core.ReagentManager.GetVisualState(RUNE_OF_PORTALS_ID, 3) or nil
    local powderVis = core.ReagentManager and core.ReagentManager.GetVisualState
        and core.ReagentManager.GetVisualState(ARCANE_POWDER_ID, 5) or nil

    if selectedTravel then
        local activeRunes = (selectedTravel.kind == "portal") and portalRunes or tpRunes
        local activeVis = (selectedTravel.kind == "portal") and portalVis or tpVis
        travelBadge = tostring(activeRunes)
        travelStatus = selectedTravel.name or selectedTravel.short
        if activeVis then
            travelBorder = activeVis.borderState
            travelColor = activeVis.color
        elseif activeRunes == 0 then
            travelBorder = "warn"
            travelColor = C.warn
        else
            travelBorder = "normal"
            travelColor = C.normal
        end
    end

    return {
        {
            key = "water",
            globalName = "MajordomoBtnWater",
            section = "conjure",
            label = L.LABEL_WATER,
            spellID = st.waterSpell and st.waterSpell.spellID or nil,
            iconSpellID = 5504,
            unit = nil,
            badge = st.waterSpell and tostring(waterCount) or "",
            topBadge = st.waterSpell and ("R" .. st.waterSpell.rank) or "",
            statusText = st.waterSpell and string.format(L.LABEL_BAG_COUNT, waterCount) or L.LABEL_NOT_LEARNED,
            statusColor = waterState.statusColor,
            borderState = waterState.borderState,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                tooltip:AddLine(string.format(L.LABEL_BAG_COUNT, waterCount), 0.85, 0.92, 1.0)
                if st.waterSpell then
                    tooltip:AddLine(L.TIP_CLICK_TO_CAST, 0.6, 0.9, 0.6)
                end
            end,
        },
        {
            key = "food",
            globalName = "MajordomoBtnFood",
            section = "conjure",
            label = L.LABEL_FOOD,
            spellID = st.foodSpell and st.foodSpell.spellID or nil,
            iconSpellID = 587,
            unit = nil,
            badge = st.foodSpell and tostring(foodCount) or "",
            topBadge = st.foodSpell and ("R" .. st.foodSpell.rank) or "",
            statusText = st.foodSpell and string.format(L.LABEL_BAG_COUNT, foodCount) or L.LABEL_NOT_LEARNED,
            statusColor = foodState.statusColor,
            borderState = foodState.borderState,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                tooltip:AddLine(string.format(L.LABEL_BAG_COUNT, foodCount), 0.85, 0.92, 1.0)
                if st.foodSpell then
                    tooltip:AddLine(L.TIP_CLICK_TO_CAST, 0.6, 0.9, 0.6)
                end
            end,
        },
        {
            key = "armor",
            globalName = "MajordomoBtnArmor",
            section = "buffs",
            label = L.LABEL_ARMOR,
            menuTitle = L.LABEL_ARMOR,
            spellID = armorSpell and armorSpell.spellID or nil,
            iconSpellID = 168,
            unit = "player",
            badge = armorState.badge,
            topBadge = (st.effectiveArmorMode == "MAGE") and "M" or "F",
            statusText = armorState.statusText,
            statusColor = armorState.statusColor,
            borderState = armorState.borderState,
            timer = armorState.timer,
            options = armorOptions,
            onSelectOption = function(opt, didCast)
                if cfg and (opt.key == "FROST" or opt.key == "MAGE") then
                    cfg.preferredArmor = opt.key
                    if not didCast then
                        core.Print(string.format(L.OPTION_SELECTED, opt.label))
                    end
                end
            end,
            tooltipBuilder = function(_, tooltip)
                local modeLabel = (cfg and cfg.preferredArmor == "MAGE") and L.ARMOR_MODE_MAGE or L.ARMOR_MODE_FROST
                tooltip:AddLine(" ")
                tooltip:AddLine(string.format(L.TIP_ARMOR_MODE, modeLabel), 0.85, 0.92, 1.0)
                tooltip:AddLine(L.TIP_ARMOR_RIGHTCLICK, 0.75, 0.78, 0.85, true)
            end,
        },
        {
            key = "intellect",
            globalName = "MajordomoBtnIntellect",
            section = "buffs",
            label = L.LABEL_GROUP_BUFF,
            menuTitle = L.LABEL_GROUP_BUFF,
            spellID = intSpell and intSpell.spellID or nil,
            iconSpellID = 1459,
            unit = intState.unit,
            badge = intState.badge,
            badgeColor = intState.badgeColor,
            topBadge = (st.effectiveIntMode == "GROUP") and "AB" or (intSpell and ("R" .. intSpell.rank) or ""),
            statusText = intState.statusText,
            statusColor = intState.statusColor,
            borderState = intState.borderState,
            timer = intState.timer,
            partyStates = intState.partyStates,
            options = intOptions,
            onSelectOption = function(opt, didCast)
                if cfg and (opt.key == "SINGLE" or opt.key == "GROUP") then
                    cfg.preferredIntellect = opt.key
                    if not didCast then
                        core.Print(string.format(L.OPTION_SELECTED, opt.label))
                    end
                end
            end,
            tooltipBuilder = function(_, tooltip)
                if not groupScan then
                    return
                end
                tooltip:AddLine(" ")
                if st.brillianceSpell then
                    local pr, pg, pb = 0.85, 0.92, 1.0
                    if powderVis and (powderVis.state == "empty" or powderVis.state == "low") then
                        pr, pg, pb = powderVis.color[1], powderVis.color[2], powderVis.color[3]
                    end
                    tooltip:AddLine(string.format(L.LABEL_ARCANE_POWDER_COUNT, st.arcanePowder or 0), pr, pg, pb)
                end
                AU.AppendGroupMissingTooltip(tooltip, groupScan)
                tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
            end,
        },
        {
            key = "travel",
            globalName = "MajordomoBtnTravel",
            section = "utility",
            label = L.LABEL_TRAVEL,
            menuTitle = L.LABEL_TRAVEL,
            spellID = selectedTravel and selectedTravel.spellID or nil,
            iconSpellID = 3567,
            unit = nil,
            badge = travelBadge,
            topBadge = selectedTravel and selectedTravel.short or "",
            statusText = travelStatus,
            statusColor = travelColor,
            borderState = travelBorder,
            options = (#travelOptions > 0) and travelOptions or nil,
            onSelectOption = function(opt, didCast)
                if cfg and opt.spellID then
                    cfg.selectedTravelSpellID = opt.spellID
                    if not didCast then
                        core.Print(string.format(L.OPTION_SELECTED, opt.label or tostring(opt.spellID)))
                    end
                end
            end,
            tooltipBuilder = function(_, tooltip)
                tooltip:AddLine(" ")
                local rr, rg, rb = 0.85, 0.92, 1.0
                if (tpVis and tpVis.state == "empty") or (portalVis and portalVis.state == "empty") then
                    rr, rg, rb = C.alert[1], C.alert[2], C.alert[3]
                elseif (tpVis and tpVis.state == "low") or (portalVis and portalVis.state == "low") then
                    rr, rg, rb = C.warn[1], C.warn[2], C.warn[3]
                end
                tooltip:AddLine(string.format(L.LABEL_RUNES_COUNT, tpRunes, portalRunes), rr, rg, rb)
                if selectedTravel then
                    tooltip:AddLine(L.TIP_CLICK_TO_CAST, 0.6, 0.9, 0.6)
                    tooltip:AddLine(L.TIP_OPTIONS_RIGHTCLICK, 0.75, 0.78, 0.85, true)
                else
                    tooltip:AddLine(L.LABEL_NOT_LEARNED, 0.9, 0.4, 0.4)
                end
            end,
        },
    }
end

function mageModule.GetSummaryStatus(core)
    local st = mageModule.state
    local C = core.ActionUtil.COLORS
    local missingInt = st.groupInt and st.groupInt.missingCount or 0
    local armorScan = st.activeArmorSpell and st.selfArmor

    if missingInt > 0 then
        local onlyExpiring = st.groupInt and st.groupInt.actuallyMissingCount == 0
        local countStr = string.format(onlyExpiring and L.LABEL_EXPIRING_COUNT or L.LABEL_MISSING_COUNT, missingInt)
        return {
            text = string.format("%s: %s", L.LABEL_GROUP_BUFF, countStr),
            color = (st.groupInt and st.groupInt.playerActuallyMissing) and C.summaryAlert or C.warn,
        }
    end
    if armorScan and armorScan.needsRefresh then
        if armorScan.active then
            return {
                text = string.format("%s: %s", L.LABEL_ARMOR, core.FormatDuration(armorScan.remaining)),
                color = C.warn,
                timer = (type(armorScan.expirationTime) == "number" and armorScan.expirationTime > 0)
                    and { expirationTime = armorScan.expirationTime, prefix = L.LABEL_ARMOR } or nil,
            }
        end
        return {
            text = string.format("%s: %s", L.LABEL_ARMOR, L.LABEL_MISSING),
            color = C.summaryAlert,
        }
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

function mageModule.GetReagentSpecs(core)
    local st = mageModule.state
    local knownTravel = st.knownTravel or CollectKnownTravelSpells(core)
    local tpSpellIDs = {}
    local portalSpellIDs = {}
    for i = 1, #knownTravel do
        local tr = knownTravel[i]
        if tr.kind == "portal" then
            portalSpellIDs[#portalSpellIDs + 1] = tr.spellID
        else
            tpSpellIDs[#tpSpellIDs + 1] = tr.spellID
        end
    end
    local hasBrilliance = (st.brillianceSpell ~= nil)
        or (core.SpellUtil.GetHighestKnownSpell(mageModule.spells.brilliance) ~= nil)

    return {
        {
            itemID = RUNE_OF_TELEPORTATION_ID,
            label = L.REAGENT_NAME_TP_RUNE,
            stackSize = 10,
            defaultLow = 3,
            defaultTarget = 10,
            learned = #tpSpellIDs > 0,
            spellIDs = tpSpellIDs,
        },
        {
            itemID = RUNE_OF_PORTALS_ID,
            label = L.REAGENT_NAME_PORTAL_RUNE,
            stackSize = 10,
            defaultLow = 3,
            defaultTarget = 10,
            learned = #portalSpellIDs > 0,
            spellIDs = portalSpellIDs,
        },
        {
            itemID = ARCANE_POWDER_ID,
            label = L.REAGENT_NAME_ARCANE_POWDER,
            stackSize = 20,
            defaultLow = 5,
            defaultTarget = 20,
            learned = hasBrilliance,
            spellIDs = { 23028 },
        },
    }
end

function mageModule.GetAnnounceMessage()
    return L.ANNOUNCE_MAGE_MESSAGE
end

function mageModule.GetHelpLines()
    return { L.HELP_ARMOR }
end

function mageModule.HandleSlashCommand(core, cmd)
    if cmd == "armor" then
        mageModule.ToggleArmor(core)
        return true
    end
    return false
end

function mageModule.GetTradeConfig(core)
    return GetConfig(core)
end

function mageModule.SetAutoTradeEnabled(core, enabled)
    local cfg = GetConfig(core)
    if cfg then
        cfg.autoTradeEnabled = enabled and true or false
    end
end

function mageModule.GetTradePlan(core, classFile)
    local cfg = GetConfig(core)
    if not cfg or type(cfg.tradePresets) ~= "table" then
        return {}
    end
    local preset = cfg.tradePresets[classFile]
    if type(preset) ~= "table" then
        return {}
    end

    local plan = {}
    if preset.water and preset.water > 0 then
        plan[#plan + 1] = {
            category = "water",
            label = L.LABEL_WATER,
            spellList = mageModule.spells.water,
            amount = preset.water,
        }
    end
    if preset.food and preset.food > 0 then
        plan[#plan + 1] = {
            category = "food",
            label = L.LABEL_FOOD,
            spellList = mageModule.spells.food,
            amount = preset.food,
        }
    end
    return plan
end

function mageModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    return {
        {
            type = "toggle",
            key = "autoTradeEnabled",
            section = L.SETTINGS_SECTION_TRADE,
            label = L.CHK_AUTOTRADE,
            get = function()
                return cfg and cfg.autoTradeEnabled and true or false
            end,
            set = function(val)
                if core.TradeManager and core.TradeManager.SetAutoTradeEnabled then
                    core.TradeManager.SetAutoTradeEnabled(val)
                elseif cfg then
                    cfg.autoTradeEnabled = val and true or false
                end
            end,
        },
        {
            type = "toggle",
            key = "allowNonGroupTrade",
            section = L.SETTINGS_SECTION_TRADE,
            label = L.CHK_AUTOTRADE_NONGROUP,
            get = function()
                return cfg and cfg.allowNonGroupTrade and true or false
            end,
            set = function(val)
                if cfg then
                    cfg.allowNonGroupTrade = val and true or false
                end
            end,
        },
        {
            type = "choice",
            key = "preferredArmor",
            section = L.SETTINGS_SECTION_BUFFS,
            label = L.LABEL_ARMOR,
            options = {
                { id = "FROST", label = L.ARMOR_MODE_FROST },
                { id = "MAGE", label = L.ARMOR_MODE_MAGE },
            },
            get = function()
                return (cfg and cfg.preferredArmor) or "FROST"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and (val == "FROST" or val == "MAGE") then
                    cfg.preferredArmor = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
        {
            type = "choice",
            key = "preferredIntellect",
            section = L.SETTINGS_SECTION_BUFFS,
            label = L.LABEL_GROUP_BUFF,
            options = {
                { id = "SINGLE", label = L.INT_MODE_SINGLE },
                { id = "GROUP", label = L.INT_MODE_GROUP },
            },
            get = function()
                return (cfg and cfg.preferredIntellect) or "SINGLE"
            end,
            set = function(val)
                if core.IsInCombat() then
                    core.Print(L.COMBAT_BLOCKED)
                    return
                end
                if cfg and (val == "SINGLE" or val == "GROUP") then
                    cfg.preferredIntellect = val
                    core.RequestRefresh("MODULE_SETTINGS")
                end
            end,
        },
    }
end

function mageModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.autoTradeEnabled = true
    cfg.allowNonGroupTrade = false
    cfg.preferredArmor = "FROST"
    cfg.preferredIntellect = "SINGLE"
    core.RequestRefresh("MODULE_SETTINGS_RESET")
end

ns.RegisterModule("MAGE", mageModule)
