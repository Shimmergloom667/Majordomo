local _, ns = ...
local L = ns.L

local BuffFood = {}
ns.BuffFood = BuffFood

-- Known Well Fed buff aura names (enUS / deDE) and icons for reliable Forever detection.
local WELL_FED_NAMES = {
    ["Well Fed"] = true,
    ["Satt"] = true,
    ["Satt gegessen"] = true,
    ["Well Fed!"] = true,
}

local WELL_FED_ICONS = {
    [136000] = true, -- Spell_Misc_Food (classic Well Fed icon)
    [134062] = true,
}

-- Exclude conjured mage water/food from auto-picking buff food unless explicitly chosen.
local CONJURED_FOOD_WATER_IDS = {
    [5350] = true, [2288] = true, [2136] = true, [3772] = true, [8077] = true, [8078] = true, [8079] = true, [231778] = true,
    [5349] = true, [1113] = true, [1114] = true, [1487] = true, [8075] = true, [8076] = true, [22895] = true,
}

local DEFAULT_FOOD_ICON = 136000

local function GetReagentsDB()
    return ns.db and ns.db.reagents or nil
end

function BuffFood.IsEnabled()
    local rdb = GetReagentsDB()
    return (not rdb) or (rdb.showFoodButton ~= false)
end

function BuffFood.SetEnabled(enabled)
    local rdb = GetReagentsDB()
    if not rdb then
        return
    end
    rdb.showFoodButton = enabled and true or false
    if ns.RequestRefresh then
        ns.RequestRefresh("FOOD_CONFIG")
    end
end

function BuffFood.GetSelectedFoodID()
    local rdb = GetReagentsDB()
    return (rdb and type(rdb.selectedFoodID) == "number" and rdb.selectedFoodID > 0) and rdb.selectedFoodID or nil
end

function BuffFood.SetSelectedFoodID(itemID)
    local rdb = GetReagentsDB()
    if not rdb then
        return
    end
    if type(itemID) == "number" and itemID > 0 then
        rdb.selectedFoodID = itemID
    else
        rdb.selectedFoodID = nil
    end
    if ns.RequestRefresh then
        ns.RequestRefresh("FOOD_CONFIG")
    end
end

-- Scans bags for Food & Drink consumables (classID == 0, subClassID == 5).
function BuffFood.ScanBagFoods(includeConjured)
    local byId = {}
    local list = {}
    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerItemInfo) == "function")
    then
        return list
    end

    local maxBag = NUM_BAG_SLOTS or 4
    for bag = 0, maxBag do
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and type(info) == "table" and type(info.itemID) == "number" then
                    local id = info.itemID
                    if includeConjured or (not CONJURED_FOOD_WATER_IDS[id]) then
                        local okInst, _, _, _, _, iconID, cId, scId = pcall(
                            C_Item and C_Item.GetItemInfoInstant or function() end,
                            id
                        )
                        if okInst and cId == 0 and scId == 5 then
                            local entry = byId[id]
                            if not entry then
                                local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
                                    and ns.ReagentManager.GetItemMeta(id, nil, 20)
                                    or { name = tostring(id), iconID = iconID or DEFAULT_FOOD_ICON, stackSize = 20 }
                                entry = {
                                    itemID = id,
                                    name = meta.name,
                                    iconID = meta.iconID or iconID or DEFAULT_FOOD_ICON,
                                    count = 0,
                                }
                                byId[id] = entry
                                list[#list + 1] = entry
                            end
                            entry.count = entry.count + (info.stackCount or 1)
                        end
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.itemID > b.itemID
    end)

    return list
end

