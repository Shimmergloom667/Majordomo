-- Unit tests for Core/ReagentManager.lua (vendor top-up planning, pack/chunk/gold/bag limits,
-- auto-buy opt-in & Shift-skip, and individual low-stock warning triggers/channels).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ clock = 1000, playerClass = "MAGE" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/SpecInspector.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Core/ReagentManager.lua")
env:LoadFile("Modules/Mage.lua")

local RM = env.ns.ReagentManager
local mage = env.ns.activeModule
mage.OnInitialize(env.ns)
RM.Init()

-- Learn Teleport: Orgrimmar (3567), Portal: Orgrimmar (11417), Arcane Brilliance (23028)
env.knownSpells[3567] = true
env.knownSpells[11417] = true
env.knownSpells[23028] = true
env.itemMeta[17031] = { name = "Rune of Teleportation", stackSize = 10, iconID = 134419 }
env.itemMeta[17032] = { name = "Rune of Portals", stackSize = 10, iconID = 134421 }
env.itemMeta[17020] = { name = "Arcane Powder", stackSize = 20, iconID = 133848 }

env.itemCounts[17031] = 10
env.itemCounts[17032] = 10
env.itemCounts[17020] = 20

-- 1. Initial baseline scan must not spam threshold warnings
mage.RefreshState(env.ns, "INIT")
RM.Refresh("INIT")
assert(#env.prints == 0, "Initial refresh must not emit threshold-crossing warnings")

-- 2. Threshold crossing (ok -> low -> empty) fires once per transition, respects channels
env.ns.db.reagents.notifyScreen = "errors"
env.itemCounts[17032] = 2 -- below default low=3
RM.Refresh("BAG_UPDATE_DELAYED")
assert(#env.prints == 1, "Dropping below low threshold must warn once in chat")
assert(#env.uiErrors == 1, "notifyScreen='errors' must emit to UIErrorsFrame")

-- Repeated refresh while still low must not spam
RM.Refresh("BAG_UPDATE_DELAYED")
assert(#env.prints == 1, "Repeated refresh at same low state must not spam")

-- Dropping further from low -> empty waits for short confirmation delay before warning
env.itemCounts[17032] = 0
RM.Refresh("BAG_UPDATE_DELAYED")
assert(#env.prints == 1, "Empty alert must wait for short confirmation delay")
env.clock = env.clock + 2
env:FlushTimers()
assert(#env.prints == 2, "Confirmed drop from low to empty must warn once")
assert(#env.uiErrors == 2)

-- 3. Post-cast warning under threshold (works even in combat!) & suppresses duplicate bag-update cross
env.prints = {}
env.raidWarnings = {}
env.ns.db.reagents.notifyScreen = "banner"
env.itemCounts[17031] = 2
env.inCombat = true
env:FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 3567)
env:FlushTimers()
assert(#env.prints == 1, "Post-cast warning must trigger below threshold even during combat")
assert(#env.raidWarnings == 1, "notifyScreen='banner' must emit to RaidWarningUtil")
-- Immediate BAG_UPDATE_DELAYED within suppression window must not duplicate
RM.Refresh("BAG_UPDATE_DELAYED")
assert(#env.prints == 1, "Immediate bag refresh after cast warning must not duplicate")
env.inCombat = false

-- Disabling warnOnLowCast silences cast warnings
env.ns.db.reagents.warnOnLowCast = false
env:FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 3567)
env:FlushTimers()
assert(#env.prints == 1, "Disabling warnOnLowCast must prevent cast warnings")
env.ns.db.reagents.warnOnLowCast = true

-- 4. Capital city entry trigger (classic uiMapID + Dalaran/Forever fallback)
env.prints = {}
env.raidWarnings = {}
env.mapID = 1458 -- Undercity
env:FireEvent("ZONE_CHANGED_NEW_AREA")
assert(#env.prints == 1, "Entering a capital with low reagents must emit one bundled reminder")
assert(string.find(env.prints[1], "Rune of Teleportation", 1, true)
    and string.find(env.prints[1], "Rune of Portals", 1, true),
    "Capital reminder should list all low reagents together")

-- Staying in capital does not re-trigger
env:FireEvent("ZONE_CHANGED_NEW_AREA")
assert(#env.prints == 1, "Repeated zone events inside same capital must not re-warn")

-- Leaving capital and entering a Forever capital (unknown mapID, resting + Trade channel)
env.mapID = 1420 -- Tirisfal Glades
env.resting = false
env.serverChannels = { "General", "LocalDefense" }
env:FireEvent("ZONE_CHANGED_NEW_AREA")
assert(not RM.IsInCapital(), "Open world must not count as capital")

env.mapID = 99999 -- Hypothetical Forever Dalaran mapID
env.resting = true
env.serverChannels = { "General", "Trade", "LocalDefense" }
env:FireEvent("ZONE_CHANGED_NEW_AREA")
assert(RM.IsInCapital(), "Resting + Trade server channel should detect Forever capital cities")
assert(#env.prints == 2, "Re-entering a capital must warn once again")

-- 5. Visual warning toggle
local visOn = RM.GetVisualState(17032, 3)
assert(visOn.borderState == "alert" and visOn.state == "empty")
env.ns.db.reagents.warnVisual = false
local visOff = RM.GetVisualState(17032, 3)
assert(visOff.borderState == "normal" and visOff.state == "ok", "warnVisual=false must neutralize visual highlight")
assert(RM.GetSummaryAlert() == nil, "warnVisual=false must suppress footer summary alert")
env.ns.db.reagents.warnVisual = true

-- 6. Vendor Top-Up planning & execution (default autoBuy=false, Shift-skip, multi-chunk, extendedCost guard)
env.merchantItems = {
    { itemID = 17031, name = "Rune of Teleportation", price = 900, stackCount = 1, maxStack = 10 },
    { itemID = 17032, name = "Rune of Portals", price = 1800, stackCount = 1, maxStack = 10 },
    { itemID = 17020, name = "Arcane Powder", price = 900, stackCount = 1, maxStack = 20, hasExtendedCost = true },
}
env.itemCounts[17031] = 3  -- target 10 -> need 7
env.itemCounts[17032] = 0  -- set target 20 (2 stacks) -> need 20 -> 2 chunks of 10!
env.itemCounts[17020] = 0  -- hasExtendedCost=true -> MUST be skipped!
RM.SetItemConfig(17032, 3, 20)
env.money = 100000
env.freeBagSlots = 10
env.buyCalls = {}

-- Default autoBuy is false -> opening vendor does NOT auto-buy
env:FireEvent("MERCHANT_SHOW")
env:FlushTimers()
assert(#env.buyCalls == 0, "autoBuy defaults to false and must not buy on MERCHANT_SHOW")

-- Enable autoBuy + hold Shift -> skipped!
env.ns.db.reagents.autoBuy = true
env.shiftDown = true
env:FireEvent("MERCHANT_CLOSED")
env:FireEvent("MERCHANT_SHOW")
env:FlushTimers()
assert(#env.buyCalls == 0, "Holding Shift must skip auto top-up")

-- Release Shift -> auto-buys 7 TP runes (1 chunk) + 20 Portal runes (2 chunks of 10), skips extendedCost Arcane Powder
env.shiftDown = false
env:FireEvent("MERCHANT_CLOSED")
env:FireEvent("MERCHANT_SHOW")
env:FlushTimers()
-- Flush chained timers for multi-chunk buy queue
for _ = 1, 5 do
    env:FlushTimers()
end
assert(#env.buyCalls == 3, "Expected 3 BuyMerchantItem calls (7 + 10 + 10), got " .. tostring(#env.buyCalls))
assert(env.itemCounts[17031] == 10, "TP runes must be topped up to 10")
assert(env.itemCounts[17032] == 20, "Portal runes must be topped up to 20")
assert(env.itemCounts[17020] == 0, "Extended-cost item must NEVER be purchased")

-- 7. Pack > 1 (Symbol of Kings: pack=20, maxStack=100) + Gold & Bag-slot caps
env.ns.activeModule = {
    GetReagentSpecs = function()
        return {
            {
                itemID = 21177,
                label = "Symbol of Kings",
                stackSize = 100,
                defaultLow = 20,
                defaultTarget = 100,
                learned = true,
                spellIDs = { 25898 },
            },
        }
    end,
}
env.itemMeta[21177] = { name = "Symbol of Kings", stackSize = 100, iconID = 135995 }
env.merchantItems = {
    { itemID = 21177, name = "Symbol of Kings", price = 2700, stackCount = 20, maxStack = 100 },
}
env.itemCounts[21177] = 55 -- missing=45 -> floor(45/20)=2 packs = 40 units (ends at 95, no overbuy)
env.money = 100000
env.freeBagSlots = 5
local packPlan = RM.BuildMerchantPlan()
assert(#packPlan.entries == 1 and packPlan.entries[1].unitsToBuy == 40 and packPlan.entries[1].totalCost == 5400,
    "Pack=20 item must buy exact pack multiples without exceeding target")

-- Gold limit: only 3000 copper -> can afford only 1 pack (20 units, 2700c)
env.money = 3000
local goldPlan = RM.BuildMerchantPlan()
assert(goldPlan.limitedByGold and goldPlan.entries[1].unitsToBuy == 20 and goldPlan.totalCost == 2700,
    "Plan must cap purchases to available gold")

-- Bag space limit: 0 free slots, owned=85 -> only 15 partial space left -> 0 packs of 20 fit
env.money = 100000
env.freeBagSlots = 0
env.itemCounts[21177] = 85
RM.SetItemConfig(21177, 20, 200)
local spacePlan = RM.BuildMerchantPlan()
assert(spacePlan.limitedBySpace and #spacePlan.entries == 0,
    "Plan must cap purchases when free bag slots + partial stack cannot fit another pack")

-- Loading screen / continent / seamless zone transfer regressions:
-- Temporary 0 bag counts during transitions or single-tick bag resyncs must NOT emit false "Out of ..." alerts.
env.clock = 2000
env.itemCounts[21177] = 10 -- low (< 20)
RM.Refresh("BAG_UPDATE_DELAYED")
env.prints = {}

-- 8a. Full loading screen lifecycle (PLAYER_LEAVING_WORLD / LOADING_SCREEN_ENABLED -> PLAYER_ENTERING_WORLD)
env:FireEvent("PLAYER_LEAVING_WORLD")
env:FireEvent("LOADING_SCREEN_ENABLED")
env.itemCounts[21177] = 0 -- transient empty inventory while loading
RM.Refresh("BAG_UPDATE_DELAYED")
env:FireEvent("PLAYER_ENTERING_WORLD")
env:FireEvent("LOADING_SCREEN_DISABLED")
env.clock = 2002 -- still within 5s loading grace window
RM.Refresh("BAG_UPDATE_DELAYED")
env:FlushTimers()
assert(#env.prints == 0, "Transient 0 counts during/after loading screen must not emit false empty warning")
env.itemCounts[21177] = 10 -- bags finish syncing
env.clock = 2006 -- grace window over
RM.Refresh("BAG_UPDATE_DELAYED")
assert(#env.prints == 0, "Restored real stock after loading screen must not warn")

-- 8b. Seamless zone change (e.g. entering Tanaris without loading screen): transient 0 right before ZONE_CHANGED_NEW_AREA
env.clock = 2020
env.itemCounts[21177] = 50 -- ok (>= 20)
RM.Refresh("BAG_UPDATE_DELAYED")
env.prints = {}
env.itemCounts[21177] = 0 -- transient 0 tick right before zone channel switch
RM.Refresh("BAG_UPDATE_DELAYED")
env:FireEvent("ZONE_CHANGED_NEW_AREA")
env.clock = 2022
env:FlushTimers() -- pending check must be cancelled by ZONE_CHANGED_NEW_AREA!
assert(#env.prints == 0, "Zone transition must cancel pending transient-zero alert")
env.itemCounts[21177] = 50
env.clock = 2025
RM.Refresh("BAG_UPDATE_DELAYED")
assert(#env.prints == 0, "Restored stock after seamless zone change must not warn")

-- 8c. Single-tick bag resync glitch with NO zone event (50 -> 0 -> 50 within 1.5s confirm window)
env.clock = 2040
env.itemCounts[21177] = 0
RM.Refresh("BAG_UPDATE_DELAYED")
assert(#env.prints == 0, "Single-tick 0 reading must not warn immediately")
env.itemCounts[21177] = 50 -- recovers before confirmation timer fires
RM.Refresh("BAG_UPDATE_DELAYED")
env.clock = 2042
env:FlushTimers()
assert(#env.prints == 0, "Recovered single-tick 0 glitch must never emit false empty alert")

-- 8d. Genuine depletion later (stays at 0 past confirmation delay) must still warn once
env.clock = 2060
env.itemCounts[21177] = 0
RM.Refresh("BAG_UPDATE_DELAYED")
assert(#env.prints == 0, "Pending confirmation before emitting empty alert")
env.clock = 2062
env:FlushTimers()
assert(#env.prints == 1, "Genuine depletion after confirm delay must still trigger warning")
RM.Refresh("BAG_UPDATE_DELAYED")
env:FlushTimers()
assert(#env.prints == 1, "Repeated refresh while empty must not spam")

print("ReagentManager tests passed")
