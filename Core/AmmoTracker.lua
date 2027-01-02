local _, ns = ...
local L = ns.L

local AmmoTracker = {}
ns.AmmoTracker = AmmoTracker

local INVSLOT_AMMO = 0
local INVSLOT_RANGED = 18

-- Weapon subClassIDs (classID == 2)
local WEAPON_SUBCLASS_BOW = 2
local WEAPON_SUBCLASS_GUN = 3
local WEAPON_SUBCLASS_THROWN = 16
local WEAPON_SUBCLASS_CROSSBOW = 18

-- Projectile subClassIDs (classID == 6)
local AMMO_SUBCLASS_ARROW = 2
local AMMO_SUBCLASS_BULLET = 3

-- Container / Quiver subClassIDs (classID == 11) and bagType bitmasks
local CONTAINER_CLASS_QUIVER = 11
local QUIVER_SUBCLASS_ARROW = 2
local QUIVER_SUBCLASS_BULLET = 3
local BAGTYPE_ARROW_QUIVER = 1
local BAGTYPE_BULLET_POUCH = 2

local MAX_AMMO_LIMIT = 4000
local DEFAULT_AMMO_STACK = 200

-- Verified Classic/Forever baseline NPC VENDOR ammo ordered from highest to lowest level.
-- (Crafted ammo like Thorium Headed Arrow 18042 / Thorium Shells 15997 is still auto-tracked
-- whenever equipped, present in bags, or manually pinned, but never forced as a 0-stock vendor default.)
local DEFAULT_ARROWS = {
    { itemID = 11285, minLevel = 40, label = "Jagged Arrow" },
    { itemID = 3030,  minLevel = 25, label = "Razor Arrow" },
    { itemID = 2515,  minLevel = 10, label = "Sharp Arrow" },
    { itemID = 2512,  minLevel = 1,  label = "Rough Arrow" },
}

local DEFAULT_BULLETS = {
    { itemID = 11284, minLevel = 40, label = "Accurate Slugs" },
    { itemID = 3033,  minLevel = 25, label = "Solid Shot" },
    { itemID = 2519,  minLevel = 10, label = "Heavy Shot" },
    { itemID = 2516,  minLevel = 1,  label = "Light Shot" },
}

AmmoTracker.CONST = {
    INVSLOT_AMMO = INVSLOT_AMMO,
    INVSLOT_RANGED = INVSLOT_RANGED,
    AMMO_SUBCLASS_ARROW = AMMO_SUBCLASS_ARROW,
    AMMO_SUBCLASS_BULLET = AMMO_SUBCLASS_BULLET,
    WEAPON_SUBCLASS_THROWN = WEAPON_SUBCLASS_THROWN,
    MAX_AMMO_LIMIT = MAX_AMMO_LIMIT,
}

local function GetReagentsDB()
    return ns.db and ns.db.reagents or nil
end

