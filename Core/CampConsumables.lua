local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Core Camp & Utility Consumables (Out-of-Combat Items for All Classes)
-- =============================================================================
-- Collects useful non-combat consumables from player bags:
--   - Forever Campfire Kits & camp features / misc "Other" consumables (class=0, subClass=8)
--     excluding weapon stones/oils/lures handled by Core/WeaponEnhancement.lua
--   - Elixirs (class=0, subClass=2) & Flasks (class=0, subClass=3)
--   - Scrolls (class=0, subClass=4)
-- Deliberately excludes combat potions (subClass=1), bandages (subClass=7) and
-- food/drink (subClass=5, handled by Core/BuffFood.lua).
-- Uses SecureActionButtonTemplate type1="item" WITHOUT target-slot.
-- =============================================================================

local CampConsumables = {}
ns.CampConsumables = CampConsumables

local DEFAULT_CAMP_ICON = 135805 -- Campfire / fire icon fallback

-- Consumable subClassIDs (classID == 0) accepted into the Camp & Utility flyout.
local UTILITY_SUBCLASSES = {
    [2] = { group = "elixir", priority = 20 }, -- Elixir
    [3] = { group = "flask",  priority = 30 }, -- Flask
    [4] = { group = "scroll", priority = 15 }, -- Scroll
    [8] = { group = "camp",   priority = 25 }, -- Other (Campfire Kits, Camp features, misc)
}

local function GetReagentsDB()
    return ns.db and ns.db.reagents or nil
end

function CampConsumables.IsEnabled()
    local rdb = GetReagentsDB()
    return (not rdb) or (rdb.showCampButton ~= false)
end

function CampConsumables.SetEnabled(enabled)
    local rdb = GetReagentsDB()
    if not rdb then
        return
    end
    rdb.showCampButton = enabled and true or false
    if ns.RequestRefresh then
        ns.RequestRefresh("CAMP_CONFIG")
    end
end

function CampConsumables.GetSelectedItemID()
    local rdb = GetReagentsDB()
    return (rdb and type(rdb.selectedCampItemID) == "number" and rdb.selectedCampItemID > 0)
        and rdb.selectedCampItemID or nil
end

function CampConsumables.SetSelectedItemID(itemID)
    local rdb = GetReagentsDB()
    if not rdb then
        return
    end
    if type(itemID) == "number" and itemID > 0 then
        rdb.selectedCampItemID = itemID
    else
        rdb.selectedCampItemID = nil
    end
    if ns.RequestRefresh then
        ns.RequestRefresh("CAMP_CONFIG")
    end
end

function CampConsumables.ScanBagItems()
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
                    local okInst, _, _, _, _, iconID, cId, scId = pcall(
                        C_Item and C_Item.GetItemInfoInstant or function() end,
                        id
                    )
                    local subMeta = (okInst and cId == 0) and UTILITY_SUBCLASSES[scId] or nil
                    if subMeta then
                        -- Exclude sharpening stones / weightstones / weapon oils / fishing lures
                        -- which belong to Core/WeaponEnhancement.lua.
                        local isWeaponEnh = (scId == 8)
                            and ns.WeaponEnhancement
                            and type(ns.WeaponEnhancement.IsWeaponEnhancementItem) == "function"
                            and ns.WeaponEnhancement.IsWeaponEnhancementItem(id)
                        if not isWeaponEnh then
                            local entry = byId[id]
                            if not entry then
                                local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
                                    and ns.ReagentManager.GetItemMeta(id, nil, 20)
                                    or { name = tostring(id), iconID = iconID or DEFAULT_CAMP_ICON, stackSize = 20 }
                                -- Double-check with resolved name once available
                                local nameWeaponEnh = (scId == 8)
                                    and ns.WeaponEnhancement
                                    and type(ns.WeaponEnhancement.IsWeaponEnhancementItem) == "function"
                                    and ns.WeaponEnhancement.IsWeaponEnhancementItem(id, meta.name)
                                if not nameWeaponEnh then
                                    entry = {
                                        itemID = id,
                                        name = meta.name,
                                        iconID = meta.iconID or iconID or DEFAULT_CAMP_ICON,
                                        group = subMeta.group,
                                        priority = subMeta.priority,
                                        count = 0,
                                    }
                                    byId[id] = entry
                                    list[#list + 1] = entry
                                end
                            end
                            if entry then
                                entry.count = entry.count + (info.stackCount or 1)
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.priority ~= b.priority then
            return a.priority > b.priority
        end
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.itemID > b.itemID
    end)

    return list
