local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Core Weapon Enhancement (Sharpening/Weightstones, Oils & Lures)
-- =============================================================================
-- Works across all classes (Melee stones, Caster/Healer wizard & mana oils,
-- and Fishing lures when a fishing pole is equipped).
-- Live-verified in WoW Forever 1.60.1 (Build 71619, 31.12.2026):
--   - C_PaperDollInfo.GetTemporaryEnchantmentInfo(16/17) & C_Item.GetWeaponEnchantInfo(0/1)
--     are 100% plain both out of and in combat.
--   - Windfury / Shaman imbues no longer overwrite temporary stones/oils in Forever.
--   - SecureActionButtonTemplate type1="item" + target-slot1="16"/"17" applies cleanly.
-- =============================================================================

local WeaponEnhancement = {}
ns.WeaponEnhancement = WeaponEnhancement

local INVSLOT_MH = 16
local INVSLOT_OH = 17

local DEFAULT_ENH_ICON = 135252 -- Dense Sharpening Stone

-- Weapon subClassIDs (classID == 2)
local BLADE_SUBCLASSES = {
    [0] = true,  -- 1H Axe
    [1] = true,  -- 2H Axe
    [6] = true,  -- Polearm
    [7] = true,  -- 1H Sword
    [8] = true,  -- 2H Sword
    [15] = true, -- Dagger
}
local BLUNT_SUBCLASSES = {
    [4] = true,  -- 1H Mace
    [5] = true,  -- 2H Mace
    [10] = true, -- Staff
    [13] = true, -- Fist Weapon
}
local FISHING_POLE_SUBCLASS = 20

-- Known items for smart auto-selection priority (any unknown class=0/8 item still shows in flyout!).
local KNOWN_ENHANCEMENTS = {
    -- Sharpening Stones (blades)
    [2862]  = { tier = 10, kind = "blade", label = "Rough Sharpening Stone" },
    [2863]  = { tier = 20, kind = "blade", label = "Coarse Sharpening Stone" },
    [2871]  = { tier = 30, kind = "blade", label = "Heavy Sharpening Stone" },
    [7964]  = { tier = 40, kind = "blade", label = "Solid Sharpening Stone" },
    [12404] = { tier = 50, kind = "blade", label = "Dense Sharpening Stone" },
    [23122] = { tier = 60, kind = "blade", label = "Consecrated Sharpening Stone" },
    [18262] = { tier = 70, kind = "blade", label = "Elemental Sharpening Stone" },
    -- Weightstones (blunt)
    [3239]  = { tier = 10, kind = "blunt", label = "Rough Weightstone" },
    [3240]  = { tier = 20, kind = "blunt", label = "Coarse Weightstone" },
    [3241]  = { tier = 30, kind = "blunt", label = "Heavy Weightstone" },
    [7965]  = { tier = 40, kind = "blunt", label = "Solid Weightstone" },
    [12643] = { tier = 50, kind = "blunt", label = "Dense Weightstone" },
    -- Wizard & Mana Oils (all weapons / casters & healers)
    [20744] = { tier = 15, kind = "oil", label = "Minor Wizard Oil" },
    [20745] = { tier = 16, kind = "oil", label = "Minor Mana Oil" },
    [20746] = { tier = 35, kind = "oil", label = "Lesser Wizard Oil" },
    [20747] = { tier = 36, kind = "oil", label = "Lesser Mana Oil" },
    [20750] = { tier = 55, kind = "oil", label = "Wizard Oil" },
    [23123] = { tier = 62, kind = "oil", label = "Blessed Wizard Oil" },
    [20748] = { tier = 65, kind = "oil", label = "Brilliant Mana Oil" },
    [20749] = { tier = 70, kind = "oil", label = "Brilliant Wizard Oil" },
    -- Fishing Lures (auto-picked only when Fishing Pole is equipped; always selectable in flyout)
    [6529]  = { tier = 1, kind = "lure", label = "Shiny Bauble" },
    [6530]  = { tier = 2, kind = "lure", label = "Nightcrawlers" },
    [6532]  = { tier = 3, kind = "lure", label = "Bright Baubles" },
    [6811]  = { tier = 4, kind = "lure", label = "Aquadynamic Fish Lens" },
    [7307]  = { tier = 5, kind = "lure", label = "Flesh Eating Worm" },
    [6533]  = { tier = 6, kind = "lure", label = "Aquadynamic Fish Attractor" },
}

