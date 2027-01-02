-- Tests for Core/ShoppingList.lua (v0.12.0):
--   - Forever C_Bank character tabs, bank cache, tab-scoped & combined withdrawal
--   - 3-Tab reports: Supplies, One-Time Shopping, Crafting Queue & aggregation
--   - Auctionator.API.v1 price/age/vendor lookup & CreateShoppingList export
--   - Native Forever AH SearchForItemKeys + SelectBrowseResult/SetQuantitySelected prefill
--   - Post-purchase "In Mail" tracking (AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION) + Mailbox sync
--   - Alt bank/mail breakdown & ReagentManager custom items / durability / auto-repair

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
env.ns.db.bankCache = {
    ["Altbank-TestRealm"] = {
        items = {
            [10940] = 14, -- Strange Dust on Alt Bank
            [250068] = 8,
        },
        scannedAt = 1000,
    },
}
env.ns.db.mailCache = {}
env.ns.db.shopping = {
    activeTab = "supplies",
    winW = 424,
    winH = 480,
    collapsed = {},
    craftIncludeBank = true,
    craftIncludeAlts = false,
    autoOpenAtAH = false,
    autoOpenAtProf = false,
    oneTime = {},
    craftByChar = {},
}

-- Mock Forever C_Bank character tab system (tabs 6 & 7)
local bankBags = {
    [6] = {
        slots = 4,
        items = {
            [1] = { itemID = 250068, stackCount = 10 }, -- Savory Turtle Stew in Bank
            [2] = { itemID = 12404, stackCount = 6 },   -- Dense Sharpening Stone in Bank
            [3] = { itemID = 10940, stackCount = 2 },   -- Strange Dust in Bank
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

local itemNames = {
    [250068] = "Savory Turtle Stew",
    [12404]  = "Dense Sharpening Stone",
    [13452]  = "Elixir of the Mongoose",
    [10940]  = "Strange Dust",
    [10998]  = "Lesser Astral Essence",
    [17032]  = "Rune of Portals",
}
_G.C_Item.GetItemInfo = function(id)
    return itemNames[id] or ("Supply#" .. tostring(id)), nil, 1, 60, 1, nil, nil, 20, nil, 134400
end
_G.C_Item.GetItemInfoInstant = function(id)
    return id, nil, nil, "", 134400, 0, 5
end

-- Mock Auctionator.API.v1
local auctCreatedList = nil
local auctCreatedTerms = nil
local auctDBCallback = nil
_G.Auctionator = {
    API = {
        v1 = {
            GetAuctionPriceByItemID = function(_, itemID)
                local map = {
                    [10940] = 181,
                    [10998] = 1395,
                    [17032] = 2598,
                    [250068] = 5000,
                    [13452] = 45000,
                }
                return map[itemID]
            end,
            GetAuctionAgeByItemID = function(_, itemID)
                return (itemID == 10940) and 0 or 1
            end,
            GetVendorPriceByItemID = function(_, itemID)
                return (itemID == 17032) and 1800 or nil
            end,
            RegisterForDBUpdate = function(_, cb)
                auctDBCallback = cb
            end,
            ConvertToSearchString = function(_, term)
                return string.format('"%s";;;;;;;;;;;#;;%d', term.searchString, term.quantity or 1)
            end,
            CreateShoppingList = function(_, listName, terms)
                auctCreatedList = listName
                auctCreatedTerms = terms
            end,
        },
    },
}

-- 1. ExtractItemID & coin icon formatter
assert(env.ns.ShoppingList.ExtractItemID("|cffffffff|Hitem:10940::::::::60:::::::|h[Strange Dust]|h|r") == 10940)
assert(env.ns.ShoppingList.ExtractItemID("  10998 ") == 10998)
assert(env.ns.ShoppingList.ExtractItemID("not-an-item") == nil)
assert(string.find(env.ns.ShoppingList.FormatMoneyShort(123456), "UI%-GoldIcon") ~= nil)
assert(string.find(env.ns.ShoppingList.FormatMoneyShort(5517), "UI%-SilverIcon") ~= nil)
assert(string.find(env.ns.ShoppingList.FormatMoneyShort(49), "UI%-CopperIcon") ~= nil)

-- 2. Add custom items & verify Tab 1 Supplies grouping + Auctionator prices + Alt bank breakdown
assert(env.ns.ReagentManager.AddCustomItem(250068, "food", 5, 20))
assert(env.ns.ReagentManager.AddCustomItem(12404, "weapon", 2, 10))
assert(env.ns.ReagentManager.AddCustomItem(13452, "consumable", 2, 5))

env.itemCounts[250068] = 4   -- missing 16 (10 in bank -> pull 10, buy 6)
env.itemCounts[12404]  = 10  -- stocked!
env.itemCounts[13452]  = 0   -- missing 5 (0 in bank -> buy 5)

env.ns.ShoppingList.Init()
assert(type(auctDBCallback) == "function", "Expected Auctionator DB update callback registered")

env:FireEvent("BANKFRAME_OPENED")
env.FlushTimers()

assert(env.ns.ShoppingList.HasBankCache(), "Bank cache should be populated after BANKFRAME_OPENED")
assert(env.ns.ShoppingList.GetBankCount(250068) == 10, "Expected 10 Savory Turtle Stew cached from Bank Tab 6")

local altTotal, alts = env.ns.ShoppingList.GetAltStockBreakdown(10940)
assert(altTotal == 14 and #alts == 1 and alts[1].char == "Altbank", "Expected 14 Strange Dust on Altbank")

-- Vendor price beats AH price for Rune of Portals (1800 vs 2598)
local portalPrice = env.ns.ShoppingList.GetPriceInfo(17032)
assert(portalPrice and portalPrice.preferVendor == true and portalPrice.effectivePrice == 1800, "Expected vendor price preferred for Rune of Portals")

local rep = env.ns.ShoppingList.BuildReport()
assert(#rep.fromBank == 1 and rep.fromBank[1].itemID == 250068 and rep.fromBank[1].pullCount == 10, "Expected 10 to pull from bank")
assert(#rep.toAcquire == 2, "Expected 2 items in toAcquire (6 food + 5 elixir), got " .. #rep.toAcquire)
assert(#rep.stocked == 1 and rep.stocked[1].itemID == 12404, "Expected 12404 stocked")
assert(rep.totalEstimatedCost == (6 * 5000 + 5 * 45000), "Expected Auctionator estimated total cost")

-- 3. Tab 2: One-Time Shopping List (independent of ReagentManager)
assert(env.ns.ShoppingList.AddOneTimeItem(10998, 3))
env.itemCounts[10998] = 1
local otRep = env.ns.ShoppingList.BuildOneTimeReport()
assert(#otRep.toAcquire == 1 and otRep.toAcquire[1].needCount == 2, "Expected 2 Lesser Astral Essence missing on One-Time list")
assert(otRep.totalEstimatedCost == 2 * 1395)

-- Toggle checked -> moves to done & ClearCompletedOneTime removes it
assert(env.ns.ShoppingList.ToggleOneTimeChecked(10998))
local otRep2 = env.ns.ShoppingList.BuildOneTimeReport()
assert(#otRep2.done == 1 and #otRep2.toAcquire == 0)
assert(env.ns.ShoppingList.ClearCompletedOneTime() == 1)
assert(#env.ns.ShoppingList.GetOneTimeItems() == 0)

-- 4. Tab 3: Crafting Queue & Material Aggregation (Enchant Chest - Stamina x2)
_G.C_TradeSkillUI = {
    GetBaseProfessionInfo = function()
        return { professionID = 333, professionName = "Enchanting" }
    end,
    GetRecipeInfo = function(id)
        if id == 7857 then
            return { recipeID = 7857, name = "Enchant Chest - Stamina", icon = 135913, isEnchantingRecipe = true }
        end
        return nil
    end,
    GetRecipeSchematic = function(id)
        if id == 7857 then
            return {
                recipeID = 7857,
                name = "Enchant Chest - Stamina",
                recipeType = 3,
                reagentSlotSchematics = {
                    { required = true, reagentType = 1, quantityRequired = 2, reagents = { { itemID = 10940 } } },
                    { required = true, reagentType = 1, quantityRequired = 1, reagents = { { itemID = 10998 } } },
                },
            }
        end
        return nil
    end,
}

env.itemCounts[10940] = 0 -- 2 in bank, 14 on Altbank
env.itemCounts[10998] = 0
assert(env.ns.ShoppingList.AddCraftRecipe(7857, 2))

local cRep = env.ns.ShoppingList.BuildCraftingReport()
assert(#cRep.planned == 1 and cRep.planned[1].count == 2 and cRep.planned[1].isEnchant == true)
assert(#cRep.materials == 2, "Expected 2 aggregated materials")
-- Strange Dust: need 4, 0 bags + 2 bank (craftIncludeBank=true, alts=false) -> missing 2, pullFromBank=2
assert(cRep.materials[1].itemID == 10940 and cRep.materials[1].needTotal == 4 and cRep.materials[1].needCount == 2 and cRep.materials[1].pullCount == 2)
-- Lesser Astral Essence: need 2 -> missing 2
assert(cRep.materials[2].itemID == 10998 and cRep.materials[2].needTotal == 2 and cRep.materials[2].needCount == 2)
assert(cRep.totalEstimatedCost == (2 * 181 + 2 * 1395))

-- Enable craftIncludeAlts -> Altbank's 14 Strange Dust covers the remaining 2!
env.ns.db.shopping.craftIncludeAlts = true
local cRepAlts = env.ns.ShoppingList.BuildCraftingReport()
assert(cRepAlts.materials[1].needCount == 0, "Expected Strange Dust covered when Include Alts is enabled")
env.ns.db.shopping.craftIncludeAlts = false

-- 5. Send Crafting tab to Auctionator with exact quantities
assert(env.ns.ShoppingList.SendToAuctionator("crafting") == true)
assert(auctCreatedList and type(auctCreatedTerms) == "table" and #auctCreatedTerms == 2)
assert(auctCreatedTerms[1] == '"Strange Dust";;;;;;;;;;;#;;2', "Unexpected Auctionator term: " .. tostring(auctCreatedTerms[1]))
assert(auctCreatedTerms[2] == '"Lesser Astral Essence";;;;;;;;;;;#;;2')

-- 6. Tab-scoped vs combined Bank withdrawal
local craftPulls, craftUnits = env.ns.ShoppingList.CollectBankPullEntries("crafting")
assert(#craftPulls == 1 and craftPulls[1].itemID == 10940 and craftUnits == 2)
local allPulls, allUnits = env.ns.ShoppingList.CollectBankPullEntries(nil)
assert(#allPulls == 2 and allUnits == 12, "Combined Bank pull should include Supplies (10) + Crafting (2)")

assert(env.ns.ShoppingList.WithdrawMissingFromBank("supplies") == true)
assert(#movedLog >= 1 and movedLog[1].bag == 6 and movedLog[1].slot == 1, "Expected bank tab 6 slot 1 withdrawn for supplies")

-- 7. Native Forever AH: SearchForItemKeys + SelectBrowseResult/SetQuantitySelected + Won Notification + Mail Sync
local selectedBrowseKey = nil
local prefilledQty = nil
local ahSearchText = nil
local ahSearchStarted = false
local scanKeysCount = 0

_G.C_AuctionHouse = {
    MakeItemKey = function(id) return { itemID = id } end,
    SearchForItemKeys = function(keys) scanKeysCount = #keys end,
    GetBrowseResults = function()
        return {
            { itemKey = { itemID = 10940 }, minPrice = 179, totalQuantity = 7821 },
            { itemKey = { itemID = 10998 }, minPrice = 1394, totalQuantity = 2364 },
        }
    end,
    GetItemKeyInfo = function() return { isCommodity = true } end,
}
_G.AuctionHouseFrame = {
    IsShown = function() return true end,
    SearchBar = {
        SearchBox = { SetText = function(_, txt) ahSearchText = txt end },
        StartSearch = function() ahSearchStarted = true end,
    },
    SelectBrowseResult = function(_, res)
        selectedBrowseKey = res.itemKey
    end,
    CommoditiesBuyFrame = {
        BuyDisplay = {
            SetQuantitySelected = function(_, qty) prefilledQty = qty end,
        },
    },
}

assert(env.ns.ShoppingList.SearchInAuctionHouse("Savory Turtle Stew") == true)
assert(ahSearchText == "Savory Turtle Stew" and ahSearchStarted == true)

env:FireEvent("AUCTION_HOUSE_SHOW")
assert(env.ns.ShoppingList.ScanAuctionHousePrices("crafting") == true and scanKeysCount == 2)
env:FireEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
local liveDust = env.ns.ShoppingList.GetPriceInfo(10940)
assert(liveDust and liveDust.source == "live" and liveDust.ahPrice == 179 and liveDust.ahQty == 7821, "Live AH scan should supersede Auctionator cache")

assert(env.ns.ShoppingList.OpenItemInAuctionHouse(10940, "Strange Dust", 2) == true)
assert(selectedBrowseKey and selectedBrowseKey.itemID == 10940)
env:FireEvent("COMMODITY_SEARCH_RESULTS_RECEIVED")
assert(prefilledQty == 2, "Expected Commodity quantity pre-filled to 2")

-- Forever live-verified purchase notification updates "In Mail" count immediately!
env:FireEvent("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Strange Dust", 2)
assert(env.ns.ShoppingList.GetMailCount(10940) == 2, "Expected 2 Strange Dust tracked in session mail immediately after AH win")
local cRepAfterBuy = env.ns.ShoppingList.BuildCraftingReport()
assert(cRepAfterBuy.materials[1].needCount == 0, "Bought Strange Dust in mail should satisfy missing crafting count")

-- Mailbox sync replaces session count with real GetInboxItem data
_G.GetInboxNumItems = function() return 1, 1 end
_G.GetInboxHeaderInfo = function() return nil, nil, nil, nil, 0, 0, nil, 1 end
_G.GetInboxItem = function(_, a)
    if a == 1 then return "Strange Dust", 10940, 132858, 2 end
    return nil
end
env:FireEvent("MAIL_SHOW")
assert(env.ns.ShoppingList.GetMailCount(10940) == 2, "Mailbox scan should reflect exact 2 Strange Dust in inbox")
-- Simulate taking the mail -> inbox now empty
_G.GetInboxNumItems = function() return 0, 0 end
env:FireEvent("MAIL_INBOX_UPDATE")
assert(env.ns.ShoppingList.GetMailCount(10940) == 0, "Mail count should drop to 0 after looting inbox")

-- 8. Durability check & auto-repair
local repaired = false
_G.GetInventoryItemDurability = function(slot)
    if slot == 1 then return 20, 100 end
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

-- 9. Remove custom item
assert(env.ns.ReagentManager.RemoveCustomItem(13452) == true)
assert(#env.ns.ReagentManager.GetCustomItems() == 2)

-- 10. NPC Merchant integration: live vendor pricing, single-item Buy, Buy-All, packs, limits & extended-cost guard
local merchantStock = {
    { itemID = 4340, name = "Gray Dye", price = 350, stackCount = 1, maxStack = 20, numAvailable = -1 },
    { itemID = 2320, name = "Coarse Thread", price = 10, stackCount = 1, maxStack = 20, numAvailable = -1 },
    { itemID = 3371, name = "Empty Vial", price = 20, stackCount = 5, maxStack = 20, numAvailable = -1 },
    { itemID = 99901, name = "Token Dye", price = 100, stackCount = 1, maxStack = 20, numAvailable = -1, hasExtendedCost = true },
    { itemID = 99902, name = "Sold Out Dye", price = 100, stackCount = 1, maxStack = 20, numAvailable = 0 },
}
local merchantBuys = {}
_G.GetMerchantNumItems = function() return #merchantStock end
_G.GetMerchantItemID = function(idx) return merchantStock[idx] and merchantStock[idx].itemID or nil end
_G.GetMerchantItemMaxStack = function(idx) return merchantStock[idx] and merchantStock[idx].maxStack or 20 end
_G.C_MerchantFrame = {
    GetItemInfo = function(idx)
        local it = merchantStock[idx]
        if not it then return nil end
        return {
            name = it.name,
            price = it.price,
            stackCount = it.stackCount,
            numAvailable = it.numAvailable,
            isPurchasable = true,
            hasExtendedCost = it.hasExtendedCost and true or false,
        }
    end,
}
_G.BuyMerchantItem = function(idx, qty)
    local it = merchantStock[idx]
    assert(it, "Invalid merchant index")
    local count = qty or it.stackCount or 1
    merchantBuys[#merchantBuys + 1] = { index = idx, itemID = it.itemID, qty = count }
    env.itemCounts[it.itemID] = (env.itemCounts[it.itemID] or 0) + count
end
_G.C_Container.CalculateTotalNumberOfFreeBagSlots = function() return 10 end
_G.GetMoney = function() return 50000 end

itemNames[4340] = "Gray Dye"
itemNames[2320] = "Coarse Thread"
itemNames[3371] = "Empty Vial"
itemNames[99901] = "Token Dye"
itemNames[99902] = "Sold Out Dye"

-- Queue a Dark Leather Boots crafting recipe needing 1x Gray Dye + 3x Empty Vial (sold in packs of 5) + 1x Token Dye
env.ns.ShoppingList.ClearCraftQueue()
assert(env.ns.ShoppingList.AddCraftRecipe(2158, 1, {
    recipeID = 2158,
    name = "Dark Leather Boots",
    icon = 132535,
    isEnchant = false,
    skillLineID = 165,
    reagents = {
        { itemID = 4340, qty = 1 },
        { itemID = 3371, qty = 3 },
        { itemID = 99901, qty = 1 },
        { itemID = 99902, qty = 1 },
    },
}))
env.itemCounts[4340] = 0
env.itemCounts[3371] = 0
env.itemCounts[99901] = 0
env.itemCounts[99902] = 0

-- Auto-open at Merchant docks and selects the tab that has matching vendor items
local dockedCalls = {}
local origOpenDocked = env.ns.ShoppingList.OpenDocked
env.ns.ShoppingList.OpenDocked = function(mode, tabId)
    dockedCalls[#dockedCalls + 1] = { mode = mode, tabId = tabId }
    return origOpenDocked(mode, tabId)
end
env.ns.db.shopping.activeTab = "supplies"
env.ns.db.shopping.autoOpenAtMerchant = true

env:FireEvent("MERCHANT_SHOW")
env:FlushTimers()
env.ns.ShoppingList.OpenDocked = origOpenDocked

assert(#dockedCalls == 1 and dockedCalls[1].mode == "merchant" and dockedCalls[1].tabId == "crafting",
    "Auto-open at merchant must dock and switch to tab with matching vendor items")
assert(env.ns.ShoppingList.IsMerchantOpen() == true, "Merchant should be marked open after MERCHANT_SHOW")
assert(env.ns.ShoppingList.GetMerchantOffer(4340) ~= nil, "Gray Dye must be detected at merchant")
assert(env.ns.ShoppingList.GetMerchantOffer(99901) == nil, "Extended-cost items must be excluded from merchant offers")
assert(env.ns.ShoppingList.GetMerchantOffer(99902) == nil, "Sold-out items must be excluded from merchant offers")

-- Live vendor price works even when Auctionator has no vendor price for Gray Dye
local dyePrice = env.ns.ShoppingList.GetPriceInfo(4340)
assert(dyePrice and dyePrice.preferVendor == true and dyePrice.vendorPrice == 350, "Expected live vendor price 350c for Gray Dye")

-- Buy plan for crafting tab includes Gray Dye (1x = 350c) and Empty Vial (need 3, pack=5 -> buys 1 pack = 5x = 20c)
local mPlan = env.ns.ShoppingList.BuildMerchantBuyPlan("crafting")
assert(mPlan.matchedCount == 2 and #mPlan.entries == 2, "Expected 2 purchasable vendor items on crafting tab")
assert(mPlan.totalUnits == 6 and mPlan.totalCost == 370, "Expected 1 Gray Dye (350c) + 5 Empty Vials (20c) = 6 units / 370c")

-- Single-item Buy button buys exact Gray Dye
assert(env.ns.ShoppingList.BuyItemFromMerchant(4340, 1) == true)
env:FlushTimers()
assert(#merchantBuys == 1 and merchantBuys[1].itemID == 4340 and merchantBuys[1].qty == 1)
assert(env.itemCounts[4340] == 1, "Gray Dye bag count must increase to 1")

-- Buy All on crafting tab buys remaining Empty Vials (5x pack)
assert(env.ns.ShoppingList.BuyAllFromMerchant("crafting") == true)
env:FlushTimers()
assert(#merchantBuys == 2 and merchantBuys[2].itemID == 3371 and merchantBuys[2].qty == 5)
assert(env.itemCounts[3371] == 5, "Empty Vial bag count must increase to 5")

-- Multi-chunk purchase & gold cap on One-Time shopping tab (need 35x Coarse Thread, maxStack=20 -> 2 chunks: 20 + 15)
assert(env.ns.ShoppingList.AddOneTimeItem(2320, 35))
env.itemCounts[2320] = 0
merchantBuys = {}
assert(env.ns.ShoppingList.BuyAllFromMerchant("onetime") == true)
for _ = 1, 5 do env:FlushTimers() end
assert(#merchantBuys == 2 and merchantBuys[1].qty == 20 and merchantBuys[2].qty == 15, "Expected 2 chunks (20 + 15) for 35 Coarse Thread")
assert(env.itemCounts[2320] == 35)

-- Gold cap prevents buying when player lacks gold
env.itemCounts[4340] = 0
_G.GetMoney = function() return 100 end -- Gray Dye costs 350c
merchantBuys = {}
assert(env.ns.ShoppingList.BuyItemFromMerchant(4340, 1) == false, "Must refuse purchase when gold is insufficient")
assert(#merchantBuys == 0)

-- Combat guard blocks vendor buy
_G.GetMoney = function() return 50000 end
env.inCombat = true
assert(env.ns.ShoppingList.BuyItemFromMerchant(4340, 1) == false, "Must block merchant purchase during combat")
env.inCombat = false

-- MERCHANT_CLOSED resets open state and clears offers
env:FireEvent("MERCHANT_CLOSED")
assert(env.ns.ShoppingList.IsMerchantOpen() == false)
assert(env.ns.ShoppingList.GetMerchantOffer(4340) == nil)

-- 11. Clicking Craft while ProfessionsFrame is closed opens the matching profession & selects the recipe
local openedRecipeID = nil
local openedTradeSkillID = nil
local loadedProfUI = false
_G.ProfessionsFrame = nil
_G.ProfessionsFrame_LoadUI = function() loadedProfUI = true end
_G.C_TradeSkillUI.IsRecipeProfessionLearned = function() return true end
_G.C_TradeSkillUI.OpenRecipe = function(rid) openedRecipeID = rid end
_G.C_TradeSkillUI.OpenTradeSkill = function(sid) openedTradeSkillID = sid; return true end

local planned = env.ns.ShoppingList.BuildCraftingReport().planned[1]
assert(planned and planned.recipeID == 2158)
assert(env.ns.ShoppingList.CraftPlannedRecipe(planned) == true, "Craft click should open Profession window when closed")
assert(loadedProfUI == true, "Should load Blizzard_Professions UI before calling OpenRecipe")
assert(openedRecipeID == 2158, "Should call C_TradeSkillUI.OpenRecipe with exact recipeID")
assert(openedTradeSkillID == nil, "Should not need OpenTradeSkill fallback when OpenRecipe succeeded")
assert(env.ns.ShoppingList.BuildCraftingReport().planned[1].count == 1, "Opening profession must not decrement recipe count before crafting")

-- Fallback to OpenTradeSkill when OpenRecipe is unavailable
_G.C_TradeSkillUI.OpenRecipe = nil
assert(env.ns.ShoppingList.CraftPlannedRecipe(planned) == true, "Should fall back to OpenTradeSkill when OpenRecipe is missing")
assert(openedTradeSkillID == 165, "Should open Leatherworking skillLineID 165")

print("ShoppingList tests passed")
