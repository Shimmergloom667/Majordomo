local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Shopping List (v0.12.0):
--   - 3 Tabs: Supplies (permanent), Shopping (one-time), Crafting (Professions)
--   - Auctionator.API.v1 price cache & 1-click Shopping List export (optional)
--   - Native WoW Forever AH (C_AuctionHouse.SearchForItemKeys + Commodity prefill)
--   - Post-purchase "In Mail" tracking + Mailbox sync (GetInboxItem)
--   - Character Bank Butler (C_Bank tabs) + Alt Bank tooltip breakdown
--   - Docks cleanly to AuctionHouseFrame, ProfessionsFrame & MerchantFrame
--   - 1-click single-item & Buy-All vendor purchasing at NPC merchants
-- =============================================================================

local ShoppingList = {}
ns.ShoppingList = ShoppingList

local BANK_TYPE_CHARACTER = (Enum and Enum.BankType and Enum.BankType.Character) or 0
local DEFAULT_W = 424
local DEFAULT_H = 480
local MIN_W = 360
local MIN_H = 360
local MAX_W = 660
local MAX_H = 760
local ROW_H = 42
local ROW_H_SINGLE = 32
local CRAFT_ROW_H = 42
local FALLBACK_ICON = 134400
local AUCT_CALLER_ID = "Majordomo"
local COIN_GOLD   = "|TInterface\\MoneyFrame\\UI-GoldIcon:11:11:1:0|t"
local COIN_SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:11:11:1:0|t"
local COIN_COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:11:11:1:0|t"

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