local CASTER_CLASSES = {
    MAGE = true,
    PRIEST = true,
    WARLOCK = true,
}

local state = {
    isDualWield = false,
    isFishingPole = false,
    mhKind = nil, -- "blade" | "blunt" | "fishing" | nil
    ohKind = nil,
    mh = { active = false, remaining = 0, expirationTime = 0, duration = 1800, enchantID = 0, iconID = nil },
    oh = { active = false, remaining = 0, expirationTime = 0, duration = 1800, enchantID = 0, iconID = nil },
    bagItems = {},
    selectedItemID = nil,
    selectedCount = 0,
    selectedIconID = DEFAULT_ENH_ICON,
    selectedName = nil,
    selectedKind = nil,
    nextTargetSlot = INVSLOT_MH,
}

local function GetReagentsDB()
    return ns.db and ns.db.reagents or nil
end

function WeaponEnhancement.IsEnabled()
    local rdb = GetReagentsDB()
    return (not rdb) or (rdb.showWeaponEnhButton ~= false)
end

function WeaponEnhancement.SetEnabled(enabled)
    local rdb = GetReagentsDB()
    if not rdb then
        return
    end
    rdb.showWeaponEnhButton = enabled and true or false
    if ns.RequestRefresh then
        ns.RequestRefresh("WEAPON_ENH_CONFIG")
    end
end

function WeaponEnhancement.GetSelectedItemID()
    local rdb = GetReagentsDB()
    return (rdb and type(rdb.selectedWeaponEnhID) == "number" and rdb.selectedWeaponEnhID > 0)
        and rdb.selectedWeaponEnhID or nil
end

function WeaponEnhancement.SetSelectedItemID(itemID)
    local rdb = GetReagentsDB()
    if not rdb then
        return
    end
    if type(itemID) == "number" and itemID > 0 then
        rdb.selectedWeaponEnhID = itemID
    else
        rdb.selectedWeaponEnhID = nil
    end
    if ns.RequestRefresh then
        ns.RequestRefresh("WEAPON_ENH_CONFIG")
    end
end

local function GetWeaponKind(invSlot)
    if type(GetInventoryItemID) ~= "function" then
        return nil
    end
    local okId, itemID = pcall(GetInventoryItemID, "player", invSlot)
    if not okId or type(itemID) ~= "number" then
        return nil
    end
    if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local okInst, _, _, _, _, _, classID, subClassID = pcall(C_Item.GetItemInfoInstant, itemID)
        if okInst and classID == 2 then
            if subClassID == FISHING_POLE_SUBCLASS then
                return "fishing"
            elseif BLADE_SUBCLASSES[subClassID] then
                return "blade"
            elseif BLUNT_SUBCLASSES[subClassID] then
                return "blunt"
            end
        end
    end
    return nil
end

-- Name patterns used to allow future/Forever weapon stones, oils, poisons & lures under class 0/8
-- while excluding unrelated "Other" consumables such as Campfire Kits or vouchers.
local WEAPON_ENH_NAME_PATTERNS = {
    "sharpening", "weightstone", "wetzstein", "gewichtsstein",
    "wizard oil", "mana oil", "weapon oil", "zauberöl", "manaöl", "waffenöl",
    "poison", "bauble", "nightcrawler", "attractor", "fish lens", "fishing lure", "köder",
}