local function GetItemClassInstant(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return nil, nil, nil
    end
    if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local ok, _, _, _, equipLoc, iconID, classID, subClassID = pcall(C_Item.GetItemInfoInstant, itemID)
        if ok then
            return classID, subClassID, iconID, equipLoc
        end
    end
    return nil, nil, nil, nil
end

local function GetAmmoTypeForRangedWeapon(itemID)
    local classID, subClassID = GetItemClassInstant(itemID)
    if classID ~= 2 then
        return nil
    end
    if subClassID == WEAPON_SUBCLASS_BOW or subClassID == WEAPON_SUBCLASS_CROSSBOW then
        return "arrows", AMMO_SUBCLASS_ARROW
    end
    if subClassID == WEAPON_SUBCLASS_GUN then
        return "bullets", AMMO_SUBCLASS_BULLET
    end
    if subClassID == WEAPON_SUBCLASS_THROWN then
        return "thrown", nil
    end
    return nil
end

local function BitMaskHas(mask, bitVal)
    if type(mask) ~= "number" or mask <= 0 then
        return false
    end
    if type(bit) == "table" and type(bit.band) == "function" then
        return bit.band(mask, bitVal) ~= 0
    end
    return (math.floor(mask / bitVal) % 2) == 1
end

-- Inspects backpack + equipped bags to separate normal slots from arrow quivers & ammo pouches.
function AmmoTracker.GetBagSlotSummary()
    local summary = {
        normalFree = 0,
        arrowQuiverSlots = 0,
        arrowQuiverFree = 0,
        bulletPouchSlots = 0,
        bulletPouchFree = 0,
        hasDetailedInfo = false,
    }

    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerNumFreeSlots) == "function")
    then
        return summary
    end

    local maxBag = NUM_BAG_SLOTS or 4
    for bag = 0, maxBag do
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        local okF, freeSlots, bagType = pcall(C_Container.GetContainerNumFreeSlots, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 and okF and type(freeSlots) == "number" then
            summary.hasDetailedInfo = true
            local isArrowQuiver = BitMaskHas(bagType, BAGTYPE_ARROW_QUIVER)
            local isBulletPouch = BitMaskHas(bagType, BAGTYPE_BULLET_POUCH)

            -- Secondary fallback via equipped bag item class/subClass (for mocks or special quivers).
            if (not isArrowQuiver) and (not isBulletPouch) and bag > 0
                and C_Container.ContainerIDToInventoryID and type(GetInventoryItemID) == "function"
            then
                local okInv, invSlot = pcall(C_Container.ContainerIDToInventoryID, bag)
                if okInv and invSlot then
                    local okId, bagItemID = pcall(GetInventoryItemID, "player", invSlot)
                    if okId and type(bagItemID) == "number" then
                        local cId, scId = GetItemClassInstant(bagItemID)
                        if cId == CONTAINER_CLASS_QUIVER then
                            if scId == QUIVER_SUBCLASS_ARROW then
                                isArrowQuiver = true
                            elseif scId == QUIVER_SUBCLASS_BULLET then
                                isBulletPouch = true
                            end
                        end
                    end
                end
            end

            if isArrowQuiver then
                summary.arrowQuiverSlots = summary.arrowQuiverSlots + numSlots
                summary.arrowQuiverFree = summary.arrowQuiverFree + math.max(0, freeSlots)
            elseif isBulletPouch then
                summary.bulletPouchSlots = summary.bulletPouchSlots + numSlots
                summary.bulletPouchFree = summary.bulletPouchFree + math.max(0, freeSlots)
            elseif (bagType == nil) or (bagType == 0) then
                summary.normalFree = summary.normalFree + math.max(0, freeSlots)
            end
        end
    end

    return summary
end

-- Returns free bag slots usable by a specific itemID (quivers for arrows, pouches for bullets, normal bags for others).
function AmmoTracker.GetFreeSlotsForItem(itemID)
    local summary = AmmoTracker.GetBagSlotSummary()
    if not summary.hasDetailedInfo then
        return nil -- caller falls back to CalculateTotalNumberOfFreeBagSlots
    end
    local classID, subClassID = GetItemClassInstant(itemID)
    if classID == 6 and subClassID == AMMO_SUBCLASS_ARROW then
        return summary.arrowQuiverFree + summary.normalFree
    end
    if classID == 6 and subClassID == AMMO_SUBCLASS_BULLET then
        return summary.bulletPouchFree + summary.normalFree
    end
    return summary.normalFree
end

-- Scans bags for all projectile items of a given subClassID (2=arrows, 3=bullets) or all projectiles when nil.
function AmmoTracker.ScanBagAmmo(filterSubClass)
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
                    local cId, scId, iconID = GetItemClassInstant(info.itemID)
                    if cId == 6 and ((not filterSubClass) or scId == filterSubClass) then
                        local entry = byId[info.itemID]
                        if not entry then
                            local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
                                and ns.ReagentManager.GetItemMeta(info.itemID, nil, DEFAULT_AMMO_STACK)
                                or { name = tostring(info.itemID), iconID = iconID or 134400, stackSize = DEFAULT_AMMO_STACK }
                            local reqLevel = 0
                            if C_Item and type(C_Item.GetItemInfo) == "function" then
                                local okReq, _, _, _, _, itemMinLevel = pcall(C_Item.GetItemInfo, info.itemID)
                                if okReq and type(itemMinLevel) == "number" then
                                    reqLevel = itemMinLevel
                                end
                            end
                            entry = {
                                itemID = info.itemID,
                                subClassID = scId,
                                name = meta.name,
                                iconID = meta.iconID or iconID or 134400,
                                stackSize = meta.stackSize or DEFAULT_AMMO_STACK,
                                reqLevel = reqLevel,
                                count = 0,
                            }
                            byId[info.itemID] = entry
                            list[#list + 1] = entry
                        end
                        entry.count = entry.count + (info.stackCount or 1)
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.reqLevel ~= b.reqLevel then
            return a.reqLevel > b.reqLevel
        end
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.itemID > b.itemID
    end)

    return list
end

-- Scans bags for spare Thrown weapons (classID == 2, subClassID == 16).
-- Empirically verified in WoW Forever 1.60.1 (Build 71619): Thrown weapons have maxStack=1
-- and use durability (e.g. 184/200) rather than consumable stacks.
function AmmoTracker.ScanBagThrown()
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
                    local cId, scId, iconID = GetItemClassInstant(info.itemID)
                    if cId == 2 and scId == WEAPON_SUBCLASS_THROWN then
                        local entry = byId[info.itemID]
                        if not entry then
                            local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
                                and ns.ReagentManager.GetItemMeta(info.itemID, nil, 1)
                                or { name = tostring(info.itemID), iconID = iconID or 132324, stackSize = 1 }
                            local reqLevel = 0
                            if C_Item and type(C_Item.GetItemInfo) == "function" then
                                local okReq, _, _, _, _, itemMinLevel = pcall(C_Item.GetItemInfo, info.itemID)
                                if okReq and type(itemMinLevel) == "number" then
                                    reqLevel = itemMinLevel
                                end
                            end
                            entry = {
                                itemID = info.itemID,
                                subClassID = scId,
                                name = meta.name,
                                iconID = meta.iconID or iconID or 132324,
                                reqLevel = reqLevel,
                                count = 0,
                            }
                            byId[info.itemID] = entry
                            list[#list + 1] = entry
                        end
                        entry.count = entry.count + (info.stackCount or 1)
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.reqLevel ~= b.reqLevel then
            return a.reqLevel > b.reqLevel
        end
        return a.itemID > b.itemID
    end)

    return list
end

function AmmoTracker.EquipThrownItem(itemID)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    if C_Item and type(C_Item.EquipItemByName) == "function" then
        pcall(C_Item.EquipItemByName, itemID)
        return true
    elseif type(EquipItemByName) == "function" then
        pcall(EquipItemByName, itemID)
        return true
    end
    return false
end

local function PickDefaultAmmoForLevel(kind)
    local level = (type(UnitLevel) == "function" and UnitLevel("player")) or 60
    local tableRef = (kind == "bullets") and DEFAULT_BULLETS or DEFAULT_ARROWS
    for i = 1, #tableRef do
        if level >= tableRef[i].minLevel then
            return tableRef[i].itemID, tableRef[i].label
        end
    end
    local fallback = tableRef[#tableRef]
    return fallback.itemID, fallback.label
end

-- Detects equipped ranged weapon and (when ammoTrackBoth is enabled) alternate ranged weapons in bags.
function AmmoTracker.DetectRangedNeeds()
    local needs = {
        arrows = false,
        bullets = false,
        thrownItemID = nil,
        primaryKind = nil, -- "arrows" | "bullets" | "thrown" | nil
        equippedRangedID = nil,
        equippedAmmoID = nil,
        equippedAmmoCount = 0,
    }

    if type(GetInventoryItemID) == "function" then
        local okR, rangedID = pcall(GetInventoryItemID, "player", INVSLOT_RANGED)
        if okR and type(rangedID) == "number" then
            needs.equippedRangedID = rangedID
            local kind = GetAmmoTypeForRangedWeapon(rangedID)
            needs.primaryKind = kind
            if kind == "arrows" then
                needs.arrows = true
            elseif kind == "bullets" then
                needs.bullets = true
            elseif kind == "thrown" then
                needs.thrownItemID = rangedID
            end
        end

        local okA, ammoID = pcall(GetInventoryItemID, "player", INVSLOT_AMMO)
        if okA and type(ammoID) == "number" then
            needs.equippedAmmoID = ammoID
        end
    end

    if needs.equippedAmmoID then
        if type(GetInventoryItemCount) == "function" then
            local okCnt, cnt = pcall(GetInventoryItemCount, "player", INVSLOT_AMMO)
            if okCnt and type(cnt) == "number" and not (ns.IsSecret and ns.IsSecret(cnt)) then
                needs.equippedAmmoCount = cnt
            end
        end
    end

    local rdb = GetReagentsDB()
    if rdb and rdb.ammoTrackBoth and C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo then
        local maxBag = NUM_BAG_SLOTS or 4
        for bag = 0, maxBag do
            local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
            if okS and type(numSlots) == "number" and numSlots > 0 then
                for slot = 1, numSlots do
                    local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                    if okI and type(info) == "table" and type(info.itemID) == "number" then
                        local kind = GetAmmoTypeForRangedWeapon(info.itemID)
                        if kind == "arrows" then
                            needs.arrows = true
                        elseif kind == "bullets" then
                            needs.bullets = true
                        end
                    end
                end
            end
        end
    end

    -- Manual pins always activate tracking for that ammo kind even if weapon is currently unequipped.
    if rdb then
        if type(rdb.ammoManualArrows) == "number" and rdb.ammoManualArrows > 0 then
            needs.arrows = true
        end
        if type(rdb.ammoManualBullets) == "number" and rdb.ammoManualBullets > 0 then
            needs.bullets = true
        end
    end

    return needs
end

function AmmoTracker.ResolveAmmoItem(kind, needs)
    needs = needs or AmmoTracker.DetectRangedNeeds()
    local rdb = GetReagentsDB()
    local subClass = (kind == "bullets") and AMMO_SUBCLASS_BULLET or AMMO_SUBCLASS_ARROW

    -- 1. Explicit manual pin (use explicit if/else: Lua `a and b or c` falls through to c when b is nil!)
    local manualID = nil
    if rdb then
        if kind == "bullets" then
            manualID = rdb.ammoManualBullets
        else
            manualID = rdb.ammoManualArrows
        end
    end
    if type(manualID) == "number" and manualID > 0 then
        local cId, scId = GetItemClassInstant(manualID)
        if (not cId) or (cId == 6 and scId == subClass) then
            return manualID, nil, true
        end
    end

    -- 2. Currently equipped ammo in INVSLOT_AMMO if it matches the requested kind
    if type(needs.equippedAmmoID) == "number" and needs.equippedAmmoID > 0 then
        local cId, scId = GetItemClassInstant(needs.equippedAmmoID)
        if cId == 6 and scId == subClass then
            return needs.equippedAmmoID, nil, false
        end
    end

    -- 3. Highest-level matching ammo already in bags
    local inBags = AmmoTracker.ScanBagAmmo(subClass)
    if #inBags > 0 then
        return inBags[1].itemID, inBags[1].name, false
    end

    -- 4. Level-appropriate default suggestion
    local defID, defLabel = PickDefaultAmmoForLevel(kind)
    return defID, defLabel, false
end

local function ComputeDefaultAmmoTargets(kind, stackSize)
    local stack = (type(stackSize) == "number" and stackSize > 0) and stackSize or DEFAULT_AMMO_STACK
    local bags = AmmoTracker.GetBagSlotSummary()
    local quiverSlots = (kind == "bullets") and bags.bulletPouchSlots or bags.arrowQuiverSlots

    local classFile = nil
    if type(UnitClass) == "function" then
        local _, cf = UnitClass("player")
        classFile = cf
    end
    if quiverSlots > 0 then
        local target = math.min(MAX_AMMO_LIMIT, quiverSlots * stack)
        local low = math.max(stack, math.floor((target * 0.25) / stack + 0.5) * stack)
        return low, target
    end
    if classFile == "HUNTER" then
        return stack * 2, math.min(MAX_AMMO_LIMIT, stack * 8)
    end
    return math.max(40, math.floor(stack * 0.2)), stack
end

-- Returns ReagentManager-compatible specs for active ammo needs.
function AmmoTracker.GetSpecs()
    local rdb = GetReagentsDB()
    if rdb and rdb.ammoEnabled == false then
        return {}
    end

    local needs = AmmoTracker.DetectRangedNeeds()
    local specs = {}

    local function PushAmmoKind(kind, subClass)
        local itemID, fallbackLabel, isManual = AmmoTracker.ResolveAmmoItem(kind, needs)
        if not itemID then
            return
        end
        local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
            and ns.ReagentManager.GetItemMeta(itemID, fallbackLabel, DEFAULT_AMMO_STACK)
            or { name = fallbackLabel or tostring(itemID), stackSize = DEFAULT_AMMO_STACK }
        local stackSize = meta.stackSize or DEFAULT_AMMO_STACK
        local defLow, defTarget = ComputeDefaultAmmoTargets(kind, stackSize)
        specs[#specs + 1] = {
            itemID = itemID,
            label = meta.name,
            stackSize = stackSize,
            defaultLow = defLow,
            defaultTarget = defTarget,
            maxLimit = MAX_AMMO_LIMIT,
            learned = true,
            source = "ammo",
            ammoKind = kind,
            ammoSubClass = subClass,
            isManualPin = isManual,
        }
    end

    if needs.arrows then
        PushAmmoKind("arrows", AMMO_SUBCLASS_ARROW)
    end
    if needs.bullets then
        PushAmmoKind("bullets", AMMO_SUBCLASS_BULLET)
    end

    return specs
end

function AmmoTracker.SetManualPin(kind, itemID)
    local rdb = GetReagentsDB()
    if not rdb then
        return
    end
    local key = (kind == "bullets") and "ammoManualBullets" or "ammoManualArrows"
    if type(itemID) == "number" and itemID > 0 then
        rdb[key] = itemID
    else
        rdb[key] = nil
    end
    if ns.RequestRefresh then
        ns.RequestRefresh("REAGENT_CONFIG")
    end
end

function AmmoTracker.EquipAmmoItem(itemID)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    if type(GetInventoryItemID) == "function" then
        local okCur, curID = pcall(GetInventoryItemID, "player", INVSLOT_AMMO)
        if okCur and curID == itemID then
            return true
        end
    end

    -- Check if the ammo stack is temporarily locked mid-equipment-swap; if every stack is locked,
    -- return false so the caller's retry timer tries again once unlocked.
    if C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerItemInfo) == "function"
    then
        local foundAny, foundUnlocked = false, false
        local maxBag = NUM_BAG_SLOTS or 4
        for bag = 0, maxBag do
            local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
            if okS and type(numSlots) == "number" and numSlots > 0 then
                for slot = 1, numSlots do
                    local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                    if okI and type(info) == "table" and info.itemID == itemID then
                        foundAny = true
                        if not info.isLocked then
                            foundUnlocked = true
                            break
                        end
                    end
                end
            end
            if foundUnlocked then break end
        end
        if foundAny and not foundUnlocked then
            return false
        end
    end

    -- Empirically verified on WoW Forever: C_Item.EquipItemByName(itemID) equips arrows & bullets into INVSLOT_AMMO.
    if C_Item and type(C_Item.EquipItemByName) == "function" then
        pcall(C_Item.EquipItemByName, itemID)
        return true
    elseif type(EquipItemByName) == "function" then
        pcall(EquipItemByName, itemID)
        return true
    end
    return false
end

-- Returns a concise snapshot for class action buttons (Warrior / Hunter / Rogue).
function AmmoTracker.GetPrimaryStatus()
    local needs = AmmoTracker.DetectRangedNeeds()
    local kind = needs.primaryKind

    if kind == "thrown" and type(needs.thrownItemID) == "number" and needs.thrownItemID > 0 then
        local itemID = needs.thrownItemID
        local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
            and ns.ReagentManager.GetItemMeta(itemID, nil, 1)
            or { name = tostring(itemID), iconID = 132324, stackSize = 1 }
        local curDur, maxDur = nil, nil
        if type(GetInventoryItemDurability) == "function" then
            local okD, cur, maxVal = pcall(GetInventoryItemDurability, INVSLOT_RANGED)
            if okD and type(cur) == "number" and type(maxVal) == "number" and maxVal > 0
                and not (ns.IsSecret and (ns.IsSecret(cur) or ns.IsSecret(maxVal)))
            then
                curDur = cur
                maxDur = maxVal
            end
        end
        local count = curDur or 1
        local maxCount = maxDur or 0
        local low = (maxCount > 0) and math.max(15, math.floor((maxCount * 0.20) + 0.5)) or 0
        local st, bs = "ok", "normal"
        local rdb = GetReagentsDB()
        local visualEnabled = (not rdb) or (rdb.warnVisual ~= false)
        if visualEnabled and maxCount > 0 then
            if count <= 0 then
                st = "empty"
                bs = "alert"
            elseif count <= low then
                st = "low"
                bs = "warn"
            else
                st = "ok"
                bs = "ok"
            end
        end
        return {
            kind = "thrown",
            isDurability = true,
            subClassID = WEAPON_SUBCLASS_THROWN,
            itemID = itemID,
            name = meta.name,
            iconID = meta.iconID or 132324,
            stackSize = 1,
            count = count,
            maxCount = maxCount,
            low = low,
            state = st,
            borderState = bs,
            isManualPin = false,
            isEquipped = true,
        }
    end

    if kind ~= "arrows" and kind ~= "bullets" then
        if needs.arrows then
            kind = "arrows"
        elseif needs.bullets then
            kind = "bullets"
        else
            return nil
        end
    end
    local subClass = (kind == "bullets") and AMMO_SUBCLASS_BULLET or AMMO_SUBCLASS_ARROW
    local itemID, fallbackLabel, isManual = AmmoTracker.ResolveAmmoItem(kind, needs)
    local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
        and ns.ReagentManager.GetItemMeta(itemID, fallbackLabel, DEFAULT_AMMO_STACK)
        or { name = fallbackLabel or tostring(itemID), iconID = 132382, stackSize = DEFAULT_AMMO_STACK }
    local count = (ns.SpellUtil and ns.SpellUtil.CountItemSafe and ns.SpellUtil.CountItemSafe(itemID)) or 0
    if ns.IsInCombat and ns.IsInCombat() and needs.equippedAmmoID == itemID and type(needs.equippedAmmoCount) == "number" then
        count = needs.equippedAmmoCount
    end
    local defLow, defTarget = ComputeDefaultAmmoTargets(kind, meta.stackSize)
    local vis = ns.ReagentManager and ns.ReagentManager.GetVisualState
        and ns.ReagentManager.GetVisualState(itemID, defLow)
        or { state = (count <= 0 and "empty" or (count < defLow and "low" or "ok")), borderState = "normal", low = defLow }

    -- Detect ammo slot mismatch (bow/crossbow vs bullets or empty ammo slot while matching ammo is needed).
    local ammoMismatch = false
    if needs.primaryKind == "arrows" or needs.primaryKind == "bullets" then
        if type(needs.equippedAmmoID) ~= "number" or needs.equippedAmmoID <= 0 then
            ammoMismatch = true
        else
            local eqClass, eqSub = GetItemClassInstant(needs.equippedAmmoID)
            if eqClass ~= 6 or eqSub ~= subClass then
                ammoMismatch = true
            end
        end
    end

    -- Detect quiver / ammo pouch capacity & mismatch (e.g. quiver equipped while holding a gun).
    local bags = AmmoTracker.GetBagSlotSummary()
    local quiverSlots = (kind == "bullets") and bags.bulletPouchSlots or bags.arrowQuiverSlots
    local quiverFree = (kind == "bullets") and bags.bulletPouchFree or bags.arrowQuiverFree
    local otherContainerSlots = (kind == "bullets") and bags.arrowQuiverSlots or bags.bulletPouchSlots
    local quiverUsed = math.max(0, quiverSlots - quiverFree)
    local quiverMismatch = (needs.primaryKind == "arrows" or needs.primaryKind == "bullets")
        and (quiverSlots == 0) and (otherContainerSlots > 0)

    local st = vis.state
    local bs = vis.borderState
    if ammoMismatch and count > 0 then
        st = "mismatch"
        bs = "alert"
    end

    return {
        kind = kind,
        subClassID = subClass,
        itemID = itemID,
        name = meta.name,
        iconID = meta.iconID,
        stackSize = meta.stackSize,
        count = count,
        low = vis.low or defLow,
        defaultTarget = defTarget,
        state = st,
        borderState = bs,
        color = vis.color,
        isManualPin = isManual,
        equippedAmmoID = needs.equippedAmmoID,
        isEquipped = (needs.equippedAmmoID == itemID),
        ammoMismatch = ammoMismatch,
        quiverSlots = quiverSlots,
        quiverFree = quiverFree,
        quiverUsed = quiverUsed,
        quiverMismatch = quiverMismatch,
    }
end

-- Returns Ready-Check issues for ammo slot mismatches & quiver/pouch mismatches.
function AmmoTracker.GetReadyCheckIssues(_, opts)
    opts = opts or {}
    local ammo = opts.ammo or AmmoTracker.GetPrimaryStatus()
    local issues = {}
    if not ammo or ammo.kind == "thrown" then
        return issues
    end
    if ammo.ammoMismatch and (ammo.count or 0) > 0 then
        issues[#issues + 1] = {
            key = "ammo:mismatch",
            text = L.AMMO_RC_NOT_EQUIPPED,
            severity = "alert",
            iconID = ammo.iconID or 132382,
        }
    end
    if opts.checkQuiver and ammo.quiverMismatch then
        issues[#issues + 1] = {
            key = "ammo:quiver_mismatch",
            text = (ammo.kind == "bullets") and L.AMMO_RC_WRONG_POUCH or L.AMMO_RC_WRONG_QUIVER,
            severity = "warn",
            iconID = ammo.iconID or 132382,
        }
    end
    return issues
end

-- Shared action descriptor builder for Warrior, Rogue and Hunter.
-- opts: { globalName = string, ammo = table|nil, section = string|nil, showQuiverInfo = bool|nil }
function AmmoTracker.BuildActionDescriptor(core, opts)
    opts = opts or {}
    local C = (core and core.ActionUtil and core.ActionUtil.COLORS) or {
        ok = { 0.45, 0.90, 0.55 },
        warn = { 0.95, 0.78, 0.30 },
        alert = { 0.95, 0.42, 0.42 },
        muted = { 0.72, 0.76, 0.84 },
    }
    local ammo = opts.ammo
    if ammo == nil and opts.useLiveFallback ~= false then
        ammo = AmmoTracker.GetPrimaryStatus()
    end
    local visible = (ammo ~= nil)
    local isThrown = (ammo and ammo.kind == "thrown") and true or false
    local defaultAmmoIcon = 132382
    local defaultThrownIcon = 132324
    local throwSpellID = 2764

    local borderState, statusText, statusColor = "normal", L.LABEL_NONE, C.muted
    local badge, badgeColor = "", nil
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
            if ammo.state == "mismatch" then
                statusColor = C.alert
                statusText = L.AMMO_NOT_EQUIPPED
                badgeColor = C.alert
                badge = "!"
            elseif ammo.state == "empty" then
                statusColor = C.alert
                statusText = L.WARRIOR_AMMO_EMPTY
                badgeColor = C.alert
                badge = tostring(ammo.count)
            elseif ammo.state == "low" then
                statusColor = C.warn
                statusText = string.format(L.WARRIOR_AMMO_LOW, ammo.count)
                badgeColor = C.warn
                badge = tostring(ammo.count)
            else
                statusColor = C.ok
                statusText = string.format(L.WARRIOR_AMMO_OK, ammo.count)
                badge = tostring(ammo.count)
            end
            if ammo.quiverMismatch and (borderState == "normal" or borderState == "ok") then
                borderState = "warn"
            end
        end
    end

    local options = {}
    if ammo and isThrown then
        local bagThrown = AmmoTracker.ScanBagThrown()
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
    elseif ammo then
        local bagAmmo = AmmoTracker.ScanBagAmmo(ammo.subClassID)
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
                iconTexture = defaultAmmoIcon,
                shortLabel = "AUTO",
                selectOnly = true,
                ammoItemID = false,
                ammoKind = ammo.kind,
            }
        end
    end

    return {
        key = "ammo",
        globalName = opts.globalName or "MajordomoBtnCoreAmmo",
        section = opts.section or "utility",
        label = (ammo and ammo.name) or (isThrown and L.LABEL_THROWN or L.LABEL_AMMO),
        actionType = isThrown and "spell" or "item",
        spellID = isThrown and throwSpellID or nil,
        itemID = (not isThrown and ammo and (ammo.count or 0) > 0) and ammo.itemID or nil,
        iconTexture = (ammo and ammo.iconID) or (isThrown and defaultThrownIcon or defaultAmmoIcon),
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        options = (#options > 0) and options or nil,
        menuTitle = isThrown and L.MENU_THROWN_SELECT or L.MENU_AMMO_SELECT,
        onSelectOption = function(opt)
            if type(opt.thrownItemID) == "number" then
                AmmoTracker.EquipThrownItem(opt.thrownItemID)
            elseif opt.ammoKind then
                if opt.ammoItemID == false then
                    AmmoTracker.SetManualPin(opt.ammoKind, nil)
                elseif type(opt.ammoItemID) == "number" then
                    AmmoTracker.SetManualPin(opt.ammoKind, opt.ammoItemID)
                    AmmoTracker.EquipAmmoItem(opt.ammoItemID)
                end
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", isThrown and L.LABEL_THROWN or L.LABEL_AMMO, statusText), statusColor[1], statusColor[2], statusColor[3])
            if ammo and (not isThrown) then
                if ammo.ammoMismatch and (ammo.count or 0) > 0 then
                    tooltip:AddLine(L.TIP_AMMO_CLICK_EQUIP, C.alert[1], C.alert[2], C.alert[3])
                end
                if ammo.quiverMismatch then
                    local warnMsg = (ammo.kind == "bullets") and L.AMMO_RC_WRONG_POUCH or L.AMMO_RC_WRONG_QUIVER
                    tooltip:AddLine(warnMsg, C.warn[1], C.warn[2], C.warn[3])
                elseif (opts.showQuiverInfo or (ammo.quiverSlots or 0) > 0) and (ammo.quiverSlots or 0) > 0 then
                    local bagLbl = (ammo.kind == "bullets") and L.LABEL_AMMO_POUCH or L.LABEL_QUIVER
                    tooltip:AddLine(string.format(L.TIP_QUIVER_SLOTS, bagLbl, ammo.quiverUsed or 0, ammo.quiverSlots or 0), 0.78, 0.88, 1.0)
                end
                tooltip:AddLine(L.TIP_AMMO_RIGHTCLICK, 0.65, 0.78, 0.95)
            elseif isThrown then
                tooltip:AddLine(L.TIP_THROWN_REPAIR, 0.65, 0.78, 0.95)
            end
        end,
    }
end