-- Grouped runtime state (keeps local count well below Lua 5.1's 200 limit)
local S = {
    initialized = false,
    bankOpen = false,
    ahOpen = false,
    mailOpen = false,
    profOpen = false,
    merchantOpen = false,
    dockMode = "free", -- "free" | "ah" | "prof" | "merchant"
    activeWithdrawJob = nil,
    activeMerchantBuyJob = nil,
    merchantItems = {},      -- [itemID] = { index, itemID, name, pricePerPack, pack, unitPrice, maxBuy, bagStackMax, numAvailable }
    ahLivePrices = {},       -- [itemID] = { price = copper, qty = n, isCommodity = bool, scannedAt = t }
    sessionPurchased = {},   -- [itemID] = qty bought in AH since last mail sync
    lastSelectedAHItemID = nil,
    pendingBrowseScan = false,
    pendingPreFill = nil,    -- { itemID = number, qty = number }
    auctRegistered = false,
    profHooked = false,
    pendingDockProf = false,
    chatLinkHooked = false,
}

-- Grouped UI widgets
local UI = {
    frame = nil,
    resizeGrip = nil,
    tabButtons = {},
    tabOrder = { "supplies", "onetime", "crafting" },
    addBar = nil,
    dropBtn = nil,
    dropFS = nil,
    addEB = nil,
    addQtyEB = nil,
    addGoBtn = nil,
    craftBar = nil,
    craftBankChk = nil,
    craftAltChk = nil,
    scrollFrame = nil,
    scrollChild = nil,
    emptyFS = nil,
    rowPool = {},
    summaryFS = nil,
    statusFS = nil,
    btnClear = nil,
    btnAuct = nil,
    btnScanAH = nil,
    btnPullBank = nil,
    btnBuyVendor = nil,
    -- External attach buttons
    bankAttachBtn = nil,
    ahAttachBtn = nil,
    profToggleBtn = nil,
    profAddRecipeBtn = nil,
    merchantAttachBtn = nil,
}

-- =============================================================================
-- Safe Helpers & DB Accessors
-- =============================================================================

local function ApplyFontSafe(fs, size)
    if fs and ns.Theme and ns.Theme.ApplyFont then
        ns.Theme.ApplyFont(fs, size or 11)
    end
end

local function GetPaletteSafe()
    return (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette() or {
        isBlizzard = false,
        bg = { 0.07, 0.09, 0.13, 0.95 },
        border = { 0.24, 0.34, 0.48, 0.95 },
        accent = { 0.42, 0.76, 1.00 },
        titleColor = { 0.94, 0.97, 1.00 },
        textMuted = { 0.74, 0.79, 0.88 },
    }
end

local function GetCharKey()
    local name = (type(UnitName) == "function" and UnitName("player")) or "Player"
    local realm = (type(GetRealmName) == "function" and GetRealmName()) or ""
    if realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

local function ShortCharName(charKey)
    if type(charKey) ~= "string" then
        return "?"
    end
    local dash = string.find(charKey, "-", 1, true)
    return dash and string.sub(charKey, 1, dash - 1) or charKey
end

local function GetShopDB()
    if not ns.db then
        ns.db = {}
    end
    if type(ns.db.shopping) ~= "table" then
        ns.db.shopping = {}
    end
    local sdb = ns.db.shopping
    if sdb.activeTab ~= "supplies" and sdb.activeTab ~= "onetime" and sdb.activeTab ~= "crafting" then
        sdb.activeTab = "supplies"
    end
    if type(sdb.winW) ~= "number" then sdb.winW = DEFAULT_W end
    if type(sdb.winH) ~= "number" then sdb.winH = DEFAULT_H end
    if type(sdb.collapsed) ~= "table" then sdb.collapsed = {} end
    if sdb.craftIncludeBank == nil then sdb.craftIncludeBank = true end
    if sdb.craftIncludeAlts == nil then sdb.craftIncludeAlts = false end
    if sdb.autoOpenAtAH == nil then sdb.autoOpenAtAH = false end
    if sdb.autoOpenAtProf == nil then sdb.autoOpenAtProf = false end
    if sdb.autoOpenAtMerchant == nil then sdb.autoOpenAtMerchant = true end
    if type(sdb.oneTime) ~= "table" then sdb.oneTime = {} end
    if type(sdb.craftByChar) ~= "table" then sdb.craftByChar = {} end
    return sdb
end

local function GetCraftQueue(createIfMissing)
    local sdb = GetShopDB()
    local key = GetCharKey()
    if type(sdb.craftByChar[key]) ~= "table" then
        if not createIfMissing then
            return {}
        end
        sdb.craftByChar[key] = {}
    end
    return sdb.craftByChar[key]
end

local function GetBankCacheTable(createIfMissing)
    if not ns.db then
        return nil
    end
    if type(ns.db.bankCache) ~= "table" then
        if not createIfMissing then return nil end
        ns.db.bankCache = {}
    end
    local key = GetCharKey()
    if type(ns.db.bankCache[key]) ~= "table" then
        if not createIfMissing then return nil end
        ns.db.bankCache[key] = { items = {}, scannedAt = 0 }
    end
    if type(ns.db.bankCache[key].items) ~= "table" then
        ns.db.bankCache[key].items = {}
    end
    return ns.db.bankCache[key]
end

local function GetMailCacheTable(createIfMissing)
    if not ns.db then
        return nil
    end
    if type(ns.db.mailCache) ~= "table" then
        if not createIfMissing then return nil end
        ns.db.mailCache = {}
    end
    local key = GetCharKey()
    if type(ns.db.mailCache[key]) ~= "table" then
        if not createIfMissing then return nil end
        ns.db.mailCache[key] = { items = {}, scannedAt = 0 }
    end
    if type(ns.db.mailCache[key].items) ~= "table" then
        ns.db.mailCache[key].items = {}
    end
    return ns.db.mailCache[key]
end

local function GetItemMeta(itemID, fallbackName)
    if ns.ReagentManager and type(ns.ReagentManager.GetItemMeta) == "function" then
        return ns.ReagentManager.GetItemMeta(itemID, fallbackName, 20)
    end
    local name = fallbackName or ("item:" .. tostring(itemID))
    local icon = FALLBACK_ICON
    local stack = 20
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        local ok, n, _, _, _, _, _, _, st, _, ic = pcall(C_Item.GetItemInfo, itemID)
        if ok then
            if type(n) == "string" and n ~= "" then name = n end
            if type(st) == "number" and st > 0 then stack = st end
            if ic then icon = ic end
        end
    end
    return { itemID = itemID, name = name, iconID = icon, stackSize = stack }
end

local function CountItemInBags(itemID)
    if ns.SpellUtil and type(ns.SpellUtil.CountItemSafe) == "function" then
        return ns.SpellUtil.CountItemSafe(itemID)
    end
    if C_Item and type(C_Item.GetItemCount) == "function" then
        local ok, n = pcall(C_Item.GetItemCount, itemID, false)
        if ok and type(n) == "number" then
            return n
        end
    end
    return 0
end

function ShoppingList.FormatMoneyShort(copper)
    local amount = math.max(0, math.floor(tonumber(copper) or 0))
    local g = math.floor(amount / 10000)
    local s = math.floor((amount % 10000) / 100)
    local c = amount % 100
    if g >= 100 then
        return tostring(g) .. COIN_GOLD
    elseif g > 0 then
        if s > 0 then
            return tostring(g) .. COIN_GOLD .. " " .. tostring(s) .. COIN_SILVER
        end
        return tostring(g) .. COIN_GOLD
    elseif s > 0 then
        if c > 0 then
            return tostring(s) .. COIN_SILVER .. " " .. tostring(c) .. COIN_COPPER
        end
        return tostring(s) .. COIN_SILVER
    end
    return tostring(c) .. COIN_COPPER
end

function ShoppingList.ExtractItemID(input)
    if type(input) == "number" then
        return (input > 0) and math.floor(input) or nil
    end
    if type(input) ~= "string" then
        return nil
    end
    local trimmed = strtrim and strtrim(input) or input
    if trimmed == "" then
        return nil
    end
    local linkId = string.match(trimmed, "item:(%d+)")
    if linkId then
        local n = tonumber(linkId)
        return (n and n > 0) and n or nil
    end
    local plainId = string.match(trimmed, "^(%d+)$")
    if plainId then
        local n = tonumber(plainId)
        return (n and n > 0) and n or nil
    end
    return nil
end

-- =============================================================================
-- Bank, Mailbox & Alt Stock Cache
-- =============================================================================

function ShoppingList.GetCharacterBankBagIDs()
    local ids = {}
    if C_Bank and type(C_Bank.FetchPurchasedBankTabIDs) == "function" then
        local ok, tabIds = pcall(C_Bank.FetchPurchasedBankTabIDs, BANK_TYPE_CHARACTER)
        if ok and type(tabIds) == "table" and #tabIds > 0 then
            for i = 1, #tabIds do
                if type(tabIds[i]) == "number" then
                    ids[#ids + 1] = tabIds[i]
                end
            end
            return ids
        end
    end
    if Enum and Enum.BagIndex then
        for i = 1, 6 do
            local b = Enum.BagIndex["CharacterBankTab_" .. i]
            if type(b) == "number" then
                ids[#ids + 1] = b
            end
        end
    end
    return ids
end

function ShoppingList.IsBankOpen()
    return S.bankOpen
end

function ShoppingList.IsAuctionHouseOpen()
    return S.ahOpen or ((AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown()) and true or false)
end

function ShoppingList.ScanOpenBank()
    if not S.bankOpen then
        return false
    end
    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerItemInfo) == "function")
    then
        return false
    end

    local bagIDs = ShoppingList.GetCharacterBankBagIDs()
    local items = {}
    local scannedAny = false

    for i = 1, #bagIDs do
        local bag = bagIDs[i]
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 then
            scannedAny = true
            for slot = 1, numSlots do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and type(info) == "table" and type(info.itemID) == "number" then
                    items[info.itemID] = (items[info.itemID] or 0) + (info.stackCount or 1)
                end
            end
        end
    end

    if not scannedAny then
        return false
    end

    local cache = GetBankCacheTable(true)
    if cache then
        cache.items = items
        cache.scannedAt = (type(time) == "function" and time()) or 1
    end
    return true
end

function ShoppingList.GetBankCount(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return 0
    end
    local cache = GetBankCacheTable(false)
    if cache and type(cache.items) == "table" then
        return cache.items[itemID] or 0
    end
    return 0
end

function ShoppingList.HasBankCache()
    local cache = GetBankCacheTable(false)
    return (cache and type(cache.scannedAt) == "number" and cache.scannedAt > 0) and true or false
end

function ShoppingList.ScanOpenMail()
    if not S.mailOpen then
        return false
    end
    if type(GetInboxNumItems) ~= "function" or type(GetInboxItem) ~= "function" then
        return false
    end
    local okN, numItems = pcall(GetInboxNumItems)
    if not okN or type(numItems) ~= "number" then
        return false
    end
    local items = {}
    local maxAttach = (type(ATTACHMENTS_MAX_RECEIVE) == "number") and ATTACHMENTS_MAX_RECEIVE or 12
    for idx = 1, numItems do
        local hasItem = 1
        if type(GetInboxHeaderInfo) == "function" then
            local okH, _, _, _, _, _, _, _, hi = pcall(GetInboxHeaderInfo, idx)
            if okH then
                hasItem = hi or 0
            end
        end
        if hasItem and hasItem > 0 then
            for a = 1, maxAttach do
                local okI, _, itemID, _, count = pcall(GetInboxItem, idx, a)
                if okI and type(itemID) == "number" and itemID > 0 then
                    items[itemID] = (items[itemID] or 0) + (count or 1)
                end
            end
        end
    end

    local cache = GetMailCacheTable(true)
    if cache then
        cache.items = items
        cache.scannedAt = (type(time) == "function" and time()) or 1
    end
    -- Real mailbox contents supersede temporary session AH purchase estimates.
    S.sessionPurchased = {}
    return true
end

function ShoppingList.GetMailCount(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return 0
    end
    local cached = 0
    local cache = GetMailCacheTable(false)
    if cache and type(cache.items) == "table" then
        cached = cache.items[itemID] or 0
    end
    local session = S.sessionPurchased[itemID] or 0
    return cached + session
end

function ShoppingList.RecordSessionPurchase(itemID, qty)
    if type(itemID) ~= "number" or itemID <= 0 then
        return false
    end
    local add = math.max(1, math.floor(tonumber(qty) or 1))
    S.sessionPurchased[itemID] = (S.sessionPurchased[itemID] or 0) + add
    return true
end

function ShoppingList.GetAltStockBreakdown(itemID)
    if type(itemID) ~= "number" or itemID <= 0 or not ns.db then
        return 0, {}
    end
    local myKey = GetCharKey()
    local byChar = {}
    if type(ns.db.bankCache) == "table" then
        for ck, data in pairs(ns.db.bankCache) do
            if ck ~= myKey and type(data) == "table" and type(data.items) == "table" then
                local n = data.items[itemID]
                if type(n) == "number" and n > 0 then
                    byChar[ck] = (byChar[ck] or 0) + n
                end
            end
        end
    end
    if type(ns.db.mailCache) == "table" then
        for ck, data in pairs(ns.db.mailCache) do
            if ck ~= myKey and type(data) == "table" and type(data.items) == "table" then
                local n = data.items[itemID]
                if type(n) == "number" and n > 0 then
                    byChar[ck] = (byChar[ck] or 0) + n
                end
            end
        end
    end

    local total = 0
    local list = {}
    for ck, count in pairs(byChar) do
        total = total + count
        list[#list + 1] = { charKey = ck, char = ShortCharName(ck), count = count }
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.char < b.char
    end)
    return total, list
end

-- =============================================================================
-- Auctionator.API.v1 & Live AH Price Lookup
-- =============================================================================

function ShoppingList.IsAuctionatorAvailable()
    return (Auctionator and type(Auctionator.API) == "table" and type(Auctionator.API.v1) == "table") and true or false
end

function ShoppingList.GetPriceInfo(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return nil
    end

    local ahPrice = nil
    local ahQty = nil
    local source = nil
    local ageDays = nil
    local vendorPrice = nil

    -- 1. Live AH scan result (highest priority while current)
    local live = S.ahLivePrices[itemID]
    if type(live) == "table" and type(live.price) == "number" and live.price > 0 then
        ahPrice = live.price
        ahQty = live.qty
        source = "live"
    end

    -- 1b. Live open merchant price (works even without Auctionator!)
    local mOffer = ShoppingList.GetMerchantOffer and ShoppingList.GetMerchantOffer(itemID)
    if mOffer and type(mOffer.unitPrice) == "number" and mOffer.unitPrice > 0 then
        vendorPrice = mOffer.unitPrice
    end

    -- 2. Auctionator cached AH price, age & vendor price (works away from AH!)
    if ShoppingList.IsAuctionatorAvailable() then
        local api = Auctionator.API.v1
        if not ahPrice and type(api.GetAuctionPriceByItemID) == "function" then
            local okP, p = pcall(api.GetAuctionPriceByItemID, AUCT_CALLER_ID, itemID)
            if okP and type(p) == "number" and p > 0 then
                ahPrice = p
                source = "auctionator"
            end
        end
        if type(api.GetAuctionAgeByItemID) == "function" then
            local okA, a = pcall(api.GetAuctionAgeByItemID, AUCT_CALLER_ID, itemID)
            if okA and type(a) == "number" then
                ageDays = a
            end
        end
        if not vendorPrice and type(api.GetVendorPriceByItemID) == "function" then
            local okV, v = pcall(api.GetVendorPriceByItemID, AUCT_CALLER_ID, itemID)
            if okV and type(v) == "number" and v > 0 then
                vendorPrice = v
            end
        end
    end

    if not ahPrice and not vendorPrice then
        return nil
    end

    local preferVendor = (vendorPrice ~= nil) and ((not ahPrice) or (vendorPrice < ahPrice))
    local effectivePrice = preferVendor and vendorPrice or ahPrice

    return {
        ahPrice = ahPrice,
        ahQty = ahQty,
        ageDays = ageDays,
        vendorPrice = vendorPrice,
        preferVendor = preferVendor,
        effectivePrice = effectivePrice,
        source = preferVendor and "vendor" or source,
    }
end

-- =============================================================================
-- Tab 1: Supplies Report (Permanent Stock — backward-compatible with v0.10/v0.11)
-- =============================================================================

function ShoppingList.BuildReport()
    local report = {
        fromBank = {},
        toAcquire = {},
        stocked = {},
        disabled = {},
        totalMissingItems = 0,
        totalBankPullUnits = 0,
        totalEstimatedCost = 0,
        hasBankCache = ShoppingList.HasBankCache(),
    }

    if not (ns.ReagentManager and type(ns.ReagentManager.GetActiveSpecs) == "function"
        and type(ns.ReagentManager.EvaluateSpec) == "function")
    then
        return report
    end

    local specs = ns.ReagentManager.GetActiveSpecs() or {}
    for i = 1, #specs do
        if not specs[i].noShop then
        local ev = ns.ReagentManager.EvaluateSpec(specs[i])
        if ev then
            local target = ev.target or 0
            local missing = math.max(0, target - ev.count)
            local inBank = ShoppingList.GetBankCount(ev.itemID)
            local inMail = ShoppingList.GetMailCount(ev.itemID)
            local altTotal, alts = ShoppingList.GetAltStockBreakdown(ev.itemID)
            local priceInfo = ShoppingList.GetPriceInfo(ev.itemID)
            local maxLimit = (ev.spec and ev.spec.maxLimit) or ((ev.spec and ev.spec.source == "ammo") and 4000 or 999)
            local entry = {
                itemID = ev.itemID,
                name = ev.name,
                iconID = ev.iconID,
                stackSize = ev.stackSize,
                owned = ev.count,
                target = target,
                missing = missing,
                inBank = inBank,
                inMail = inMail,
                altTotal = altTotal,
                alts = alts,
                priceInfo = priceInfo,
                maxLimit = maxLimit,
                source = ev.spec and ev.spec.source or "class",
                category = ev.spec and ev.spec.category or nil,
            }

            if target <= 0 then
                report.disabled[#report.disabled + 1] = entry
            elseif missing <= 0 then
                report.stocked[#report.stocked + 1] = entry
            else
                report.totalMissingItems = report.totalMissingItems + 1
                local pullFromBank = math.min(missing, inBank)
                if pullFromBank > 0 then
                    local bankEntry = ns.CopyTable(entry)
                    bankEntry.pullCount = pullFromBank
                    report.fromBank[#report.fromBank + 1] = bankEntry
                    report.totalBankPullUnits = report.totalBankPullUnits + pullFromBank
                end
                local needAcquire = math.max(0, missing - pullFromBank - inMail)
                if needAcquire > 0 then
                    local acqEntry = ns.CopyTable(entry)
                    acqEntry.needCount = needAcquire
                    if priceInfo and priceInfo.effectivePrice then
                        acqEntry.estCost = priceInfo.effectivePrice * needAcquire
                        report.totalEstimatedCost = report.totalEstimatedCost + acqEntry.estCost
                    end
                    report.toAcquire[#report.toAcquire + 1] = acqEntry
                elseif inMail > 0 and pullFromBank < missing then
                    -- Already bought & waiting in mailbox -> show in stocked with mail tag
                    local mailEntry = ns.CopyTable(entry)
                    mailEntry.waitingInMail = true
                    report.stocked[#report.stocked + 1] = mailEntry
                end
            end
        end
        end
    end

    return report
end

-- =============================================================================
-- Tab 2: One-Time Shopping List (No ReagentManager Warning Toasts!)
-- =============================================================================

function ShoppingList.GetOneTimeItems()
    return GetShopDB().oneTime
end

function ShoppingList.AddOneTimeItem(itemID, qty)
    local id = ShoppingList.ExtractItemID(itemID)
    if not id then
        return false
    end
    local sdb = GetShopDB()
    local addQty = math.max(1, math.min(9999, math.floor(tonumber(qty) or 1)))
    for i = 1, #sdb.oneTime do
        local it = sdb.oneTime[i]
        if type(it) == "table" and it.itemID == id then
            it.qty = math.min(9999, (it.qty or 0) + addQty)
            it.checked = false
            ShoppingList.Refresh()
            return true
        end
    end
    sdb.oneTime[#sdb.oneTime + 1] = {
        itemID = id,
        qty = addQty,
        checked = false,
    }
    ShoppingList.Refresh()
    return true
end

function ShoppingList.SetOneTimeQty(itemID, qty)
    local sdb = GetShopDB()
    local n = math.max(0, math.min(9999, math.floor(tonumber(qty) or 0)))
    for i = #sdb.oneTime, 1, -1 do
        local it = sdb.oneTime[i]
        if type(it) == "table" and it.itemID == itemID then
            if n <= 0 then
                table.remove(sdb.oneTime, i)
            else
                it.qty = n
                it.checked = false
            end
            ShoppingList.Refresh()
            return true
        end
    end
    return false
end

function ShoppingList.ToggleOneTimeChecked(itemID)
    local sdb = GetShopDB()
    for i = 1, #sdb.oneTime do
        local it = sdb.oneTime[i]
        if type(it) == "table" and it.itemID == itemID then
            it.checked = not (it.checked and true or false)
            ShoppingList.Refresh()
            return true
        end
    end
    return false
end

function ShoppingList.RemoveOneTimeItem(itemID)
    local sdb = GetShopDB()
    for i = #sdb.oneTime, 1, -1 do
        local it = sdb.oneTime[i]
        if type(it) == "table" and it.itemID == itemID then
            table.remove(sdb.oneTime, i)
            ShoppingList.Refresh()
            return true
        end
    end
    return false
end

function ShoppingList.ClearCompletedOneTime()
    local rep = ShoppingList.BuildOneTimeReport()
    local doneIds = {}
    for i = 1, #rep.done do
        doneIds[rep.done[i].itemID] = true
    end
    local sdb = GetShopDB()
    local removed = 0
    for i = #sdb.oneTime, 1, -1 do
        local it = sdb.oneTime[i]
        if type(it) == "table" and doneIds[it.itemID] then
            table.remove(sdb.oneTime, i)
            removed = removed + 1
        end
    end
    ShoppingList.Refresh()
    return removed
end

function ShoppingList.BuildOneTimeReport()
    local report = {
        fromBank = {},
        toAcquire = {},
        done = {},
        totalBankPullUnits = 0,
        totalEstimatedCost = 0,
        hasBankCache = ShoppingList.HasBankCache(),
    }

    local list = GetShopDB().oneTime
    for i = 1, #list do
        local it = list[i]
        if type(it) == "table" and type(it.itemID) == "number" and it.itemID > 0 then
            local meta = GetItemMeta(it.itemID)
            local owned = CountItemInBags(it.itemID)
            local inBank = ShoppingList.GetBankCount(it.itemID)
            local inMail = ShoppingList.GetMailCount(it.itemID)
            local altTotal, alts = ShoppingList.GetAltStockBreakdown(it.itemID)
            local priceInfo = ShoppingList.GetPriceInfo(it.itemID)
            local target = math.max(1, it.qty or 1)
            local missing = math.max(0, target - owned)

            local entry = {
                itemID = it.itemID,
                name = meta.name,
                iconID = meta.iconID,
                stackSize = meta.stackSize,
                owned = owned,
                target = target,
                missing = missing,
                inBank = inBank,
                inMail = inMail,
                altTotal = altTotal,
                alts = alts,
                priceInfo = priceInfo,
                checked = it.checked and true or false,
            }

            if entry.checked or (owned + inMail >= target and missing <= inMail) then
                entry.waitingInMail = (not entry.checked) and (owned < target) and (inMail > 0)
                report.done[#report.done + 1] = entry
            else
                local pullFromBank = math.min(missing, inBank)
                if pullFromBank > 0 then
                    local bankEntry = ns.CopyTable(entry)
                    bankEntry.pullCount = pullFromBank
                    report.fromBank[#report.fromBank + 1] = bankEntry
                    report.totalBankPullUnits = report.totalBankPullUnits + pullFromBank
                end
                local needAcquire = math.max(0, missing - pullFromBank - inMail)
                if needAcquire > 0 then
                    local acqEntry = ns.CopyTable(entry)
                    acqEntry.needCount = needAcquire
                    if priceInfo and priceInfo.effectivePrice then
                        acqEntry.estCost = priceInfo.effectivePrice * needAcquire
                        report.totalEstimatedCost = report.totalEstimatedCost + acqEntry.estCost
                    end
                    report.toAcquire[#report.toAcquire + 1] = acqEntry
                elseif pullFromBank <= 0 then
                    report.done[#report.done + 1] = entry
                end
            end
        end
    end

    return report
end

-- =============================================================================
-- Tab 3: Crafting Queue & Material Aggregation (ProfessionsFrame)
-- =============================================================================

local function ReadRecipeSchematic(recipeID)
    if type(recipeID) ~= "number" or recipeID <= 0 then
        return nil
    end
    if not (C_TradeSkillUI and type(C_TradeSkillUI.GetRecipeSchematic) == "function") then
        return nil
    end
    local okS, sch = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if not okS or type(sch) ~= "table" then
        return nil
    end

    local info = nil
    if type(C_TradeSkillUI.GetRecipeInfo) == "function" then
        local okI, ri = pcall(C_TradeSkillUI.GetRecipeInfo, recipeID)
        if okI and type(ri) == "table" then
            info = ri
        end
    end

    local baseProf = nil
    if type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
        local okP, pi = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if okP and type(pi) == "table" then
            baseProf = pi
        end
    end

    local reagents = {}
    if type(sch.reagentSlotSchematics) == "table" then
        for i = 1, #sch.reagentSlotSchematics do
            local slot = sch.reagentSlotSchematics[i]
            if type(slot) == "table" and slot.required ~= false and type(slot.reagents) == "table" and #slot.reagents > 0 then
                local rg = slot.reagents[1]
                if type(rg) == "table" and type(rg.itemID) == "number" and rg.itemID > 0 then
                    local qty = math.max(1, slot.quantityRequired or 1)
                    reagents[#reagents + 1] = { itemID = rg.itemID, qty = qty }
                end
            end
        end
    end

    local icon = (info and info.icon) or sch.icon or FALLBACK_ICON
    if (not icon or icon == FALLBACK_ICON) and type(sch.outputItemID) == "number" then
        icon = GetItemMeta(sch.outputItemID).iconID
    end

    return {
        recipeID = recipeID,
        name = (info and info.name) or sch.name or ("Recipe #" .. tostring(recipeID)),
        icon = icon,
        isEnchant = ((info and info.isEnchantingRecipe) or (sch.recipeType == 3)) and true or false,
        skillLineID = (baseProf and baseProf.professionID) or 0,
        reagents = reagents,
    }
end

function ShoppingList.AddCraftRecipe(recipeID, count, overrideData)
    local data = overrideData or ReadRecipeSchematic(recipeID)
    if not data or type(data.recipeID) ~= "number" then
        return false
    end
    local addCount = math.max(1, math.min(999, math.floor(tonumber(count) or 1)))
    local queue = GetCraftQueue(true)

    for i = 1, #queue do
        local q = queue[i]
        if type(q) == "table" and q.recipeID == data.recipeID then
            q.count = math.min(999, (q.count or 1) + addCount)
            q.name = data.name or q.name
            q.icon = data.icon or q.icon
            q.isEnchant = data.isEnchant and true or false
            if data.skillLineID and data.skillLineID > 0 then
                q.skillLineID = data.skillLineID
            end
            if type(data.reagents) == "table" and #data.reagents > 0 then
                q.reagents = ns.CopyTable(data.reagents)
            end
            ShoppingList.Refresh()
            return true
        end
    end

    queue[#queue + 1] = {
        recipeID = data.recipeID,
        name = data.name,
        icon = data.icon or FALLBACK_ICON,
        count = addCount,
        isEnchant = data.isEnchant and true or false,
        skillLineID = data.skillLineID or 0,
        reagents = ns.CopyTable(data.reagents or {}),
    }
    ShoppingList.Refresh()
    return true
end

function ShoppingList.SetCraftRecipeCount(recipeID, count)
    local queue = GetCraftQueue(false)
    local n = math.floor(tonumber(count) or 0)
    for i = #queue, 1, -1 do
        local q = queue[i]
        if type(q) == "table" and q.recipeID == recipeID then
            if n <= 0 then
                table.remove(queue, i)
            else
                q.count = math.min(999, n)
            end
            ShoppingList.Refresh()
            return true
        end
    end
    return false
end

function ShoppingList.RemoveCraftRecipe(recipeID)
    return ShoppingList.SetCraftRecipeCount(recipeID, 0)
end

function ShoppingList.ClearCraftQueue()
    local sdb = GetShopDB()
    sdb.craftByChar[GetCharKey()] = {}
    ShoppingList.Refresh()
end

function ShoppingList.GetActiveProfessionRecipe()
    if not (ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm) then
        return nil, 1
    end
    local sf = ProfessionsFrame.CraftingPage.SchematicForm
    if type(sf.GetRecipeInfo) ~= "function" then
        return nil, 1
    end
    local okR, ri = pcall(sf.GetRecipeInfo, sf)
    if not okR or type(ri) ~= "table" or type(ri.recipeID) ~= "number" then
        return nil, 1
    end
    local mult = 1
    local mb = ProfessionsFrame.CraftingPage.CreateMultipleInputBox
    if mb and mb.IsShown and mb:IsShown() and type(mb.GetNumber) == "function" then
        local okM, n = pcall(mb.GetNumber, mb)
        if okM and type(n) == "number" and n > 1 then
            mult = math.floor(n)
        end
    end
    return ri, mult
end

local function ResolveOpenSkillLineIDs(recipeObj)
    local childID = (recipeObj and type(recipeObj.skillLineID) == "number" and recipeObj.skillLineID > 0) and recipeObj.skillLineID or nil
    local openID = childID
    if recipeObj and type(recipeObj.recipeID) == "number"
        and C_TradeSkillUI and type(C_TradeSkillUI.GetTradeSkillLineForRecipe) == "function"
    then
        local okLine, tsId, _, parentTsId = pcall(C_TradeSkillUI.GetTradeSkillLineForRecipe, recipeObj.recipeID)
        if okLine and type(tsId) == "number" and tsId > 0 then
            childID = tsId
            openID = (type(parentTsId) == "number" and parentTsId > 0) and parentTsId or tsId
        end
    end
    return openID, childID
end

local function TryOpenTradeSkillFallback(recipeObj)
    if not (C_TradeSkillUI and type(C_TradeSkillUI.OpenTradeSkill) == "function") then
        return false
    end
    local openID, childID = ResolveOpenSkillLineIDs(recipeObj)
    if not (type(openID) == "number" and openID > 0) then
        return false
    end
    if ProfessionsFrame and type(ProfessionsFrame.SetOpenRecipeResponse) == "function" and childID and childID > 0 then
        pcall(ProfessionsFrame.SetOpenRecipeResponse, ProfessionsFrame, childID, recipeObj.recipeID)
    end
    local okTS, resTS = pcall(C_TradeSkillUI.OpenTradeSkill, openID)
    return (okTS and resTS ~= false) and true or false
end

function ShoppingList.OpenProfessionForRecipe(recipeObj)
    if not recipeObj or type(recipeObj.recipeID) ~= "number" or not C_TradeSkillUI then
        return false
    end

    if not ProfessionsFrame then
        if type(_G.ProfessionsFrame_LoadUI) == "function" then
            pcall(_G.ProfessionsFrame_LoadUI)
        elseif C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
            pcall(C_AddOns.LoadAddOn, "Blizzard_Professions")
        end
    end

    -- Switch dockMode before opening ProfessionsFrame so MERCHANT_CLOSED (when UIPanel swaps frames)
    -- does not hide the Shopping List.
    if S.dockMode == "merchant" then
        S.dockMode = "prof"
    end
    S.pendingDockProf = true

    local usedOpenRecipe = false
    local opened = false

    if type(C_TradeSkillUI.OpenRecipe) == "function" then
        local learned = true
        if type(C_TradeSkillUI.IsRecipeProfessionLearned) == "function" then
            local okL, isL = pcall(C_TradeSkillUI.IsRecipeProfessionLearned, recipeObj.recipeID)
            if okL and isL == false then
                learned = false
            end
        end
        if learned then
            local okO = pcall(C_TradeSkillUI.OpenRecipe, recipeObj.recipeID)
            if okO then
                usedOpenRecipe = true
                opened = true
            end
        end
    end

    if not opened then
        opened = TryOpenTradeSkillFallback(recipeObj)
    end

    if not opened then
        S.pendingDockProf = false
        return false
    end

    local function DockIfProfShown(allowFallback)
        if ProfessionsFrame and ProfessionsFrame.IsShown and ProfessionsFrame:IsShown() then
            if S.pendingDockProf then
                S.pendingDockProf = false
                ShoppingList.OpenDocked("prof", "crafting")
            end
            return true
        end
        if allowFallback and usedOpenRecipe then
            usedOpenRecipe = false
            TryOpenTradeSkillFallback(recipeObj)
        end
        return false
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.15, function() DockIfProfShown(true) end)
        C_Timer.After(0.45, function()
            DockIfProfShown(false)
            S.pendingDockProf = false
        end)
    else
        DockIfProfShown(false)
        S.pendingDockProf = false
    end

    return true
end

function ShoppingList.CraftPlannedRecipe(recipeObj)
    if not recipeObj or type(recipeObj.recipeID) ~= "number" then
        return false
    end
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end

    local profShown = (ProfessionsFrame and ProfessionsFrame.IsShown and ProfessionsFrame:IsShown()) and true or false
    local curSkillLine = 0
    if profShown and C_TradeSkillUI and type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
        local okP, pi = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if okP and type(pi) == "table" and type(pi.professionID) == "number" then
            curSkillLine = pi.professionID
        end
    end

    local sameProf = profShown and (recipeObj.skillLineID == 0 or curSkillLine == recipeObj.skillLineID)

    -- Enchanting requires a target item -> select the recipe in ProfessionsFrame instead of blind crafting.
    -- If ProfessionsFrame is closed or showing another profession, open it directly to this recipe.
    if recipeObj.isEnchant or not sameProf then
        if sameProf and ProfessionsFrame.CraftingPage and type(ProfessionsFrame.CraftingPage.SelectRecipe) == "function"
            and C_TradeSkillUI and type(C_TradeSkillUI.GetRecipeInfo) == "function"
        then
            local okI, ri = pcall(C_TradeSkillUI.GetRecipeInfo, recipeObj.recipeID)
            if okI and type(ri) == "table" then
                pcall(ProfessionsFrame.CraftingPage.SelectRecipe, ProfessionsFrame.CraftingPage, ri, false)
                if recipeObj.isEnchant then
                    ns.Print(string.format(L.SHOP_CRAFT_SELECT_ENCHANT, recipeObj.name or ""))
                end
                return true
            end
        end
        if ShoppingList.OpenProfessionForRecipe(recipeObj) then
            if recipeObj.isEnchant then
                ns.Print(string.format(L.SHOP_CRAFT_SELECT_ENCHANT, recipeObj.name or ""))
            end
            return true
        end
        ns.Print(L.SHOP_CRAFT_OPEN_PROF)
        return false
    end

    if C_TradeSkillUI and type(C_TradeSkillUI.CraftRecipe) == "function" then
        local okC = pcall(C_TradeSkillUI.CraftRecipe, recipeObj.recipeID, 1)
        if okC then
            if (recipeObj.count or 1) > 1 then
                ShoppingList.SetCraftRecipeCount(recipeObj.recipeID, recipeObj.count - 1)
            else
                ShoppingList.RemoveCraftRecipe(recipeObj.recipeID)
            end
            return true
        end
    end
    return false
end

function ShoppingList.BuildCraftingReport()
    local sdb = GetShopDB()
    local includeBank = sdb.craftIncludeBank and true or false
    local includeAlts = sdb.craftIncludeAlts and true or false
    local queue = GetCraftQueue(false)

    local report = {
        planned = {},
        materials = {},
        fromBank = {},
        toAcquire = {},
        totalBankPullUnits = 0,
        totalEstimatedCost = 0,
        includeBank = includeBank,
        includeAlts = includeAlts,
        hasBankCache = ShoppingList.HasBankCache(),
    }

    local matMap = {}
    local matOrder = {}

    for i = 1, #queue do
        local q = queue[i]
        if type(q) == "table" and type(q.recipeID) == "number" and (q.count or 0) > 0 then
            local canCraftBags = true
            local singleCost = 0
            local hasAnyPrice = false
            for j = 1, #(q.reagents or {}) do
                local rg = q.reagents[j]
                if type(rg) == "table" and type(rg.itemID) == "number" then
                    local needOne = math.max(1, rg.qty or 1)
                    local needTotal = needOne * q.count
                    if CountItemInBags(rg.itemID) < needOne then
                        canCraftBags = false
                    end
                    local pi = ShoppingList.GetPriceInfo(rg.itemID)
                    if pi and pi.effectivePrice then
                        singleCost = singleCost + (pi.effectivePrice * needOne)
                        hasAnyPrice = true
                    end
                    local m = matMap[rg.itemID]
                    if not m then
                        m = { itemID = rg.itemID, needTotal = 0 }
                        matMap[rg.itemID] = m
                        matOrder[#matOrder + 1] = rg.itemID
                    end
                    m.needTotal = m.needTotal + needTotal
                end
            end

            report.planned[#report.planned + 1] = {
                recipeID = q.recipeID,
                name = q.name,
                icon = q.icon or FALLBACK_ICON,
                count = q.count,
                isEnchant = q.isEnchant and true or false,
                skillLineID = q.skillLineID or 0,
                canCraftNow = canCraftBags,
                unitCost = hasAnyPrice and singleCost or nil,
            }
        end
    end

    for i = 1, #matOrder do
        local itemID = matOrder[i]
        local raw = matMap[itemID]
        local meta = GetItemMeta(itemID)
        local inBags = CountItemInBags(itemID)
        local inBank = ShoppingList.GetBankCount(itemID)
        local inMail = ShoppingList.GetMailCount(itemID)
        local altTotal, alts = ShoppingList.GetAltStockBreakdown(itemID)
        local priceInfo = ShoppingList.GetPriceInfo(itemID)

        local haveEffective = inBags + inMail
        if includeBank then
            haveEffective = haveEffective + inBank
        end
        if includeAlts then
            haveEffective = haveEffective + altTotal
        end

        local missingInBags = math.max(0, raw.needTotal - inBags)
        local pullFromBank = math.min(missingInBags, inBank)
        local needAcquire = math.max(0, raw.needTotal - haveEffective)

        local matEntry = {
            itemID = itemID,
            name = meta.name,
            iconID = meta.iconID,
            stackSize = meta.stackSize,
            owned = inBags,
            haveEffective = haveEffective,
            target = raw.needTotal,
            needTotal = raw.needTotal,
            inBank = inBank,
            inMail = inMail,
            altTotal = altTotal,
            alts = alts,
            pullCount = pullFromBank,
            needCount = needAcquire,
            priceInfo = priceInfo,
        }
        report.materials[#report.materials + 1] = matEntry

        if pullFromBank > 0 then
            report.fromBank[#report.fromBank + 1] = ns.CopyTable(matEntry)
            report.totalBankPullUnits = report.totalBankPullUnits + pullFromBank
        end

        if needAcquire > 0 then
            local acq = ns.CopyTable(matEntry)
            if priceInfo and priceInfo.effectivePrice then
                acq.estCost = priceInfo.effectivePrice * needAcquire
                report.totalEstimatedCost = report.totalEstimatedCost + acq.estCost
            end
            report.toAcquire[#report.toAcquire + 1] = acq
        end
    end

    return report
end

-- Helper: collects missing bank-pull items for one tab or all 3 tabs combined.
function ShoppingList.CollectBankPullEntries(scopeTab)
    local byId = {}
    local order = {}
    local function MergeList(list)
        for i = 1, #list do
            local e = list[i]
            if e and e.itemID and (e.pullCount or 0) > 0 then
                local existing = byId[e.itemID]
                if not existing then
                    existing = {
                        itemID = e.itemID,
                        name = e.name,
                        owned = e.owned or 0,
                        target = e.target or 0,
                        pullCount = 0,
                        inBank = e.inBank or ShoppingList.GetBankCount(e.itemID),
                    }
                    byId[e.itemID] = existing
                    order[#order + 1] = e.itemID
                end
                existing.pullCount = math.min(existing.inBank, existing.pullCount + e.pullCount)
                existing.target = math.max(existing.target, e.target or 0)
            end
        end
    end

    if scopeTab == "supplies" then
        MergeList(ShoppingList.BuildReport().fromBank)
    elseif scopeTab == "onetime" then
        MergeList(ShoppingList.BuildOneTimeReport().fromBank)
    elseif scopeTab == "crafting" then
        MergeList(ShoppingList.BuildCraftingReport().fromBank)
    else
        MergeList(ShoppingList.BuildReport().fromBank)
        MergeList(ShoppingList.BuildOneTimeReport().fromBank)
        MergeList(ShoppingList.BuildCraftingReport().fromBank)
    end

    local result = {}
    local totalUnits = 0
    for i = 1, #order do
        local rec = byId[order[i]]
        if rec.pullCount > 0 then
            result[#result + 1] = rec
            totalUnits = totalUnits + rec.pullCount
        end
    end
    return result, totalUnits
end

-- Helper: returns the `toAcquire` list for a given tab (defaults to active tab).
local function GetAcquireEntriesForTab(tabId)
    tabId = tabId or GetShopDB().activeTab
    if tabId == "onetime" then
        return ShoppingList.BuildOneTimeReport().toAcquire, L.SHOP_TAB_ONETIME
    elseif tabId == "crafting" then
        return ShoppingList.BuildCraftingReport().toAcquire, L.SHOP_TAB_CRAFTING
    end
    return ShoppingList.BuildReport().toAcquire, L.SHOP_TAB_SUPPLIES
end

-- =============================================================================
-- 1-Click Bank Withdrawal (per active tab or combined from BankFrame button)
-- =============================================================================

local function FindFreePlayerBagSlot(itemID)
    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerItemInfo) == "function")
    then
        return nil, nil
    end

    local classID, subClassID
    if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local ok, _, _, _, _, _, cId, scId = pcall(C_Item.GetItemInfoInstant, itemID)
        if ok then
            classID, subClassID = cId, scId
        end
    end

    local maxBag = NUM_BAG_SLOTS or 4
    for pass = 1, 2 do
        for bag = 0, maxBag do
            local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
            local okF, freeSlots, bagType = pcall(C_Container.GetContainerNumFreeSlots or function() return 1, 0 end, bag)
            if okS and type(numSlots) == "number" and numSlots > 0 and okF and (freeSlots or 0) > 0 then
                local accepts = false
                if pass == 1 then
                    if classID == 6 and subClassID == 2 and bagType == 1 then
                        accepts = true
                    elseif classID == 6 and subClassID == 3 and bagType == 2 then
                        accepts = true
                    end
                else
                    accepts = (bagType == nil or bagType == 0)
                end
                if accepts then
                    for slot = 1, numSlots do
                        local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                        if okI and info == nil then
                            return bag, slot
                        end
                    end
                end
            end
        end
    end
    return nil, nil
end

function ShoppingList.WithdrawMissingFromBank(scopeTab)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not S.bankOpen then
        ns.Print(L.SHOP_BANK_NOT_OPEN)
        return false
    end
    if S.activeWithdrawJob then
        return false
    end
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo
        and C_Container.PickupContainerItem)
    then
        return false
    end

    ShoppingList.ScanOpenBank()
    local pullEntries = ShoppingList.CollectBankPullEntries(scopeTab)
    if #pullEntries == 0 then
        ns.Print(L.SHOP_BANK_NOTHING)
        return false
    end

    local remainingByItem = {}
    local nameByItem = {}
    for i = 1, #pullEntries do
        local e = pullEntries[i]
        remainingByItem[e.itemID] = e.pullCount
        nameByItem[e.itemID] = e.name
    end

    local ops = {}
    local bankBags = ShoppingList.GetCharacterBankBagIDs()
    for bi = 1, #bankBags do
        local bag = bankBags[bi]
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and type(info) == "table" and type(info.itemID) == "number" and not info.isLocked then
                    local need = remainingByItem[info.itemID]
                    if need and need > 0 then
                        local stack = info.stackCount or 1
                        local take = math.min(need, stack)
                        ops[#ops + 1] = {
                            bankBag = bag,
                            bankSlot = slot,
                            itemID = info.itemID,
                            name = nameByItem[info.itemID] or tostring(info.itemID),
                            take = take,
                            fullStack = (take >= stack),
                        }
                        remainingByItem[info.itemID] = need - take
                    end
                end
            end
        end
    end

    if #ops == 0 then
        ns.Print(L.SHOP_BANK_NOTHING)
        return false
    end

    local job = {
        index = 1,
        ops = ops,
        pulledByItem = {},
        pulledOrder = {},
        limitedBySpace = false,
    }
    S.activeWithdrawJob = job

    local function Finish()
        S.activeWithdrawJob = nil
        if #job.pulledOrder > 0 then
            local parts = {}
            for i = 1, #job.pulledOrder do
                local id = job.pulledOrder[i]
                local rec = job.pulledByItem[id]
                parts[#parts + 1] = string.format("%dx %s", rec.qty, rec.name)
            end
            ns.Print(string.format(L.SHOP_BANK_PULLED_MSG, table.concat(parts, ", ")))
        end
        if job.limitedBySpace then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_SPACE)
        end
        local function AfterPull()
            ShoppingList.ScanOpenBank()
            ShoppingList.UpdateBankButton()
            ShoppingList.Refresh()
            if ns.RequestRefresh then
                ns.RequestRefresh("BANK_WITHDRAW")
            end
        end
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(0.25, AfterPull)
        else
            AfterPull()
        end
    end

    local function Step()
        if S.activeWithdrawJob ~= job or not S.bankOpen or (ns.IsInCombat and ns.IsInCombat()) then
            Finish()
            return
        end
        local op = job.ops[job.index]
        if not op then
            Finish()
            return
        end

        local moved = false
        if op.fullStack and type(C_Container.UseContainerItem) == "function" then
            local freeBag = FindFreePlayerBagSlot(op.itemID)
            if freeBag ~= nil then
                local okUse = pcall(C_Container.UseContainerItem, op.bankBag, op.bankSlot)
                moved = okUse and true or false
            else
                job.limitedBySpace = true
            end
        else
            local freeBag, freeSlot = FindFreePlayerBagSlot(op.itemID)
            if freeBag ~= nil and freeSlot ~= nil then
                if type(ClearCursor) == "function" then
                    pcall(ClearCursor)
                end
                local okPick
                if (not op.fullStack) and type(C_Container.SplitContainerItem) == "function" then
                    okPick = pcall(C_Container.SplitContainerItem, op.bankBag, op.bankSlot, op.take)
                else
                    okPick = pcall(C_Container.PickupContainerItem, op.bankBag, op.bankSlot)
                end
                if okPick then
                    local okPut = pcall(C_Container.PickupContainerItem, freeBag, freeSlot)
                    moved = okPut and true or false
                end
            else
                job.limitedBySpace = true
            end
        end

        if moved then
            if not job.pulledByItem[op.itemID] then
                job.pulledByItem[op.itemID] = { name = op.name, qty = 0 }
                job.pulledOrder[#job.pulledOrder + 1] = op.itemID
            end
            job.pulledByItem[op.itemID].qty = job.pulledByItem[op.itemID].qty + op.take
        end

        job.index = job.index + 1
        if job.index <= #job.ops then
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.14, Step)
            else
                Step()
            end
        else
            Finish()
        end
    end

    Step()
    return true
end

-- =============================================================================
-- NPC Vendor Scanning, Single-Item Buy & Tab Buy-All (MerchantFrame)
-- =============================================================================

local function SafePlayerMoney()
    if type(GetMoney) == "function" then
        local ok, m = pcall(GetMoney)
        if ok and type(m) == "number" then
            return math.max(0, m)
        end
    end
    return 0
end

local function SafeFreeBagSlots()
    if C_Container and type(C_Container.CalculateTotalNumberOfFreeBagSlots) == "function" then
        local ok, n = pcall(C_Container.CalculateTotalNumberOfFreeBagSlots)
        if ok and type(n) == "number" then
            return math.max(0, n)
        end
    end
    return 999
end

function ShoppingList.IsMerchantOpen()
    return S.merchantOpen
end

function ShoppingList.ScanOpenMerchant()
    S.merchantItems = {}
    if not S.merchantOpen then
        return false
    end
    if type(GetMerchantNumItems) ~= "function" or type(GetMerchantItemID) ~= "function" then
        return false
    end
    local okN, numItems = pcall(GetMerchantNumItems)
    if not okN or type(numItems) ~= "number" or numItems <= 0 then
        return true
    end

    for idx = 1, numItems do
        local okId, itemID = pcall(GetMerchantItemID, idx)
        if okId and type(itemID) == "number" and itemID > 0 and not S.merchantItems[itemID] then
            local okInfo, info = pcall(C_MerchantFrame and C_MerchantFrame.GetItemInfo or function() return nil end, idx)
            if okInfo and type(info) == "table"
                and info.isPurchasable ~= false
                and info.numAvailable ~= 0
                and not info.hasExtendedCost
            then
                local meta = GetItemMeta(itemID, info.name)
                local pack = (type(info.stackCount) == "number" and info.stackCount >= 1) and math.floor(info.stackCount) or 1
                local pricePerPack = (type(info.price) == "number" and info.price >= 0) and math.floor(info.price) or 0
                local okMax, maxBuy = pcall(GetMerchantItemMaxStack or function() return meta.stackSize end, idx)
                maxBuy = (okMax and type(maxBuy) == "number" and maxBuy >= pack) and math.floor(maxBuy) or math.max(pack, meta.stackSize or 20)
                local numAvail = (type(info.numAvailable) == "number") and info.numAvailable or -1

                S.merchantItems[itemID] = {
                    index = idx,
                    itemID = itemID,
                    name = (type(info.name) == "string" and info.name ~= "") and info.name or meta.name,
                    pricePerPack = pricePerPack,
                    pack = pack,
                    unitPrice = (pack > 0) and math.floor((pricePerPack / pack) + 0.5) or pricePerPack,
                    maxBuy = maxBuy,
                    bagStackMax = math.max(1, meta.stackSize or 20),
                    numAvailable = numAvail,
                }
            end
        end
    end

    return true
end

function ShoppingList.GetMerchantOffer(itemID)
    if not S.merchantOpen or type(itemID) ~= "number" or itemID <= 0 then
        return nil
    end
    return S.merchantItems[itemID]
end

local function ComputeMerchantBuyForItem(itemID, needQty, remainingMoney, remainingFreeSlots)
    local offer = ShoppingList.GetMerchantOffer(itemID)
    local qty = math.floor(tonumber(needQty) or 0)
    if not offer or qty <= 0 then
        return nil
    end

    local pack = math.max(1, offer.pack or 1)
    local packsWanted = math.ceil(qty / pack)
    if offer.numAvailable and offer.numAvailable > 0 and packsWanted > offer.numAvailable then
        packsWanted = offer.numAvailable
    end

    local packsAllowed = packsWanted
    local limitedByGold = false
    if packsAllowed > 0 and offer.pricePerPack > 0 and remainingMoney ~= nil then
        local affordable = math.floor(remainingMoney / offer.pricePerPack)
        if affordable < packsAllowed then
            packsAllowed = affordable
            limitedByGold = true
        end
    end

    local limitedBySpace = false
    local owned = CountItemInBags(itemID)
    local bagStackMax = math.max(1, offer.bagStackMax or 20)
    local partialFree = (owned > 0) and ((bagStackMax - (owned % bagStackMax)) % bagStackMax) or 0
    if remainingFreeSlots ~= nil then
        local maxUnitsForBags = partialFree + (math.max(0, remainingFreeSlots) * bagStackMax)
        local maxPacksForBags = math.floor(maxUnitsForBags / pack)
        if packsAllowed > maxPacksForBags then
            packsAllowed = maxPacksForBags
            limitedBySpace = true
        end
    end

    local unitsToBuy = packsAllowed * pack
    local totalCost = packsAllowed * offer.pricePerPack
    local unitsBeyondPartial = math.max(0, unitsToBuy - partialFree)
    local slotsConsumed = (unitsToBuy > 0) and math.ceil(unitsBeyondPartial / bagStackMax) or 0

    return {
        offer = offer,
        index = offer.index,
        itemID = itemID,
        name = offer.name,
        pack = pack,
        maxBuy = offer.maxBuy,
        pricePerPack = offer.pricePerPack,
        packsWanted = packsWanted,
        unitsWanted = packsWanted * pack,
        wantedCost = packsWanted * offer.pricePerPack,
        packsToBuy = packsAllowed,
        unitsToBuy = unitsToBuy,
        totalCost = totalCost,
        slotsConsumed = slotsConsumed,
        limitedByGold = limitedByGold,
        limitedBySpace = limitedBySpace,
        numAvailable = offer.numAvailable,
    }
end

function ShoppingList.BuildMerchantBuyPlan(tabId)
    local plan = {
        entries = {},
        matchedCount = 0,
        totalUnits = 0,
        totalCost = 0,
        limitedByGold = false,
        limitedBySpace = false,
    }
    if not S.merchantOpen then
        return plan
    end

    local acquireList = GetAcquireEntriesForTab(tabId)
    local remainingMoney = SafePlayerMoney()
    local remainingFreeSlots = SafeFreeBagSlots()
    local seen = {}

    for i = 1, #acquireList do
        local e = acquireList[i]
        if e and type(e.itemID) == "number" and not seen[e.itemID] and (e.needCount or 0) > 0 then
            seen[e.itemID] = true
            local calc = ComputeMerchantBuyForItem(e.itemID, e.needCount, remainingMoney, remainingFreeSlots)
            if calc then
                plan.matchedCount = plan.matchedCount + 1
                if calc.limitedByGold then plan.limitedByGold = true end
                if calc.limitedBySpace then plan.limitedBySpace = true end
                if calc.unitsToBuy > 0 then
                    remainingMoney = math.max(0, remainingMoney - calc.totalCost)
                    remainingFreeSlots = math.max(0, remainingFreeSlots - calc.slotsConsumed)
                    plan.entries[#plan.entries + 1] = calc
                    plan.totalUnits = plan.totalUnits + calc.unitsToBuy
                    plan.totalCost = plan.totalCost + calc.totalCost
                end
            end
        end
    end

    return plan
end

local function FindBestMerchantTab()
    if not S.merchantOpen then
        return GetShopDB().activeTab, 0
    end
    local activeTab = GetShopDB().activeTab
    local bestTab = nil
    local uniqueMatched = {}
    local totalUnique = 0

    local order = { activeTab }
    for i = 1, #UI.tabOrder do
        if UI.tabOrder[i] ~= activeTab then
            order[#order + 1] = UI.tabOrder[i]
        end
    end

    for i = 1, #order do
        local tid = order[i]
        local acq = GetAcquireEntriesForTab(tid)
        local tabMatches = 0
        for j = 1, #acq do
            local e = acq[j]
            if e and type(e.itemID) == "number" and (e.needCount or 0) > 0 and ShoppingList.GetMerchantOffer(e.itemID) then
                tabMatches = tabMatches + 1
                if not uniqueMatched[e.itemID] then
                    uniqueMatched[e.itemID] = true
                    totalUnique = totalUnique + 1
                end
            end
        end
        if not bestTab and tabMatches > 0 then
            bestTab = tid
        end
    end

    return bestTab or activeTab, totalUnique
end

local function ExecuteMerchantBuyEntries(entries, limitedByGold, limitedBySpace)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not S.merchantOpen then
        ns.Print(L.SHOP_MERCHANT_NOT_OPEN)
        return false
    end
    if type(BuyMerchantItem) ~= "function" then
        return false
    end
    if S.activeMerchantBuyJob then
        return false
    end

    local queue = {}
    for i = 1, #entries do
        local e = entries[i]
        if e and (e.unitsToBuy or 0) > 0 then
            local pack = math.max(1, e.pack or 1)
            local maxChunkUnits = math.max(pack, math.floor((e.maxBuy or pack) / pack) * pack)
            local remaining = e.unitsToBuy
            while remaining > 0 do
                local chunk = math.min(remaining, maxChunkUnits)
                queue[#queue + 1] = {
                    index = e.index,
                    itemID = e.itemID,
                    name = e.name,
                    chunk = chunk,
                    cost = math.floor((chunk / pack) * (e.pricePerPack or 0) + 0.5),
                }
                remaining = remaining - chunk
            end
        end
    end

    if #queue == 0 then
        return false
    end

    local job = {
        index = 1,
        queue = queue,
        boughtByItem = {},
        boughtOrder = {},
        totalCost = 0,
        limitedByGold = limitedByGold and true or false,
        limitedBySpace = limitedBySpace and true or false,
    }
    S.activeMerchantBuyJob = job

    local function FinishJob()
        S.activeMerchantBuyJob = nil
        if #job.boughtOrder > 0 then
            local parts = {}
            for i = 1, #job.boughtOrder do
                local id = job.boughtOrder[i]
                local rec = job.boughtByItem[id]
                parts[#parts + 1] = string.format("%dx %s", rec.qty, rec.name)
            end
            ns.Print(string.format(L.SHOP_MERCHANT_BOUGHT_MSG, table.concat(parts, ", "), ShoppingList.FormatMoneyShort(job.totalCost)))
        end
        if job.limitedByGold then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_GOLD)
        end
        if job.limitedBySpace then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_SPACE)
        end
        local function AfterBuy()
            if S.merchantOpen then
                ShoppingList.ScanOpenMerchant()
                ShoppingList.UpdateMerchantButton()
            end
            ShoppingList.Refresh()
            if ns.RequestRefresh then
                ns.RequestRefresh("MERCHANT_BUY")
            end
        end
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(0.25, AfterBuy)
        else
            AfterBuy()
        end
    end

    local function Step()
        if S.activeMerchantBuyJob ~= job or not S.merchantOpen or (ns.IsInCombat and ns.IsInCombat()) then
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

function ShoppingList.BuyItemFromMerchant(itemID, needQty)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not S.merchantOpen then
        ns.Print(L.SHOP_MERCHANT_NOT_OPEN)
        return false
    end
    ShoppingList.ScanOpenMerchant()
    local calc = ComputeMerchantBuyForItem(itemID, needQty, SafePlayerMoney(), SafeFreeBagSlots())
    if not calc then
        return false
    end
    if calc.unitsToBuy <= 0 then
        if calc.limitedByGold then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_GOLD)
        elseif calc.limitedBySpace then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_SPACE)
        end
        return false
    end
    return ExecuteMerchantBuyEntries({ calc }, calc.limitedByGold, calc.limitedBySpace)
end

function ShoppingList.BuyAllFromMerchant(tabId)
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not S.merchantOpen then
        ns.Print(L.SHOP_MERCHANT_NOT_OPEN)
        return false
    end
    ShoppingList.ScanOpenMerchant()
    local plan = ShoppingList.BuildMerchantBuyPlan(tabId or GetShopDB().activeTab)
    if #plan.entries == 0 then
        if plan.limitedByGold then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_GOLD)
        elseif plan.limitedBySpace then
            ns.Print(L.REAGENT_BOUGHT_LIMIT_SPACE)
        else
            ns.Print(L.SHOP_MERCHANT_NOTHING)
        end
        return false
    end
    return ExecuteMerchantBuyEntries(plan.entries, plan.limitedByGold, plan.limitedBySpace)
end

-- =============================================================================
-- Auction House Actions (Native Forever AH + Auctionator Export)
-- =============================================================================

function ShoppingList.SearchInAuctionHouse(itemName)
    if type(itemName) ~= "string" or itemName == "" then
        return false
    end
    if not (AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown()) then
        return false
    end
    local sb = AuctionHouseFrame.SearchBar
    if sb and sb.SearchBox and sb.SearchBox.SetText then
        pcall(sb.SearchBox.SetText, sb.SearchBox, itemName)
        if sb.StartSearch then
            pcall(sb.StartSearch, sb)
            return true
        elseif sb.SearchButton and sb.SearchButton.Click then
            pcall(sb.SearchButton.Click, sb.SearchButton)
            return true
        end
        return true
    end
    return false
end

function ShoppingList.OpenItemInAuctionHouse(itemID, itemName, needQty)
    if not ShoppingList.IsAuctionHouseOpen() then
        return false
    end
    local qty = math.max(1, math.floor(tonumber(needQty) or 1))
    if type(itemID) == "number" and itemID > 0
        and C_AuctionHouse and type(C_AuctionHouse.MakeItemKey) == "function"
        and AuctionHouseFrame and type(AuctionHouseFrame.SelectBrowseResult) == "function"
    then
        local okK, key = pcall(C_AuctionHouse.MakeItemKey, itemID)
        if okK and type(key) == "table" then
            local live = S.ahLivePrices[itemID]
            S.lastSelectedAHItemID = itemID
            S.pendingPreFill = { itemID = itemID, qty = qty }
            local okSel = pcall(AuctionHouseFrame.SelectBrowseResult, AuctionHouseFrame, {
                itemKey = key,
                minPrice = (live and live.price) or 0,
                totalQuantity = (live and live.qty) or 0,
            })
            if okSel then
                ns.Print(string.format(L.SHOP_AH_OPENED_ITEM, itemName or tostring(itemID), qty))
                return true
            end
        end
    end
    if ShoppingList.SearchInAuctionHouse(itemName) then
        ns.Print(string.format(L.SHOP_AH_SEARCHED, itemName or ""))
        return true
    end
    return false
end

function ShoppingList.ScanAuctionHousePrices(tabId)
    if not ShoppingList.IsAuctionHouseOpen() then
        ns.Print(L.SHOP_AH_NOT_OPEN)
        return false
    end
    if not (C_AuctionHouse and type(C_AuctionHouse.MakeItemKey) == "function"
        and type(C_AuctionHouse.SearchForItemKeys) == "function")
    then
        return false
    end

    local entries = GetAcquireEntriesForTab(tabId)
    local keys = {}
    local seen = {}
    for i = 1, #entries do
        local id = entries[i].itemID
        if type(id) == "number" and id > 0 and not seen[id] then
            seen[id] = true
            local okK, key = pcall(C_AuctionHouse.MakeItemKey, id)
            if okK and type(key) == "table" then
                keys[#keys + 1] = key
            end
            if #keys >= 30 then
                break
            end
        end
    end

    if #keys == 0 then
        ns.Print(L.SHOP_AH_NOTHING_TO_SCAN)
        return false
    end

    local sorts = {}
    if Enum and Enum.AuctionHouseSortOrder then
        sorts[1] = { sortOrder = Enum.AuctionHouseSortOrder.Price or 0, reverseSort = false }
    end

    S.pendingBrowseScan = true
    local ok = pcall(C_AuctionHouse.SearchForItemKeys, keys, sorts)
    if ok then
        ns.Print(string.format(L.SHOP_AH_SCANNING, #keys))
    else
        S.pendingBrowseScan = false
    end
    return ok
end

function ShoppingList.SendToAuctionator(tabId)
    if not ShoppingList.IsAuctionatorAvailable() then
        ns.Print(L.SHOP_AUCT_MISSING)
        return false
    end
    local api = Auctionator.API.v1
    if type(api.ConvertToSearchString) ~= "function" or type(api.CreateShoppingList) ~= "function" then
        ns.Print(L.SHOP_AUCT_MISSING)
        return false
    end

    local entries, tabLabel = GetAcquireEntriesForTab(tabId)
    local terms = {}
    local skippedVendor = 0
    for i = 1, #entries do
        local e = entries[i]
        local pi = e.priceInfo
        if pi and pi.preferVendor then
            skippedVendor = skippedVendor + 1
        elseif type(e.name) == "string" and e.name ~= "" and (e.needCount or 0) > 0 then
            local okT, sStr = pcall(api.ConvertToSearchString, AUCT_CALLER_ID, {
                searchString = e.name,
                isExact = true,
                quantity = e.needCount,
            })
            if okT and type(sStr) == "string" and sStr ~= "" then
                terms[#terms + 1] = sStr
            end
        end
    end

    -- If every missing item was a vendor item, include them anyway if user explicitly clicked Send.
    if #terms == 0 and skippedVendor > 0 then
        for i = 1, #entries do
            local e = entries[i]
            if type(e.name) == "string" and e.name ~= "" and (e.needCount or 0) > 0 then
                local okT, sStr = pcall(api.ConvertToSearchString, AUCT_CALLER_ID, {
                    searchString = e.name,
                    isExact = true,
                    quantity = e.needCount,
                })
                if okT and type(sStr) == "string" and sStr ~= "" then
                    terms[#terms + 1] = sStr
                end
            end
        end
    end

    if #terms == 0 then
        ns.Print(L.SHOP_AUCT_EMPTY)
        return false
    end

    local listName = string.format("Majordomo: %s", tabLabel or L.SHOP_TAB_SUPPLIES)
    local okC = pcall(api.CreateShoppingList, AUCT_CALLER_ID, listName, terms)
    if okC then
        ns.Print(string.format(L.SHOP_AUCT_SENT, #terms, listName))
    end
    return okC
end

-- =============================================================================
-- External Frame Attach Buttons (BankFrame, AuctionHouseFrame, ProfessionsFrame)
-- =============================================================================

local function RaiseButtonAboveParent(btn, parentFrame)
    if not (btn and btn.SetFrameLevel and parentFrame) then
        return
    end
    local lvl = (parentFrame.GetFrameLevel and parentFrame:GetFrameLevel() or 1) + 12
    local candidates = {
        parentFrame.NineSlice,
        parentFrame.TitleContainer,
        parentFrame.CloseButton,
    }
    for i = 1, #candidates do
        local f = candidates[i]
        if f and type(f.GetFrameLevel) == "function" then
            local fl = f:GetFrameLevel()
            if type(fl) == "number" and (fl + 5) > lvl then
                lvl = fl + 5
            end
        end
    end
    btn:SetFrameLevel(lvl)
end

local function PaintBankAttachButton(btn)
    if not btn then return end
    local p = GetPaletteSafe()
    local canPull = btn._mdCanPull and true or false
    btn:ClearAllPoints()
    if p.isBlizzard then
        btn:SetSize(154, 24)
        btn:SetPoint("TOPRIGHT", BankFrame, "BOTTOMRIGHT", -2, -2)
        if btn.mdIcon then btn.mdIcon:Hide() end
        if btn.accentLine then btn.accentLine:Hide() end
        if ns.Theme and ns.Theme.PaintThemedButton then
            ns.Theme.PaintThemedButton(btn, canPull, not canPull)
        end
        return
    end
    btn:SetSize(154, 28)
    btn:SetPoint("TOPRIGHT", BankFrame, "BOTTOMRIGHT", 0, 1)
    if btn._mdBlizzVis then btn._mdBlizzVis:Hide() end
    if btn.SetBackdrop then
        btn:SetBackdrop(FLAT_BACKDROP)
        btn:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.96)
        if canPull then
            btn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.85)
        else
            btn:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.65)
        end
    end
    if btn.accentLine then
        if canPull then
            btn.accentLine:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
            btn.accentLine:Show()
        else
            btn.accentLine:Hide()
        end
    end
    if btn.mdIcon then
        btn.mdIcon:Show()
        btn.mdIcon:SetDesaturated(not canPull)
        btn.mdIcon:SetAlpha(canPull and 1.0 or 0.55)
    end
    if btn.label then
        btn.label:Show()
        btn.label:ClearAllPoints()
        btn.label:SetPoint("LEFT", btn.mdIcon or btn, btn.mdIcon and "RIGHT" or "LEFT", 6, 0)
        if canPull then
            btn.label:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        else
            btn.label:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        end
        ApplyFontSafe(btn.label, 11)
    end
end

local function EnsureBankAttachButton()
    if UI.bankAttachBtn or not BankFrame or type(CreateFrame) ~= "function" then
        return UI.bankAttachBtn
    end
    local btn
    if ns.Theme and type(ns.Theme.CreateThemedButton) == "function" then
        btn = ns.Theme.CreateThemedButton(BankFrame, 154, 28, L.SHOP_BANK_BTN_EMPTY, function()
            ShoppingList.WithdrawMissingFromBank(nil)
        end)
    else
        btn = CreateFrame("Button", "MajordomoBankPullButton", BankFrame, "UIPanelButtonTemplate")
        btn:SetSize(154, 28)
        btn:SetScript("OnClick", function()
            ShoppingList.WithdrawMissingFromBank(nil)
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

    if BankFrame.GetFrameLevel and btn.SetFrameLevel then
        btn:SetFrameLevel((BankFrame:GetFrameLevel() or 1) + 10)
    end
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.SHOP_BANK_TIP_TITLE)
        local entries = ShoppingList.CollectBankPullEntries(nil)
        for i = 1, #entries do
            local e = entries[i]
            GameTooltip:AddLine(string.format("%s: %d/%d (+%d)", e.name, e.owned, e.target, e.pullCount), 0.95, 0.85, 0.45)
        end
        if #entries == 0 then
            GameTooltip:AddLine(L.SHOP_BANK_NOTHING, 0.65, 0.90, 0.72)
        else
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.SHOP_BANK_TIP_CLICK, 0.6, 0.9, 0.6)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    btn:Hide()
    UI.bankAttachBtn = btn
    PaintBankAttachButton(btn)
    return btn
end

function ShoppingList.UpdateBankButton()
    if not S.bankOpen then
        if UI.bankAttachBtn then UI.bankAttachBtn:Hide() end
        return
    end
    local entries, totalUnits = ShoppingList.CollectBankPullEntries(nil)
    local rep = ShoppingList.BuildReport()
    if #entries == 0 and #rep.toAcquire == 0 then
        if UI.bankAttachBtn then UI.bankAttachBtn:Hide() end
        return
    end
    local btn = EnsureBankAttachButton()
    if not btn then return end
    if totalUnits > 0 then
        btn._mdCanPull = true
        btn:SetText(string.format(L.SHOP_BANK_BTN_PULL, totalUnits))
    else
        btn._mdCanPull = false
        btn:SetText(L.SHOP_BANK_BTN_EMPTY)
    end
    PaintBankAttachButton(btn)
    btn:Show()
end

local function EnsureAHAttachButton()
    if UI.ahAttachBtn then
        RaiseButtonAboveParent(UI.ahAttachBtn, AuctionHouseFrame)
        if ns.Theme and ns.Theme.PaintThemedButton then
            ns.Theme.PaintThemedButton(UI.ahAttachBtn, (UI.frame and UI.frame:IsShown()) and true or false, false)
        end
        return UI.ahAttachBtn
    end
    if not AuctionHouseFrame or type(CreateFrame) ~= "function"
        or not (ns.Theme and type(ns.Theme.CreateThemedButton) == "function")
    then
        return nil
    end
    local btn = ns.Theme.CreateThemedButton(AuctionHouseFrame, 102, 20, L.SHOP_BTN_SHORT, function()
        if UI.frame and UI.frame:IsShown() and S.dockMode == "ah" then
            UI.frame:Hide()
        else
            ShoppingList.OpenDocked("ah")
        end
    end)
    btn:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -32, -2)
    RaiseButtonAboveParent(btn, AuctionHouseFrame)
    UI.ahAttachBtn = btn
    return btn
end

local function ComputeProfRightOffset()
    local overhang = 0
    if ProfessionsFrame and type(ProfessionsFrame.rightProfessionTabs) == "table" and ProfessionsFrame.GetRight then
        local pfR = ProfessionsFrame:GetRight()
        if type(pfR) == "number" then
            for i = 1, #ProfessionsFrame.rightProfessionTabs do
                local tab = ProfessionsFrame.rightProfessionTabs[i]
                if tab and tab.IsShown and tab:IsShown() and tab.GetRight then
                    local tR = tab:GetRight()
                    if type(tR) == "number" and (tR - pfR) > overhang then
                        overhang = tR - pfR
                    end
                end
            end
        end
    end
    -- ForeverProbe v0.9.0 verified: rightProfessionTabs overhang ProfessionsFrame by 55.0 px.
    if overhang <= 0 then
        overhang = 55
    end
    return math.floor(overhang + 6 + 0.5)
end

local function EnsureProfButtons()
    if not (ProfessionsFrame and ProfessionsFrame.CraftingPage) or type(CreateFrame) ~= "function"
        or not (ns.Theme and type(ns.Theme.CreateThemedButton) == "function")
    then
        return
    end
    if not UI.profToggleBtn then
        local btn = ns.Theme.CreateThemedButton(ProfessionsFrame, 54, 22, L.SHOP_BTN_TOGGLE_MINI, function()
            if UI.frame and UI.frame:IsShown() and S.dockMode == "prof" then
                UI.frame:Hide()
            else
                ShoppingList.OpenDocked("prof", "crafting")
            end
        end)
        -- Sits cleanly above rightProfessionTabs (which start ~117px below ProfessionsFrame top)
        -- so it never overlaps title bar buttons like "Unlearned" or "Most profitable".
        btn:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 2, -6)
        RaiseButtonAboveParent(btn, ProfessionsFrame)
        btn:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L.SHOP_WINDOW_TITLE)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        UI.profToggleBtn = btn
    else
        RaiseButtonAboveParent(UI.profToggleBtn, ProfessionsFrame)
    end

    if not UI.profAddRecipeBtn then
        local addBtn = ns.Theme.CreateThemedButton(ProfessionsFrame.CraftingPage, 76, 22, L.SHOP_CRAFT_BTN_ADD, function()
            local ri, mult = ShoppingList.GetActiveProfessionRecipe()
            if ri and ri.recipeID then
                if ShoppingList.AddCraftRecipe(ri.recipeID, mult) then
                    ns.Print(string.format(L.SHOP_CRAFT_ADDED, mult, ri.name or tostring(ri.recipeID)))
                    ShoppingList.OpenDocked("prof", "crafting")
                end
            end
        end)
        -- Placed cleanly above the "Track Recipe" row & skill bar, aligned with CreateButton on the right.
        local anchor = ProfessionsFrame.CraftingPage.CreateButton
        if anchor then
            addBtn:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 42)
        else
            addBtn:SetPoint("BOTTOMRIGHT", ProfessionsFrame.CraftingPage, "BOTTOMRIGHT", -12, 76)
        end
        RaiseButtonAboveParent(addBtn, ProfessionsFrame.CraftingPage)
        addBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.SHOP_CRAFT_TIP_ADD_TITLE)
            GameTooltip:AddLine(L.SHOP_CRAFT_TIP_ADD_BODY, 0.85, 0.90, 0.96, true)
            local ri, mult = ShoppingList.GetActiveProfessionRecipe()
            if ri and ri.recipeID then
                local sch = ReadRecipeSchematic(ri.recipeID)
                if sch and #(sch.reagents or {}) > 0 then
                    GameTooltip:AddLine(" ")
                    local total = 0
                    local anyPrice = false
                    for i = 1, #sch.reagents do
                        local rg = sch.reagents[i]
                        local meta = GetItemMeta(rg.itemID)
                        local need = rg.qty * mult
                        local have = CountItemInBags(rg.itemID)
                        local pi = ShoppingList.GetPriceInfo(rg.itemID)
                        local pTxt = ""
                        if pi and pi.effectivePrice then
                            local c = pi.effectivePrice * need
                            total = total + c
                            anyPrice = true
                            pTxt = " (~" .. ShoppingList.FormatMoneyShort(c) .. ")"
                        end
                        local rCol = (have >= need) and 0.45 or 0.95
                        local gCol = (have >= need) and 0.90 or 0.72
                        GameTooltip:AddLine(string.format("%s: %d/%d%s", meta.name, have, need, pTxt), rCol, gCol, 0.45)
                    end
                    if anyPrice then
                        GameTooltip:AddLine(string.format(L.SHOP_EST_COST_FMT, ShoppingList.FormatMoneyShort(total)), 0.95, 0.85, 0.45)
                    end
                end
            end
            GameTooltip:Show()
        end)
        addBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        UI.profAddRecipeBtn = addBtn
    end

    if ns.Theme and ns.Theme.PaintThemedButton then
        local shown = (UI.frame and UI.frame:IsShown() and S.dockMode == "prof") and true or false
        ns.Theme.PaintThemedButton(UI.profToggleBtn, shown, false)
        ns.Theme.PaintThemedButton(UI.profAddRecipeBtn, true, false)
    end
end

local function EnsureMerchantAttachButton()
    if UI.merchantAttachBtn then
        RaiseButtonAboveParent(UI.merchantAttachBtn, MerchantFrame)
        return UI.merchantAttachBtn
    end
    if not MerchantFrame or type(CreateFrame) ~= "function"
        or not (ns.Theme and type(ns.Theme.CreateThemedButton) == "function")
    then
        return nil
    end
    local btn = ns.Theme.CreateThemedButton(MerchantFrame, 56, 20, L.SHOP_BTN_TOGGLE_MINI, function()
        if UI.frame and UI.frame:IsShown() and S.dockMode == "merchant" then
            UI.frame:Hide()
        else
            local bestTab = FindBestMerchantTab()
            ShoppingList.OpenDocked("merchant", bestTab)
        end
    end)
    btn:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -32, -2)
    RaiseButtonAboveParent(btn, MerchantFrame)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.SHOP_WINDOW_TITLE)
        local _, matchCount = FindBestMerchantTab()
        if matchCount > 0 then
            GameTooltip:AddLine(string.format(L.SHOP_MERCHANT_BTN_TIP_MATCH, matchCount), 0.55, 0.92, 0.62)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    UI.merchantAttachBtn = btn
    return btn
end

function ShoppingList.UpdateMerchantButton()
    if not S.merchantOpen then
        if UI.merchantAttachBtn then UI.merchantAttachBtn:Hide() end
        return
    end
    local btn = EnsureMerchantAttachButton()
    if not btn then return end
    local _, matchCount = FindBestMerchantTab()
    btn._mdHasMatches = (matchCount > 0)
    if ns.Theme and ns.Theme.PaintThemedButton then
        local active = ((UI.frame and UI.frame:IsShown() and S.dockMode == "merchant") or btn._mdHasMatches) and true or false
        ns.Theme.PaintThemedButton(btn, active, false)
    end
    btn:Show()
end

-- =============================================================================
-- Main 3-Tab Shopping List Window (Resizable, Dockable, Fully Themed)
-- =============================================================================

local function GetWindowWidth()
    if UI.frame and UI.frame.GetWidth then
        local w = UI.frame:GetWidth()
        if type(w) == "number" and w >= MIN_W then
            return math.floor(w + 0.5)
        end
    end
    return math.max(MIN_W, math.min(MAX_W, GetShopDB().winW or DEFAULT_W))
end

local function SaveFreePosition()
    if not (UI.frame and UI.frame.GetPoint) then return end
    local pt, _, relPt, x, y = UI.frame:GetPoint(1)
    if type(pt) == "string" and type(x) == "number" and type(y) == "number" then
        GetShopDB().winPos = {
            point = pt,
            relativePoint = relPt or pt,
            x = math.floor(x + 0.5),
            y = math.floor(y + 0.5),
        }
    end
end

local function AnchorListFrame()
    if not UI.frame then return end
    UI.frame:ClearAllPoints()
    if S.dockMode == "ah" and AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() then
        UI.frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 6, 0)
        return
    end
    if S.dockMode == "prof" and ProfessionsFrame and ProfessionsFrame.IsShown and ProfessionsFrame:IsShown() then
        local xOff = ComputeProfRightOffset()
        UI.frame:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", xOff, 0)
        return
    end
    if S.dockMode == "merchant" and MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() then
        UI.frame:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 6, 0)
        return
    end
    S.dockMode = "free"
    local pos = GetShopDB().winPos
    if type(pos) == "table" and type(pos.point) == "string" then
        UI.frame:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, pos.x or 0, pos.y or 40)
    else
        UI.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
end

local function PaintResizeGrip(p, hovered)
    if not (UI.resizeGrip and UI.resizeGrip.dots) then return end
    local col = hovered and p.accent or p.textMuted
    local alpha = hovered and 0.98 or 0.55
    for i = 1, #UI.resizeGrip.dots do
        UI.resizeGrip.dots[i]:SetColorTexture(col[1], col[2], col[3], alpha)
    end
end

local function LayoutWindowContents(width)
    if not UI.frame then return end
    local w = math.max(MIN_W, math.floor((width or GetWindowWidth()) + 0.5))
    local innerW = w - 24
    local rowW = math.max(140, innerW - 22)

    local tabW = math.floor((innerW - 8) / 3)
    for i = 1, #UI.tabOrder do
        local tb = UI.tabButtons[UI.tabOrder[i]]
        if tb then
            tb:SetWidth(tabW)
            tb:ClearAllPoints()
            tb:SetPoint("TOPLEFT", UI.frame, "TOPLEFT", 12 + (i - 1) * (tabW + 4), -34)
        end
    end

    if UI.scrollChild then
        UI.scrollChild:SetWidth(rowW)
    end
    for i = 1, #UI.rowPool do
        UI.rowPool[i]:SetWidth(rowW)
    end
end

local function FormatPriceTag(priceInfo, qty)
    if not priceInfo or not priceInfo.effectivePrice then
        return ""
    end
    local sum = priceInfo.effectivePrice * math.max(1, qty or 1)
    if priceInfo.preferVendor then
        return "NPC " .. ShoppingList.FormatMoneyShort(sum)
    end
    return ShoppingList.FormatMoneyShort(sum)
end

local function AddItemPriceAndAltTooltip(tooltip, priceInfo, inBank, inMail, altTotal, alts)
    if not tooltip then return end
    if (inBank or 0) > 0 or (inMail or 0) > 0 then
        tooltip:AddLine(" ")
        if (inBank or 0) > 0 then
            tooltip:AddLine(string.format(L.SHOP_TIP_IN_BANK, inBank), 0.48, 0.82, 1.00)
        end
        if (inMail or 0) > 0 then
            tooltip:AddLine(string.format(L.SHOP_TIP_IN_MAIL, inMail), 0.65, 0.92, 0.72)
        end
    end
    if (altTotal or 0) > 0 and type(alts) == "table" and #alts > 0 then
        local parts = {}
        for i = 1, math.min(#alts, 5) do
            parts[#parts + 1] = string.format("%s (%d)", alts[i].char, alts[i].count)
        end
        tooltip:AddLine(string.format(L.SHOP_TIP_ALT_BANK, table.concat(parts, ", ")), 0.78, 0.74, 0.98, true)
    end
    if priceInfo then
        tooltip:AddLine(" ")
        if priceInfo.ahPrice then
            local srcLabel = (priceInfo.source == "live") and L.SHOP_PRICE_SRC_LIVE
                or ((priceInfo.ageDays ~= nil) and string.format(L.SHOP_PRICE_SRC_AUCT_AGE, priceInfo.ageDays) or L.SHOP_PRICE_SRC_AUCT)
            tooltip:AddLine(string.format(L.SHOP_TIP_AH_PRICE, ShoppingList.FormatMoneyShort(priceInfo.ahPrice), srcLabel), 0.95, 0.85, 0.45)
            if type(priceInfo.ahQty) == "number" then
                tooltip:AddLine(string.format(L.SHOP_TIP_AH_AVAIL, priceInfo.ahQty), 0.74, 0.82, 0.92)
            end
        end
        if priceInfo.vendorPrice then
            local col = priceInfo.preferVendor and { 0.45, 0.95, 0.55 } or { 0.74, 0.79, 0.88 }
            tooltip:AddLine(string.format(L.SHOP_TIP_VENDOR_PRICE, ShoppingList.FormatMoneyShort(priceInfo.vendorPrice)), col[1], col[2], col[3])
        end
    end
end

local function EnsureRow(idx)
    if UI.rowPool[idx] then
        return UI.rowPool[idx]
    end
    local row = CreateFrame("Button", nil, UI.scrollChild, "BackdropTemplate")
    row:SetSize(math.max(140, GetWindowWidth() - 46), ROW_H)
    row:SetBackdrop(FLAT_BACKDROP)

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.08)

    local chkBox = CreateFrame("Button", nil, row, "BackdropTemplate")
    chkBox:SetSize(14, 14)
    chkBox:SetPoint("LEFT", row, "LEFT", 6, 0)
    chkBox:SetBackdrop(FLAT_BACKDROP)
    local chkFill = chkBox:CreateTexture(nil, "ARTWORK")
    chkFill:SetPoint("TOPLEFT", chkBox, "TOPLEFT", 3, -3)
    chkFill:SetPoint("BOTTOMRIGHT", chkBox, "BOTTOMRIGHT", -3, 3)
    chkBox.fill = chkFill
    chkBox:SetScript("OnClick", function()
        if row._onCheck then row._onCheck() end
    end)
    chkBox:Hide()
    row.chkBox = chkBox

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local removeBtn = ns.Theme.CreateThemedButton(row, 18, 18, "x", function()
        if row._onRemove then row._onRemove() end
    end)
    removeBtn:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    removeBtn:Hide()
    row.removeBtn = removeBtn

    -- Crafting row controls: [Craft] [-] [count] [+] [x]
    local plusBtn = ns.Theme.CreateThemedButton(row, 18, 18, "+", function()
        if row._onDelta then row._onDelta(1) end
    end)
    plusBtn:SetPoint("RIGHT", removeBtn, "LEFT", -3, 0)
    plusBtn:Hide()
    row.plusBtn = plusBtn

    local countFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("RIGHT", plusBtn, "LEFT", -4, 0)
    countFS:SetWidth(24)
    countFS:SetJustifyH("CENTER")
    countFS:Hide()
    row.countFS = countFS

    local minusBtn = ns.Theme.CreateThemedButton(row, 18, 18, "-", function()
        if row._onDelta then row._onDelta(-1) end
    end)
    minusBtn:SetPoint("RIGHT", countFS, "LEFT", -4, 0)
    minusBtn:Hide()
    row.minusBtn = minusBtn

    local craftBtn = ns.Theme.CreateThemedButton(row, 48, 18, L.SHOP_CRAFT_BTN_DO, function()
        if row._onCraft then row._onCraft() end
    end)
    craftBtn:SetPoint("RIGHT", minusBtn, "LEFT", -4, 0)
    craftBtn:Hide()
    row.craftBtn = craftBtn

    local buyBtn = ns.Theme.CreateThemedButton(row, 54, 18, L.SHOP_BTN_BUY, function()
        if row._onBuy then row._onBuy() end
    end)
    buyBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    buyBtn:SetScript("OnEnter", function(self)
        if not GameTooltip or not row._mdBuyCalc then return end
        local c = row._mdBuyCalc
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.SHOP_TIP_BUY_TITLE)
        local qtyShow = (c.unitsToBuy > 0) and c.unitsToBuy or c.unitsWanted
        local costShow = (c.unitsToBuy > 0) and c.totalCost or c.wantedCost
        GameTooltip:AddLine(
            string.format(L.SHOP_TIP_BUY_ITEM, qtyShow, c.name or "", ShoppingList.FormatMoneyShort(costShow)),
            0.95, 0.88, 0.55, true
        )
        if c.numAvailable and c.numAvailable > 0 then
            GameTooltip:AddLine(string.format(L.SHOP_TIP_BUY_STOCK, c.numAvailable), 0.74, 0.82, 0.92)
        end
        if c.limitedByGold then
            GameTooltip:AddLine(L.REAGENT_BOUGHT_LIMIT_GOLD, 0.95, 0.45, 0.45)
        end
        if c.limitedBySpace then
            GameTooltip:AddLine(L.REAGENT_BOUGHT_LIMIT_SPACE, 0.95, 0.65, 0.35)
        end
        GameTooltip:Show()
    end)
    buyBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    buyBtn:Hide()
    row.buyBtn = buyBtn

    -- Editable target EditBox (Supplies & One-Time tabs)
    local targetEB = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    targetEB:SetSize(42, 20)
    targetEB:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    targetEB:SetBackdrop(FLAT_BACKDROP)
    targetEB:SetAutoFocus(false)
    targetEB:SetJustifyH("CENTER")
    targetEB:SetMaxLetters(4)
    targetEB:SetTextInsets(2, 2, 0, 0)
    targetEB:SetFontObject("GameFontHighlightSmall")
    targetEB:EnableMouseWheel(true)
    targetEB._mdValue = 0
    targetEB._mdMax = 999

    local function CommitTarget(eb, forcedVal)
        local n = forcedVal
        if n == nil then
            local raw = strtrim and strtrim(eb:GetText() or "") or (eb:GetText() or "")
            n = tonumber(raw)
        end
        if n then
            local maxVal = eb._mdMax or 999
            n = math.max(0, math.min(maxVal, math.floor(n + 0.5)))
            eb._mdValue = n
            eb:SetText(tostring(n))
            if row._onTargetCommit then
                row._onTargetCommit(n, maxVal)
            end
        else
            eb:SetText(tostring(eb._mdValue or 0))
        end
    end

    targetEB:SetScript("OnEnterPressed", function(self)
        CommitTarget(self)
        self:ClearFocus()
    end)
    targetEB:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(self._mdValue or 0))
        self:ClearFocus()
    end)
    targetEB:SetScript("OnEditFocusLost", function(self)
        CommitTarget(self)
    end)
    targetEB:SetScript("OnMouseWheel", function(self, delta)
        local step = (row._mdIsAmmo) and ((IsShiftKeyDown and IsShiftKeyDown()) and 200 or 20)
            or ((IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1)
        local cur = tonumber(self:GetText()) or self._mdValue or 0
        CommitTarget(self, cur + (delta > 0 and step or -step))
    end)
    targetEB:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L.SHOP_TIP_TARGET_EDIT)
            GameTooltip:Show()
        end
    end)
    targetEB:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    row.targetEB = targetEB

    local ownedFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ownedFS:SetPoint("RIGHT", targetEB, "LEFT", -4, 0)
    ownedFS:SetJustifyH("RIGHT")
    row.ownedFS = ownedFS

    local deltaFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    deltaFS:SetPoint("RIGHT", ownedFS, "LEFT", -6, 0)
    deltaFS:SetJustifyH("RIGHT")
    row.deltaFS = deltaFS

    local titleFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    titleFS:SetPoint("TOPLEFT", icon, "TOPRIGHT", 7, -2)
    titleFS:SetPoint("RIGHT", deltaFS, "LEFT", -6, 0)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetWordWrap(false)
    row.titleFS = titleFS

    local subFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 7, 1)
    subFS:SetPoint("RIGHT", deltaFS, "LEFT", -6, 0)
    subFS:SetJustifyH("LEFT")
    subFS:SetWordWrap(false)
    subFS:Hide()
    row.subFS = subFS

    local headerFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    headerFS:SetPoint("LEFT", row, "LEFT", 4, 0)
    headerFS:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    headerFS:SetJustifyH("LEFT")
    headerFS:Hide()
    row.headerFS = headerFS

    row:SetScript("OnClick", function(self)
        if self._mdIsHeader and self._mdCollapseKey then
            local col = GetShopDB().collapsed
            col[self._mdCollapseKey] = not (col[self._mdCollapseKey] and true or false)
            ShoppingList.Refresh()
            return
        end
        if self._mdSearchable and self._mdItemID then
            ShoppingList.OpenItemInAuctionHouse(self._mdItemID, self._mdItemName, self._mdNeedQty)
        end
    end)
    row:SetScript("OnEnter", function(self)
        if not GameTooltip or self._mdIsHeader then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self._mdRecipeID then
            GameTooltip:SetText(self._mdItemName or "")
            if self._mdSubTip then
                GameTooltip:AddLine(self._mdSubTip, 0.85, 0.90, 0.96, true)
            end
            GameTooltip:Show()
            return
        end
        if not self._mdItemID then return end
        if GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(self._mdItemID)
        else
            GameTooltip:SetText(self._mdItemName or "")
        end
        AddItemPriceAndAltTooltip(
            GameTooltip,
            self._mdPriceInfo,
            self._mdInBank,
            self._mdInMail,
            self._mdAltTotal,
            self._mdAlts
        )
        if self._mdSearchable and ShoppingList.IsAuctionHouseOpen() then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.SHOP_TIP_AH_CLICK, 0.6, 0.9, 0.6)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    UI.rowPool[idx] = row
    return row
end

local function StyleEditBox(eb, p)
    if not eb then return end
    eb:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
    eb:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.90)
    eb:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
    ApplyFontSafe(eb, 11)
end

local function ApplyListTheme()
    if not UI.frame then return end
    local p = GetPaletteSafe()
    local activeTab = GetShopDB().activeTab

    if ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(UI.frame, {
            isPopup = true,
            blizzChrome = true,
            title = L.SHOP_WINDOW_TITLE,
            titleAlign = "LEFT",
            onClose = function() UI.frame:Hide() end,
        })
    end
    if UI.frame.titleFS then
        if p.isBlizzard then
            UI.frame.titleFS:Hide()
        else
            UI.frame.titleFS:Show()
            UI.frame.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            ApplyFontSafe(UI.frame.titleFS, 13)
        end
    end
    if UI.frame.closeBtn and UI.frame.configBtn then
        if p.isBlizzard then
            UI.frame.closeBtn:Hide()
            UI.frame.configBtn:ClearAllPoints()
            UI.frame.configBtn:SetPoint("TOPRIGHT", UI.frame, "TOPRIGHT", -30, -4)
        else
            UI.frame.closeBtn:Show()
            UI.frame.configBtn:ClearAllPoints()
            UI.frame.configBtn:SetPoint("RIGHT", UI.frame.closeBtn, "LEFT", -6, 0)
            ns.Theme.PaintThemedButton(UI.frame.closeBtn, false, false)
        end
        ns.Theme.PaintThemedButton(UI.frame.configBtn, false, false)
    end

    for id, tb in pairs(UI.tabButtons) do
        ns.Theme.PaintThemedButton(tb, activeTab == id, false)
    end

    if UI.dropBtn then
        UI.dropBtn:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.55)
        UI.dropBtn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.55)
    end
    if UI.dropFS then
        UI.dropFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ApplyFontSafe(UI.dropFS, 10)
    end
    StyleEditBox(UI.addEB, p)
    StyleEditBox(UI.addQtyEB, p)
    if UI.addGoBtn then ns.Theme.PaintThemedButton(UI.addGoBtn, true, false) end

    if UI.craftBankChk then ns.Theme.PaintThemedCheckbox(UI.craftBankChk) end
    if UI.craftAltChk then ns.Theme.PaintThemedCheckbox(UI.craftAltChk) end

    if UI.emptyFS then
        UI.emptyFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ApplyFontSafe(UI.emptyFS, 11)
    end
    if UI.summaryFS then
        UI.summaryFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        ApplyFontSafe(UI.summaryFS, 10)
    end
    if UI.statusFS then
        UI.statusFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        ApplyFontSafe(UI.statusFS, 10)
    end

    if UI.btnClear then ns.Theme.PaintThemedButton(UI.btnClear, false, false) end
    if UI.btnAuct then
        local hasAuct = ShoppingList.IsAuctionatorAvailable()
        ns.Theme.PaintThemedButton(UI.btnAuct, hasAuct, not hasAuct)
    end
    if UI.btnScanAH then
        local ahOn = ShoppingList.IsAuctionHouseOpen()
        ns.Theme.PaintThemedButton(UI.btnScanAH, ahOn, not ahOn)
    end
    if UI.btnPullBank then
        local canPull = UI.btnPullBank._mdCanPull and true or false
        ns.Theme.PaintThemedButton(UI.btnPullBank, canPull, not canPull)
    end
    if UI.btnBuyVendor then
        local canBuy = UI.btnBuyVendor._mdCanBuy and true or false
        ns.Theme.PaintThemedButton(UI.btnBuyVendor, canBuy, not canBuy)
    end

    PaintResizeGrip(p, UI.resizeGrip and UI.resizeGrip._hovered)

    for i = 1, #UI.rowPool do
        local r = UI.rowPool[i]
        if r._mdIsHeader then
            r:SetBackdropColor(0, 0, 0, 0)
            r:SetBackdropBorderColor(0, 0, 0, 0)
            r.headerFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
            ApplyFontSafe(r.headerFS, 11)
        else
            r:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.72)
            r:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.55)
            r.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            ApplyFontSafe(r.titleFS, 11)
            r.subFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            ApplyFontSafe(r.subFS, 10)
            r.ownedFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            ApplyFontSafe(r.ownedFS, 11)
            ApplyFontSafe(r.deltaFS, 11)
            r.countFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            ApplyFontSafe(r.countFS, 11)
            StyleEditBox(r.targetEB, p)
            if r.chkBox and r.chkBox:IsShown() then
                r.chkBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.92)
                r.chkBox:SetBackdropBorderColor(
                    r._mdChecked and p.accent[1] or p.border[1],
                    r._mdChecked and p.accent[2] or p.border[2],
                    r._mdChecked and p.accent[3] or p.border[3],
                    0.90
                )
                r.chkBox.fill:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.95)
                if r._mdChecked then r.chkBox.fill:Show() else r.chkBox.fill:Hide() end
            end
            if r.removeBtn and r.removeBtn:IsShown() then ns.Theme.PaintThemedButton(r.removeBtn, false, false) end
            if r.plusBtn and r.plusBtn:IsShown() then ns.Theme.PaintThemedButton(r.plusBtn, false, false) end
            if r.minusBtn and r.minusBtn:IsShown() then ns.Theme.PaintThemedButton(r.minusBtn, false, false) end
            if r.craftBtn and r.craftBtn:IsShown() then
                ns.Theme.PaintThemedButton(r.craftBtn, r._mdCanCraft and true or false, false)
            end
            if r.buyBtn and r.buyBtn:IsShown() then
                local canBuy = r._mdCanBuy and true or false
                ns.Theme.PaintThemedButton(r.buyBtn, canBuy, not canBuy)
            end
        end
    end

    if UI.ahAttachBtn and ns.Theme and ns.Theme.PaintThemedButton then
        ns.Theme.PaintThemedButton(UI.ahAttachBtn, (UI.frame:IsShown() and S.dockMode == "ah"), false)
    end
    if UI.profToggleBtn and ns.Theme and ns.Theme.PaintThemedButton then
        ns.Theme.PaintThemedButton(UI.profToggleBtn, (UI.frame:IsShown() and S.dockMode == "prof"), false)
    end
    if UI.profAddRecipeBtn and ns.Theme and ns.Theme.PaintThemedButton then
        ns.Theme.PaintThemedButton(UI.profAddRecipeBtn, true, false)
    end
    if UI.merchantAttachBtn and ns.Theme and ns.Theme.PaintThemedButton then
        local active = ((UI.frame:IsShown() and S.dockMode == "merchant") or (UI.merchantAttachBtn._mdHasMatches and true or false)) and true or false
        ns.Theme.PaintThemedButton(UI.merchantAttachBtn, active, false)
    end