function WeaponEnhancement.IsWeaponEnhancementItem(itemID, itemName)
    if type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    if KNOWN_ENHANCEMENTS[itemID] then
        return true
    end
    if WeaponEnhancement.GetSelectedItemID() == itemID then
        return true
    end
    local name = itemName
    if (type(name) ~= "string" or name == "") and C_Item and type(C_Item.GetItemInfo) == "function" then
        local ok, n = pcall(C_Item.GetItemInfo, itemID)
        if ok and type(n) == "string" then
            name = n
        end
    end
    if type(name) == "string" and name ~= "" then
        local lower = string.lower(name)
        for i = 1, #WEAPON_ENH_NAME_PATTERNS do
            if string.find(lower, WEAPON_ENH_NAME_PATTERNS[i], 1, true) then
                return true
            end
        end
    end
    return false
end

local function ReadWeaponEnchantSlot(invSlot)
    local result = { active = false, remaining = 0, expirationTime = 0, duration = 1800, enchantID = 0, iconID = nil }
    local now = (type(GetTime) == "function") and GetTime() or 0
    local cSlot = (invSlot == INVSLOT_OH) and 1 or 0

    -- Primary check via C_Item.GetWeaponEnchantInfo(0=MH, 1=OH):
    -- Strictly ignore Shaman imbues (type == 3) so Flametongue/Rockbiter/Windfury never
    -- masquerade as a sharpening stone or wizard oil.
    local hasDetailedList = false
    if C_Item and type(C_Item.GetWeaponEnchantInfo) == "function" then
        local okL, list = pcall(C_Item.GetWeaponEnchantInfo, cSlot)
        if okL and type(list) == "table" and #list > 0 then
            hasDetailedList = true
            for i = 1, #list do
                local e = list[i]
                if type(e) == "table" and e.hasEnchant and e.type ~= 3
                    and not (ns.IsSecret and ns.IsSecret(e.hasEnchant))
                then
                    result.active = true
                    if type(e.enchantID) == "number" and not (ns.IsSecret and ns.IsSecret(e.enchantID)) then
                        result.enchantID = e.enchantID
                    end
                    if type(e.enchantIconID) == "number" and e.enchantIconID > 0
                        and not (ns.IsSecret and ns.IsSecret(e.enchantIconID))
                    then
                        result.iconID = e.enchantIconID
                    end
                    if type(e.expiration) == "number" and e.expiration > 0
                        and not (ns.IsSecret and ns.IsSecret(e.expiration))
                    then
                        local remSec = math.max(0, e.expiration / 1000)
                        result.remaining = remSec
                        result.expirationTime = now + remSec
                        result.duration = (remSec > 1800) and 3600 or 1800
                    end
                    break
                end
            end
        end
    end

    -- Read remaining time from C_PaperDollInfo.GetTemporaryEnchantmentInfo(16/17).
    -- When C_Item.GetWeaponEnchantInfo was available, only enrich if a non-imbue enchant is actually active
    -- and matches enchantID (since GetTemporaryEnchantmentInfo prioritizes Shaman imbues).
    if C_PaperDollInfo and type(C_PaperDollInfo.GetTemporaryEnchantmentInfo) == "function" then
        local ok, info = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, invSlot)
        if ok and type(info) == "table" and type(info.enchantID) == "number" and info.enchantID > 0
            and not (ns.IsSecret and ns.IsSecret(info.enchantID))
        then
            local matches = (not hasDetailedList)
                or (result.active and (result.enchantID == 0 or result.enchantID == info.enchantID))
            if matches then
                local remMs = (type(info.remainingTimeMs) == "number" and not (ns.IsSecret and ns.IsSecret(info.remainingTimeMs)))
                    and info.remainingTimeMs or 0
                local remSec = math.max(0, remMs / 1000)
                result.active = true
                result.enchantID = info.enchantID
                if remSec > 0 then
                    result.remaining = remSec
                    result.expirationTime = now + remSec
                    result.duration = (remSec > 1800) and 3600 or 1800
                end
            end
        end
    end

    -- Fallback: global GetWeaponEnchantInfo() (only if detailed C_Item list was unavailable or matched).
    if ((not hasDetailedList and not result.active) or (result.active and result.remaining <= 0))
        and type(GetWeaponEnchantInfo) == "function"
    then
        local ok, hasMH, mhExp, _, mhId, hasOH, ohExp, _, ohId = pcall(GetWeaponEnchantInfo)
        if ok then
            local has = (invSlot == INVSLOT_OH) and hasOH or hasMH
            local expMs = (invSlot == INVSLOT_OH) and ohExp or mhExp
            local eid = (invSlot == INVSLOT_OH) and ohId or mhId
            if has and not (ns.IsSecret and ns.IsSecret(has)) then
                local eidNum = (type(eid) == "number" and not (ns.IsSecret and ns.IsSecret(eid))) and eid or 0
                local matches = (not hasDetailedList)
                    or (result.active and (result.enchantID == 0 or result.enchantID == eidNum))
                if matches then
                    local remSec = (type(expMs) == "number" and not (ns.IsSecret and ns.IsSecret(expMs))) and math.max(0, expMs / 1000) or 0
                    result.active = true
                    if eidNum > 0 then
                        result.enchantID = eidNum
                    end
                    if remSec > 0 then
                        result.remaining = remSec
                        result.expirationTime = now + remSec
                        result.duration = (remSec > 1800) and 3600 or 1800
                    end
                end
            end
        end
    end

    return result
