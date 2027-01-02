-- Tests for Core/Wardrobe.lua & Core/WardrobeUI.lua:
--   - Hybrid C_EquipmentSet base sets + Layer Undo Stack
--   - Smart Set Generator (Fire Res, Riding Enchant/Carrot, Tank 1H+Shield)
--   - Saving a proposal as a native Blizzard C_EquipmentSet
--   - Combat Queue + Auto-Triggers (Mount + Instance guard)
--   - Ready-Check Guard (Carrot on a Stick / active layer + Spec mismatch)
--   - Bank Butler (Withdraw set & Deposit unused sets while protecting shared items)
--   - Item Tooltip tags

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New()
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")
env:LoadFile("Core/SpecInspector.lua")
env:LoadFile("Core/ActionUtil.lua")
env:LoadFile("Core/ReagentManager.lua")
env:LoadFile("Core/ShoppingList.lua")
env:LoadFile("Core/Wardrobe.lua")
env:LoadFile("Core/WardrobeUI.lua")

env.ns.db.wardrobe = {
    enabled = true,
    showTooltipTags = true,
    autoEnabled = true,
    frozen = false,
    disableAutoInInstance = true,
    autoSpecSwitch = false,
    warnReadyCheck = true,
    perChar = {},
}
env.ns.db.bankCache = {}

-- Simulated worn gear, bags, bank tabs, and native Blizzard C_EquipmentSet store
local worn = {
    [1]  = 20521, -- Fury Helm
    [8]  = 13527, -- Boots (+20 Fire Res)
    [11] = 22255, -- Shared Ring
    [13] = 276743,-- Tank Trinket (+6 Def)
    [16] = 279259,-- 1H Sword
    [17] = 278992,-- Shield
}
local links = {
    [20521]  = "|Hitem:20521:0:0:0|h[Fury Helm]|h",
    [10749]  = "|Hitem:10749:0:0:0|h[Prot Helm]|h",
    [13527]  = "|Hitem:13527:464:0:0|h[Lavawalker Greaves]|h", -- +20 Fire Res + Mithril Spurs (464)!
    [22255]  = "|Hitem:22255:0:0:0|h[Shared Ring]|h",
    [276743] = "|Hitem:276743:0:0:0|h[Tank Trinket]|h",
    [11122]  = "|Hitem:11122:0:0:0|h[Carrot on a Stick]|h",
    [279259] = "|Hitem:279259:1900:0:0|h[Ironwood Blade]|h",
    [278992] = "|Hitem:278992:0:0:0|h[Barrow Bastion]|h",
    [15000]  = "|Hitem:15000:0:0:0|h[Fire Res Helm]|h",
}
local itemInstant = {
    [20521]  = { "INVTYPE_HEAD", 133131, 4, 4 },
    [10749]  = { "INVTYPE_HEAD", 133132, 4, 4 },
    [13527]  = { "INVTYPE_FEET", 132535, 4, 4 },
    [22255]  = { "INVTYPE_FINGER", 133345, 4, 0 },
    [276743] = { "INVTYPE_TRINKET", 133442, 4, 0 },
    [11122]  = { "INVTYPE_TRINKET", 133988, 4, 0 },
    [279259] = { "INVTYPE_WEAPON", 135349, 2, 7 },
    [278992] = { "INVTYPE_SHIELD", 134955, 4, 6 },
    [15000]  = { "INVTYPE_HEAD", 133133, 4, 4 },
}
local itemStats = {
    [links[20521]]  = { ITEM_MOD_STRENGTH_SHORT = 18, ITEM_MOD_CRIT_RATING_SHORT = 14, RESISTANCE0_NAME = 445 },
    [links[10749]]  = { ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 10, ITEM_MOD_STAMINA_SHORT = 24, RESISTANCE0_NAME = 600 },
    [links[13527]]  = { RESISTANCE2_NAME = 20, ITEM_MOD_FIRE_RESISTANCE_SHORT = 20, RESISTANCE0_NAME = 445 },
    [links[276743]] = { ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 6 },
    [links[279259]] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 47, ITEM_MOD_STAMINA_SHORT = 12 },
    [links[278992]] = { ITEM_MOD_BLOCK_RATING_SHORT = 15, RESISTANCE0_NAME = 2100 },
    [links[15000]]  = { RESISTANCE2_NAME = 35, RESISTANCE0_NAME = 400 },
}

