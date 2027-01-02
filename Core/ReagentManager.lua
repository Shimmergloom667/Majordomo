local _, ns = ...
local L = ns.L

local ReagentManager = {}
ns.ReagentManager = ReagentManager

-- Classic / Forever faction capital UiMapIDs (Undercity 1458 live-verified in Build 71542).
local CAPITAL_MAP_IDS = {
    [1453] = true, -- Stormwind City
    [1454] = true, -- Orgrimmar
    [1455] = true, -- Ironforge
    [1456] = true, -- Thunder Bluff
    [1457] = true, -- Darnassus
    [1458] = true, -- Undercity
}

local FALLBACK_ICON_ID = 134400

local initialized = false
local eventsRegistered = false
local merchantOpen = false
local vendorButton = nil
local wasInCapital = false
local lastStateByItem = {}
local suppressCrossUntil = {}
local suppressAllCrossUntil = 0
local inLoadingScreen = false
local transitionGen = 0
local pendingEmptyChecks = {}
local activeRestockJob = nil

local EMPTY_CONFIRM_DELAY = 1.5

local function BeginTransitionGrace(seconds, resetInit)
    transitionGen = transitionGen + 1
    pendingEmptyChecks = {}
    local now = (type(GetTime) == "function") and GetTime() or 0
    suppressAllCrossUntil = math.max(suppressAllCrossUntil, now + (seconds or 3.0))
    if resetInit then
        initialized = false
    end
end

local function GetDB()
    return ns.db and ns.db.reagents or nil
end