end

-- Scans player bags for all weapon enhancements / class=0, subClass=8 consumables.
function WeaponEnhancement.ScanBagEnhancements()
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
                    local known = KNOWN_ENHANCEMENTS[id]
                    local instIcon = nil
                    local isEnhancement = (known ~= nil)
                    if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
                        local okInst, _, _, _, _, iconID, cId, scId = pcall(C_Item.GetItemInfoInstant, id)
                        if okInst then
                            instIcon = iconID
                            if (not isEnhancement) and cId == 0 and scId == 8 then
                                isEnhancement = WeaponEnhancement.IsWeaponEnhancementItem(id)
                            end
                        end
                    end

                    if isEnhancement then
                        local entry = byId[id]
                        if not entry then
                            local meta = ns.ReagentManager and ns.ReagentManager.GetItemMeta
                                and ns.ReagentManager.GetItemMeta(id, known and known.label, 20)
                                or { name = (known and known.label) or tostring(id), iconID = instIcon or DEFAULT_ENH_ICON, stackSize = 20 }
                            local kind = (known and known.kind) or "other"
                            local tier = (known and known.tier) or 12
                            entry = {
                                itemID = id,
                                name = meta.name,
                                iconID = meta.iconID or instIcon or DEFAULT_ENH_ICON,
                                kind = kind,
                                tier = tier,
                                isKnown = (known ~= nil),
                                count = 0,
                            }
                            byId[id] = entry
                            list[#list + 1] = entry
                        end
                        entry.count = entry.count + (info.stackCount or 1)
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b)
        local aLure = (a.kind == "lure") and 1 or 0
        local bLure = (b.kind == "lure") and 1 or 0
        if aLure ~= bLure then
            return aLure < bLure -- keep lures at the end of the flyout unless fishing
        end
        if a.tier ~= b.tier then
            return a.tier > b.tier
        end
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.itemID > b.itemID
    end)

    return list
end

local function ScoreAutoCandidate(item, weaponKind, isCaster)
    if weaponKind == "fishing" then
        return (item.kind == "lure") and (1000 + item.tier) or -1
    end
    if item.kind == "lure" then
        return -1 -- never auto-pick fishing lures on combat weapons
    end
    if isCaster then
        if item.kind == "oil" then
            return 500 + item.tier
        elseif item.kind == "other" then
            return 100 + item.tier
        end
        return -1
    end
    if item.kind == "oil" then
        return 300 + item.tier
    end
    if weaponKind == "blade" and item.kind == "blade" then
        return 450 + item.tier
    end
    if weaponKind == "blunt" and item.kind == "blunt" then
        return 450 + item.tier
    end
    if item.kind == "other" then
        return 120 + item.tier
    end
    return 10 + item.tier