end

local function AddItemFromInput(text, qtyVal)
    local id = ShoppingList.ExtractItemID(text)
    if not id then
        ns.Print(L.SHOP_ADD_INVALID)
        return false
    end
    local tab = GetShopDB().activeTab
    local qty = math.max(1, math.floor(tonumber(qtyVal) or 1))
    local meta = GetItemMeta(id)
    if tab == "onetime" then
        ShoppingList.AddOneTimeItem(id, qty)
        ns.Print(string.format(L.SHOP_ONETIME_ADDED, qty, meta.name))
        return true
    elseif ns.ReagentManager and ns.ReagentManager.AddCustomItem then
        local defLow = math.max(1, math.floor(qty * 0.25))
        ns.ReagentManager.AddCustomItem(id, nil, defLow, qty)
        ns.Print(string.format(L.REAGENT_CUSTOM_ADDED, meta.name))
        ShoppingList.Refresh()
        return true
    end
    return false
end

local function EnsureListFrame()
    if UI.frame or type(CreateFrame) ~= "function"
        or not (ns.Theme and type(ns.Theme.CreateThemedButton) == "function")
    then
        return UI.frame
    end
    local sdb = GetShopDB()
    local initW = math.max(MIN_W, math.min(MAX_W, sdb.winW or DEFAULT_W))
    local initH = math.max(MIN_H, math.min(MAX_H, sdb.winH or DEFAULT_H))

    local f = CreateFrame("Frame", "MajordomoShoppingListFrame", UIParent, "BackdropTemplate")
    if not f or type(f.SetFrameStrata) ~= "function" or type(f.CreateFontString) ~= "function" then
        return nil
    end
    f:SetSize(initW, initH)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:SetResizable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    if f.SetResizeBounds then
        pcall(f.SetResizeBounds, f, MIN_W, MIN_H, MAX_W, MAX_H)
    elseif f.SetMinResize and f.SetMaxResize then
        pcall(f.SetMinResize, f, MIN_W, MIN_H)
        pcall(f.SetMaxResize, f, MAX_W, MAX_H)
    end
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        S.dockMode = "free"
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveFreePosition()
    end)
    f:SetScript("OnSizeChanged", function(_, width)
        LayoutWindowContents(width)
    end)
    f:SetScript("OnHide", function()
        ApplyListTheme()
    end)
    f:Hide()
    if UISpecialFrames then
        table.insert(UISpecialFrames, "MajordomoShoppingListFrame")
    end

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    titleFS:SetText(L.SHOP_WINDOW_TITLE)
    f.titleFS = titleFS

    local closeBtn = ns.Theme.CreateThemedButton(f, 20, 20, "x", function()
        f:Hide()
    end)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
    f.closeBtn = closeBtn

    local configBtn = ns.Theme.CreateThemedButton(f, 72, 20, L.BTN_SUPPLIES_CONFIG, function()
        if ns.Settings and ns.Settings.OpenCategory then
            ns.Settings.OpenCategory("reagents")
        elseif ns.Settings and ns.Settings.Open then
            ns.Settings.Open()
        end
    end)
    configBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    f.configBtn = configBtn

    -- 3 Top Tabs: Supplies | Shopping (One-Time) | Crafting
    local tabDefs = {
        { id = "supplies", label = L.SHOP_TAB_SUPPLIES },
        { id = "onetime",  label = L.SHOP_TAB_ONETIME },
        { id = "crafting", label = L.SHOP_TAB_CRAFTING },
    }
    for i = 1, #tabDefs do
        local td = tabDefs[i]
        local tb = ns.Theme.CreateThemedButton(f, 110, 22, td.label, function()
            GetShopDB().activeTab = td.id
            ShoppingList.Refresh()
        end)
        UI.tabButtons[td.id] = tb
    end

    -- Add / Drop bar (shown in Supplies & One-Time tabs)
    local addBar = CreateFrame("Frame", nil, f)
    addBar:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -60)
    addBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -60)
    addBar:SetHeight(50)
    UI.addBar = addBar

    local dropBtn = CreateFrame("Button", nil, addBar, "BackdropTemplate")
    dropBtn:SetPoint("TOPLEFT", addBar, "TOPLEFT", 0, 0)
    dropBtn:SetPoint("TOPRIGHT", addBar, "TOPRIGHT", 0, 0)
    dropBtn:SetHeight(22)
    dropBtn:SetBackdrop(FLAT_BACKDROP)
    dropBtn:RegisterForDrag("LeftButton")
    local function TryAcceptDrop()
        if type(GetCursorInfo) ~= "function" then return end
        local infoType, itemID = GetCursorInfo()
        if infoType == "item" and type(itemID) == "number" and itemID > 0 then
            if type(ClearCursor) == "function" then pcall(ClearCursor) end
            local tab = GetShopDB().activeTab
            if tab == "onetime" then
                local q = math.max(1, tonumber(UI.addQtyEB and UI.addQtyEB:GetText()) or 1)
                ShoppingList.AddOneTimeItem(itemID, q)
                local meta = GetItemMeta(itemID)
                ns.Print(string.format(L.SHOP_ONETIME_ADDED, q, meta.name))
            elseif ns.ReagentManager and ns.ReagentManager.AddCustomItem then
                ns.ReagentManager.AddCustomItem(itemID)
                local meta = GetItemMeta(itemID)
                ns.Print(string.format(L.REAGENT_CUSTOM_ADDED, meta.name))
                ShoppingList.Refresh()
            end
        end
    end
    dropBtn:SetScript("OnReceiveDrag", TryAcceptDrop)
    dropBtn:SetScript("OnClick", TryAcceptDrop)
    UI.dropBtn = dropBtn

    local dropFS = dropBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dropFS:SetPoint("CENTER", dropBtn, "CENTER", 0, 0)
    dropFS:SetText(L.REAGENT_DROP_ZONE_TEXT)
    UI.dropFS = dropFS

    local addGoBtn = ns.Theme.CreateThemedButton(addBar, 46, 22, L.SHOP_BTN_ADD, function()
        local txt = UI.addEB and UI.addEB:GetText() or ""
        local q = UI.addQtyEB and UI.addQtyEB:GetText() or "1"
        if AddItemFromInput(txt, q) then
            UI.addEB:SetText("")
            UI.addEB:ClearFocus()
        end
    end)
    addGoBtn:SetPoint("BOTTOMRIGHT", addBar, "BOTTOMRIGHT", 0, 0)
    UI.addGoBtn = addGoBtn

    local addQtyEB = CreateFrame("EditBox", nil, addBar, "BackdropTemplate")
    addQtyEB:SetSize(40, 22)
    addQtyEB:SetPoint("RIGHT", addGoBtn, "LEFT", -4, 0)
    addQtyEB:SetBackdrop(FLAT_BACKDROP)
    addQtyEB:SetAutoFocus(false)
    addQtyEB:SetJustifyH("CENTER")
    addQtyEB:SetMaxLetters(4)
    addQtyEB:SetTextInsets(2, 2, 0, 0)
    addQtyEB:SetFontObject("GameFontHighlightSmall")
    addQtyEB:SetText("20")
    addQtyEB:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    addQtyEB:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if UI.addGoBtn then UI.addGoBtn:Click() end
    end)
    UI.addQtyEB = addQtyEB

    local addEB = CreateFrame("EditBox", nil, addBar, "BackdropTemplate")
    addEB:SetPoint("BOTTOMLEFT", addBar, "BOTTOMLEFT", 0, 0)
    addEB:SetPoint("RIGHT", addQtyEB, "LEFT", -4, 0)
    addEB:SetHeight(22)
    addEB:SetBackdrop(FLAT_BACKDROP)
    addEB:SetAutoFocus(false)
    addEB:SetTextInsets(6, 6, 0, 0)
    addEB:SetFontObject("GameFontHighlightSmall")
    addEB:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    addEB:SetScript("OnEnterPressed", function()
        if UI.addGoBtn then UI.addGoBtn:Click() end
    end)
    addEB:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L.SHOP_ADD_INPUT_TIP)
            GameTooltip:Show()
        end
    end)
    addEB:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    UI.addEB = addEB

    -- Hook Shift-Click link insertion when our addEB has focus (classic & Retail ChatFrameUtil)!
    if not S.chatLinkHooked and type(hooksecurefunc) == "function" then
        S.chatLinkHooked = true
        local function OnLinkInserted(link)
            if UI.addEB and UI.addEB:IsVisible() and UI.addEB:HasFocus() and type(link) == "string" then
                UI.addEB:SetText(link)
            end
        end
        if type(_G.ChatEdit_InsertLink) == "function" then
            hooksecurefunc("ChatEdit_InsertLink", OnLinkInserted)
        end
        if type(_G.ChatFrameUtil) == "table" and type(_G.ChatFrameUtil.InsertLink) == "function" then
            hooksecurefunc(_G.ChatFrameUtil, "InsertLink", OnLinkInserted)
        end
    end

    -- Crafting toggles bar (shown in Crafting tab)
    local craftBar = CreateFrame("Frame", nil, f)
    craftBar:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -60)
    craftBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -60)
    craftBar:SetHeight(24)
    craftBar:Hide()
    UI.craftBar = craftBar

    local cBank = ns.Theme.CreateThemedCheckbox(craftBar, L.SHOP_CRAFT_INC_BANK, function(_, checked)
        GetShopDB().craftIncludeBank = checked and true or false
        ShoppingList.Refresh()
    end)
    cBank:SetPoint("LEFT", craftBar, "LEFT", 0, 0)
    UI.craftBankChk = cBank

    local cAlt = ns.Theme.CreateThemedCheckbox(craftBar, L.SHOP_CRAFT_INC_ALTS, function(_, checked)
        GetShopDB().craftIncludeAlts = checked and true or false
        ShoppingList.Refresh()
    end)
    cAlt:SetPoint("LEFT", cBank, "RIGHT", 14, 0)
    UI.craftAltChk = cAlt

    -- Scroll area
    local sf = CreateFrame("ScrollFrame", "MajordomoShoppingListScroll", f, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -116)
    sf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 66)
    UI.scrollFrame = sf

    local sc = CreateFrame("Frame", nil, sf)
    sc:SetSize(initW - 46, 200)
    sf:SetScrollChild(sc)
    UI.scrollChild = sc

    local emptyFS = sc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyFS:SetPoint("TOPLEFT", sc, "TOPLEFT", 6, -8)
    emptyFS:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -6, -8)
    emptyFS:SetJustifyH("LEFT")
    emptyFS:SetWordWrap(true)
    emptyFS:SetText(L.SHOP_ALL_STOCKED)
    emptyFS:Hide()
    UI.emptyFS = emptyFS

    -- Footer info line (Estimated cost vs gold + Bank status)
    local summaryFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryFS:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 42)
    summaryFS:SetPoint("RIGHT", f, "BOTTOMRIGHT", -16, 42)
    summaryFS:SetJustifyH("LEFT")
    summaryFS:SetWordWrap(false)
    UI.summaryFS = summaryFS

    local statusFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusFS:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
    statusFS:SetPoint("RIGHT", f, "BOTTOMRIGHT", -240, 14)
    statusFS:SetJustifyH("LEFT")
    statusFS:SetWordWrap(false)
    UI.statusFS = statusFS

    -- Footer action buttons
    local btnPullBank = ns.Theme.CreateThemedButton(f, 118, 22, L.SHOP_BANK_BTN_EMPTY, function()
        ShoppingList.WithdrawMissingFromBank(GetShopDB().activeTab)
    end)
    btnPullBank:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 12)
    UI.btnPullBank = btnPullBank

    local btnBuyVendor = ns.Theme.CreateThemedButton(f, 118, 22, string.format(L.SHOP_BTN_BUY_VENDOR, 0), function()
        ShoppingList.BuyAllFromMerchant(GetShopDB().activeTab)
    end)
    btnBuyVendor:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 12)
    btnBuyVendor:SetScript("OnEnter", function(self)
        if not GameTooltip or not S.merchantOpen then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L.SHOP_TIP_BUY_ALL_TITLE)
        local plan = ShoppingList.BuildMerchantBuyPlan(GetShopDB().activeTab)
        for i = 1, #plan.entries do
            local e = plan.entries[i]
            GameTooltip:AddLine(
                string.format(L.SHOP_TIP_BUY_ALL_ENTRY, e.unitsToBuy, e.name or "", ShoppingList.FormatMoneyShort(e.totalCost)),
                0.95, 0.88, 0.55
            )
        end
        if #plan.entries > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format(L.SHOP_TIP_BUY_ALL_TOTAL, ShoppingList.FormatMoneyShort(plan.totalCost)), 1.0, 0.92, 0.55)
            GameTooltip:AddLine(L.SHOP_TIP_BUY_ALL_CLICK, 0.6, 0.9, 0.6)
        end
        if plan.limitedByGold then
            GameTooltip:AddLine(L.REAGENT_BOUGHT_LIMIT_GOLD, 0.95, 0.45, 0.45)
        end
        if plan.limitedBySpace then
            GameTooltip:AddLine(L.REAGENT_BOUGHT_LIMIT_SPACE, 0.95, 0.65, 0.35)
        end
        GameTooltip:Show()
    end)
    btnBuyVendor:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    btnBuyVendor:Hide()
    UI.btnBuyVendor = btnBuyVendor

    local btnAuct = ns.Theme.CreateThemedButton(f, 108, 22, L.SHOP_BTN_SEND_AUCT, function()
        ShoppingList.SendToAuctionator(GetShopDB().activeTab)
    end)
    btnAuct:SetPoint("RIGHT", btnPullBank, "LEFT", -6, 0)
    btnAuct:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L.SHOP_TIP_SEND_AUCT)
            GameTooltip:Show()
        end
    end)
    btnAuct:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    UI.btnAuct = btnAuct

    local btnScanAH = ns.Theme.CreateThemedButton(f, 78, 22, L.SHOP_BTN_SCAN_AH, function()
        ShoppingList.ScanAuctionHousePrices(GetShopDB().activeTab)
    end)
    btnScanAH:SetPoint("RIGHT", btnAuct, "LEFT", -6, 0)
    btnScanAH:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L.SHOP_TIP_SCAN_AH)
            GameTooltip:Show()
        end
    end)
    btnScanAH:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    UI.btnScanAH = btnScanAH

    local btnClear = ns.Theme.CreateThemedButton(f, 84, 22, L.SHOP_BTN_CLEAR, function()
        local tab = GetShopDB().activeTab
        if tab == "crafting" then
            ShoppingList.ClearCraftQueue()
        elseif tab == "onetime" then
            ShoppingList.ClearCompletedOneTime()
        end
    end)
    btnClear:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
    btnClear:Hide()
    UI.btnClear = btnClear

    -- Bottom-right 6-dot resize grip (matches WardrobeUI)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
    if f.GetFrameLevel and grip.SetFrameLevel then
        grip:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
    end
    grip.dots = {}
    local dotCoords = {
        { -2,  2 }, { -6,  2 }, { -10, 2 },
        { -2,  6 }, { -6,  6 },
        { -2, 10 },
    }
    for i = 1, #dotCoords do
        local dot = grip:CreateTexture(nil, "OVERLAY")
        dot:SetSize(2, 2)
        dot:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", dotCoords[i][1], dotCoords[i][2])
        grip.dots[#grip.dots + 1] = dot
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and f.StartSizing then
            f:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function()
        if f.StopMovingOrSizing then f:StopMovingOrSizing() end
        local db = GetShopDB()
        if f.GetWidth and f.GetHeight then
            db.winW = math.max(MIN_W, math.min(MAX_W, math.floor(f:GetWidth() + 0.5)))
            db.winH = math.max(MIN_H, math.min(MAX_H, math.floor(f:GetHeight() + 0.5)))
        end
        LayoutWindowContents(f:GetWidth())
    end)
    grip:SetScript("OnEnter", function(self)
        self._hovered = true
        PaintResizeGrip(GetPaletteSafe(), true)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.WARDROBE_RESIZE_TIP)
            GameTooltip:Show()
        end
    end)
    grip:SetScript("OnLeave", function(self)
        self._hovered = false
        PaintResizeGrip(GetPaletteSafe(), false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    UI.resizeGrip = grip

    UI.frame = f
    AnchorListFrame()
    LayoutWindowContents(initW)
    ApplyListTheme()
    return f
end

-- =============================================================================
-- Row List Builders & Window Refresh
-- =============================================================================

local function BuildSubText(e, qtyForPrice, showBankHint)
    local parts = {}
    if showBankHint and (e.inBank or 0) > 0 then
        parts[#parts + 1] = string.format(L.SHOP_TAG_BANK, e.inBank)
    end
    if (e.inMail or 0) > 0 then
        parts[#parts + 1] = string.format(L.SHOP_TAG_MAIL, e.inMail)
    end
    if (e.altTotal or 0) > 0 then
        parts[#parts + 1] = string.format(L.SHOP_TAG_ALTS, e.altTotal)
    end
    local pTag = FormatPriceTag(e.priceInfo, qtyForPrice)
    if pTag ~= "" then
        parts[#parts + 1] = pTag
    end
    return table.concat(parts, " · ")
end

local function AppendSectionHeader(rows, text, collapseKey)
    local collapsed = collapseKey and GetShopDB().collapsed[collapseKey] and true or false
    local prefix = collapseKey and (collapsed and "> " or "v ") or ""
    rows[#rows + 1] = {
        isHeader = true,
        text = prefix .. text,
        collapseKey = collapseKey,
    }
    return collapsed
end

function ShoppingList.Refresh()
    if not (UI.frame and UI.frame:IsShown()) then
        return
    end
    local sdb = GetShopDB()
    local tab = sdb.activeTab
    local rows = {}
    local totalBankPull
    local totalEstCost
    local hasBankCache = ShoppingList.HasBankCache()

    if tab == "crafting" then
        UI.addBar:Hide()
        UI.craftBar:Show()
        UI.craftBankChk:SetChecked(sdb.craftIncludeBank)
        UI.craftAltChk:SetChecked(sdb.craftIncludeAlts)
        UI.scrollFrame:ClearAllPoints()
        UI.scrollFrame:SetPoint("TOPLEFT", UI.frame, "TOPLEFT", 12, -88)
        UI.scrollFrame:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -30, 66)
        UI.btnClear:SetText(L.SHOP_BTN_CLEAR)
        UI.btnClear:Show()

        local rep = ShoppingList.BuildCraftingReport()
        totalBankPull = rep.totalBankPullUnits
        totalEstCost = rep.totalEstimatedCost

        if #rep.planned > 0 then
            AppendSectionHeader(rows, string.format(L.SHOP_CRAFT_SEC_PLANNED, #rep.planned), nil)
            for i = 1, #rep.planned do
                local pl = rep.planned[i]
                local sub = pl.unitCost and string.format(L.SHOP_CRAFT_COST_ONE, ShoppingList.FormatMoneyShort(pl.unitCost)) or ""
                rows[#rows + 1] = {
                    kind = "recipe",
                    recipeObj = pl,
                    recipeID = pl.recipeID,
                    name = pl.name,
                    iconID = pl.icon,
                    count = pl.count,
                    canCraftNow = pl.canCraftNow,
                    isEnchant = pl.isEnchant,
                    subText = sub,
                }
            end
        end

        if #rep.materials > 0 then
            local colMat = AppendSectionHeader(rows, string.format(L.SHOP_CRAFT_SEC_MATS, #rep.materials), "craft_mats")
            if not colMat then
                for i = 1, #rep.materials do
                    local m = rep.materials[i]
                    local ok = (m.needCount <= 0)
                    rows[#rows + 1] = {
                        kind = "material",
                        itemID = m.itemID,
                        name = m.name,
                        iconID = m.iconID,
                        ownedText = string.format("%d/%d", m.haveEffective, m.needTotal),
                        deltaText = ok and "OK" or string.format("-%d", m.needCount),
                        deltaColor = ok and { 0.55, 0.88, 0.65 } or { 0.95, 0.62, 0.38 },
                        subText = BuildSubText(m, m.needCount > 0 and m.needCount or m.needTotal, true),
                        searchable = (m.needCount > 0),
                        needQty = m.needCount,
                        entry = m,
                    }
                end
            end
        end

        if #rep.toAcquire > 0 then
            AppendSectionHeader(rows, string.format(L.SHOP_CRAFT_SEC_TOGET, #rep.toAcquire), nil)
            for i = 1, #rep.toAcquire do
                local e = rep.toAcquire[i]
                rows[#rows + 1] = {
                    kind = "material",
                    itemID = e.itemID,
                    name = e.name,
                    iconID = e.iconID,
                    ownedText = "",
                    deltaText = string.format("-%d", e.needCount),
                    deltaColor = { 0.95, 0.45, 0.45 },
                    subText = BuildSubText(e, e.needCount, false),
                    searchable = true,
                    needQty = e.needCount,
                    entry = e,
                }
            end
        end
        UI.emptyFS:SetText(L.SHOP_CRAFT_EMPTY)

    elseif tab == "onetime" then
        UI.craftBar:Hide()
        UI.addBar:Show()
        UI.scrollFrame:ClearAllPoints()
        UI.scrollFrame:SetPoint("TOPLEFT", UI.frame, "TOPLEFT", 12, -116)
        UI.scrollFrame:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -30, 66)
        UI.btnClear:SetText(L.SHOP_BTN_CLEAR_DONE)
        UI.btnClear:Show()

        local rep = ShoppingList.BuildOneTimeReport()
        totalBankPull = rep.totalBankPullUnits
        totalEstCost = rep.totalEstimatedCost

        if #rep.fromBank > 0 then
            AppendSectionHeader(rows, string.format(L.SHOP_SEC_BANK, #rep.fromBank), nil)
            for i = 1, #rep.fromBank do
                local e = rep.fromBank[i]
                rows[#rows + 1] = {
                    kind = "onetime",
                    itemID = e.itemID,
                    name = e.name,
                    iconID = e.iconID,
                    owned = e.owned,
                    target = e.target,
                    maxLimit = 9999,
                    checked = e.checked,
                    deltaText = string.format("+%d", e.pullCount),
                    deltaColor = { 0.48, 0.82, 1.00 },
                    subText = BuildSubText(e, e.pullCount, true),
                    searchable = false,
                    entry = e,
                }
            end
        end

        if #rep.toAcquire > 0 then
            AppendSectionHeader(rows, string.format(L.SHOP_SEC_BUY, #rep.toAcquire), nil)
            for i = 1, #rep.toAcquire do
                local e = rep.toAcquire[i]
                rows[#rows + 1] = {
                    kind = "onetime",
                    itemID = e.itemID,
                    name = e.name,
                    iconID = e.iconID,
                    owned = e.owned,
                    target = e.target,
                    maxLimit = 9999,
                    checked = e.checked,
                    deltaText = string.format("-%d", e.needCount),
                    deltaColor = (e.owned <= 0) and { 0.95, 0.42, 0.42 } or { 0.95, 0.78, 0.30 },
                    subText = BuildSubText(e, e.needCount, false),
                    searchable = true,
                    needQty = e.needCount,
                    entry = e,
                }
            end
        end

        if #rep.done > 0 then
            local colDone = AppendSectionHeader(rows, string.format(L.SHOP_SEC_DONE, #rep.done), "onetime_done")
            if not colDone then
                for i = 1, #rep.done do
                    local e = rep.done[i]
                    rows[#rows + 1] = {
                        kind = "onetime",
                        itemID = e.itemID,
                        name = e.name,
                        iconID = e.iconID,
                        owned = e.owned,
                        target = e.target,
                        maxLimit = 9999,
                        checked = e.checked,
                        deltaText = e.waitingInMail and L.SHOP_TAG_POST_SHORT or "OK",
                        deltaColor = { 0.55, 0.88, 0.65 },
                        subText = BuildSubText(e, e.target, false),
                        searchable = false,
                        entry = e,
                    }
                end
            end
        end
        UI.emptyFS:SetText(L.SHOP_ONETIME_EMPTY)

    else
        -- Tab 1: Supplies (Permanent stock)
        UI.craftBar:Hide()
        UI.addBar:Show()
        UI.scrollFrame:ClearAllPoints()
        UI.scrollFrame:SetPoint("TOPLEFT", UI.frame, "TOPLEFT", 12, -116)
        UI.scrollFrame:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -30, 66)
        UI.btnClear:Hide()

        local rep = ShoppingList.BuildReport()
        totalBankPull = rep.totalBankPullUnits
        totalEstCost = rep.totalEstimatedCost

        if #rep.fromBank > 0 then
            AppendSectionHeader(rows, string.format(L.SHOP_SEC_BANK, #rep.fromBank), nil)
            for i = 1, #rep.fromBank do
                local e = rep.fromBank[i]
                rows[#rows + 1] = {
                    kind = "supply",
                    itemID = e.itemID,
                    name = e.name,
                    iconID = e.iconID,
                    owned = e.owned,
                    target = e.target,
                    maxLimit = e.maxLimit,
                    isCustom = (e.source == "custom"),
                    isAmmo = (e.source == "ammo"),
                    deltaText = string.format("+%d", e.pullCount),
                    deltaColor = { 0.48, 0.82, 1.00 },
                    subText = BuildSubText(e, e.pullCount, true),
                    searchable = false,
                    entry = e,
                }
            end
        end

        if #rep.toAcquire > 0 then
            AppendSectionHeader(rows, string.format(L.SHOP_SEC_BUY, #rep.toAcquire), nil)
            for i = 1, #rep.toAcquire do
                local e = rep.toAcquire[i]
                rows[#rows + 1] = {
                    kind = "supply",
                    itemID = e.itemID,
                    name = e.name,
                    iconID = e.iconID,
                    owned = e.owned,
                    target = e.target,
                    maxLimit = e.maxLimit,
                    isCustom = (e.source == "custom"),
                    isAmmo = (e.source == "ammo"),
                    deltaText = string.format("-%d", e.needCount),
                    deltaColor = (e.owned <= 0) and { 0.95, 0.42, 0.42 } or { 0.95, 0.78, 0.30 },
                    subText = BuildSubText(e, e.needCount, false),
                    searchable = true,
                    needQty = e.needCount,
                    entry = e,
                }
            end
        end

        if #rep.stocked > 0 then
            local colSt = AppendSectionHeader(rows, string.format(L.SHOP_SEC_STOCKED, #rep.stocked), "supplies_stocked")
            if not colSt then
                for i = 1, #rep.stocked do
                    local e = rep.stocked[i]
                    rows[#rows + 1] = {
                        kind = "supply",
                        itemID = e.itemID,
                        name = e.name,
                        iconID = e.iconID,
                        owned = e.owned,
                        target = e.target,
                        maxLimit = e.maxLimit,
                        isCustom = (e.source == "custom"),
                        isAmmo = (e.source == "ammo"),
                        deltaText = e.waitingInMail and L.SHOP_TAG_POST_SHORT or "OK",
                        deltaColor = { 0.55, 0.88, 0.65 },
                        subText = BuildSubText(e, e.target, false),
                        searchable = false,
                        entry = e,
                    }
                end
            end
        end

        if #rep.disabled > 0 then
            local colDis = AppendSectionHeader(rows, string.format(L.SHOP_SEC_DISABLED, #rep.disabled), "supplies_disabled")
            if not colDis then
                for i = 1, #rep.disabled do
                    local e = rep.disabled[i]
                    rows[#rows + 1] = {
                        kind = "supply",
                        itemID = e.itemID,
                        name = e.name,
                        iconID = e.iconID,
                        owned = e.owned,
                        target = 0,
                        maxLimit = e.maxLimit,
                        isCustom = (e.source == "custom"),
                        isAmmo = (e.source == "ammo"),
                        deltaText = L.OFF,
                        deltaColor = { 0.60, 0.64, 0.72 },
                        subText = "",
                        searchable = false,
                        entry = e,
                    }
                end
            end
        end
        UI.emptyFS:SetText(L.SHOP_ALL_STOCKED)
    end

    -- Render rows
    for i = 1, #UI.rowPool do
        UI.rowPool[i]:Hide()
    end

    local yOff = 0
    if #rows == 0 then
        UI.emptyFS:Show()
        yOff = 40
    else
        UI.emptyFS:Hide()
        for i = 1, #rows do
            local d = rows[i]
            local row = EnsureRow(i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", UI.scrollChild, "TOPLEFT", 0, -yOff)

            -- Reset per-row state
            row._mdIsHeader = false
            row._mdCollapseKey = nil
            row._mdItemID = nil
            row._mdItemName = nil
            row._mdSearchable = false
            row._mdNeedQty = 1
            row._mdIsAmmo = false
            row._mdChecked = false
            row._mdRecipeID = nil
            row._mdSubTip = nil
            row._mdCanCraft = false
            row._mdBuyCalc = nil
            row._mdCanBuy = false
            row._mdPriceInfo = nil
            row._mdInBank = 0
            row._mdInMail = 0
            row._mdAltTotal = 0
            row._mdAlts = nil
            row._onCheck = nil
            row._onRemove = nil
            row._onTargetCommit = nil
            row._onDelta = nil
            row._onCraft = nil
            row._onBuy = nil

            row.headerFS:Hide()
            row.chkBox:Hide()
            row.icon:Hide()
            row.titleFS:Hide()
            row.subFS:Hide()
            row.deltaFS:Hide()
            row.ownedFS:Hide()
            row.targetEB:Hide()
            row.removeBtn:Hide()
            row.craftBtn:Hide()
            row.buyBtn:Hide()
            row.minusBtn:Hide()
            row.countFS:Hide()
            row.plusBtn:Hide()

            if d.isHeader then
                if yOff > 0 then
                    yOff = yOff + 6
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", UI.scrollChild, "TOPLEFT", 0, -yOff)
                end
                row._mdIsHeader = true
                row._mdCollapseKey = d.collapseKey
                row:SetHeight(20)
                row.headerFS:SetText(d.text)
                row.headerFS:Show()
                yOff = yOff + 24
            elseif d.kind == "recipe" then
                row._mdRecipeID = d.recipeID
                row._mdItemName = d.name
                row._mdCanCraft = d.canCraftNow
                row._mdSubTip = d.isEnchant and L.SHOP_CRAFT_TIP_ENCHANT or L.SHOP_CRAFT_TIP_DO
                local hasSub = (d.subText and d.subText ~= "") and true or false
                local rowH = hasSub and CRAFT_ROW_H or ROW_H_SINGLE
                row:SetHeight(rowH)
                row.icon:ClearAllPoints()
                row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
                row.icon:SetTexture(d.iconID or FALLBACK_ICON)
                row.icon:Show()

                row.removeBtn:Show()
                row.plusBtn:Show()
                row.countFS:SetText(tostring(d.count or 1))
                row.countFS:Show()
                row.minusBtn:Show()
                row.craftBtn:SetText(d.isEnchant and L.SHOP_CRAFT_BTN_SELECT or L.SHOP_CRAFT_BTN_DO)
                row.craftBtn:Show()

                local capturedObj = d.recipeObj
                row._onCraft = function() ShoppingList.CraftPlannedRecipe(capturedObj) end
                row._onDelta = function(delta) ShoppingList.SetCraftRecipeCount(capturedObj.recipeID, (capturedObj.count or 1) + delta) end
                row._onRemove = function() ShoppingList.RemoveCraftRecipe(capturedObj.recipeID) end

                row.titleFS:ClearAllPoints()
                if hasSub then
                    row.titleFS:SetPoint("TOP", row, "TOP", 0, -6)
                    row.titleFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.titleFS:SetPoint("RIGHT", row.craftBtn, "LEFT", -6, 0)
                    row.subFS:ClearAllPoints()
                    row.subFS:SetPoint("BOTTOM", row, "BOTTOM", 0, 6)
                    row.subFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.subFS:SetPoint("RIGHT", row.craftBtn, "LEFT", -6, 0)
                    row.subFS:SetText(d.subText)
                    row.subFS:Show()
                else
                    row.titleFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.titleFS:SetPoint("RIGHT", row.craftBtn, "LEFT", -6, 0)
                end
                row.titleFS:SetText(d.name or "")
                row.titleFS:Show()
                yOff = yOff + rowH + 4
            elseif d.kind == "material" then
                local e = d.entry
                row._mdItemID = d.itemID
                row._mdItemName = d.name
                row._mdSearchable = d.searchable
                row._mdNeedQty = d.needQty or 1
                if e then
                    row._mdPriceInfo = e.priceInfo
                    row._mdInBank = e.inBank
                    row._mdInMail = e.inMail
                    row._mdAltTotal = e.altTotal
                    row._mdAlts = e.alts
                end
                local hasSub = (d.subText and d.subText ~= "") and true or false
                local rowH = hasSub and ROW_H or ROW_H_SINGLE
                row:SetHeight(rowH)
                row.icon:ClearAllPoints()
                row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
                row.icon:SetTexture(d.iconID or FALLBACK_ICON)
                row.icon:Show()

                local buyCalc = (S.merchantOpen and (d.needQty or 0) > 0)
                    and ComputeMerchantBuyForItem(d.itemID, d.needQty, SafePlayerMoney(), SafeFreeBagSlots()) or nil
                row.deltaFS:ClearAllPoints()
                if buyCalc then
                    local cid, cqty = d.itemID, d.needQty
                    row._mdBuyCalc = buyCalc
                    row._mdCanBuy = (buyCalc.unitsToBuy > 0)
                    row._onBuy = function() ShoppingList.BuyItemFromMerchant(cid, cqty) end
                    row.buyBtn:ClearAllPoints()
                    row.buyBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                    row.buyBtn:Show()
                    row.deltaFS:SetPoint("RIGHT", row.buyBtn, "LEFT", -6, 0)
                else
                    row.deltaFS:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                end
                row.deltaFS:SetText(d.deltaText or "")
                if d.deltaColor then
                    row.deltaFS:SetTextColor(d.deltaColor[1], d.deltaColor[2], d.deltaColor[3])
                end
                row.deltaFS:Show()

                local rightAnchor = row.deltaFS
                if d.ownedText and d.ownedText ~= "" then
                    row.ownedFS:ClearAllPoints()
                    row.ownedFS:SetPoint("RIGHT", row.deltaFS, "LEFT", -8, 0)
                    row.ownedFS:SetText(d.ownedText)
                    row.ownedFS:Show()
                    rightAnchor = row.ownedFS
                end

                row.titleFS:ClearAllPoints()
                if hasSub then
                    row.titleFS:SetPoint("TOP", row, "TOP", 0, -6)
                    row.titleFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.titleFS:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
                    row.subFS:ClearAllPoints()
                    row.subFS:SetPoint("BOTTOM", row, "BOTTOM", 0, 6)
                    row.subFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.subFS:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
                    row.subFS:SetText(d.subText)
                    row.subFS:Show()
                else
                    row.titleFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.titleFS:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
                end
                row.titleFS:SetText(d.name or "")
                row.titleFS:Show()
                yOff = yOff + rowH + 4
            else
                -- Supply or One-Time row
                local e = d.entry
                local isOneTime = (d.kind == "onetime")
                row._mdItemID = d.itemID
                row._mdItemName = d.name
                row._mdSearchable = d.searchable
                row._mdNeedQty = d.needQty or 1
                row._mdIsAmmo = d.isAmmo and true or false
                row._mdChecked = d.checked and true or false
                if e then
                    row._mdPriceInfo = e.priceInfo
                    row._mdInBank = e.inBank
                    row._mdInMail = e.inMail
                    row._mdAltTotal = e.altTotal
                    row._mdAlts = e.alts
                end
                local hasSub = (d.subText and d.subText ~= "") and true or false
                local rowH = hasSub and ROW_H or ROW_H_SINGLE
                row:SetHeight(rowH)

                if isOneTime then
                    row.chkBox:Show()
                    row.icon:ClearAllPoints()
                    row.icon:SetPoint("LEFT", row.chkBox, "RIGHT", 6, 0)
                    local cid = d.itemID
                    row._onCheck = function() ShoppingList.ToggleOneTimeChecked(cid) end
                    row._onRemove = function() ShoppingList.RemoveOneTimeItem(cid) end
                    row._onTargetCommit = function(n) ShoppingList.SetOneTimeQty(cid, n) end
                else
                    row.icon:ClearAllPoints()
                    row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
                    local cid = d.itemID
                    row._onRemove = function()
                        if ns.ReagentManager and ns.ReagentManager.RemoveCustomItem then
                            ns.ReagentManager.RemoveCustomItem(cid)
                            ShoppingList.Refresh()
                        end
                    end
                    row._onTargetCommit = function(n, maxVal)
                        if ns.ReagentManager and ns.ReagentManager.SetItemConfig then
                            ns.ReagentManager.SetItemConfig(cid, nil, n, maxVal)
                            ShoppingList.Refresh()
                        end
                    end
                end

                row.icon:SetTexture(d.iconID or FALLBACK_ICON)
                row.icon:Show()

                local buyCalc = (S.merchantOpen and (d.needQty or 0) > 0)
                    and ComputeMerchantBuyForItem(d.itemID, d.needQty, SafePlayerMoney(), SafeFreeBagSlots()) or nil
                local hasRemove = (isOneTime or d.isCustom) and true or false
                if hasRemove then
                    row.removeBtn:Show()
                end
                if buyCalc then
                    local cid, cqty = d.itemID, d.needQty
                    row._mdBuyCalc = buyCalc
                    row._mdCanBuy = (buyCalc.unitsToBuy > 0)
                    row._onBuy = function() ShoppingList.BuyItemFromMerchant(cid, cqty) end
                    row.buyBtn:ClearAllPoints()
                    if hasRemove then
                        row.buyBtn:SetPoint("RIGHT", row.removeBtn, "LEFT", -4, 0)
                    else
                        row.buyBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                    end
                    row.buyBtn:Show()
                    row.targetEB:ClearAllPoints()
                    row.targetEB:SetPoint("RIGHT", row.buyBtn, "LEFT", -4, 0)
                elseif hasRemove then
                    row.targetEB:ClearAllPoints()
                    row.targetEB:SetPoint("RIGHT", row.removeBtn, "LEFT", -4, 0)
                else
                    row.targetEB:ClearAllPoints()
                    row.targetEB:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                end

                row.targetEB._mdMax = d.maxLimit or 999
                row.targetEB._mdValue = d.target or 0
                if not row.targetEB:HasFocus() then
                    row.targetEB:SetText(tostring(d.target or 0))
                end
                row.targetEB:Show()

                row.ownedFS:ClearAllPoints()
                row.ownedFS:SetPoint("RIGHT", row.targetEB, "LEFT", -4, 0)
                row.ownedFS:SetText(string.format("%d /", d.owned or 0))
                row.ownedFS:Show()

                row.deltaFS:ClearAllPoints()
                row.deltaFS:SetPoint("RIGHT", row.ownedFS, "LEFT", -6, 0)
                row.deltaFS:SetText(d.deltaText or "")
                if d.deltaColor then
                    row.deltaFS:SetTextColor(d.deltaColor[1], d.deltaColor[2], d.deltaColor[3])
                end
                row.deltaFS:Show()

                row.titleFS:ClearAllPoints()
                if hasSub then
                    row.titleFS:SetPoint("TOP", row, "TOP", 0, -6)
                    row.titleFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.titleFS:SetPoint("RIGHT", row.deltaFS, "LEFT", -6, 0)
                    row.subFS:ClearAllPoints()
                    row.subFS:SetPoint("BOTTOM", row, "BOTTOM", 0, 6)
                    row.subFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.subFS:SetPoint("RIGHT", row.deltaFS, "LEFT", -6, 0)
                    row.subFS:SetText(d.subText)
                    row.subFS:Show()
                else
                    row.titleFS:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                    row.titleFS:SetPoint("RIGHT", row.deltaFS, "LEFT", -6, 0)
                end
                row.titleFS:SetText(d.name or "")
                row.titleFS:Show()
                yOff = yOff + rowH + 4
            end
            row:Show()
        end
    end
    UI.scrollChild:SetHeight(math.max(40, yOff + 8))

    -- Footer summary & contextual action buttons
    if UI.summaryFS then
        local money = (type(GetMoney) == "function" and GetMoney()) or 0
        if totalEstCost > 0 then
            local costStr = ShoppingList.FormatMoneyShort(totalEstCost)
            if money > 0 and money < totalEstCost then
                UI.summaryFS:SetText(string.format(L.SHOP_EST_TOTAL_SHORT_GOLD, costStr, ShoppingList.FormatMoneyShort(money)))
            else
                UI.summaryFS:SetText(string.format(L.SHOP_EST_TOTAL, costStr))
            end
        elseif #rows > 0 then
            UI.summaryFS:SetText(string.format(L.SHOP_EST_TOTAL, ShoppingList.FormatMoneyShort(0)))
        else
            UI.summaryFS:SetText("")
        end
    end

    -- Contextual footer buttons: Bank Pull vs Vendor Buy All vs AH Scan / Auctionator
    local ahOn = ShoppingList.IsAuctionHouseOpen()
    local hasAuct = ShoppingList.IsAuctionatorAvailable()
    local vendorPlan = S.merchantOpen and ShoppingList.BuildMerchantBuyPlan(tab) or nil
    local showBuyVendor = (S.merchantOpen and vendorPlan and vendorPlan.matchedCount > 0) and true or false

    if UI.btnBuyVendor then
        if showBuyVendor then
            UI.btnBuyVendor._mdCanBuy = (vendorPlan.totalUnits > 0)
            UI.btnBuyVendor:SetText(string.format(L.SHOP_BTN_BUY_VENDOR, vendorPlan.totalUnits))
            UI.btnBuyVendor:ClearAllPoints()
            UI.btnBuyVendor:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -18, 12)
            UI.btnBuyVendor:Show()
        else
            UI.btnBuyVendor:Hide()
        end
    end

    if UI.btnPullBank then
        local canPull = S.bankOpen and (totalBankPull > 0)
        UI.btnPullBank._mdCanPull = canPull
        if totalBankPull > 0 then
            UI.btnPullBank:SetText(string.format(L.SHOP_BANK_BTN_PULL, totalBankPull))
        else
            UI.btnPullBank:SetText(L.SHOP_BANK_BTN_EMPTY)
        end
        if (ahOn or showBuyVendor) and not S.bankOpen then
            UI.btnPullBank:Hide()
        else
            UI.btnPullBank:Show()
        end
    end

    local rightAnchorBtn = nil
    if UI.btnPullBank and UI.btnPullBank:IsShown() then
        rightAnchorBtn = UI.btnPullBank
    elseif UI.btnBuyVendor and UI.btnBuyVendor:IsShown() then
        rightAnchorBtn = UI.btnBuyVendor
    end

    if UI.btnAuct then
        if hasAuct then
            UI.btnAuct:ClearAllPoints()
            if rightAnchorBtn then
                UI.btnAuct:SetPoint("RIGHT", rightAnchorBtn, "LEFT", -6, 0)
            else
                UI.btnAuct:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -18, 12)
            end
            UI.btnAuct:Show()
            rightAnchorBtn = UI.btnAuct
        else
            UI.btnAuct:Hide()
        end
    end

    if UI.btnScanAH then
        if ahOn then
            UI.btnScanAH:ClearAllPoints()
            if rightAnchorBtn then
                UI.btnScanAH:SetPoint("RIGHT", rightAnchorBtn, "LEFT", -6, 0)
            else
                UI.btnScanAH:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -18, 12)
            end
            UI.btnScanAH:Show()
        else
            UI.btnScanAH:Hide()
        end
    end

    if UI.statusFS then
        if tab == "supplies" then
            UI.statusFS:SetText(S.bankOpen and L.SHOP_BANK_STATUS_OPEN or (hasBankCache and L.SHOP_BANK_STATUS_CACHED or L.SHOP_BANK_STATUS_UNSCANNED))
            UI.statusFS:Show()
        else
            UI.statusFS:Hide()
        end
    end

    ApplyListTheme()
end

-- =============================================================================
-- Open / Toggle / Docked Helpers & Slash Commands
-- =============================================================================

function ShoppingList.OpenDocked(mode, tabId)
    local f = EnsureListFrame()
    if not f then return end
    if tabId == "supplies" or tabId == "onetime" or tabId == "crafting" then
        GetShopDB().activeTab = tabId
    end
    S.dockMode = mode or "free"
    AnchorListFrame()
    f:Show()
    ShoppingList.Refresh()
end

function ShoppingList.Toggle()
    local f = EnsureListFrame()
    if not f then return end
    if f:IsShown() then
        f:Hide()
    else
        S.dockMode = "free"
        AnchorListFrame()
        f:Show()
        ShoppingList.Refresh()
    end
end

function ShoppingList.Open(tabId)
    ShoppingList.OpenDocked("free", tabId)
end

function ShoppingList.HandleSlashCommand(arg)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))
    if sub == "pull" or sub == "bank" then
        ShoppingList.WithdrawMissingFromBank(nil)
        return
    elseif sub == "craft" or sub == "crafting" then
        ShoppingList.Open("crafting")
        return
    elseif sub == "buy" or sub == "onetime" or sub == "shop" then
        ShoppingList.Open("onetime")
        return
    elseif sub == "scan" or sub == "ah" then
        ShoppingList.ScanAuctionHousePrices(GetShopDB().activeTab)
        return
    elseif sub == "auct" or sub == "auctionator" then
        ShoppingList.SendToAuctionator(GetShopDB().activeTab)
        return
    elseif sub == "vendor" or sub == "merchant" then
        ShoppingList.BuyAllFromMerchant(GetShopDB().activeTab)
        return
    end
    ShoppingList.Toggle()
end

-- =============================================================================
-- Event Wiring & Initialization
-- =============================================================================

local function ResolvePurchasedItemIDByName(itemName)
    if type(itemName) ~= "string" or itemName == "" then
        return nil
    end
    local lower = string.lower(itemName)
    local function CheckList(list)
        for i = 1, #list do
            local e = list[i]
            if type(e.name) == "string" and string.lower(e.name) == lower then
                return e.itemID
            end
        end
        return nil
    end
    return CheckList(ShoppingList.BuildReport().toAcquire)
        or CheckList(ShoppingList.BuildOneTimeReport().toAcquire)
        or CheckList(ShoppingList.BuildCraftingReport().toAcquire)
        or S.lastSelectedAHItemID
end

local function HookProfessionsFrameIfLoaded()
    if S.profHooked or not ProfessionsFrame then
        return
    end
    S.profHooked = true
    EnsureProfButtons()
    if ProfessionsFrame.HookScript then
        ProfessionsFrame:HookScript("OnShow", function()
            S.profOpen = true
            EnsureProfButtons()
            if S.pendingDockProf or GetShopDB().autoOpenAtProf then
                S.pendingDockProf = false
                ShoppingList.OpenDocked("prof", "crafting")
            end
        end)
        ProfessionsFrame:HookScript("OnHide", function()
            S.profOpen = false
            if UI.frame and UI.frame:IsShown() and S.dockMode == "prof" then
                UI.frame:Hide()
            end
        end)
    end
    if EventRegistry and type(EventRegistry.RegisterCallback) == "function" then
        pcall(EventRegistry.RegisterCallback, EventRegistry, "ProfessionsRecipeListMixin.Event.OnRecipeSelected", function()
            if UI.frame and UI.frame:IsShown() and GetShopDB().activeTab == "crafting" then
                ShoppingList.Refresh()
            end
        end, ShoppingList)
    end
end

local function RegisterAuctionatorDBCallback()
    if S.auctRegistered or not ShoppingList.IsAuctionatorAvailable() then
        return
    end
    local api = Auctionator.API.v1
    if type(api.RegisterForDBUpdate) == "function" then
        S.auctRegistered = true
        pcall(api.RegisterForDBUpdate, AUCT_CALLER_ID, function()
            ShoppingList.Refresh()
        end)
    end
end

function ShoppingList.Init()
    if S.initialized then
        return
    end
    S.initialized = true

    RegisterAuctionatorDBCallback()
    HookProfessionsFrameIfLoaded()

    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(function()
            ApplyListTheme()
            if UI.bankAttachBtn then
                PaintBankAttachButton(UI.bankAttachBtn)
            end
        end)
    end

    local frame = CreateFrame("Frame")
    local events = {
        "ADDON_LOADED",
        "BANKFRAME_OPENED",
        "BANKFRAME_CLOSED",
        "BAG_UPDATE_DELAYED",
        "AUCTION_HOUSE_SHOW",
        "AUCTION_HOUSE_CLOSED",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
        "AUCTION_HOUSE_BROWSE_FAILURE",
        "COMMODITY_SEARCH_RESULTS_RECEIVED",
        "COMMODITY_SEARCH_RESULTS_UPDATED",
        "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION",
        "COMMODITY_PURCHASED",
        "ITEM_PURCHASED",
        "MAIL_SHOW",
        "MAIL_CLOSED",
        "MAIL_INBOX_UPDATE",
        "TRADE_SKILL_SHOW",
        "MERCHANT_SHOW",
        "MERCHANT_CLOSED",
        "MERCHANT_UPDATE",
    }
    for i = 1, #events do
        pcall(frame.RegisterEvent, frame, events[i])
    end

    frame:SetScript("OnEvent", function(_, event, a1, a2)
        if event == "ADDON_LOADED" then
            if a1 == "Blizzard_Professions" then
                HookProfessionsFrameIfLoaded()
            elseif a1 == "Auctionator" then
                RegisterAuctionatorDBCallback()
            end
        elseif event == "BANKFRAME_OPENED" then
            S.bankOpen = true
            local function AfterBankReady()
                if not S.bankOpen then return end
                ShoppingList.ScanOpenBank()
                ShoppingList.UpdateBankButton()
                ShoppingList.Refresh()
            end
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.18, AfterBankReady)
            else
                AfterBankReady()
            end
        elseif event == "BANKFRAME_CLOSED" then
            S.bankOpen = false
            S.activeWithdrawJob = nil
            if UI.bankAttachBtn then UI.bankAttachBtn:Hide() end
            ShoppingList.Refresh()
        elseif event == "AUCTION_HOUSE_SHOW" then
            S.ahOpen = true
            EnsureAHAttachButton()
            if GetShopDB().autoOpenAtAH then
                ShoppingList.OpenDocked("ah")
            else
                ShoppingList.Refresh()
            end
        elseif event == "AUCTION_HOUSE_CLOSED" then
            S.ahOpen = false
            S.pendingBrowseScan = false
            S.pendingPreFill = nil
            if UI.frame and UI.frame:IsShown() and S.dockMode == "ah" then
                UI.frame:Hide()
            else
                ShoppingList.Refresh()
            end
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            if S.pendingBrowseScan and C_AuctionHouse and type(C_AuctionHouse.GetBrowseResults) == "function" then
                S.pendingBrowseScan = false
                local okR, res = pcall(C_AuctionHouse.GetBrowseResults)
                if okR and type(res) == "table" then
                    local now = (type(GetTime) == "function") and GetTime() or 1
                    for i = 1, #res do
                        local r = res[i]
                        local iid = r and r.itemKey and r.itemKey.itemID
                        if type(iid) == "number" and iid > 0 then
                            local isComm = nil
                            if type(C_AuctionHouse.GetItemKeyInfo) == "function" then
                                local okK, ki = pcall(C_AuctionHouse.GetItemKeyInfo, r.itemKey)
                                if okK and type(ki) == "table" then isComm = ki.isCommodity end
                            end
                            S.ahLivePrices[iid] = {
                                price = r.minPrice or 0,
                                qty = r.totalQuantity or 0,
                                isCommodity = isComm,
                                scannedAt = now,
                            }
                        end
                    end
                    ShoppingList.Refresh()
                end
            end
        elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
            S.pendingBrowseScan = false
        elseif event == "COMMODITY_SEARCH_RESULTS_RECEIVED" or event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
            if S.pendingPreFill and (a1 == nil or a1 == S.pendingPreFill.itemID) then
                local req = S.pendingPreFill
                S.pendingPreFill = nil
                if AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
                    and AuctionHouseFrame.CommoditiesBuyFrame.BuyDisplay
                    and type(AuctionHouseFrame.CommoditiesBuyFrame.BuyDisplay.SetQuantitySelected) == "function"
                then
                    pcall(AuctionHouseFrame.CommoditiesBuyFrame.BuyDisplay.SetQuantitySelected, AuctionHouseFrame.CommoditiesBuyFrame.BuyDisplay, req.qty)
                end
            end
        elseif event == "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION" then
            -- Live-verified in Forever 16001: fires with (commodityName, commodityQuantity).
            local id = ResolvePurchasedItemIDByName(a1)
            if id then
                ShoppingList.RecordSessionPurchase(id, a2)
                ShoppingList.Refresh()
            end
        elseif event == "COMMODITY_PURCHASED" then
            if type(a1) == "number" and a1 > 0 then
                ShoppingList.RecordSessionPurchase(a1, a2)
                ShoppingList.Refresh()
            end
        elseif event == "ITEM_PURCHASED" then
            if type(a1) == "number" and a1 > 0 then
                ShoppingList.RecordSessionPurchase(a1, 1)
                ShoppingList.Refresh()
            end
        elseif event == "MAIL_SHOW" then
            S.mailOpen = true
            ShoppingList.ScanOpenMail()
            ShoppingList.Refresh()
        elseif event == "MAIL_INBOX_UPDATE" then
            if S.mailOpen then
                ShoppingList.ScanOpenMail()
                ShoppingList.Refresh()
            end
        elseif event == "MAIL_CLOSED" then
            S.mailOpen = false
        elseif event == "TRADE_SKILL_SHOW" then
            S.profOpen = true
            HookProfessionsFrameIfLoaded()
            EnsureProfButtons()
            if S.pendingDockProf or GetShopDB().autoOpenAtProf then
                S.pendingDockProf = false
                ShoppingList.OpenDocked("prof", "crafting")
            end
        elseif event == "MERCHANT_SHOW" then
            S.merchantOpen = true
            S.activeMerchantBuyJob = nil
            ShoppingList.ScanOpenMerchant()
            local function AfterMerchantReady()
                if not S.merchantOpen then return end
                ShoppingList.ScanOpenMerchant()
                ShoppingList.UpdateMerchantButton()
                local bestTab, matchCount = FindBestMerchantTab()
                if GetShopDB().autoOpenAtMerchant and matchCount > 0 then
                    if UI.frame and UI.frame:IsShown() then
                        ShoppingList.Refresh()
                    else
                        ShoppingList.OpenDocked("merchant", bestTab)
                    end
                else
                    ShoppingList.Refresh()
                end
            end
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.20, AfterMerchantReady)
            else
                AfterMerchantReady()
            end
        elseif event == "MERCHANT_CLOSED" then
            S.merchantOpen = false
            S.merchantItems = {}
            S.activeMerchantBuyJob = nil
            if UI.merchantAttachBtn then UI.merchantAttachBtn:Hide() end
            if UI.frame and UI.frame:IsShown() and S.dockMode == "merchant" then
                UI.frame:Hide()
            else
                ShoppingList.Refresh()
            end
        elseif event == "MERCHANT_UPDATE" then
            if S.merchantOpen then
                ShoppingList.ScanOpenMerchant()
                ShoppingList.UpdateMerchantButton()
                ShoppingList.Refresh()
            end
        elseif event == "BAG_UPDATE_DELAYED" then
            if S.bankOpen then
                ShoppingList.ScanOpenBank()
                ShoppingList.UpdateBankButton()
            end
            if S.mailOpen then
                ShoppingList.ScanOpenMail()
            end
            if S.merchantOpen then
                ShoppingList.UpdateMerchantButton()
            end
            ShoppingList.Refresh()
        end
    end)
end