local playerBags = {
    [0] = {
        slots = 6, free = 2, bagType = 0,
        items = {
            [1] = { itemID = 10749, hyperlink = links[10749], stackCount = 1 }, -- Prot Helm (inactive set!)
            [2] = { itemID = 11122, hyperlink = links[11122], stackCount = 1 }, -- Carrot on a Stick
            [3] = { itemID = 15000, hyperlink = links[15000], stackCount = 1 }, -- Fire Res Helm
            [4] = { itemID = 22255, hyperlink = links[22255], stackCount = 1 }, -- Shared Ring (must NOT be deposited!)
        },
    },
}
local bankBags = {
    [6] = {
        slots = 6, free = 4, bagType = 0,
        items = {
            [1] = { itemID = 99999, stackCount = 1 }, -- Dummy item
        },
    },
}

local blizzSets = {
    [0] = { id = 0, name = "Prot", icon = 1322724, equipped = false, items = { [1] = 10749, [11] = 22255, [16] = 279259, [17] = 278992 } },
    [1] = { id = 1, name = "Fury", icon = 132155,  equipped = true,  items = { [1] = 20521, [11] = 22255, [16] = 279259 } },
}
local ignoredForSave = {}
local createdBlizzSets = {}

_G.MAX_EQUIPMENT_SETS_PER_PLAYER = 10
_G.C_EquipmentSet = {
    CanUseEquipmentSets = function() return true end,
    GetNumEquipmentSets = function()
        local n = 0
        for _ in pairs(blizzSets) do n = n + 1 end
        return n
    end,
    GetEquipmentSetIDs = function()
        local ids = {}
        for id in pairs(blizzSets) do ids[#ids + 1] = id end
        table.sort(ids)
        return ids
    end,
    GetEquipmentSetID = function(name)
        for id, s in pairs(blizzSets) do
            if s.name == name then return id end
        end
        return nil
    end,
    GetEquipmentSetInfo = function(id)
        local s = blizzSets[id]
        if not s then return nil end
        return s.name, s.icon, s.id, s.equipped, 4, s.equipped and 4 or 2, s.equipped and 0 or 2, 0, 0
    end,
    GetItemIDs = function(id) return blizzSets[id] and blizzSets[id].items or {} end,
    GetItemLocations = function() return {} end,
    UseEquipmentSet = function(id)
        if not blizzSets[id] then return false end
        for sid, s in pairs(blizzSets) do s.equipped = (sid == id) end
        for slot, iid in pairs(blizzSets[id].items) do worn[slot] = iid end
        return true
    end,
    ClearIgnoredSlotsForSave = function() ignoredForSave = {} end,
    IgnoreSlotForSave = function(slot) ignoredForSave[slot] = true end,
    CreateEquipmentSet = function(name, icon)
        local newId = 2 + #createdBlizzSets
        local saved = {}
        for slot, iid in pairs(worn) do
            if not ignoredForSave[slot] then saved[slot] = iid end
        end
        blizzSets[newId] = { id = newId, name = name, icon = icon, equipped = true, items = saved }
        createdBlizzSets[#createdBlizzSets + 1] = blizzSets[newId]
    end,
    SaveEquipmentSet = function(id, icon)
        if blizzSets[id] then
            if icon then blizzSets[id].icon = icon end
            blizzSets[id].equipped = true
        end
    end,
    DeleteEquipmentSet = function(id)
        blizzSets[id] = nil
    end,
}

_G.GetInventoryItemID = function(_, slot) return worn[slot] end
_G.GetInventoryItemLink = function(_, slot) return worn[slot] and links[worn[slot]] or nil end
_G.EquipItemByName = function(itemID, slot)
    if slot then worn[slot] = itemID end
end
_G.C_Item.EquipItemByName = _G.EquipItemByName
_G.C_Item.GetItemInfoInstant = function(id)
    local d = itemInstant[id]
    if d then return id, nil, nil, d[1], d[2], d[3], d[4] end
    return id, nil, nil, "", 134400, 0, 0
end
_G.C_Item.GetItemInfo = function(arg)
    local id = type(arg) == "number" and arg or tonumber(string.match(tostring(arg), "item:(%d+)"))
    return "Item#" .. tostring(id), links[id], 3, 60, 55, nil, nil, 1, nil, (itemInstant[id] and itemInstant[id][2]) or 134400
end
_G.C_Item.GetItemStats = function(link)
    return itemStats[link] or {}
end

local cursorBag, cursorSlot = nil, nil
local depositedItems = {}
_G.NUM_BAG_SLOTS = 0
_G.C_Bank = { FetchPurchasedBankTabIDs = function() return { 6 } end }
_G.C_Container.GetContainerNumSlots = function(b)
    if playerBags[b] then return playerBags[b].slots end
    if bankBags[b] then return bankBags[b].slots end
    return 0
end
_G.C_Container.GetContainerNumFreeSlots = function(b)
    if playerBags[b] then return playerBags[b].free, playerBags[b].bagType end
    if bankBags[b] then return bankBags[b].free, bankBags[b].bagType end
    return 0, 0
end
_G.C_Container.GetContainerItemInfo = function(b, s)
    if playerBags[b] then return playerBags[b].items[s] end
    if bankBags[b] then return bankBags[b].items[s] end
    return nil
end
_G.C_Container.PickupContainerItem = function(b, s)
    if not cursorBag then
        cursorBag, cursorSlot = b, s
    else
        local srcContainer = playerBags[cursorBag] or bankBags[cursorBag]
        local item = srcContainer and srcContainer.items[cursorSlot]
        if item and bankBags[b] then
            depositedItems[item.itemID] = true
            bankBags[b].items[s] = item
            srcContainer.items[cursorSlot] = nil
        elseif item and playerBags[b] then
            playerBags[b].items[s] = item
            srcContainer.items[cursorSlot] = nil
        end
        cursorBag, cursorSlot = nil, nil
    end
end
_G.EquipCursorItem = function(slot)
    if cursorBag and playerBags[cursorBag] and playerBags[cursorBag].items[cursorSlot] then
        worn[slot] = playerBags[cursorBag].items[cursorSlot].itemID
    end
    cursorBag, cursorSlot = nil, nil
end

local mounted, swimming, resting, inInstance = false, false, false, false
_G.IsMounted = function() return mounted end
_G.IsSwimming = function() return swimming end
_G.IsResting = function() return resting end
_G.IsInInstance = function() return inInstance end

-- 1. Native Blizzard sets read cleanly + Tooltip tags work
local baseSets = env.ns.Wardrobe.GetBaseSets()
assert(#baseSets == 2 and baseSets[1].name == "Prot" and baseSets[2].name == "Fury")
local tagNames = env.ns.Wardrobe.GetSetNamesForItem(22255)
assert(#tagNames == 2, "Shared ring 22255 should belong to both Prot and Fury")

-- 2. Smart Generator: Fire Res picks Fire Res Helm (35) + Lavawalker Greaves (20) = 55!
local fireProp = env.ns.Wardrobe.BuildProposal("fire_res")
assert(fireProp.itemCount == 2 and fireProp.totalScore == 55, "Expected 2 Fire Res items totaling 55, got " .. tostring(fireProp.totalScore))
assert(fireProp.slots[1].itemID == 15000 and fireProp.slots[8].itemID == 13527)

-- 3. Smart Generator: Riding picks Carrot on a Stick (11122) + Mithril Spurs boots (13527, ench=464)!
local rideProp = env.ns.Wardrobe.BuildProposal("riding")
assert(rideProp.itemCount == 2, "Expected 2 riding items (Carrot + Spurs boots), got " .. tostring(rideProp.itemCount))
assert(rideProp.slots[8].itemID == 13527 and rideProp.slots[13].itemID == 11122)

-- 4. Save Fire Res proposal as a NATIVE Blizzard C_EquipmentSet (and restore previous Fury set!)
assert(env.ns.Wardrobe.SaveAsBlizzardSet("FireRes", 135824, { [1] = 15000, [8] = 13527 }, true))
env.FlushTimers()
env.FlushTimers()
assert(#createdBlizzSets == 1 and createdBlizzSets[1].name == "FireRes", "Expected native Blizzard set FireRes created")
assert(createdBlizzSets[1].items[1] == 15000 and createdBlizzSets[1].items[8] == 13527)
assert(blizzSets[1].equipped == true, "Previous Fury set should be restored after saving")

-- 5. Accessory Layer with Undo Stack + Mount Auto-Trigger + Instance Guard
local rideLayerId = env.ns.Wardrobe.SaveLayer({
    name = "Riding",
    icon = 132261,
    trigger = "mount",
    slots = { [13] = 11122 },
})
assert(worn[13] == 276743, "Original trinket before mount should be Tank Trinket 276743")

mounted = true
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(rideLayerId) == true, "Riding layer should auto-activate on mount")
assert(worn[13] == 11122, "Carrot on a Stick should be equipped while mounted")

-- Ready-Check Guard detects active Riding layer AND Spec mismatch (real SpecInspector returns string)!
env.ns.Wardrobe.SetBaseSetSpec(0, "protection")
env.ns.SpecInspector.GetUnitSpec = function() return "protection" end
local rcIssues = env.ns.Wardrobe.GetReadyCheckIssues()
assert(#rcIssues == 2, "Expected 2 Wardrobe ReadyCheck issues (Riding layer + Prot spec mismatch), got " .. #rcIssues)

-- Dismount -> Undo stack restores EXACT previous Tank Trinket (276743)!
mounted = false
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(rideLayerId) == false, "Riding layer should auto-deactivate on dismount")
assert(worn[13] == 276743, "Undo stack must restore exact original trinket 276743, got " .. tostring(worn[13]))

-- Inside Dungeon/Raid: mounting must NOT trigger auto-layer!
inInstance = true
mounted = true
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(rideLayerId) == false, "Auto-layers must stay disabled inside dungeons/raids")
inInstance = false
mounted = false

-- 6. Combat Queue: clicking Prot during combat queues it and equips cleanly on combat end
env.inCombat = true
assert(env.ns.Wardrobe.EquipBaseSet(0) == true)
assert(env.ns.Wardrobe.GetPendingBaseSetID() == 0, "Expected Prot queued during combat")
assert(blizzSets[0].equipped == false, "Must NOT equip during combat")
env.inCombat = false
env.ns.Wardrobe.OnCombatEnd()
assert(env.ns.Wardrobe.GetPendingBaseSetID() == nil and blizzSets[0].equipped == true, "Queued Prot set should equip on combat end")

-- 7. Bank Butler: Deposit unused sets moves Prot's inactive items? Switch to Fury first so Prot Helm (10749) is unused, Shared Ring (22255) is protected!
env.ns.Wardrobe.EquipBaseSet(1) -- Fury active (uses 22255, not 10749)
env.ns.ShoppingList.Init()
env:FireEvent("BANKFRAME_OPENED")
env.FlushTimers()
assert(env.ns.Wardrobe.DepositUnusedSetsToBank() == true)
env.FlushTimers()
assert(depositedItems[10749] == true, "Inactive Prot Helm 10749 should be deposited into Bank")
assert(depositedItems[22255] == nil, "Shared Ring 22255 (used by active Fury set) MUST stay in bags!")

-- 8. WardrobeUI Bar Action Descriptor (Left & Right click menu)
local desc = env.ns.WardrobeUI.GetActionDescriptor(env.ns)
assert(desc and desc.key == "wardrobe" and desc.keepIconColor == true and type(desc.onLeftPostClick) == "function")

-- 9. Empirical Forever rating conversion (L60 fallback & live GetCombatRatingBonusForCombatRatingValue)
assert(math.abs(env.ns.Wardrobe.RatingToPercent("hit", 10) - 1.0) < 0.001, "10 hit rating must equal 1% hit")
assert(math.abs(env.ns.Wardrobe.RatingToPercent("crit", 14) - 1.0) < 0.001, "14 crit rating must equal 1% crit")
assert(math.abs(env.ns.Wardrobe.RatingToPercent("dodge", 12) - 1.0) < 0.001, "12 dodge rating must equal 1% dodge")
assert(math.abs(env.ns.Wardrobe.RatingToPercent("parry", 15) - 1.0) < 0.001, "15 parry rating must equal 1% parry")
assert(math.abs(env.ns.Wardrobe.RatingToPercent("block", 5) - 1.0) < 0.001, "5 block rating must equal 1% block")
assert(math.abs(env.ns.Wardrobe.RatingToPercent("defense", 5) - 5.0) < 0.001, "defense rating is 1:1")

-- 10. Naowh.gg spec presets + MH/OH pair logic (Prot = 1H+Shield, Fury = 1H+1H no Shield, Arms = 2H)
links[30001] = "|Hitem:30001:0:0:0|h[Second 1H Axe]|h"
links[30002] = "|Hitem:30002:0:0:0|h[Big 2H Greatsword]|h"
itemInstant[30001] = { "INVTYPE_WEAPON", 132400, 2, 0 }
itemInstant[30002] = { "INVTYPE_2HWEAPON", 135328, 2, 8 }
itemStats[links[30001]] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 45, ITEM_MOD_STRENGTH_SHORT = 10 }
itemStats[links[30002]] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 58, ITEM_MOD_STRENGTH_SHORT = 20 }
playerBags[0].items[1] = { itemID = 10749, hyperlink = links[10749], stackCount = 1 } -- restore Prot Helm
playerBags[0].items[5] = { itemID = 30001, hyperlink = links[30001], stackCount = 1 }
playerBags[0].items[6] = { itemID = 30002, hyperlink = links[30002], stackCount = 1 }

local protProp = env.ns.Wardrobe.BuildProposal("warrior_prot")
assert(protProp.slots[1].itemID == 10749, "Prot must pick Prot Helm (Def/Stam/Armor)")
assert(protProp.slots[1].isEquipped == false and protProp.slots[1].delta > 0 and protProp.slots[1].link == links[10749],
    "Bag swap entry must report isEquipped=false, positive delta and hyperlink")
assert(protProp.slots[16].itemID == 279259 and protProp.slots[16].isEquipped == true, "Equipped MH must report isEquipped=true")
assert(protProp.slots[17].itemID == 278992 and protProp.swapCount >= 1, "Prot must pick 1H + Shield and track swapCount")

local furyProp = env.ns.Wardrobe.BuildProposal("warrior_fury")
assert(furyProp.slots[1].itemID == 20521, "Fury must pick Fury Helm (Str/Crit)")
assert(furyProp.slots[16].itemID == 279259 and furyProp.slots[17].itemID == 30001, "Fury must prefer 1H+1H pair over weaker 2H and never equip Shield")

local armsProp = env.ns.Wardrobe.BuildProposal("warrior_arms")
assert(armsProp.slots[16].itemID == 30002 and armsProp.slots[17] == nil, "Arms must pick 2H weapon with empty OH")

-- 11. Custom Weights, Reset & Pawn String Import (auto-converts Rating -> % using Forever factors!)
assert(env.ns.Wardrobe.SetCustomWeight("warrior_fury", "str", 2.5) == true)
local effCustom = env.ns.Wardrobe.GetEffectiveWeights("warrior_fury")
assert(effCustom.isCustom == true and effCustom.weights.str == 2.5)
assert(env.ns.Wardrobe.ResetCustomWeights("warrior_fury") == true)
local effReset = env.ns.Wardrobe.GetEffectiveWeights("warrior_fury")
assert(effReset.isCustom == false and effReset.weights.str == 1.0)

local okPawn, cntPawn = env.ns.Wardrobe.ImportPawnString(
    "warrior_fury",
    '( Pawn: v1: "My Fury": Class=Warrior, Strength=1, HitRating=1.5, CritRating=1.0, ExpertiseRating=1.2, Dps=6.5 )'
)
assert(okPawn == true and cntPawn == 5, "Expected 5 stats imported from Pawn string, got " .. tostring(cntPawn))
local effPawn = env.ns.Wardrobe.GetEffectiveWeights("warrior_fury")
assert(effPawn.isCustom == true)
assert(effPawn.weights.str == 1.0)
assert(math.abs(effPawn.weights.hitPct - 15.0) < 0.01, "HitRating=1.5 * 10 must become hitPct=15.0")
assert(math.abs(effPawn.weights.critPct - 14.0) < 0.01, "CritRating=1.0 * 14 must become critPct=14.0")
assert(math.abs(effPawn.weights.expPct - 12.0) < 0.01, "ExpertiseRating=1.2 * 10 must become expPct=12.0")
assert(effPawn.weights.dps == 6.5)

-- 12. DeleteBaseSet & Icon Picker catalog
local icons = env.ns.Wardrobe.GetIconChoices({ [1] = 20521, [16] = 279259 })
assert(#icons >= 25 and icons[1] == 133131, "Icon choices must start with set item icons followed by curated catalog")
assert(env.ns.Wardrobe.DeleteBaseSet(2) == true, "DeleteBaseSet must delete existing Blizzard set")
assert(blizzSets[2] == nil, "Deleted Blizzard set must be removed from store")

-- 13. WithdrawLayerFromBank pulls manual layer items back out of Bank into player bags
bankBags[6].items[2] = { itemID = 15000, hyperlink = links[15000], stackCount = 1 }
playerBags[0].items[3] = nil -- free slot in player bag
local fireLayerId = env.ns.Wardrobe.SaveLayer({ name = "FireLayer", trigger = "none", slots = { [1] = 15000 } })
assert(env.ns.Wardrobe.WithdrawLayerFromBank(fireLayerId) == true, "WithdrawLayerFromBank must withdraw layer item from bank")
env.FlushTimers()
assert(bankBags[6].items[2] == nil and playerBags[0].items[3] and playerBags[0].items[3].itemID == 15000,
    "Withdrawn layer item 15000 must move from bank into player bag")

-- 14. Argent Dawn preset (prefers Seal 13209 over Commission 12846; respects trinketSlot 13 vs 14)
links[12846] = "|Hitem:12846:0:0:0|h[Argent Dawn Commission]|h"
links[13209] = "|Hitem:13209:0:0:0|h[Seal of the Dawn]|h"
itemInstant[12846] = { "INVTYPE_TRINKET", 133440, 4, 0 }
itemInstant[13209] = { "INVTYPE_TRINKET", 133441, 4, 0 }
playerBags[0].items[2] = { itemID = 12846, hyperlink = links[12846], stackCount = 1 }
playerBags[0].items[4] = { itemID = 13209, hyperlink = links[13209], stackCount = 1 }

local adProp14 = env.ns.Wardrobe.BuildProposal("argent_dawn", { trinketSlot = 14 })
assert(adProp14.itemCount == 1 and adProp14.slots[14] and adProp14.slots[14].itemID == 13209 and adProp14.slots[13] == nil,
    "Argent Dawn must prefer Seal of the Dawn (13209) over Commission (12846) in chosen Trinket Slot 14")
local adProp13 = env.ns.Wardrobe.BuildProposal("argent_dawn", { trinketSlot = 13 })
assert(adProp13.itemCount == 1 and adProp13.slots[13] and adProp13.slots[13].itemID == 13209 and adProp13.slots[14] == nil,
    "Argent Dawn must target Trinket Slot 13 when requested")

-- 15. Zone/Instance auto-trigger (Stratholme 329 / Scholomance 289): activates even with disableAutoInInstance=true,
-- does NOT trigger false Ready-Check warning inside Stratholme, and restores previous trinket on exit!
worn[14] = 276743 -- original Trinket 2
local adLayerId = env.ns.Wardrobe.SaveLayer({
    name = "Argent Dawn",
    icon = 133440,
    trigger = "zone",
    zones = env.ns.Wardrobe.DEFAULT_ARGENT_ZONES,
    slots = { [14] = 13209 },
})
local curInstName, curInstType, curInstID = "", "none", 0
_G.GetInstanceInfo = function()
    return curInstName, curInstType, 0, "", 5, 0, false, curInstID, 5, 0
end
inInstance = true
curInstName, curInstType, curInstID = "Stratholme", "party", 329
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(adLayerId) == true, "Argent Dawn zone layer must auto-activate inside Stratholme")
assert(worn[14] == 13209, "Seal of the Dawn must be equipped in slot 14 inside Stratholme")

-- Ready-Check inside Stratholme must NOT complain about the active Argent Dawn layer!
env.ns.SpecInspector.GetUnitSpec = function() return nil end
local rcInStrat = env.ns.Wardrobe.GetReadyCheckIssues()
assert(#rcInStrat == 0, "Matching active zone layer must NOT emit Ready-Check warning, got " .. tostring(#rcInStrat))

-- Leaving Stratholme restores original trinket via Undo stack!
inInstance = false
curInstName, curInstType, curInstID = "", "none", 0
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(adLayerId) == false, "Zone layer must auto-deactivate when leaving Stratholme")
assert(worn[14] == 276743, "Undo stack must restore previous trinket 276743 after leaving Stratholme")

-- 16. 2H weapon in Layer (e.g. Fishing Pole / Hydrocane) automatically snapshots & restores Shield (slot 17)!
worn[16] = 279259 -- 1H Sword
worn[17] = 278992 -- Shield
links[9452] = "|Hitem:9452:0:0:0|h[Hydrocane]|h"
itemInstant[9452] = { "INVTYPE_2HWEAPON", 135145, 2, 10 }
local swim2HLayer = env.ns.Wardrobe.SaveLayer({ name = "SwimStaff", trigger = "swim", slots = { [16] = 9452 } })
env.clock = 3000
swimming = true
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(swim2HLayer) == true and worn[16] == 9452, "Swim 2H layer must equip Hydrocane")
worn[17] = nil -- WoW un-equips shield when 2H staff is equipped!