end

function WeaponEnhancement.RefreshState(core)
    core = core or ns
    local isDW = false
    if C_PaperDollInfo and type(C_PaperDollInfo.OffhandHasWeapon) == "function" then
        local okW, val = pcall(C_PaperDollInfo.OffhandHasWeapon)
        if okW and val and not (core.IsSecret and core.IsSecret(val)) then
            isDW = true
        end
    end
    state.isDualWield = isDW
    state.mhKind = GetWeaponKind(INVSLOT_MH)
    state.ohKind = isDW and GetWeaponKind(INVSLOT_OH) or nil
    state.isFishingPole = (state.mhKind == "fishing")

    state.mh = ReadWeaponEnchantSlot(INVSLOT_MH)
    state.oh = isDW and ReadWeaponEnchantSlot(INVSLOT_OH)
        or { active = false, remaining = 0, expirationTime = 0, duration = 1800, enchantID = 0, iconID = nil }

    local threshold = (core and core.db and core.db.buffRefreshThreshold) or 300
    local mhNeeds = (not state.mh.active) or (state.mh.remaining <= threshold)
    local ohNeeds = isDW and ((not state.oh.active) or (state.oh.remaining <= threshold))
    local nextSlot = INVSLOT_MH
    if (not mhNeeds) and ohNeeds then
        nextSlot = INVSLOT_OH
    end
    state.nextTargetSlot = nextSlot

    local bagItems = WeaponEnhancement.ScanBagEnhancements()
    state.bagItems = bagItems

    local classFile = nil
    if type(UnitClass) == "function" then
        local _, cf = UnitClass("player")
        classFile = cf
    end
    local isCaster = (classFile and CASTER_CLASSES[classFile]) and true or false
    local targetWeaponKind = (nextSlot == INVSLOT_OH) and state.ohKind or state.mhKind
    local selectedID = WeaponEnhancement.GetSelectedItemID()
    local chosen = nil

    if selectedID then
        for i = 1, #bagItems do
            if bagItems[i].itemID == selectedID then
                chosen = bagItems[i]
                break
            end
        end
        if not chosen then
            local known = KNOWN_ENHANCEMENTS[selectedID]
            local meta = core.ReagentManager and core.ReagentManager.GetItemMeta
                and core.ReagentManager.GetItemMeta(selectedID, known and known.label, 20)
                or { name = (known and known.label) or tostring(selectedID), iconID = DEFAULT_ENH_ICON }
            chosen = {
                itemID = selectedID,
                name = meta.name,
                iconID = meta.iconID or DEFAULT_ENH_ICON,
                kind = known and known.kind or "other",
                count = 0,
            }
        end
    else
        local bestScore = -1
        for i = 1, #bagItems do
            local score = ScoreAutoCandidate(bagItems[i], targetWeaponKind, isCaster)
            if score > bestScore then
                bestScore = score
                chosen = bagItems[i]
            end
        end
    end

    if chosen then
        state.selectedItemID = chosen.itemID
        state.selectedCount = chosen.count or 0
        state.selectedIconID = chosen.iconID or DEFAULT_ENH_ICON
        state.selectedName = chosen.name
        state.selectedKind = chosen.kind
    else
        state.selectedItemID = nil
        state.selectedCount = 0
        state.selectedIconID = DEFAULT_ENH_ICON
        state.selectedName = nil
        state.selectedKind = nil
    end
end

function WeaponEnhancement.GetState()
    return state
end