function ReagentManager.FormatMoney(copper)
    local amount = math.max(0, math.floor(tonumber(copper) or 0))
    local g = math.floor(amount / 10000)
    local s = math.floor((amount % 10000) / 100)
    local c = amount % 100
    local parts = {}
    if g > 0 then
        parts[#parts + 1] = g .. "g"
    end
    if s > 0 or g > 0 then
        parts[#parts + 1] = s .. "s"
    end
    if c > 0 or #parts == 0 then
        parts[#parts + 1] = c .. "c"
    end
    return table.concat(parts, " ")
end

function ReagentManager.GetItemMeta(itemID, fallbackLabel, fallbackStackSize)
    local name = fallbackLabel or tostring(itemID)
    local iconID = FALLBACK_ICON_ID
    local stackSize = (type(fallbackStackSize) == "number" and fallbackStackSize > 0) and fallbackStackSize or 20

    if type(itemID) == "number" and C_Item then
        if type(C_Item.GetItemInfoInstant) == "function" then
            local okInst, _, _, _, _, instIcon = pcall(C_Item.GetItemInfoInstant, itemID)
            if okInst and instIcon then
                iconID = instIcon
            end
        end
        if type(C_Item.GetItemInfo) == "function" then
            local okInfo, itemName, _, _, _, _, _, _, maxStack, _, infoIcon = pcall(C_Item.GetItemInfo, itemID)
            if okInfo then
                if type(itemName) == "string" and itemName ~= "" then
                    name = itemName
                end
                if type(maxStack) == "number" and maxStack > 0 then
                    stackSize = maxStack
                end
                if infoIcon then
                    iconID = infoIcon
                end
            end
        end
    end

    return {
        itemID = itemID,
        name = name,
        iconID = iconID,
        stackSize = stackSize,
    }
end

function ReagentManager.GetActiveSpecs()
    local result = {}
    local seen = {}

    local function PushSpec(s, defaultSource)
        if type(s) == "table" and type(s.itemID) == "number" and s.itemID > 0 and s.learned ~= false and not seen[s.itemID] then
            seen[s.itemID] = true
            if not s.source then
                s.source = defaultSource
            end
            result[#result + 1] = s
        end
    end

    -- 1. Active class module reagent specs
    if ns.activeModule and type(ns.activeModule.GetReagentSpecs) == "function" then
        local ok, specs = pcall(ns.activeModule.GetReagentSpecs, ns)
        if ok and type(specs) == "table" then
            for i = 1, #specs do
                PushSpec(specs[i], "class")
            end
        end
    end

    -- 2. Smart ammo specs (Warrior, Rogue, Hunter — auto-silent when no ammo-using weapon)
    if ns.AmmoTracker and type(ns.AmmoTracker.GetSpecs) == "function" then
        local okA, ammoSpecs = pcall(ns.AmmoTracker.GetSpecs)
        if okA and type(ammoSpecs) == "table" then
            for i = 1, #ammoSpecs do
                PushSpec(ammoSpecs[i], "ammo")
            end
        end
    end

    -- 2b. Active weapon enhancement stone/oil (all classes)
    if ns.WeaponEnhancement and type(ns.WeaponEnhancement.GetSpecs) == "function" then
        local okW, enhSpecs = pcall(ns.WeaponEnhancement.GetSpecs)
        if okW and type(enhSpecs) == "table" then
            for i = 1, #enhSpecs do
                PushSpec(enhSpecs[i], "weapon")
            end
        end
    end

    -- 3. User-defined custom supply / raid consumable items
    local rdb = GetDB()
    if rdb and type(rdb.customItems) == "table" then
        for i = 1, #rdb.customItems do
            local ci = rdb.customItems[i]
            if type(ci) == "table" and type(ci.itemID) == "number" and ci.itemID > 0 then
                local meta = ReagentManager.GetItemMeta(ci.itemID, ci.label, ci.stackSize or 20)
                PushSpec({
                    itemID = ci.itemID,
                    label = ci.label or meta.name,
                    stackSize = meta.stackSize,
                    defaultLow = ci.low or 5,
                    defaultTarget = ci.target or math.min(20, meta.stackSize or 20),
                    maxLimit = (meta.stackSize and meta.stackSize >= 100) and 4000 or 999,
                    learned = true,
                    source = "custom",
                    category = ci.category or "consumable",
                }, "custom")
            end
        end
    end

    return result
end

local function GetSpecMaxLimit(spec)
    if type(spec) == "table" then
        if type(spec.maxLimit) == "number" and spec.maxLimit > 0 then
            return spec.maxLimit
        end
        if spec.source == "ammo" then
            return 4000
        end
    end
    return 999
end

function ReagentManager.GetItemConfig(spec)
    local rdb = GetDB()
    local saved = rdb and rdb.items and rdb.items[spec.itemID]
    local maxLimit = GetSpecMaxLimit(spec)
    local low = (saved and type(saved.low) == "number") and saved.low or (spec.defaultLow or 0)
    local target = (saved and type(saved.target) == "number") and saved.target or (spec.defaultTarget or 0)
    return {
        low = math.max(0, math.min(maxLimit, math.floor(low))),
        target = math.max(0, math.min(maxLimit, math.floor(target))),
        maxLimit = maxLimit,
    }
end

function ReagentManager.SetItemConfig(itemID, low, target, maxLimit)
    local rdb = GetDB()
    if not rdb or type(itemID) ~= "number" then
        return
    end
    if type(rdb.items) ~= "table" then
        rdb.items = {}
    end
    local entry = rdb.items[itemID]
    if type(entry) ~= "table" then
        entry = {}
        rdb.items[itemID] = entry
    end
    local limit = (type(maxLimit) == "number" and maxLimit > 0) and maxLimit or 4000
    -- Preserve historical 999 cap unless item is high-stack/ammo (>999 requested or explicit limit)
    if maxLimit == nil then
        local isHighStack = false
        if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
            local okI, _, _, _, _, _, cId = pcall(C_Item.GetItemInfoInstant, itemID)
            if okI and cId == 6 then
                isHighStack = true
            end
        end
        limit = isHighStack and 4000 or 999
    end
    if type(low) == "number" then
        entry.low = math.max(0, math.min(limit, math.floor(low + 0.5)))
    end
    if type(target) == "number" then
        entry.target = math.max(0, math.min(limit, math.floor(target + 0.5)))
    end
    ns.RequestRefresh("REAGENT_CONFIG")
end

-- =============================================================================
-- Custom Supplies (Raid Consumables / Buff Food / Stones)
-- =============================================================================

function ReagentManager.GetCustomItems()
    local rdb = GetDB()
    if not (rdb and type(rdb.customItems) == "table") then
        return {}
    end
    return rdb.customItems
end

function ReagentManager.AddCustomItem(itemID, category, low, target)
    local rdb = GetDB()
    if not rdb or type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    if type(rdb.customItems) ~= "table" then
        rdb.customItems = {}
    end
    local meta = ReagentManager.GetItemMeta(itemID, nil, 20)
    local stack = math.max(1, meta.stackSize or 20)
    local defTarget = (type(target) == "number" and target >= 0) and math.floor(target) or math.min(20, stack)
    local defLow = (type(low) == "number" and low >= 0) and math.floor(low) or math.max(1, math.floor(defTarget * 0.25))

    local cat = category
    if not cat then
        local okInst, _, _, _, _, _, cId, scId = pcall(C_Item and C_Item.GetItemInfoInstant or function() end, itemID)
        if okInst and cId == 0 and scId == 5 then
            cat = "food"
        elseif okInst and cId == 0 and scId == 8 then
            cat = "weapon"
        else
            cat = "consumable"
        end
    end

    for i = 1, #rdb.customItems do
        local existing = rdb.customItems[i]
        if type(existing) == "table" and existing.itemID == itemID then
            existing.category = cat
            existing.label = meta.name
            existing.low = defLow
            existing.target = defTarget
            ReagentManager.SetItemConfig(itemID, defLow, defTarget, (stack >= 100) and 4000 or 999)
            return true
        end
    end

    rdb.customItems[#rdb.customItems + 1] = {
        itemID = itemID,
        label = meta.name,
        category = cat,
        low = defLow,
        target = defTarget,
    }
    ReagentManager.SetItemConfig(itemID, defLow, defTarget, (stack >= 100) and 4000 or 999)
    return true
end

function ReagentManager.RemoveCustomItem(itemID)
    local rdb = GetDB()
    if not (rdb and type(rdb.customItems) == "table") or type(itemID) ~= "number" then
        return false
    end
    for i = #rdb.customItems, 1, -1 do
        local ci = rdb.customItems[i]
        if type(ci) == "table" and ci.itemID == itemID then
            table.remove(rdb.customItems, i)
            ns.RequestRefresh("REAGENT_CONFIG")
            return true
        end
    end
    return false
end

function ReagentManager.AddCursorItem(category)
    if type(GetCursorInfo) ~= "function" then
        return false
    end
    local infoType, itemID = GetCursorInfo()
    if infoType == "item" and type(itemID) == "number" and itemID > 0 then
        if type(ClearCursor) == "function" then
            pcall(ClearCursor)
        end
        local ok = ReagentManager.AddCustomItem(itemID, category)
        if ok then
            local meta = ReagentManager.GetItemMeta(itemID)
            ns.Print(string.format(L.REAGENT_CUSTOM_ADDED, meta.name))
        end
        return ok
    end
    return false
end

-- =============================================================================
-- Durability & Optional Vendor Auto-Repair
-- =============================================================================

function ReagentManager.GetDurabilityStatus()
    local rdb = GetDB()
    local threshold = (rdb and type(rdb.durabilityThreshold) == "number") and rdb.durabilityThreshold or 30
    local minPct, curSum, maxSum, damagedSlots = 100, 0, 0, 0
    if type(GetInventoryItemDurability) == "function" then
        for slot = 1, 18 do
            local ok, cur, maxVal = pcall(GetInventoryItemDurability, slot)
            if ok and type(cur) == "number" and type(maxVal) == "number" and maxVal > 0
                and not (ns.IsSecret and (ns.IsSecret(cur) or ns.IsSecret(maxVal)))
            then
                curSum = curSum + cur
                maxSum = maxSum + maxVal
                local pct = (cur / maxVal) * 100
                if pct < minPct then
                    minPct = pct
                end
                if cur < maxVal then
                    damagedSlots = damagedSlots + 1
                end
            end
        end
    end
    local avgPct = (maxSum > 0) and ((curSum / maxSum) * 100) or 100
    return {
        minPct = math.floor(minPct + 0.5),
        avgPct = math.floor(avgPct + 0.5),
        damagedSlots = damagedSlots,
        threshold = threshold,
        isLow = (maxSum > 0) and (minPct <= threshold),
    }
end

function ReagentManager.ExecuteMerchantRepair(isAuto)
    if ns.IsInCombat and ns.IsInCombat() then
        return false
    end
    local rdb = GetDB()
    if isAuto then
        if not (rdb and rdb.autoRepair) then
            return false
        end
        if IsShiftKeyDown and IsShiftKeyDown() then
            return false
        end
    end
    if type(CanMerchantRepair) ~= "function" or type(RepairAllItems) ~= "function" then
        return false
    end
    local okCan, canRep = pcall(CanMerchantRepair)
    if not (okCan and canRep) then
        return false
    end
    local cost = 0
    local needRepair = true
    if type(GetRepairAllCost) == "function" then
        local okCost, cVal, needs = pcall(GetRepairAllCost)
        if okCost then
            cost = (type(cVal) == "number") and cVal or 0
            needRepair = needs and true or false
        end
    end
    if (not needRepair) or cost <= 0 then
        return false
    end
    local money = (type(GetMoney) == "function" and GetMoney()) or 0
    if money < cost then
        ns.Print(L.REPAIR_NO_GOLD)
        return false
    end
    local okRep = pcall(RepairAllItems)
    if okRep then
        ns.Print(string.format(L.REPAIR_DONE_MSG, ReagentManager.FormatMoney(cost)))
        return true
    end
    return false
end

function ReagentManager.EvaluateSpec(spec)
    local cfg = ReagentManager.GetItemConfig(spec)
    local count = ns.SpellUtil and ns.SpellUtil.CountItemSafe and ns.SpellUtil.CountItemSafe(spec.itemID) or 0
    local meta = ReagentManager.GetItemMeta(spec.itemID, spec.label, spec.stackSize)
    local state = "ok"
    if cfg.low > 0 then
        if count <= 0 then
            state = "empty"
        elseif count < cfg.low then
            state = "low"
        end
    end
    return {
        spec = spec,
        itemID = spec.itemID,
        name = meta.name,
        iconID = meta.iconID,
        stackSize = meta.stackSize,
        count = count,
        low = cfg.low,
        target = cfg.target,
        state = state, -- "ok" | "low" | "empty"
    }
end

-- Returns visual evaluation for module action buttons & tooltips (respects warnVisual toggle).
function ReagentManager.GetVisualState(itemID, defaultLow)
    local rdb = GetDB()
    local visualEnabled = (not rdb) or (rdb.warnVisual ~= false)
    local count = ns.SpellUtil and ns.SpellUtil.CountItemSafe and ns.SpellUtil.CountItemSafe(itemID) or 0
    local C = ns.ActionUtil and ns.ActionUtil.COLORS or {
        normal = { 0.78, 0.86, 0.96 },
        warn = { 0.95, 0.78, 0.30 },
        alert = { 0.95, 0.42, 0.42 },
    }

    local low = defaultLow or 0
    local saved = rdb and rdb.items and rdb.items[itemID]
    if saved and type(saved.low) == "number" then
        low = saved.low
    end

    if (not visualEnabled) or low <= 0 then
        return {
            state = "ok",
            count = count,
            low = low,
            borderState = "normal",
            color = C.normal,
        }
    end
    if count <= 0 then
        return {
            state = "empty",
            count = count,
            low = low,
            borderState = "alert",
            color = C.alert,
        }
    end
    if count < low then
        return {
            state = "low",
            count = count,
            low = low,
            borderState = "warn",
            color = C.warn,
        }
    end
    return {
        state = "ok",
        count = count,
        low = low,
        borderState = "normal",
        color = C.normal,
    }
end

-- Returns the highest-severity visual summary status across active reagents (or nil when ok/disabled).
function ReagentManager.GetSummaryAlert()
    local rdb = GetDB()
    if rdb and rdb.warnVisual == false then
        return nil
    end
    local C = ns.ActionUtil and ns.ActionUtil.COLORS or {
        warn = { 0.95, 0.78, 0.30 },
        summaryAlert = { 0.95, 0.48, 0.48 },
    }
    local specs = ReagentManager.GetActiveSpecs()
    local worstEmpty = nil
    local worstLow = nil
    for i = 1, #specs do
        local ev = ReagentManager.EvaluateSpec(specs[i])
        if ev.state == "empty" and not worstEmpty then
            worstEmpty = ev
        elseif ev.state == "low" and not worstLow then
            worstLow = ev
        end
    end
    if worstEmpty then
        return {
            text = string.format(L.REAGENT_SUMMARY_EMPTY, worstEmpty.name),
            color = C.summaryAlert,
        }
    end
    if worstLow then
        return {
            text = string.format(L.REAGENT_SUMMARY_LOW, worstLow.name, worstLow.count),
            color = C.warn,
        }
    end
    return nil
end

-- =============================================================================
-- Capital City Detection
-- =============================================================================

function ReagentManager.IsInCapital()
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local okMap, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        if okMap and type(mapID) == "number" then
            if CAPITAL_MAP_IDS[mapID] then
                return true
            end
            if type(C_Map.GetMapInfo) == "function" then
                local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
                if okInfo and type(info) == "table" and info.parentMapID and CAPITAL_MAP_IDS[info.parentMapID] then
                    return true
                end
            end
        end
    end

    -- Fallback for Forever-specific capital cities (e.g. Dalaran): resting + server Trade channel.
    local okRest, resting = pcall(IsResting or function() return false end)
    if okRest and resting and type(EnumerateServerChannels) == "function" then
        local okCh, c1, c2, c3, c4, c5, c6 = pcall(EnumerateServerChannels)
        if okCh then
            local channels = { c1, c2, c3, c4, c5, c6 }
            for i = 1, #channels do
                local ch = channels[i]
                if type(ch) == "string" then
                    local lower = string.lower(ch)
                    if lower == "trade" or lower == "handel" then
                        return true
                    end
                end
            end
        end
    end

    return false
end

-- =============================================================================
-- Majordomo Warning Toast & Screen / Chat Notification Dispatch (via Core/Toast)
-- =============================================================================

function ReagentManager.RestoreToastPosition()
    if ns.Toast and ns.Toast.RestorePosition then
        ns.Toast.RestorePosition()
    end
end

function ReagentManager.ResetToastPosition()
    if ns.Toast and ns.Toast.ResetPosition then
        ns.Toast.ResetPosition(false)
        return
    end
    local rdb = GetDB()
    if rdb then
        rdb.toastPos = { point = "TOP", relativePoint = "TOP", x = 0, y = -180 }
    end
    ns.Print(L.REAGENT_TOAST_RESET)
end

function ReagentManager.EmitWarning(title, message, iconID, severity, holdSeconds)
    local rdb = GetDB()
    if not rdb then
        return
    end

    if ns.Toast and ns.Toast.Emit then
        ns.Toast.Emit({
            title = title or L.REAGENT_TOAST_TITLE_LOW,
            message = message,
            iconID = iconID,
            severity = severity or "warn",
            holdSeconds = holdSeconds,
            channel = rdb.notifyScreen or "toast",
            chat = rdb.notifyChat and true or false,
        })
        return
    end

    -- Fallback when Core/Toast is not loaded (e.g. isolated unit tests).
    local isEmpty = (severity == "empty")
    local r, g, b = isEmpty and 1.0 or 0.95, isEmpty and 0.38 or 0.78, isEmpty and 0.38 or 0.30
    if rdb.notifyChat then
        local colorHex = isEmpty and "|cffff5555" or "|cffffcc44"
        ns.Print(colorHex .. tostring(message) .. "|r")
    end
    local mode = rdb.notifyScreen or "toast"
    if mode == "banner" then
        if RaidWarningUtil and type(RaidWarningUtil.AddMessage) == "function" then
            pcall(RaidWarningUtil.AddMessage, "[Majordomo] " .. tostring(message), { r = r, g = g, b = b }, 5)
        elseif type(RaidNotice_AddMessage) == "function" and RaidWarningFrame then
            pcall(RaidNotice_AddMessage, RaidWarningFrame, "[Majordomo] " .. tostring(message), { r = r, g = g, b = b })
        end
    elseif mode == "errors" then
        if UIErrorsFrame and type(UIErrorsFrame.AddMessage) == "function" then
            pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, "[Majordomo] " .. tostring(message), r, g, b)
        end
    end
end

function ReagentManager.ShowTestNotification()
    local specs = ReagentManager.GetActiveSpecs()
    local itemName = L.REAGENT_NAME_PORTAL_RUNE
    local iconID
    if #specs > 0 then
        local meta = ReagentManager.GetItemMeta(specs[1].itemID, specs[1].label, specs[1].stackSize)
        itemName = meta.name
        iconID = meta.iconID
    else
        local meta = ReagentManager.GetItemMeta(17032, L.REAGENT_NAME_PORTAL_RUNE, 10)
        iconID = meta.iconID
    end
    local msg = string.format(L.REAGENT_TOAST_TEST_MSG, itemName)
    ReagentManager.EmitWarning(L.REAGENT_TOAST_TITLE_LOW, msg, iconID, "low", 8.0)
end

-- =============================================================================
-- Stock Monitoring & Warning Triggers
-- =============================================================================

local function FormatSingleReagentWarning(ev)
    local denom = (ev.target and ev.target > 0) and ev.target or ev.low
    if ev.state == "empty" then
        return L.REAGENT_TOAST_TITLE_EMPTY, string.format(L.REAGENT_WARN_EMPTY, ev.name, ev.count, denom)
    end
    return L.REAGENT_TOAST_TITLE_LOW, string.format(L.REAGENT_WARN_LOW, ev.name, ev.count, denom)
end

function ReagentManager.CheckCapitalWarning(force)
    if inLoadingScreen then
        return false
    end
    local rdb = GetDB()
    local inCap = ReagentManager.IsInCapital()
    local entered = (not wasInCapital) and inCap
    wasInCapital = inCap

    if not (inCap and (entered or force)) then
        return false
    end
    if not (rdb and rdb.warnOnCapitalEnter) then
        return false
    end

    local specs = ReagentManager.GetActiveSpecs()
    local lowEntries = {}
    local anyEmpty = false
    local firstIcon = nil

    for i = 1, #specs do
        local ev = ReagentManager.EvaluateSpec(specs[i])
        if ev.state == "low" or ev.state == "empty" then
            if ev.state == "empty" then
                anyEmpty = true
            end
            if not firstIcon then
                firstIcon = ev.iconID
            end
            lowEntries[#lowEntries + 1] = string.format("%s (%d)", ev.name, ev.count)
        end
    end

    if #lowEntries == 0 then
        return false
    end

    local msg = string.format(L.REAGENT_WARN_CAPITAL, table.concat(lowEntries, ", "))
    ReagentManager.EmitWarning(L.REAGENT_TOAST_TITLE_CAPITAL, msg, firstIcon, anyEmpty and "empty" or "low")
    return true
end

function ReagentManager.Refresh(reason)
    local rdb = GetDB()
    local specs = ReagentManager.GetActiveSpecs()
    local now = (type(GetTime) == "function") and GetTime() or 0

    -- Continent/zone transitions & loading screens can temporarily report 0 bag items before the server
    -- finishes syncing bags/shards. Suppress threshold-crossing alerts during transition grace windows
    -- and avoid poisoning cached states with transient 0 readings.
    if reason == "PLAYER_LEAVING_WORLD" or reason == "LOADING_SCREEN_ENABLED" then
        inLoadingScreen = true
        BeginTransitionGrace(10.0, true)
        return
    end
    if reason == "PLAYER_ENTERING_WORLD" or reason == "LOADING_SCREEN_DISABLED" then
        inLoadingScreen = false
        BeginTransitionGrace(5.0, true)
        return
    end
    if reason == "ZONE_CHANGED_NEW_AREA" then
        BeginTransitionGrace(3.0, false)
        return
    end
    if reason == "ADDON_LOADED" then
        BeginTransitionGrace(2.0, false)
    end
    if inLoadingScreen then
        return
    end

    local inLoadingGrace = (now < suppressAllCrossUntil)

    for i = 1, #specs do
        local spec = specs[i]
        local ev = ReagentManager.EvaluateSpec(spec)
        local prev = lastStateByItem[ev.itemID]

        if ev.count > 0 then
            pendingEmptyChecks[ev.itemID] = nil
        end

        if inLoadingGrace then
            if ev.count > 0 then
                lastStateByItem[ev.itemID] = ev.state
            end
        else
            local dropped = initialized and rdb and rdb.warnOnThresholdCross and prev
                and ((prev == "ok" and (ev.state == "low" or ev.state == "empty"))
                    or (prev == "low" and ev.state == "empty"))
            local suppressed = suppressCrossUntil[ev.itemID] and suppressCrossUntil[ev.itemID] > now

            if dropped and not suppressed then
                if ev.state == "empty" and C_Timer and type(C_Timer.After) == "function" then
                    -- Confirm drops to 0 after a short delay so single-tick zone/shard bag resyncs never false-alarm.
                    if pendingEmptyChecks[ev.itemID] ~= transitionGen then
                        local checkGen = transitionGen
                        local itemID = ev.itemID
                        local specRef = spec
                        pendingEmptyChecks[itemID] = checkGen
                        C_Timer.After(EMPTY_CONFIRM_DELAY, function()
                            if pendingEmptyChecks[itemID] ~= checkGen then
                                return
                            end
                            pendingEmptyChecks[itemID] = nil
                            if inLoadingScreen or checkGen ~= transitionGen then
                                return
                            end
                            local tNow = (type(GetTime) == "function") and GetTime() or 0
                            if tNow < suppressAllCrossUntil then
                                return
                            end
                            if suppressCrossUntil[itemID] and suppressCrossUntil[itemID] > tNow then
                                return
                            end
                            local ev2 = ReagentManager.EvaluateSpec(specRef)
                            lastStateByItem[itemID] = ev2.state
                            local curDB = GetDB()
                            if ev2.state == "empty" and ev2.count <= 0 and curDB and curDB.warnOnThresholdCross then
                                local title, msg = FormatSingleReagentWarning(ev2)
                                ReagentManager.EmitWarning(title, msg, ev2.iconID, ev2.state)
                            end
                        end)
                    end
                else
                    lastStateByItem[ev.itemID] = ev.state
                    local title, msg = FormatSingleReagentWarning(ev)
                    ReagentManager.EmitWarning(title, msg, ev.iconID, ev.state)
                end
            elseif (ev.count > 0) or (not pendingEmptyChecks[ev.itemID]) then
                lastStateByItem[ev.itemID] = ev.state
            end
        end
    end

    if (not initialized) and (not inLoadingGrace) and #specs > 0 then
        initialized = true
    end

    if reason == "REAGENT_CONFIG" and merchantOpen then
        ReagentManager.UpdateVendorButton()
    end
end

function ReagentManager.HandlePlayerSpellCastSucceeded(spellID)
    local rdb = GetDB()
    if not (rdb and rdb.warnOnLowCast) then
        return
    end
    if type(spellID) ~= "number" or (ns.IsSecret and ns.IsSecret(spellID)) then
        return
    end

    local specs = ReagentManager.GetActiveSpecs()
    local matchedSpec = nil
    for i = 1, #specs do
        local s = specs[i]
        if type(s.spellIDs) == "table" then
            for j = 1, #s.spellIDs do
                if s.spellIDs[j] == spellID then
                    matchedSpec = s
                    break
                end
            end
        end
        if matchedSpec then
            break
        end
    end
    if not matchedSpec then
        return
    end

    -- Suppress duplicate threshold-cross warning from the immediate BAG_UPDATE_DELAYED.
    local now = (type(GetTime) == "function") and GetTime() or 0
    suppressCrossUntil[matchedSpec.itemID] = now + 1.5

    local function CheckAfterCast()
        local ev = ReagentManager.EvaluateSpec(matchedSpec)
        lastStateByItem[ev.itemID] = ev.state
        if ev.state == "low" or ev.state == "empty" then
            local title, msg = FormatSingleReagentWarning(ev)
            ReagentManager.EmitWarning(title, msg, ev.iconID, ev.state)
        end
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.25, CheckAfterCast)
    else
        CheckAfterCast()
    end
end

-- =============================================================================
-- Vendor Top-Up Planning, Execution & 1-Click Button
-- =============================================================================

local function SafeFreeBagSlots()
    if C_Container and type(C_Container.CalculateTotalNumberOfFreeBagSlots) == "function" then
        local ok, n = pcall(C_Container.CalculateTotalNumberOfFreeBagSlots)
        if ok and type(n) == "number" then
            return math.max(0, n)
        end
    end
    return 999
end

local function SafePlayerMoney()
    if type(GetMoney) == "function" then
        local ok, m = pcall(GetMoney)
        if ok and type(m) == "number" then
            return math.max(0, m)
        end
    end
    return 0
end

function ReagentManager.BuildMerchantPlan()
    local plan = {
        matchedCount = 0,
        entries = {},
        allMatched = {},
        totalUnits = 0,
        totalCost = 0,
        limitedByGold = false,
        limitedBySpace = false,
    }

    if type(GetMerchantNumItems) ~= "function" or type(GetMerchantItemID) ~= "function" then
        return plan
    end
    local okNum, numItems = pcall(GetMerchantNumItems)
    if not okNum or type(numItems) ~= "number" or numItems <= 0 then
        return plan
    end

    local specs = ReagentManager.GetActiveSpecs()
    if #specs == 0 then
        return plan
    end

    local vendorIndexByItem = {}
    for idx = 1, numItems do
        local okId, itemID = pcall(GetMerchantItemID, idx)
        if okId and type(itemID) == "number" and not vendorIndexByItem[itemID] then
            vendorIndexByItem[itemID] = idx
        end
    end

    local remainingMoney = SafePlayerMoney()
    local remainingFreeSlots = SafeFreeBagSlots()
    local quiverConsumedArrows = 0
    local quiverConsumedBullets = 0
    local normalConsumed = 0

    for i = 1, #specs do
        local spec = specs[i]
        local idx = (not spec.noShop) and vendorIndexByItem[spec.itemID] or nil
        if idx then
            local okInfo, info = pcall(C_MerchantFrame and C_MerchantFrame.GetItemInfo or function() return nil end, idx)
            if okInfo and type(info) == "table"
                and info.isPurchasable ~= false
                and info.numAvailable ~= 0
                and not info.hasExtendedCost
            then
                plan.matchedCount = plan.matchedCount + 1
                local cfg = ReagentManager.GetItemConfig(spec)
                local owned = ns.SpellUtil and ns.SpellUtil.CountItemSafe and ns.SpellUtil.CountItemSafe(spec.itemID) or 0
                local meta = ReagentManager.GetItemMeta(spec.itemID, info.name or spec.label, spec.stackSize)
                local pack = (type(info.stackCount) == "number" and info.stackCount >= 1) and info.stackCount or 1
                local okMax, maxBuy = pcall(GetMerchantItemMaxStack or function() return meta.stackSize end, idx)
                maxBuy = (okMax and type(maxBuy) == "number" and maxBuy >= pack) and maxBuy or math.max(pack, meta.stackSize)
                local bagStackMax = math.max(1, meta.stackSize)
                local pricePerPack = (type(info.price) == "number" and info.price >= 0) and info.price or 0

                local missing = math.max(0, cfg.target - owned)
                local packsWanted = (cfg.target > 0) and math.floor(missing / pack) or 0

                if info.numAvailable and info.numAvailable > 0 and packsWanted > info.numAvailable then
                    packsWanted = info.numAvailable
                end

                local packsAllowed = packsWanted
                if packsAllowed > 0 and pricePerPack > 0 then
                    local affordablePacks = math.floor(remainingMoney / pricePerPack)
                    if affordablePacks < packsAllowed then
                        packsAllowed = affordablePacks
                        plan.limitedByGold = true
                    end
                end

                local itemFreeSlots = remainingFreeSlots
                local usedDetailedBags = false
                if ns.AmmoTracker and type(ns.AmmoTracker.GetFreeSlotsForItem) == "function" then
                    local detailed = ns.AmmoTracker.GetFreeSlotsForItem(spec.itemID)
                    if type(detailed) == "number" then
                        usedDetailedBags = true
                        local spent = normalConsumed
                        if spec.ammoSubClass == 2 then
                            spent = spent + quiverConsumedArrows
                        elseif spec.ammoSubClass == 3 then
                            spent = spent + quiverConsumedBullets
                        end
                        itemFreeSlots = math.max(0, detailed - spent)
                    end
                end

                local partialFreeUnits = (owned > 0) and ((bagStackMax - (owned % bagStackMax)) % bagStackMax) or 0
                local maxUnitsForBags = partialFreeUnits + (itemFreeSlots * bagStackMax)
                local maxPacksForBags = math.floor(maxUnitsForBags / pack)
                if packsAllowed > maxPacksForBags then
                    packsAllowed = maxPacksForBags
                    plan.limitedBySpace = true
                end

                local unitsToBuy = packsAllowed * pack
                local entryCost = packsAllowed * pricePerPack

                local matchedRecord = {
                    index = idx,
                    itemID = spec.itemID,
                    name = meta.name,
                    owned = owned,
                    target = cfg.target,
                    pack = pack,
                    maxBuy = maxBuy,
                    packsToBuy = packsAllowed,
                    unitsToBuy = unitsToBuy,
                    pricePerPack = pricePerPack,
                    totalCost = entryCost,
                }
                plan.allMatched[#plan.allMatched + 1] = matchedRecord

                if unitsToBuy > 0 then
                    remainingMoney = remainingMoney - entryCost
                    local unitsBeyondPartial = math.max(0, unitsToBuy - partialFreeUnits)
                    local slotsConsumed = math.ceil(unitsBeyondPartial / bagStackMax)
                    if usedDetailedBags then
                        if spec.ammoSubClass == 2 then
                            quiverConsumedArrows = quiverConsumedArrows + slotsConsumed
                        elseif spec.ammoSubClass == 3 then
                            quiverConsumedBullets = quiverConsumedBullets + slotsConsumed
                        else
                            normalConsumed = normalConsumed + slotsConsumed
                        end
                    end
                    remainingFreeSlots = math.max(0, remainingFreeSlots - slotsConsumed)

                    plan.entries[#plan.entries + 1] = matchedRecord
                    plan.totalUnits = plan.totalUnits + unitsToBuy
                    plan.totalCost = plan.totalCost + entryCost
                end
            end
        end
    end

    return plan
end

function ReagentManager.ExecuteMerchantRestock(isAuto)
    if ns.IsInCombat() then
        if not isAuto then
            ns.Print(L.COMBAT_BLOCKED)
        end
        return false
    end
    if not merchantOpen then
        return false
    end
    if type(BuyMerchantItem) ~= "function" then
        return false
    end
    if activeRestockJob then
        return false
    end

    local rdb = GetDB()
    if isAuto then
        if not (rdb and rdb.autoBuy) then
            return false
        end
        if IsShiftKeyDown and IsShiftKeyDown() then
            ns.Print(L.REAGENT_SKIPPED_SHIFT)
            return false
        end
    end

    local plan = ReagentManager.BuildMerchantPlan()
    if #plan.entries == 0 then
        if not isAuto then
            if plan.limitedByGold then
                ns.Print(L.REAGENT_BOUGHT_LIMIT_GOLD)
            elseif plan.limitedBySpace then
                ns.Print(L.REAGENT_BOUGHT_LIMIT_SPACE)
            else
                ns.Print(L.REAGENT_NOTHING_TO_BUY)
            end
        end
        return false
    end

    -- Build ordered buy chunks (each chunk <= maxBuy and multiple of pack).
    local queue = {}
    local summaryByItem = {}
    for i = 1, #plan.entries do
        local e = plan.entries[i]
        local maxChunkUnits = math.max(e.pack, math.floor(e.maxBuy / e.pack) * e.pack)
        local remaining = e.unitsToBuy
        while remaining > 0 do
            local chunk = math.min(remaining, maxChunkUnits)
            queue[#queue + 1] = {
                index = e.index,
                itemID = e.itemID,
                name = e.name,
                chunk = chunk,
                cost = math.floor((chunk / e.pack) * e.pricePerPack + 0.5),
            }
            remaining = remaining - chunk
        end
    end

    local job = {
        index = 1,
        queue = queue,
        boughtByItem = {},
        boughtOrder = {},
        totalCost = 0,
        limitedByGold = plan.limitedByGold,
        limitedBySpace = plan.limitedBySpace,
    }
    activeRestockJob = job

    local function FinishJob()
        activeRestockJob = nil
        if #job.boughtOrder > 0 then
            for i = 1, #job.boughtOrder do
                local id = job.boughtOrder[i]
                local rec = job.boughtByItem[id]
                summaryByItem[#summaryByItem + 1] = string.format("%dx %s", rec.qty, rec.name)
            end
            ns.Print(string.format(L.REAGENT_BOUGHT_MSG, table.concat(summaryByItem, ", "), ReagentManager.FormatMoney(job.totalCost)))
        end
        if job.limitedByGold then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_GOLD)
        end
        if job.limitedBySpace then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_SPACE)
        end
        if merchantOpen then
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.25, function()
                    ReagentManager.UpdateVendorButton()
                end)
            else
                ReagentManager.UpdateVendorButton()
            end
        end
    end

    local function Step()
        if activeRestockJob ~= job or not merchantOpen or ns.IsInCombat() then
            FinishJob()
            return
        end
        local stepItem = job.queue[job.index]
        if not stepItem then
            FinishJob()
            return
        end
        local okBuy = pcall(BuyMerchantItem, stepItem.index, stepItem.chunk)
        if okBuy then
            if not job.boughtByItem[stepItem.itemID] then
                job.boughtByItem[stepItem.itemID] = { name = stepItem.name, qty = 0 }
                job.boughtOrder[#job.boughtOrder + 1] = stepItem.itemID
            end
            job.boughtByItem[stepItem.itemID].qty = job.boughtByItem[stepItem.itemID].qty + stepItem.chunk
            job.totalCost = job.totalCost + stepItem.cost
        end
        job.index = job.index + 1
        if job.index <= #job.queue then
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.12, Step)
            else
                Step()
            end
        else
            FinishJob()
        end
    end

    Step()
    return true
end

local function PaintVendorButton(btn)
    if not btn then
        return
    end
    local p = (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette() or {
        isBlizzard = false,
        bg = { 0.07, 0.09, 0.13, 0.94 },
        border = { 0.24, 0.34, 0.48, 0.95 },
        accent = { 0.42, 0.76, 1.00 },
        titleColor = { 0.94, 0.97, 1.00 },
        textMuted = { 0.74, 0.79, 0.88 },
    }
    local canBuy = btn._mdCanBuy and true or false

    btn:ClearAllPoints()
    if p.isBlizzard then
        btn:SetSize(136, 24)
        btn:SetPoint("TOPRIGHT", MerchantFrame, "BOTTOMRIGHT", -2, -2)
        if btn.accentLine then
            btn.accentLine:Hide()
        end
        if btn.mdIcon then
            btn.mdIcon:Hide()
        end
        if ns.Theme and ns.Theme.PaintThemedButton then
            ns.Theme.PaintThemedButton(btn, canBuy, not canBuy)
        end
        return
    end

    btn:SetSize(126, 28)
    btn:SetPoint("TOPRIGHT", MerchantFrame, "BOTTOMRIGHT", 0, 1)
    if btn._mdBlizzVis then
        btn._mdBlizzVis:Hide()
    end
    if btn.SetBackdrop then
        btn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = false,
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        btn:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.96)
        if canBuy then
            btn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.85)
        else
            btn:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.65)
        end
    end
    if btn.accentLine then
        if canBuy then
            btn.accentLine:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
            btn.accentLine:Show()
        else
            btn.accentLine:Hide()
        end
    end
    if btn.mdIcon then
        btn.mdIcon:Show()
        btn.mdIcon:SetDesaturated(not canBuy)
        btn.mdIcon:SetAlpha(canBuy and 1.0 or 0.55)
    end
    if btn.label then
        btn.label:Show()
        btn.label:ClearAllPoints()
        if btn.mdIcon then
            btn.label:SetPoint("LEFT", btn.mdIcon, "RIGHT", 6, 0)
        else
            btn.label:SetPoint("CENTER", btn, "CENTER", 0, 0)
        end
        if canBuy then
            btn.label:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        else
            btn.label:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        end
        if ns.Theme and ns.Theme.ApplyFont then
            ns.Theme.ApplyFont(btn.label, 11)
        end
    end
end

local function EnsureVendorButton()
    if vendorButton or not MerchantFrame then
        return vendorButton
    end
    if type(CreateFrame) ~= "function" then
        return nil
    end

    local btn
    if ns.Theme and type(ns.Theme.CreateThemedButton) == "function" then
        btn = ns.Theme.CreateThemedButton(MerchantFrame, 126, 28, L.REAGENT_VENDOR_BTN_FULL, function()
            ReagentManager.ExecuteMerchantRestock(false)
        end)
    else
        btn = CreateFrame("Button", "MajordomoMerchantRestockButton", MerchantFrame, "UIPanelButtonTemplate")
        btn:SetSize(126, 28)
        btn:SetText(L.REAGENT_VENDOR_BTN_FULL)
        btn:SetScript("OnClick", function()
            ReagentManager.ExecuteMerchantRestock(false)
        end)
    end

    local mdIcon = btn:CreateTexture(nil, "ARTWORK")
    mdIcon:SetSize(15, 15)
    mdIcon:SetPoint("LEFT", btn, "LEFT", 10, 0)
    mdIcon:SetTexture("Interface\\AddOns\\Majordomo\\Media\\Icon.tga")
    mdIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.mdIcon = mdIcon

    local accentLine = btn:CreateTexture(nil, "OVERLAY")
    accentLine:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 1)
    accentLine:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    accentLine:SetHeight(2)
    accentLine:Hide()
    btn.accentLine = accentLine

    if MerchantFrame.GetFrameLevel and btn.SetFrameLevel then
        btn:SetFrameLevel((MerchantFrame:GetFrameLevel() or 1) + 10)
    end
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.REAGENT_VENDOR_TIP_TITLE)
        local plan = ReagentManager.BuildMerchantPlan()
        for i = 1, #plan.allMatched do
            local m = plan.allMatched[i]
            if m.unitsToBuy > 0 then
                GameTooltip:AddLine(
                    string.format(L.REAGENT_VENDOR_TIP_ENTRY, m.name, m.owned, m.target, m.unitsToBuy, ReagentManager.FormatMoney(m.totalCost)),
                    0.95, 0.85, 0.45
                )
            else
                GameTooltip:AddLine(
                    string.format(L.REAGENT_VENDOR_TIP_OK, m.name, m.owned, m.target),
                    0.65, 0.90, 0.72
                )
            end
        end
        if #plan.entries > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format(L.REAGENT_VENDOR_TIP_TOTAL, ReagentManager.FormatMoney(plan.totalCost)), 1.0, 0.92, 0.55)
            GameTooltip:AddLine(L.REAGENT_VENDOR_TIP_CLICK, 0.6, 0.9, 0.6)
        else
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.REAGENT_VENDOR_TIP_DISABLED, 0.72, 0.76, 0.84, true)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    btn:Hide()

    vendorButton = btn
    PaintVendorButton(btn)
    return btn
