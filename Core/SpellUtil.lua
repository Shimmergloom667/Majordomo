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

function SpellUtil.CountItemSafe(itemID)
    if type(itemID) ~= "number" then
        return 0
    end
    if C_Item and C_Item.GetItemCount then
        local ok, count = pcall(C_Item.GetItemCount, itemID, false, false, false)
        if ok and type(count) == "number" then
            return count
        end
    end
    return 0
end

-- Counts matching items in player bags (excluding bank).
-- Expects spellList ordered from lowest rank (1) to highest rank (#spellList),
-- each having .itemID (number) and/or .itemIDs (list of numbers ordered lowest -> highest variant).
function SpellUtil.CountConjuredItems(spellList)
    local total = 0
    local highestCount = 0
    local highestItemID = nil

    if type(spellList) ~= "table" or not (C_Item and C_Item.GetItemCount) then
        return 0, 0, nil
    end

    local seen = {}
    local function CheckItem(itemID)
        if type(itemID) == "number" and not seen[itemID] then
            seen[itemID] = true
            local count = SpellUtil.CountItemSafe(itemID)
            if count > 0 then
                total = total + count
                if not highestItemID then
                    highestItemID = itemID
                    highestCount = count
                end
            end
        end
    end

    for i = #spellList, 1, -1 do
        local entry = spellList[i]
        if type(entry) == "table" then
            if type(entry.itemIDs) == "table" then
                for k = #entry.itemIDs, 1, -1 do
                    CheckItem(entry.itemIDs[k])
                end
            end
            CheckItem(entry.itemID)
        end
    end

    return total, highestCount, highestItemID
end

-- Finds all unbound bag stacks matching any itemID (or itemIDs) in spellList,
-- sorted by rank desc then stackCount desc.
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
        if type(entry) == "table" then
            local baseRank = entry.rank or i
            if type(entry.itemIDs) == "table" then
                for k = 1, #entry.itemIDs do
                    local id = entry.itemIDs[k]
                    if type(id) == "number" then
                        rankByItemID[id] = baseRank + (k * 0.01)
                    end
                end
            end
            if type(entry.itemID) == "number" and not rankByItemID[entry.itemID] then
                rankByItemID[entry.itemID] = baseRank
            end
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

-- Scans the player's spellbook via C_SpellBook for learned spells whose name starts with any given prefix.
-- Useful as a dynamic fallback to auto-discover new WoW Forever cities/portals.
function SpellUtil.ScanSpellBookByPrefixes(prefixes)
    local found = {}
    if type(prefixes) ~= "table" then
        return found
    end
    if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemInfo) then
        return found
    end

    local seen = {}
    local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
    local okLines, numLines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
    if not okLines or type(numLines) ~= "number" then
        return found
    end

    for lineIdx = 1, numLines do
        local okLine, lineInfo = pcall(C_SpellBook.GetSpellBookSkillLineInfo, lineIdx)
        if okLine and type(lineInfo) == "table" and lineInfo.numSpellBookItems and lineInfo.itemIndexOffset then
            for offset = 1, lineInfo.numSpellBookItems do
                local slot = lineInfo.itemIndexOffset + offset
                local okItem, itemInfo = pcall(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                if okItem and type(itemInfo) == "table" and type(itemInfo.spellID) == "number" and type(itemInfo.name) == "string" then
                    if not seen[itemInfo.spellID] then
                        local lowerName = string.lower(itemInfo.name)
                        for pIdx = 1, #prefixes do
                            local pref = string.lower(prefixes[pIdx])
                            if string.sub(lowerName, 1, #pref) == pref then
                                seen[itemInfo.spellID] = true
                                found[#found + 1] = {
                                    spellID = itemInfo.spellID,
                                    name = itemInfo.name,
                                    prefix = prefixes[pIdx],
                                }
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    return found
end