-- Brief surface hop (0.4s out of water): 1.0s swim debounce MUST keep layer active!
swimming = false
env.clock = 3000.4
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(swim2HLayer) == true, "0.4s surface hop must NOT flicker swim layer off")
-- After >= 1.0s out of water: layer deactivates AND restores BOTH 1H Sword (16) AND Shield (17)!
env.clock = 3001.6
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(swim2HLayer) == false, "Swim layer must deactivate after 1s debounce")
assert(worn[16] == 279259 and worn[17] == 278992, "2H Undo stack MUST restore both 1H Sword (16) and Shield (17)!")

-- 17. On-Use trinket protection: auto-swap dodges On-Use trinket in slot 13 into passive slot 14 (and skips if both are On-Use)
local onUseItems = { [40001] = "Diamond Flask", [40002] = "Lifegiving Gem" }
_G.C_Item.GetItemSpell = function(id) return onUseItems[id], onUseItems[id] and 24427 or nil end
worn[13] = 40001 -- On-Use Diamond Flask
worn[14] = 276743 -- Passive Tank Trinket
env.ns.db.wardrobe.protectOnUseTrinkets = true
mounted = true
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(worn[13] == 40001, "On-Use trinket in slot 13 must NOT be swapped out on mount!")
assert(worn[14] == 11122, "Carrot on a Stick should smartly dodge into passive slot 14!")
mounted = false
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(worn[14] == 276743 and worn[13] == 40001, "Undo must restore passive slot 14 back to 276743")