end

function ReagentManager.UpdateVendorButton()
    local rdb = GetDB()
    if not (merchantOpen and rdb and rdb.showVendorButton) then
        if vendorButton then
            vendorButton:Hide()
        end
        return
    end

    local plan = ReagentManager.BuildMerchantPlan()
    if plan.matchedCount == 0 then
        if vendorButton then
            vendorButton:Hide()
        end
        return
    end

    local btn = EnsureVendorButton()
    if not btn then
        return
    end

    if plan.totalUnits > 0 then
        btn._mdCanBuy = true
        btn._mdEnabled = true
        btn:SetText(string.format(L.REAGENT_VENDOR_BTN_BUY, plan.totalUnits))
    else
        btn._mdCanBuy = false
        btn._mdEnabled = false
        btn:SetText(L.REAGENT_VENDOR_BTN_FULL)
    end
    PaintVendorButton(btn)
    btn:Show()
end

-- =============================================================================
-- Slash Commands & Lifecycle
-- =============================================================================

function ReagentManager.HandleSlashCommand(arg)
    local rdb = GetDB()
    if not rdb then
        return
    end
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))
    if sub == "autobuy" or sub == "auto" then
        rdb.autoBuy = not rdb.autoBuy
        ns.Print(rdb.autoBuy and L.REAGENT_AUTOBUY_ON or L.REAGENT_AUTOBUY_OFF)
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        return
    end
    if sub == "test" or sub == "toast" then
        ReagentManager.ShowTestNotification()
        return
    end
    if sub == "reset" then
        ReagentManager.ResetToastPosition()
        return
    end
    local addIdStr, addTargetStr, addLowStr = string.match(sub, "^add%s+(%d+)%s*(%d*)%s*(%d*)$")
    if addIdStr then
        local id = tonumber(addIdStr)
        local tgt = tonumber(addTargetStr)
        local low = tonumber(addLowStr)
        if ReagentManager.AddCustomItem(id, nil, low, tgt) then
            local meta = ReagentManager.GetItemMeta(id)
            ns.Print(string.format(L.REAGENT_CUSTOM_ADDED, meta.name))
        end
        return
    end
    local remIdStr = string.match(sub, "^remove%s+(%d+)$") or string.match(sub, "^del%s+(%d+)$")
    if remIdStr then
        local id = tonumber(remIdStr)
        if ReagentManager.RemoveCustomItem(id) then
            ns.Print(string.format(L.REAGENT_CUSTOM_REMOVED, tostring(id)))
        end
        return
    end

    local specs = ReagentManager.GetActiveSpecs()
    local parts = {}
    for i = 1, #specs do
        local ev = ReagentManager.EvaluateSpec(specs[i])
        parts[#parts + 1] = string.format("%s %d/%d", ev.name, ev.count, ev.target)
    end
    local listText = (#parts > 0) and table.concat(parts, ", ") or L.REAGENT_NO_ACTIVE_ITEMS
    ns.Print(string.format(L.REAGENT_STATUS_LINE, rdb.autoBuy and L.ON or L.OFF, listText))
end

local function OnThemeChanged()
    if vendorButton then
        PaintVendorButton(vendorButton)
    end
end

function ReagentManager.Init()
    if eventsRegistered then
        return
    end
    eventsRegistered = true

    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(OnThemeChanged)
    end

    local frame = CreateFrame("Frame")
    frame:RegisterEvent("MERCHANT_SHOW")
    frame:RegisterEvent("MERCHANT_CLOSED")
    frame:RegisterEvent("MERCHANT_UPDATE")
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:RegisterEvent("PLAYER_LEAVING_WORLD")
    frame:RegisterEvent("LOADING_SCREEN_ENABLED")
    frame:RegisterEvent("LOADING_SCREEN_DISABLED")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    frame:RegisterEvent("PLAYER_UPDATE_RESTING")
    frame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    frame:SetScript("OnEvent", function(_, event, arg1, _, arg3)
        if event == "MERCHANT_SHOW" then
            merchantOpen = true
            activeRestockJob = nil
            local function AfterMerchantReady()
                if not merchantOpen then
                    return
                end
                ReagentManager.ExecuteMerchantRepair(true)
                ReagentManager.UpdateVendorButton()
                ReagentManager.ExecuteMerchantRestock(true)
            end
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.20, AfterMerchantReady)
            else
                AfterMerchantReady()
            end
        elseif event == "MERCHANT_CLOSED" then
            merchantOpen = false
            activeRestockJob = nil
            if vendorButton then
                vendorButton:Hide()
            end
        elseif event == "MERCHANT_UPDATE" then
            if merchantOpen then
                ReagentManager.UpdateVendorButton()
            end
        elseif event == "BAG_UPDATE_DELAYED" then
            if merchantOpen then
                ReagentManager.UpdateVendorButton()
            end
        elseif event == "PLAYER_LEAVING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
            inLoadingScreen = true
            BeginTransitionGrace(10.0, true)
        elseif event == "LOADING_SCREEN_DISABLED" then
            inLoadingScreen = false
            BeginTransitionGrace(5.0, true)
        elseif event == "PLAYER_ENTERING_WORLD" then
            inLoadingScreen = false
            BeginTransitionGrace(5.0, true)
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(3.5, function()
                    ReagentManager.CheckCapitalWarning(false)
                end)
            else
                ReagentManager.CheckCapitalWarning(false)
            end
        elseif event == "ZONE_CHANGED_NEW_AREA" then
            BeginTransitionGrace(3.0, false)
            ReagentManager.CheckCapitalWarning(false)
        elseif event == "PLAYER_UPDATE_RESTING" then
            ReagentManager.CheckCapitalWarning(false)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if arg1 == "player" then
                ReagentManager.HandlePlayerSpellCastSucceeded(arg3)
            end
        end
    end)
end