-- Supplies integration: tracks the active/pinned weapon stone or oil in ReagentManager & ShoppingList.
function WeaponEnhancement.GetSpecs()
    if ns.activeModule and ns.activeModule.handlesWeaponEnhancements then
        return {}
    end
    local rdb = GetReagentsDB()
    if rdb and rdb.trackWeaponEnh == false then
        return {}
    end
    if state.selectedKind == "lure" then
        return {}
    end
    local id = state.selectedItemID
    if type(id) ~= "number" or id <= 0 then
        return {}
    end
    -- Only track known stones/oils or explicitly pinned items so random bag enhancements don't clutter supplies.
    local isPinned = (WeaponEnhancement.GetSelectedItemID() == id)
    if (not isPinned) and (not KNOWN_ENHANCEMENTS[id]) then
        return {}
    end
    return {
        {
            itemID = id,
            label = state.selectedName,
            stackSize = 20,
            defaultLow = 3,
            defaultTarget = 10,
            learned = true,
            source = "weapon",
        },
    }
end

function WeaponEnhancement.GetActionDescriptor(core)
    core = core or ns
    WeaponEnhancement.RefreshState(core)

    local C = (core.ActionUtil and core.ActionUtil.COLORS) or {
        ok = { 0.45, 0.90, 0.55 },
        warn = { 0.95, 0.78, 0.30 },
        alert = { 0.95, 0.42, 0.42 },
        muted = { 0.72, 0.76, 0.84 },
    }
    local threshold = (core.db and core.db.buffRefreshThreshold) or 300
    local enabled = WeaponEnhancement.IsEnabled()
    local hiddenByModule = (core.activeModule and core.activeModule.handlesWeaponEnhancements and (not state.isFishingPole)) and true or false
    local hasAny = (state.selectedItemID ~= nil) or (#state.bagItems > 0) or state.mh.active or (state.isDualWield and state.oh.active)
    local visible = enabled and hasAny and (not hiddenByModule)

    local mhOk = state.mh.active and (state.mh.remaining > threshold)
    local ohOk = (not state.isDualWield) or (state.oh.active and (state.oh.remaining > threshold))

    local activeIcon = state.mh.iconID or (state.isDualWield and state.oh.iconID) or state.selectedIconID or DEFAULT_ENH_ICON
    local borderState, statusText, statusColor = "normal", L.WARRIOR_STONE_NONE, C.muted
    local timer = nil

    if mhOk and ohOk then
        borderState = "ok"
        statusColor = C.ok
        local minRem = state.mh.remaining
        local minExp = state.mh.expirationTime
        local minDur = state.mh.duration
        if state.isDualWield and state.oh.remaining < minRem then
            minRem = state.oh.remaining
            minExp = state.oh.expirationTime
            minDur = state.oh.duration
        end
        if minRem > 0 then
            statusText = state.isDualWield
                and string.format(L.WARRIOR_STONE_DW_ACTIVE, core.FormatDuration(state.mh.remaining), core.FormatDuration(state.oh.remaining))
                or string.format(L.LABEL_ACTIVE_TIME, core.FormatDuration(minRem))
        else
            statusText = L.LABEL_ACTIVE
        end
        if minExp > 0 then
            timer = { expirationTime = minExp, duration = minDur, keepBadge = true }
        end
    elseif state.mh.active or (state.isDualWield and state.oh.active) then
        borderState = "warn"
        statusColor = C.warn
        if state.isDualWield then
            local mhStr = state.mh.active and core.FormatDuration(state.mh.remaining) or L.LABEL_MISSING
            local ohStr = state.oh.active and core.FormatDuration(state.oh.remaining) or L.LABEL_MISSING
            statusText = string.format(L.WARRIOR_STONE_DW_ACTIVE, mhStr, ohStr)
        else
            statusText = string.format(L.LABEL_EXPIRING_TIME, core.FormatDuration(state.mh.remaining))
        end
        local exp = state.mh.active and state.mh.expirationTime or state.oh.expirationTime
        local dur = state.mh.active and state.mh.duration or state.oh.duration
        if exp and exp > 0 then
            timer = { expirationTime = exp, duration = dur, keepBadge = true }
        end
    elseif state.selectedItemID and state.selectedCount > 0 then
        borderState = "warn"
        statusColor = C.warn
        statusText = L.LABEL_MISSING
    elseif state.selectedItemID then
        borderState = "alert"
        statusColor = C.alert
        statusText = L.WARRIOR_STONE_OUT
    end

    -- Build flyout selection menu of all class=0/8 enhancements in bags
    local options = {}
    for i = 1, #state.bagItems do
        local st = state.bagItems[i]
        options[#options + 1] = {
            key = "wenh_" .. tostring(st.itemID),
            itemID = st.itemID,
            targetSlot = state.nextTargetSlot,
            iconTexture = st.iconID,
            label = string.format("%s (%d)", st.name, st.count),
            badge = tostring(st.count),
            selected = (state.selectedItemID == st.itemID),
            enhItemID = st.itemID,
        }
    end
    if WeaponEnhancement.GetSelectedItemID() then
        options[#options + 1] = {
            key = "wenh_auto",
            label = L.BUFF_FOOD_AUTO_SELECT,
            iconTexture = DEFAULT_ENH_ICON,
            shortLabel = "AUTO",
            selectOnly = true,
            enhItemID = false,
        }
    end

    local topBadge = ""
    if state.isDualWield then
        topBadge = (state.nextTargetSlot == INVSLOT_OH) and "OH" or "MH"
    end

    return {
        key = "weaponEnh",
        globalName = "MajordomoBtnCoreWeaponEnh",
        section = "supplies",
        sectionTitle = L.SECTION_SUPPLIES,
        label = state.selectedName or L.LABEL_WEAPON_ENH,
        actionType = "item",
        itemID = (state.selectedCount > 0) and state.selectedItemID or nil,
        targetSlot = state.nextTargetSlot,
        iconTexture = activeIcon,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = state.selectedItemID and tostring(state.selectedCount) or "",
        badgeColor = (state.selectedItemID and state.selectedCount <= 0) and C.alert or nil,
        topBadge = topBadge,
        timer = timer,
        options = (#options > 0) and options or nil,
        menuTitle = L.MENU_WEAPON_ENH,
        onSelectOption = function(opt)
            if opt.enhItemID == false then
                WeaponEnhancement.SetSelectedItemID(nil)
            elseif type(opt.enhItemID) == "number" then
                WeaponEnhancement.SetSelectedItemID(opt.enhItemID)
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_WEAPON_ENH, statusText), statusColor[1], statusColor[2], statusColor[3])
            if state.isDualWield then
                local slotName = (state.nextTargetSlot == INVSLOT_OH) and L.WARRIOR_SLOT_OH or L.WARRIOR_SLOT_MH
                tooltip:AddLine(string.format(L.WARRIOR_STONE_NEXT_SLOT, slotName), 0.78, 0.88, 1.0)
            end
            if #state.bagItems > 0 then
                tooltip:AddLine(L.TIP_RIGHTCLICK_CHANGE, 0.65, 0.78, 0.95)
            end
        end,
    }
end

function WeaponEnhancement.HandleSlashCommand(arg)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))
    if sub == "auto" or sub == "reset" then
        WeaponEnhancement.SetSelectedItemID(nil)
        ns.Print(L.BUFF_FOOD_AUTO_SELECT)
        return
    end
    if sub == "toggle" or sub == "on" or sub == "off" then
        local nextState = (sub == "on") or (sub == "toggle" and (not WeaponEnhancement.IsEnabled()))
        WeaponEnhancement.SetEnabled(nextState)
        ns.Print(nextState and L.WEAPON_ENH_BTN_ON or L.WEAPON_ENH_BTN_OFF)
        return
    end
    local id = tonumber(sub)
    if id and id > 0 then
        WeaponEnhancement.SetSelectedItemID(id)
        ns.Print(string.format("%s: #%d", L.LABEL_WEAPON_ENH, id))
        return
    end
    local nextState = not WeaponEnhancement.IsEnabled()
    WeaponEnhancement.SetEnabled(nextState)
    ns.Print(nextState and L.WEAPON_ENH_BTN_ON or L.WEAPON_ENH_BTN_OFF)
end