-- 18. Dual-Spec auto-switch: both talent-tree keys ("protection" -> "fury") AND Dual-Spec slots ("spec1" -> "spec2")!
env.ns.db.wardrobe.autoSpecSwitch = true
env.ns.Wardrobe.SetBaseSetSpec(0, "protection")
env.ns.Wardrobe.SetBaseSetSpec(1, "fury")
local mockSpecStr = "protection"
local mockSpecGroup = 1
env.ns.SpecInspector.GetUnitSpec = function() return mockSpecStr end
_G.C_SpecializationInfo = { GetActiveSpecGroup = function() return mockSpecGroup end }
env.ns.Wardrobe.EquipBaseSet(0) -- Start in Prot
env.ns.Wardrobe.EvaluateAutoTriggers() -- Seed lastSpecKey = "protection|spec1"
assert(blizzSets[0].equipped == true)
-- Switch talent spec to Fury -> auto-equips Fury set (1)!
mockSpecStr = "fury"
mockSpecGroup = 2
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(blizzSets[1].equipped == true, "Dual-Spec switch to Fury must auto-equip Fury set!")
-- Now link by Primary/Secondary slot ("spec1" / "spec2") even if both builds share same tree!
env.ns.Wardrobe.SetBaseSetSpec(0, "spec1")
env.ns.Wardrobe.SetBaseSetSpec(1, "spec2")
mockSpecGroup = 1
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(blizzSets[0].equipped == true, "Switching to Primary spec1 must auto-equip set linked to spec1!")

