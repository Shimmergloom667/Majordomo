-- Unit tests for Core/TradeManager.lua (class presets, split vs pickup, whisper triggers, combat guard).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ clock = 1000, playerClass = "MAGE" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/BuffScanner.lua")
env:LoadFile("Core/TradeManager.lua")
env:LoadFile("Modules/Mage.lua")

local mage = env.ns.activeModule
mage.OnInitialize(env.ns)
env.ns.TradeManager.Init()

-- Stock bags with 2x20 R3 water (2136) + 1x20 R2 bread (1113) + 1x10 R3 water (2136)
env.bags[0] = {
    numSlots = 4,
    slots = {
        [1] = { itemID = 2136, stackCount = 20, isBound = false, isLocked = false },
        [2] = { itemID = 2136, stackCount = 20, isBound = false, isLocked = false },
        [3] = { itemID = 2136, stackCount = 10, isBound = false, isLocked = false },
        [4] = { itemID = 1113, stackCount = 20, isBound = false, isLocked = false },
    },
}

-- 1. Group auto-trade for PRIEST (preset: 40 water, 20 food -> 2x20 water pickup + 1x20 food pickup)
env.units.NPC = { class = "PRIEST", localizedClass = "Priest", name = "GroupHealer", isPlayer = true, inParty = true }
env.tradeShown = true
env:FireEvent("TRADE_SHOW")
env:FlushTimers()
assert(#env.tradeActions == 3, "Expected 3 trade placements (40 water + 20 food), got " .. tostring(#env.tradeActions))
assert(env.tradeActions[1].itemID == 2136 and env.tradeActions[1].action == "pickup" and env.tradeActions[1].amount == 20)
assert(env.tradeActions[2].itemID == 2136 and env.tradeActions[2].action == "pickup" and env.tradeActions[2].amount == 20)
assert(env.tradeActions[3].itemID == 1113 and env.tradeActions[3].action == "pickup" and env.tradeActions[3].amount == 20)

-- 2. Partial split stack: WARRIOR preset custom 15 food -> must call SplitContainerItem(0, 4, 15)
env.ns.db.moduleConfig.MAGE.tradePresets.WARRIOR = { water = 0, food = 15 }
env.tradeSlots = {}
env.tradeActions = {}
env.units.NPC = { class = "WARRIOR", localizedClass = "Warrior", name = "GroupTank", isPlayer = true, inParty = true }
env.ns.TradeManager.FillTradeForCurrentPartner(true)
assert(#env.tradeActions == 1, "Expected 1 split placement for Warrior")
assert(env.tradeActions[1].action == "split" and env.tradeActions[1].amount == 15 and env.tradeActions[1].itemID == 1113)

-- 3. Non-group player WITHOUT whisper must NOT auto-fill
env.tradeSlots = {}
env.tradeActions = {}
env.units.NPC = { class = "MAGE", localizedClass = "Mage", name = "Stranger", isPlayer = true, inParty = false }
env:FireEvent("TRADE_SHOW")
env:FlushTimers()
assert(#env.tradeActions == 0, "Stranger without whisper must not trigger auto-trade")

-- 4. Non-group player WITH matching whisper trigger DOES auto-fill within 180s TTL
env:FireEvent("CHAT_MSG_WHISPER", "Hey, !wasser bitte!", "Stranger")
env:FireEvent("TRADE_SHOW")
env:FlushTimers()
assert(#env.tradeActions == 3, "Whisper-triggered non-group player must auto-fill")

-- 5. Expired whisper (> 180s) no longer auto-fills
env.tradeSlots = {}
env.tradeActions = {}
env:FireEvent("CHAT_MSG_WHISPER", "!bread", "LatePlayer")
env.clock = 1200 -- 200s later (> 180s TTL)
env.units.NPC = { class = "WARRIOR", localizedClass = "Warrior", name = "LatePlayer", isPlayer = true, inParty = false }
env:FireEvent("TRADE_SHOW")
env:FlushTimers()
assert(#env.tradeActions == 0, "Expired whisper must not trigger auto-trade")

-- 6. Combat lockdown blocks trade fill
env.tradeSlots = {}
env.tradeActions = {}
env.inCombat = true
env.units.NPC = { class = "PRIEST", localizedClass = "Priest", name = "GroupHealer", isPlayer = true, inParty = true }
env.ns.TradeManager.FillTradeForCurrentPartner(true)
assert(#env.tradeActions == 0, "Combat must block trade filling")
env.inCombat = false

print("TradeManager tests passed")