end

function CampConsumables.GetActionDescriptor(core)
    core = core or ns
    local C = (core.ActionUtil and core.ActionUtil.COLORS) or {
        normal = { 0.78, 0.86, 0.96 },
        muted = { 0.72, 0.76, 0.84 },
        alert = { 0.95, 0.42, 0.42 },
    }

    local bagItems = CampConsumables.ScanBagItems()
    local selectedID = CampConsumables.GetSelectedItemID()
    local chosen = nil

    if selectedID then
        for i = 1, #bagItems do
            if bagItems[i].itemID == selectedID then
                chosen = bagItems[i]
                break
            end
        end
        if not chosen then
            local meta = core.ReagentManager and core.ReagentManager.GetItemMeta
                and core.ReagentManager.GetItemMeta(selectedID, nil, 20)
                or { name = tostring(selectedID), iconID = DEFAULT_CAMP_ICON }
            chosen = {
                itemID = selectedID,
                name = meta.name,
                iconID = meta.iconID or DEFAULT_CAMP_ICON,
                count = 0,
            }
        end
    elseif #bagItems > 0 then
        chosen = bagItems[1]
    end

    local enabled = CampConsumables.IsEnabled()
    local visible = enabled and (chosen ~= nil)

    local borderState = "normal"
    local statusText = L.CAMP_NONE
    local statusColor = C.muted
    local badge = ""
    local badgeColor = nil

    if chosen then
        badge = tostring(chosen.count or 0)
        if (chosen.count or 0) <= 0 then
            borderState = "alert"
            statusText = L.CAMP_OUT
            statusColor = C.alert
            badgeColor = C.alert
        else
            borderState = "normal"
            statusText = string.format(L.LABEL_BAG_COUNT, chosen.count)
            statusColor = C.normal
        end
    end

    local options = {}
    for i = 1, #bagItems do
        local it = bagItems[i]
        options[#options + 1] = {
            key = "camp_" .. tostring(it.itemID),
            itemID = it.itemID,
            iconTexture = it.iconID,
            label = string.format("%s (%d)", it.name, it.count),
            badge = tostring(it.count),
            selected = (chosen and chosen.itemID == it.itemID) and true or false,
            campItemID = it.itemID,
        }
    end
    if selectedID then
        options[#options + 1] = {
            key = "camp_auto",
            label = L.BUFF_FOOD_AUTO_SELECT,
            iconTexture = DEFAULT_CAMP_ICON,
            shortLabel = "AUTO",
            selectOnly = true,
            campItemID = false,
        }
    end

    return {
        key = "campConsumables",
        globalName = "MajordomoBtnCoreCamp",
        section = "supplies",
        sectionTitle = L.SECTION_SUPPLIES,
        label = (chosen and chosen.name) or L.LABEL_CAMP_SUPPLIES,
        actionType = "item",
        itemID = (chosen and (chosen.count or 0) > 0) and chosen.itemID or nil,
        targetSlot = nil, -- strictly plain item use, never weapon-targeted
        iconTexture = (chosen and chosen.iconID) or DEFAULT_CAMP_ICON,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        options = (#options > 0) and options or nil,
        menuTitle = L.MENU_CAMP_SUPPLIES,
        onSelectOption = function(opt)
            if opt.campItemID == false then
                CampConsumables.SetSelectedItemID(nil)
            elseif type(opt.campItemID) == "number" then
                CampConsumables.SetSelectedItemID(opt.campItemID)
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_CAMP_SUPPLIES, statusText), statusColor[1], statusColor[2], statusColor[3])
            if #bagItems > 0 then
                tooltip:AddLine(L.TIP_CAMP_RIGHTCLICK, 0.65, 0.78, 0.95)
            end
        end,
    }
end

function CampConsumables.HandleSlashCommand(arg)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))
    if sub == "auto" or sub == "reset" then
        CampConsumables.SetSelectedItemID(nil)
        ns.Print(L.BUFF_FOOD_AUTO_SELECT)
        return
    end
    local nextState = not CampConsumables.IsEnabled()
    CampConsumables.SetEnabled(nextState)
    ns.Print(nextState and L.CAMP_BTN_ON or L.CAMP_BTN_OFF)
end