-- 19. Symmetric ring pair no-op swap prevention + Dual-Wield OH->MH move metadata
links[50001] = "|Hitem:50001:0:0:0|h[Magma Forged Band]|h"
links[50002] = "|Hitem:50002:0:0:0|h[Myrmidon's Signet]|h"
itemInstant[50001] = { "INVTYPE_FINGER", 133345, 4, 0 }
itemInstant[50002] = { "INVTYPE_FINGER", 133346, 4, 0 }
itemStats[links[50001]] = { ITEM_MOD_STRENGTH_SHORT = 10, ITEM_MOD_AGILITY_SHORT = 10 }
itemStats[links[50002]] = { ITEM_MOD_STRENGTH_SHORT = 11, ITEM_MOD_AGILITY_SHORT = 10 }
-- Player already wears the slightly lower-scoring ring in slot 11 and higher-scoring in slot 12!
worn[11] = 50001
worn[12] = 50002
local propSym = env.ns.Wardrobe.BuildProposal("warrior_fury")
assert(propSym.slots[11] and propSym.slots[11].itemID == 50001 and propSym.slots[11].isEquipped == true,
    "Ring in slot 11 must stay in slot 11 without zero-sum swap!")
assert(propSym.slots[12] and propSym.slots[12].itemID == 50002 and propSym.slots[12].isEquipped == true,
    "Ring in slot 12 must stay in slot 12 without zero-sum swap!")

