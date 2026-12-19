local _, ns = ...

local SpellUtil = {}
ns.SpellUtil = SpellUtil

local FALLBACK_ICON_ID = 134400 -- Classic question mark icon FileID

function SpellUtil.IsSpellKnownSafe(spellID)
    if type(spellID) ~= "number" or type(IsSpellKnown) ~= "function" then
        return false
    end
    local ok, known = pcall(IsSpellKnown, spellID)
    return ok and known and true or false
end

-- Iterates from highest rank downwards and returns the highest known entry.
function SpellUtil.GetHighestKnownSpell(spellList)
    if type(spellList) ~= "table" then
        return nil
    end
    for i = #spellList, 1, -1 do
        local entry = spellList[i]
        local id = type(entry) == "table" and entry.spellID or entry
        if SpellUtil.IsSpellKnownSafe(id) then
            return entry
        end
    end
    return nil
end

function SpellUtil.GetSpellMeta(spellID)
    if type(spellID) ~= "number" then
        return { spellID = nil, name = "", iconID = FALLBACK_ICON_ID }
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" then
            return {
                spellID = spellID,
                name = info.name or tostring(spellID),
                iconID = info.iconID or info.originalIconID or FALLBACK_ICON_ID,
            }
        end
    end
    return { spellID = spellID, name = tostring(spellID), iconID = FALLBACK_ICON_ID }
end

function SpellUtil.BuildSpellIdSet(spellLists)
    local set = {}
    if type(spellLists) ~= "table" then
        return set
    end
    for i = 1, #spellLists do
        local list = spellLists[i]
        if type(list) == "table" then
            for j = 1, #list do
                local entry = list[j]
                local id = type(entry) == "table" and entry.spellID or entry
                if type(id) == "number" then
                    set[id] = true
                end
            end
        end
    end
    return set
end

-- Counts matching items in player bags (excluding bank).
-- Expects spellList ordered from lowest rank (1) to highest rank (#spellList), each having .itemID.
function SpellUtil.CountConjuredItems(spellList)
    local total = 0
    local highestCount = 0
    local highestItemID = nil

    if type(spellList) ~= "table" or not (C_Item and C_Item.GetItemCount) then
        return 0, 0, nil
    end

    local seen = {}
    for i = #spellList, 1, -1 do
        local entry = spellList[i]
        local itemID = type(entry) == "table" and entry.itemID or nil
        if type(itemID) == "number" and not seen[itemID] then
            seen[itemID] = true
            local ok, count = pcall(C_Item.GetItemCount, itemID, false, false, false)
            if ok and type(count) == "number" and count > 0 then
                total = total + count
                if not highestItemID then
                    highestItemID = itemID
                    highestCount = count
                end
            end
        end
    end

    return total, highestCount, highestItemID
end

-- Finds all unbound bag stacks matching any itemID in spellList, sorted by rank desc then stackCount desc.
function SpellUtil.FindBagStacksForSpellList(spellList)
    local stacks = {}
    if type(spellList) ~= "table" then
        return stacks
    end
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
        return stacks
    end

    local rankByItemID = {}
    for i = 1, #spellList do
        local entry = spellList[i]
        if type(entry) == "table" and type(entry.itemID) == "number" then
            rankByItemID[entry.itemID] = entry.rank or i
        end
    end

    local maxBag = NUM_BAG_SLOTS or 4
    for bag = 0, maxBag do
        local okSlots, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okSlots and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local okInfo, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okInfo and type(info) == "table" and info.itemID and not info.isBound and not info.isLocked then
                    local itemRank = rankByItemID[info.itemID]
                    if itemRank then
                        stacks[#stacks + 1] = {
                            bag = bag,
                            slot = slot,
                            itemID = info.itemID,
                            stackCount = info.stackCount or 1,
                            rank = itemRank,
                        }
                    end
                end
            end
        end
    end

    table.sort(stacks, function(a, b)
        if a.rank ~= b.rank then
            return a.rank > b.rank
        end
        if a.stackCount ~= b.stackCount then
            return a.stackCount > b.stackCount
        end
        if a.bag ~= b.bag then
            return a.bag < b.bag
        end
        return a.slot < b.slot
    end)

    return stacks
end
