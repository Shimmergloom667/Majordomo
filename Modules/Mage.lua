local _, ns = ...
local L = ns.L

local RUNE_OF_TELEPORTATION_ID = 17031 -- Verified in Forever DB2 (1.60.1.71542)
local RUNE_OF_PORTALS_ID = 17032       -- Verified in Forever DB2 (1.60.1.71542)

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

local function CountItemSafe(itemID)
    if C_Item and C_Item.GetItemCount then
        local ok, count = pcall(C_Item.GetItemCount, itemID, false, false, false)
        if ok and type(count) == "number" then
            return count
        end
    end
    return 0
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
    local tpRunes = CountItemSafe(RUNE_OF_TELEPORTATION_ID)
    local portalRunes = CountItemSafe(RUNE_OF_PORTALS_ID)

    local threshold = core.db.buffRefreshThreshold or 300
    local selfArmor = core.BuffScanner.ScanSelf(armorValidSet, threshold)
    local groupInt = core.BuffScanner.ScanGroup(intellectValidSet, mageModule.manaClasses, threshold)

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

    -- Water descriptor
    local waterCount = st.waterTotal or 0
    local waterBorder = "disabled"
    local waterColor = { 0.60, 0.62, 0.68 }
    if st.waterSpell then
        if waterCount == 0 then
            waterBorder = "alert"
            waterColor = { 0.95, 0.42, 0.42 }
        elseif waterCount < 20 then
            waterBorder = "warn"
            waterColor = { 0.95, 0.78, 0.30 }
        else
            waterBorder = "ok"
            waterColor = { 0.65, 0.90, 0.72 }
        end
    end

    -- Food descriptor
    local foodCount = st.foodTotal or 0
    local foodBorder = "disabled"
    local foodColor = { 0.60, 0.62, 0.68 }
    if st.foodSpell then
        if foodCount == 0 then
            foodBorder = "alert"
            foodColor = { 0.95, 0.42, 0.42 }
        elseif foodCount < 20 then
            foodBorder = "warn"
            foodColor = { 0.95, 0.78, 0.30 }
        else
            foodBorder = "ok"
            foodColor = { 0.65, 0.90, 0.72 }
        end
    end

    -- Armor descriptor + selection menu options
    local armorSpell = st.activeArmorSpell
    local armorScan = st.selfArmor
    local armorStatusText = L.LABEL_NOT_LEARNED
    local armorBorder = "disabled"
    local armorColor = { 0.60, 0.62, 0.68 }
    local armorBadge = ""
    if armorSpell then
        if armorScan and armorScan.active then
            local dur = core.FormatDuration(armorScan.remaining)
            armorStatusText = string.format("%s (%s)", L.LABEL_ACTIVE, dur)
            armorBadge = dur
            if armorScan.needsRefresh then
                armorBorder = "warn"
                armorColor = { 0.95, 0.78, 0.30 }
            else
                armorBorder = "ok"
                armorColor = { 0.65, 0.90, 0.72 }
            end
        else
            armorStatusText = L.LABEL_MISSING
            armorBadge = "!"
            armorBorder = "alert"
            armorColor = { 0.95, 0.42, 0.42 }
        end
    end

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
    local intStatusText = L.LABEL_NOT_LEARNED
    local intBorder = "disabled"
    local intColor = { 0.60, 0.62, 0.68 }
    local intBadge = ""
    local intUnit = "player"
    if intSpell then
        if groupScan and groupScan.missingCount and groupScan.missingCount > 0 then
            intUnit = (st.effectiveIntMode == "GROUP") and "player" or (groupScan.nextUnit or "player")
            intBadge = tostring(groupScan.missingCount)
            intBorder = "alert"
            intColor = { 0.95, 0.42, 0.42 }
            if st.effectiveIntMode == "GROUP" then
                intStatusText = string.format("%s (%s)", string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount), L.INT_MODE_GROUP)
            elseif groupScan.nextUnitName then
                if groupScan.nextUnitVisible then
                    intStatusText = string.format("%s - %s", string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount), groupScan.nextUnitName)
                else
                    intStatusText = string.format("%s (%s)", string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount), L.LABEL_OUT_OF_RANGE)
                end
            else
                intStatusText = string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount)
            end
        else
            intUnit = "player"
            intBorder = "ok"
            intColor = { 0.65, 0.90, 0.72 }
            local rem = groupScan and (groupScan.playerRemaining or groupScan.minRemaining) or nil
            local dur = rem and core.FormatDuration(rem) or ""
            intBadge = dur
            local isSolo = (not groupScan) or ((groupScan.totalEligible or 1) <= 1)
            if dur ~= "" then
                intStatusText = string.format("%s (%s)", isSolo and L.LABEL_ACTIVE or L.LABEL_ALL_BUFFED, dur)
            else
                intStatusText = isSolo and L.LABEL_ACTIVE or L.LABEL_ALL_BUFFED
            end
        end
    end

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
            spellID = st.brillianceSpell and st.brillianceSpell.spellID or nil,
            iconSpellID = 23028,
            unit = "player",
            learned = st.brillianceSpell ~= nil,
            selected = (st.effectiveIntMode == "GROUP"),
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
    local travelColor = { 0.60, 0.62, 0.68 }
    local travelStatus = L.LABEL_NOT_LEARNED
    local travelBadge = ""
    if selectedTravel then
        local activeRunes = (selectedTravel.kind == "portal") and portalRunes or tpRunes
        travelBadge = tostring(activeRunes)
        travelStatus = selectedTravel.name or selectedTravel.short
        if activeRunes == 0 then
            travelBorder = "warn"
            travelColor = { 0.95, 0.78, 0.30 }
        else
            travelBorder = "normal"
            travelColor = { 0.78, 0.86, 0.96 }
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
            statusColor = waterColor,
            borderState = waterBorder,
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
            statusColor = foodColor,
            borderState = foodBorder,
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
            badge = armorBadge,
            topBadge = (st.effectiveArmorMode == "MAGE") and "M" or "F",
            statusText = armorStatusText,
            statusColor = armorColor,
            borderState = armorBorder,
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
            unit = intUnit,
            badge = intBadge,
            badgeColor = (groupScan and groupScan.missingCount and groupScan.missingCount > 0) and { 1.0, 0.35, 0.35 } or nil,
            topBadge = (st.effectiveIntMode == "GROUP") and "AB" or (intSpell and ("R" .. intSpell.rank) or ""),
            statusText = intStatusText,
            statusColor = intColor,
            borderState = intBorder,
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
                if groupScan.missingCount and groupScan.missingCount > 0 then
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
                tooltip:AddLine(string.format(L.LABEL_RUNES_COUNT, tpRunes, portalRunes), 0.85, 0.92, 1.0)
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
    local missingInt = st.groupInt and st.groupInt.missingCount or 0
    local armorScan = st.activeArmorSpell and st.selfArmor

    if missingInt > 0 then
        return {
            text = string.format("%s: %s", L.LABEL_GROUP_BUFF, string.format(L.LABEL_MISSING_COUNT, missingInt)),
            color = { 0.95, 0.48, 0.48 },
        }
    end
    if armorScan and armorScan.needsRefresh then
        if armorScan.active then
            return {
                text = string.format("%s: %s", L.LABEL_ARMOR, core.FormatDuration(armorScan.remaining)),
                color = { 0.95, 0.78, 0.30 },
            }
        end
        return {
            text = string.format("%s: %s", L.LABEL_ARMOR, L.LABEL_MISSING),
            color = { 0.95, 0.48, 0.48 },
        }
    end
    return {
        text = L.LABEL_READY,
        color = { 0.55, 0.85, 0.65 },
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

ns.RegisterModule("MAGE", mageModule)
