local _, ns = ...
local L = ns.L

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
    -- Verified in Forever 16001 (Build 71542): Water R1-R3 (items R1/R3), Food R1-R2 (item R2),
    -- Arcane Intellect R1-R2, Frost Armor R1-R3. Higher ranks use Classic IDs (untested in Forever).
    spells = {
        water = {
            { rank = 1, spellID = 5504, itemID = 5350 },  -- Verified in Forever
            { rank = 2, spellID = 5505, itemID = 2288 },  -- Spell verified; Classic item ID
            { rank = 3, spellID = 5506, itemID = 2136 },  -- Verified in Forever
            { rank = 4, spellID = 6127, itemID = 3772 },  -- Classic ID (untested)
            { rank = 5, spellID = 10138, itemID = 8077 }, -- Classic ID (untested)
            { rank = 6, spellID = 10139, itemID = 8078 }, -- Classic ID (untested)
            { rank = 7, spellID = 10140, itemID = 8079 }, -- Classic ID (untested)
        },
        food = {
            { rank = 1, spellID = 587, itemID = 5349 },   -- Spell verified; Classic item ID
            { rank = 2, spellID = 597, itemID = 1113 },   -- Verified in Forever
            { rank = 3, spellID = 990, itemID = 1114 },   -- Classic ID (untested)
            { rank = 4, spellID = 6129, itemID = 1487 },  -- Classic ID (untested)
            { rank = 5, spellID = 10144, itemID = 8075 }, -- Classic ID (untested)
            { rank = 6, spellID = 10145, itemID = 8076 }, -- Classic ID (untested)
            { rank = 7, spellID = 28612, itemID = 22895 }, -- Classic ID (untested)
        },
        intellect = {
            { rank = 1, spellID = 1459 },  -- Verified in Forever
            { rank = 2, spellID = 1460 },  -- Verified in Forever
            { rank = 3, spellID = 1461 },  -- Classic ID (untested)
            { rank = 4, spellID = 10156 }, -- Classic ID (untested)
            { rank = 5, spellID = 10157 }, -- Classic ID (untested)
        },
        brilliance = {
            { rank = 1, spellID = 23028 }, -- Classic ID (untested)
        },
        frostArmor = {
            { rank = 1, spellID = 168 },   -- Frost Armor R1 (verified)
            { rank = 2, spellID = 7300 },  -- Frost Armor R2 (verified)
            { rank = 3, spellID = 7301 },  -- Frost Armor R3 (verified)
            { rank = 4, spellID = 7302 },  -- Ice Armor R1 (Classic ID, untested)
            { rank = 5, spellID = 7320 },  -- Ice Armor R2 (Classic ID, untested)
            { rank = 6, spellID = 10219 }, -- Ice Armor R3 (Classic ID, untested)
            { rank = 7, spellID = 10220 }, -- Ice Armor R4 (Classic ID, untested)
        },
        mageArmor = {
            { rank = 1, spellID = 6117 },  -- Classic ID (untested)
            { rank = 2, spellID = 22782 }, -- Classic ID (untested)
            { rank = 3, spellID = 22783 }, -- Classic ID (untested)
        },
    },

    state = {},
}

local armorValidSet = nil
local intellectValidSet = nil

local function GetConfig(core)
    return core.db and core.db.moduleConfig and core.db.moduleConfig.MAGE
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
    local frostArmorSpell = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.frostArmor)
    local mageArmorSpell = core.SpellUtil.GetHighestKnownSpell(mageModule.spells.mageArmor)

    local activeArmorSpell = frostArmorSpell
    local effectiveArmorMode = "FROST"
    if cfg.preferredArmor == "MAGE" and mageArmorSpell then
        activeArmorSpell = mageArmorSpell
        effectiveArmorMode = "MAGE"
    end

    local waterTotal = core.SpellUtil.CountConjuredItems(mageModule.spells.water)
    local foodTotal = core.SpellUtil.CountConjuredItems(mageModule.spells.food)

    local threshold = core.db.buffRefreshThreshold or 300
    local selfArmor = core.BuffScanner.ScanSelf(armorValidSet, threshold)
    local groupInt = core.BuffScanner.ScanGroup(intellectValidSet, mageModule.manaClasses, threshold)

    mageModule.state.waterSpell = waterSpell
    mageModule.state.foodSpell = foodSpell
    mageModule.state.intSpell = intSpell
    mageModule.state.activeArmorSpell = activeArmorSpell
    mageModule.state.effectiveArmorMode = effectiveArmorMode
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

    -- Armor descriptor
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

    -- Group Intellect descriptor
    local intSpell = st.intSpell
    local groupScan = st.groupInt
    local intStatusText = L.LABEL_NOT_LEARNED
    local intBorder = "disabled"
    local intColor = { 0.60, 0.62, 0.68 }
    local intBadge = ""
    local intUnit = "player"
    if intSpell then
        if groupScan and groupScan.missingCount and groupScan.missingCount > 0 then
            intUnit = groupScan.nextUnit or "player"
            intBadge = tostring(groupScan.missingCount)
            intBorder = "alert"
            intColor = { 0.95, 0.42, 0.42 }
            if groupScan.nextUnitName then
                if groupScan.nextUnitVisible then
                    intStatusText = string.format("%s · %s", string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount), groupScan.nextUnitName)
                else
                    intStatusText = string.format("%s (%s)", string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount), L.LABEL_OUT_OF_RANGE)
                end
            else
                intStatusText = string.format(L.LABEL_MISSING_COUNT, groupScan.missingCount)
            end
        else
            intUnit = "player"
            intBadge = ""
            intBorder = "ok"
            intColor = { 0.65, 0.90, 0.72 }
            intStatusText = L.LABEL_ALL_BUFFED
        end
    end

    return {
        {
            key = "water",
            globalName = "MajordomoBtnWater",
            section = "conjure",
            label = L.LABEL_WATER,
            spellID = st.waterSpell and st.waterSpell.spellID or nil,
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
            spellID = armorSpell and armorSpell.spellID or nil,
            unit = "player",
            badge = armorBadge,
            topBadge = (st.effectiveArmorMode == "MAGE") and "M" or "F",
            statusText = armorStatusText,
            statusColor = armorColor,
            borderState = armorBorder,
            onRightClick = function()
                mageModule.ToggleArmor(core)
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
            spellID = intSpell and intSpell.spellID or nil,
            unit = intUnit,
            badge = intBadge,
            badgeColor = (groupScan and groupScan.missingCount and groupScan.missingCount > 0) and { 1.0, 0.35, 0.35 } or nil,
            topBadge = intSpell and ("R" .. intSpell.rank) or "",
            statusText = intStatusText,
            statusColor = intColor,
            borderState = intBorder,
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
            end,
        },
    }
end

function mageModule.GetSummaryStatus()
    local st = mageModule.state
    local missingInt = st.groupInt and st.groupInt.missingCount or 0
    local missingArmor = st.activeArmorSpell and st.selfArmor and st.selfArmor.needsRefresh

    if missingInt > 0 then
        return {
            text = string.format("%s: %s", L.LABEL_GROUP_BUFF, string.format(L.LABEL_MISSING_COUNT, missingInt)),
            color = { 0.95, 0.48, 0.48 },
        }
    end
    if missingArmor then
        return {
            text = string.format("%s: %s", L.LABEL_ARMOR, L.LABEL_MISSING),
            color = { 0.95, 0.78, 0.30 },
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