-- Dual-Wield OH -> MH move tracks wornSlot and equippedItemID for UI transparency & keep-equipped uncheck
links[11684] = "|Hitem:11684:0:0:0|h[Ironfoe]|h"
itemInstant[11684] = { "INVTYPE_WEAPONMAINHAND", 135847, 2, 4 }
itemStats[links[11684]] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 43.54 }
worn[16] = 11684
worn[17] = 279259 -- Ironwood Blade (higher flat score in MH)
local propDW = env.ns.Wardrobe.BuildProposal("warrior_fury")
assert(propDW.slots[16] and propDW.slots[16].itemID == 279259
    and propDW.slots[16].wornSlot == 17 and propDW.slots[16].equippedItemID == 11684,
    "OH->MH weapon proposal must report wornSlot=17 and equippedItemID=11684")

-- 20. Scholomance portal scenario: Mounted Riding (slot 13) + Zone Argent Dawn (slot 14) with On-Use trinket on slot 14!
-- Phase 1 must deactivate Riding FIRST (restoring slot 13), Phase 2 must equip Seal of the Dawn in chosen slot 14
-- despite protectOnUseTrinkets=true (Zone layers always honor their configured slot!).
onUseItems[1490] = "Guarded"
worn[13] = 276743 -- Passive trinket
worn[14] = 1490   -- On-Use trinket ("Guarded")
playerBags[0].items[2] = { itemID = 11122, hyperlink = links[11122], stackCount = 1 } -- Carrot on a Stick
playerBags[0].items[4] = { itemID = 13209, hyperlink = links[13209], stackCount = 1 } -- Seal of the Dawn
env.ns.db.wardrobe.protectOnUseTrinkets = true