-- Checks player's active buffs (strictly outside combat) for a Well Fed aura.
function BuffFood.GetWellFedState()
    if ns.IsInCombat and ns.IsInCombat() then
        return nil -- preserve previous state during combat
    end
    if not (C_UnitAuras and type(C_UnitAuras.GetBuffDataByIndex) == "function") then
        return { active = false, remaining = 0, expirationTime = 0, duration = 0 }
    end

    local now = (type(GetTime) == "function") and GetTime() or 0
    for idx = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", idx)
        if not ok or not aura then
            break
        end
        if not (ns.IsSecret and ns.IsSecret(aura)) then
            local name = aura.name
            local icon = aura.icon
            local nameOk = (type(name) == "string") and (not (ns.IsSecret and ns.IsSecret(name)))
            local iconOk = (type(icon) == "number") and (not (ns.IsSecret and ns.IsSecret(icon)))
            if (nameOk and WELL_FED_NAMES[name]) or (iconOk and WELL_FED_ICONS[icon]) then
                local exp = (type(aura.expirationTime) == "number" and not (ns.IsSecret and ns.IsSecret(aura.expirationTime)))
                    and aura.expirationTime or 0
                local dur = (type(aura.duration) == "number" and not (ns.IsSecret and ns.IsSecret(aura.duration)))
                    and aura.duration or 0
                local rem = (exp > 0) and math.max(0, exp - now) or math.huge
                return {
                    active = true,
                    name = nameOk and name or L.BUFF_FOOD_WELL_FED,
                    iconID = iconOk and icon or DEFAULT_FOOD_ICON,
                    remaining = rem,
                    expirationTime = exp,
                    duration = dur,
                }
            end
        end
    end

    return { active = false, remaining = 0, expirationTime = 0, duration = 0 }
end

local lastWellFed = { active = false, remaining = 0, expirationTime = 0, duration = 0 }

-- Resolves which food item the Schnucker button should target.
function BuffFood.ResolveActiveFood()
    local selected = BuffFood.GetSelectedFoodID()
    if selected then
        local count = (ns.SpellUtil and ns.SpellUtil.CountItemSafe and ns.SpellUtil.CountItemSafe(selected)) or 0
        local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
            and ns.ReagentManager.GetItemMeta(selected, nil, 20)
            or { name = tostring(selected), iconID = DEFAULT_FOOD_ICON }
        return {
            itemID = selected,
            name = meta.name,
            iconID = meta.iconID or DEFAULT_FOOD_ICON,
            count = count,
            pinned = true,
        }
    end

    -- Check custom supply items tagged as category == "food" first.
    local rdb = GetReagentsDB()
    if rdb and type(rdb.customItems) == "table" then
        for i = 1, #rdb.customItems do
            local ci = rdb.customItems[i]
            if type(ci) == "table" and ci.category == "food" and type(ci.itemID) == "number" then
                local count = (ns.SpellUtil and ns.SpellUtil.CountItemSafe and ns.SpellUtil.CountItemSafe(ci.itemID)) or 0
                if count > 0 then
                    local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
                        and ns.ReagentManager.GetItemMeta(ci.itemID, ci.label, 20)
                        or { name = ci.label or tostring(ci.itemID), iconID = DEFAULT_FOOD_ICON }
                    return {
                        itemID = ci.itemID,
                        name = meta.name,
                        iconID = meta.iconID or DEFAULT_FOOD_ICON,
                        count = count,
                        pinned = false,
                    }
                end
            end
        end
    end

    -- Fallback: first non-conjured food in bags
    local bagFoods = BuffFood.ScanBagFoods(false)
    if #bagFoods > 0 then
        return {
            itemID = bagFoods[1].itemID,
            name = bagFoods[1].name,
            iconID = bagFoods[1].iconID,
            count = bagFoods[1].count,
            pinned = false,
        }
    end

    return nil
end

