-- Tests for Core/ShoppingList.lua (Forever C_Bank character tabs, bank cache, withdrawal, AH search)
-- plus ReagentManager custom items & durability/auto-repair.

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New()
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/ReagentManager.lua")
env:LoadFile("Core/ShoppingList.lua")

env.ns.db.reagents = {
    autoBuy = false,
    showVendorButton = true,
    autoRepair = true,
    warnDurability = true,
    durabilityThreshold = 30,
    items = {},
    customItems = {},
}
env.ns.db.bankCache = {}

-- Mock Forever C_Bank character tab system (tabs 6 & 7)
local bankBags = {
    [6] = {
        slots = 4,
        items = {
            [1] = { itemID = 250068, stackCount = 10 }, -- Savory Turtle Stew in Bank
            [2] = { itemID = 12404, stackCount = 6 },   -- Dense Sharpening Stone in Bank
        },
    },
    [7] = {
        slots = 4,
        items = {},
    },
}
local playerBags = {
    [0] = { slots = 4, free = 3, bagType = 0, items = { [1] = { itemID = 250068, stackCount = 4 } } },
}

_G.C_Bank = {
    FetchPurchasedBankTabIDs = function(bankType)
        if bankType == 0 then
            return { 6, 7 }
        end
        return {}
    end,
}
_G.NUM_BAG_SLOTS = 0
_G.C_Container.GetContainerNumSlots = function(b)
    if bankBags[b] then return bankBags[b].slots end
    if playerBags[b] then return playerBags[b].slots end
    return 0
end
_G.C_Container.GetContainerNumFreeSlots = function(b)
    if playerBags[b] then return playerBags[b].free, playerBags[b].bagType end
    return 0, 0
end
_G.C_Container.GetContainerItemInfo = function(b, s)
    if bankBags[b] then return bankBags[b].items[s] end
    if playerBags[b] then return playerBags[b].items[s] end
    return nil
end
local movedLog = {}
_G.C_Container.UseContainerItem = function(b, s)
    movedLog[#movedLog + 1] = { mode = "use", bag = b, slot = s }
end
_G.C_Container.SplitContainerItem = function(b, s, amt)
    movedLog[#movedLog + 1] = { mode = "split", bag = b, slot = s, amt = amt }
end
_G.C_Container.PickupContainerItem = function(b, s)
    movedLog[#movedLog + 1] = { mode = "pickup", bag = b, slot = s }
end
_G.C_Item.GetItemInfo = function(id)
    return "Supply#" .. tostring(id), nil, 1, 60, 1, nil, nil, 20, nil, 134400
end
_G.C_Item.GetItemInfoInstant = function(id)
    return id, nil, nil, "", 134400, 0, 5
end

-- 1. Add custom items & verify grouping (fromBank vs toAcquire vs stocked)
assert(env.ns.ReagentManager.AddCustomItem(250068, "food", 5, 20))
assert(env.ns.ReagentManager.AddCustomItem(12404, "weapon", 2, 10))
assert(env.ns.ReagentManager.AddCustomItem(13452, "consumable", 2, 5))

env.itemCounts[250068] = 4   -- missing 16 (10 in bank -> pull 10, buy 6)
env.itemCounts[12404]  = 10  -- stocked!
env.itemCounts[13452]  = 0   -- missing 5 (0 in bank -> buy 5)

-- Simulate BANKFRAME_OPENED via ShoppingList.Init()
env.ns.ShoppingList.Init()
env:FireEvent("BANKFRAME_OPENED")
env.FlushTimers()

assert(env.ns.ShoppingList.HasBankCache(), "Bank cache should be populated after BANKFRAME_OPENED")
assert(env.ns.ShoppingList.GetBankCount(250068) == 10, "Expected 10 Savory Turtle Stew cached from Bank Tab 6")

local rep = env.ns.ShoppingList.BuildReport()
assert(#rep.fromBank == 1 and rep.fromBank[1].itemID == 250068 and rep.fromBank[1].pullCount == 10, "Expected 10 to pull from bank")
assert(#rep.toAcquire == 2, "Expected 2 items in toAcquire (6 food + 5 elixir), got " .. #rep.toAcquire)
assert(#rep.stocked == 1 and rep.stocked[1].itemID == 12404, "Expected 12404 stocked")

-- 2. Test 1-click bank withdrawal executes full-stack use
assert(env.ns.ShoppingList.WithdrawMissingFromBank() == true)
assert(#movedLog >= 1 and movedLog[1].bag == 6 and movedLog[1].slot == 1, "Expected bank tab 6 slot 1 withdrawn")

-- 3. AuctionHouseFrame quick search
local ahSearchText = nil
local ahSearchStarted = false
_G.AuctionHouseFrame = {
    IsShown = function() return true end,
    SearchBar = {
        SearchBox = { SetText = function(_, txt) ahSearchText = txt end },
        StartSearch = function() ahSearchStarted = true end,
    },
}
assert(env.ns.ShoppingList.SearchInAuctionHouse("Savory Turtle Stew") == true)
assert(ahSearchText == "Savory Turtle Stew" and ahSearchStarted == true, "AH search should populate box and start search")

-- 4. Durability check & auto-repair
local repaired = false
_G.GetInventoryItemDurability = function(slot)
    if slot == 1 then return 20, 100 end -- 20%
    if slot == 5 then return 100, 100 end
    return nil, nil
end
_G.CanMerchantRepair = function() return true end
_G.GetRepairAllCost = function() return 25000, true end
_G.GetMoney = function() return 100000 end
_G.RepairAllItems = function() repaired = true end

local dur = env.ns.ReagentManager.GetDurabilityStatus()
assert(dur.minPct == 20 and dur.isLow == true and dur.damagedSlots == 1, "Expected low durability at 20%")
assert(env.ns.ReagentManager.ExecuteMerchantRepair(true) == true and repaired == true, "Expected auto-repair to run")

-- 5. Remove custom item
assert(env.ns.ReagentManager.RemoveCustomItem(13452) == true)
assert(#env.ns.ReagentManager.GetCustomItems() == 2)

print("ShoppingList tests passed")