mounted = true
inInstance = false
curInstName, curInstType, curInstID = "", "none", 0
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(rideLayerId) == true and worn[13] == 11122, "Riding active before entering portal")

-- Enter Scholomance (instance 289) while dismounted by portal
mounted = false
inInstance = true
curInstName, curInstType, curInstID = "Scholomance", "party", 289
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(rideLayerId) == false, "Riding must auto-deactivate in Phase 1 on instance entry")
assert(worn[13] == 276743, "Slot 13 must be restored to passive trinket 276743")
assert(env.ns.Wardrobe.IsLayerActive(adLayerId) == true, "Argent Dawn zone layer must activate in Scholomance")
assert(worn[14] == 13209, "Argent Dawn zone layer must equip Seal of the Dawn in chosen slot 14 even over On-Use 1490")

-- Leave Scholomance -> restores On-Use trinket 1490 to slot 14!
inInstance = false
curInstName, curInstType, curInstID = "", "none", 0
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(adLayerId) == false and worn[14] == 1490,
    "Leaving Scholomance must restore On-Use trinket 1490 to slot 14")

-- 21. Both trinkets On-Use on transient mount layer -> must NOT silently mark Riding as active!
worn[13] = 40001 -- On-Use
worn[14] = 40002 -- On-Use
mounted = true
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(rideLayerId) == false,
    "Riding layer must NOT become active when all slots are skipped by On-Use trinket protection")
mounted = false

-- 22. Loading-screen guard: if all worn slots temporarily read nil, EvaluateAutoTriggers must skip without saving EMPTY!
local savedWorn = {}
for k, v in pairs(worn) do savedWorn[k] = v; worn[k] = nil end
inInstance = true
curInstName, curInstType, curInstID = "Scholomance", "party", 289
env.ns.Wardrobe.EvaluateAutoTriggers()
assert(env.ns.Wardrobe.IsLayerActive(adLayerId) == false,
    "Must NOT activate zone layer while inventory slots are still unpopulated during loading screen")
for k, v in pairs(savedWorn) do worn[k] = v end

print("Wardrobe & WardrobeUI tests passed")