function BuffFood.GetActionDescriptor(core)
    local enabled = BuffFood.IsEnabled()
    local wf = BuffFood.GetWellFedState()
    if wf then
        lastWellFed = wf
    end

    local food = BuffFood.ResolveActiveFood()
    local visible = enabled and (food ~= nil)
    local C = (core and core.ActionUtil and core.ActionUtil.COLORS) or {
        ok = { 0.45, 0.90, 0.55 },
        warn = { 0.95, 0.78, 0.30 },
        alert = { 0.95, 0.42, 0.42 },
        muted = { 0.72, 0.76, 0.84 },
    }

    local threshold = (core and core.db and core.db.buffRefreshThreshold) or 300
    local borderState = "normal"
    local statusText = L.BUFF_FOOD_NONE
    local statusColor = C.muted
    local timer = nil

    if food then
        if lastWellFed.active then
            local rem = lastWellFed.remaining or 0
            local effThresh = threshold
            if lastWellFed.duration and lastWellFed.duration > 0 then
                effThresh = math.min(threshold, lastWellFed.duration * 0.25)
            end
            if rem ~= math.huge and rem <= effThresh then
                borderState = "warn"
                statusColor = C.warn
                statusText = string.format(L.BUFF_FOOD_EXPIRING, ns.FormatDuration(rem))
            else
                borderState = "ok"
                statusColor = C.ok
                statusText = (rem == math.huge)
                    and L.BUFF_FOOD_WELL_FED
                    or string.format(L.BUFF_FOOD_ACTIVE, ns.FormatDuration(rem))
            end
            if lastWellFed.expirationTime and lastWellFed.expirationTime > 0 then
                timer = {
                    expirationTime = lastWellFed.expirationTime,
                    duration = lastWellFed.duration,
                    keepBadge = true,
                }
            end
        elseif food.count <= 0 then
            borderState = "alert"
            statusColor = C.alert
            statusText = L.BUFF_FOOD_OUT
        else
            borderState = "warn"
            statusColor = C.warn
            statusText = L.BUFF_FOOD_MISSING
        end
    end

    return {
        key = "buffFood",
        globalName = "MajordomoBtnCoreBuffFood",
        section = "supplies",
        sectionTitle = L.SECTION_SUPPLIES,
        label = (food and food.name) or L.LABEL_BUFF_FOOD,
        actionType = "item",
        itemID = (food and food.count > 0) and food.itemID or nil,
        iconTexture = (food and food.iconID) or DEFAULT_FOOD_ICON,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = food and tostring(food.count) or "",
        badgeColor = (food and food.count <= 0) and C.alert or nil,
        timer = timer,
        hasMenu = true,
        onRightClick = function(anchorBtn, hostFrame)
            if not (ns.FlyoutMenu and ns.FlyoutMenu.Toggle) then
                return
            end
            local bagFoods = BuffFood.ScanBagFoods(true)
            local opts = {}
            local curId = BuffFood.GetSelectedFoodID()
            for i = 1, #bagFoods do
                local bf = bagFoods[i]
                opts[#opts + 1] = {
                    itemID = bf.itemID,
                    label = string.format("%s (%d)", bf.name, bf.count),
                    iconTexture = bf.iconID,
                    badge = tostring(bf.count),
                    selected = (curId == bf.itemID),
                    selectOnly = true,
                    foodID = bf.itemID,
                }
            end
            if curId then
                opts[#opts + 1] = {
                    label = L.BUFF_FOOD_AUTO_SELECT,
                    iconTexture = DEFAULT_FOOD_ICON,
                    shortLabel = "AUTO",
                    selected = false,
                    selectOnly = true,
                    foodID = false,
                }
            end
            if #opts > 0 then
                ns.FlyoutMenu.Toggle(anchorBtn, hostFrame, "buffFood", L.MENU_BUFF_FOOD_TITLE, opts, function(opt)
                    if opt.foodID == false then
                        BuffFood.SetSelectedFoodID(nil)
                    elseif type(opt.foodID) == "number" then
                        BuffFood.SetSelectedFoodID(opt.foodID)
                    end
                end)
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_BUFF_FOOD, statusText), statusColor[1], statusColor[2], statusColor[3])
            if food then
                tooltip:AddLine(string.format(L.TIP_FOOD_STOCK, food.name, food.count), 0.85, 0.90, 0.96)
            end
            tooltip:AddLine(L.TIP_FOOD_RIGHTCLICK, 0.65, 0.78, 0.95)
        end,
    }
end
