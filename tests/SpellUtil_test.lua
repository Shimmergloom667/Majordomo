-- Unit tests for Core/SpellUtil.lua.

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New()
env:LoadFile("Core/SpellUtil.lua")
local SpellUtil = env.ns.SpellUtil

-- 1. IsSpellKnownSafe & GetHighestKnownSpell
local waterList = {
    { rank = 1, spellID = 5504, itemID = 5350 },
    { rank = 2, spellID = 5505, itemID = 2288 },
    { rank = 3, spellID = 5506, itemID = 2136 },
}

assert(SpellUtil.IsSpellKnownSafe(5504) == false)
assert(SpellUtil.IsSpellKnownSafe("invalid") == false)
assert(SpellUtil.GetHighestKnownSpell(waterList) == nil)

env.knownSpells[5504] = true
env.knownSpells[5506] = true
local best = SpellUtil.GetHighestKnownSpell(waterList)
assert(best and best.spellID == 5506 and best.rank == 3, "Must return highest known rank")

-- 2. GetSpellMeta fallback & normal lookup
env.spellMeta[5506] = { name = "Conjure Water", iconID = 132816 }
local meta = SpellUtil.GetSpellMeta(5506)
assert(meta.name == "Conjure Water" and meta.iconID == 132816)
local badMeta = SpellUtil.GetSpellMeta(nil)
assert(badMeta.spellID == nil and badMeta.iconID == 134400)

-- 3. BuildSpellIdSet
local set = SpellUtil.BuildSpellIdSet({ waterList, { { spellID = 1459 }, 1460 } })
assert(set[5504] and set[5505] and set[5506] and set[1459] and set[1460])
assert(not set[9999])

-- 4. CountItemSafe & CountConjuredItems (sums all ranks, reports highest available rank)
env.itemCounts[5350] = 12
env.itemCounts[2136] = 20
assert(SpellUtil.CountItemSafe(5350) == 12)
assert(SpellUtil.CountItemSafe(99999) == 0)
assert(SpellUtil.CountItemSafe("invalid") == 0)
local total, highestCount, highestItemID = SpellUtil.CountConjuredItems(waterList)
assert(total == 32, "Expected total 32, got " .. tostring(total))
assert(highestItemID == 2136 and highestCount == 20, "Highest available item should be R3 (2136)")

-- 5. FindBagStacksForSpellList (filters bound/locked, sorts rank desc -> stackCount desc -> bag/slot asc)
env.bags[0] = {
    numSlots = 4,
    slots = {
        [1] = { itemID = 5350, stackCount = 20, isBound = false, isLocked = false }, -- R1, 20
        [2] = { itemID = 2136, stackCount = 8, isBound = false, isLocked = false },  -- R3, 8
        [3] = { itemID = 2136, stackCount = 20, isBound = true, isLocked = false },  -- bound -> skip
        [4] = { itemID = 2136, stackCount = 15, isBound = false, isLocked = true },  -- locked -> skip
    },
}
env.bags[1] = {
    numSlots = 2,
    slots = {
        [1] = { itemID = 2136, stackCount = 20, isBound = false, isLocked = false }, -- R3, 20
        [2] = { itemID = 9999, stackCount = 5, isBound = false, isLocked = false },  -- unrelated -> skip
    },
}
local stacks = SpellUtil.FindBagStacksForSpellList(waterList)
assert(#stacks == 3, "Expected 3 valid stacks, got " .. tostring(#stacks))
assert(stacks[1].itemID == 2136 and stacks[1].stackCount == 20 and stacks[1].bag == 1)
assert(stacks[2].itemID == 2136 and stacks[2].stackCount == 8 and stacks[2].bag == 0)
assert(stacks[3].itemID == 5350 and stacks[3].stackCount == 20 and stacks[3].bag == 0)

-- 6. ScanSpellBookByPrefixes (case-insensitive, deduplicates spellID, supports EN & DE)
env.spellBook = {
    { spellID = 3567, name = "Teleport: Orgrimmar" },
    { spellID = 1297659, name = "Teleportieren: Dalaran" },
    { spellID = 1297659, name = "Teleportieren: Dalaran" }, -- duplicate
    { spellID = 11417, name = "Portal: Orgrimmar" },
    { spellID = 1459, name = "Arcane Intellect" },
}
local found = SpellUtil.ScanSpellBookByPrefixes({ "Teleport:", "Portal:", "Teleportieren:" })
assert(#found == 3, "Expected 3 travel spells, got " .. tostring(#found))
assert(found[1].spellID == 3567 and found[2].spellID == 1297659 and found[3].spellID == 11417)

print("SpellUtil tests passed")
