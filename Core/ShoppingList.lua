local _, ns = ...
local L = ns.L

local ShoppingList = {}
ns.ShoppingList = ShoppingList

-- Live-verified in WoW Forever 1.60.1 (Build 71619, 31.12.2026):
--   - Forever uses Retail C_Bank character tabs: C_Bank.FetchPurchasedBankTabIDs(0) -> { 6, 7, 8, 9, 10, ... }
--   - BankFrame:IsShown() is false on the exact BANKFRAME_OPENED event frame -> gate on bankOpen flag + timer.
--   - Auction House uses Retail AuctionHouseFrame.SearchBar.SearchBox + C_AuctionHouse.

local BANK_TYPE_CHARACTER = (Enum and Enum.BankType and Enum.BankType.Character) or 0
local LIST_WIDTH = 392
local LIST_HEIGHT = 430
local ROW_HEIGHT = 34

local initialized = false
local bankOpen = false
local listFrame = nil
local dropZoneBtn = nil
local dropZoneFS = nil
local scrollFrame = nil
local scrollChild = nil
local emptyFS = nil
local bankStatusFS = nil
local pullBankBtn = nil
local bankAttachBtn = nil
local rowPool = {}
local activeWithdrawJob = nil

local FLAT_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function GetCharKey()
    local name = (type(UnitName) == "function" and UnitName("player")) or "Player"
    local realm = (type(GetRealmName) == "function" and GetRealmName()) or ""
    if realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

local function GetBankCacheTable(createIfMissing)
    if not ns.db then
        return nil
    end
    if type(ns.db.bankCache) ~= "table" then
        if not createIfMissing then
            return nil
        end
        ns.db.bankCache = {}
    end
    local key = GetCharKey()
    if type(ns.db.bankCache[key]) ~= "table" then
        if not createIfMissing then
            return nil
        end
        ns.db.bankCache[key] = { items = {}, scannedAt = 0 }
    end
    if type(ns.db.bankCache[key].items) ~= "table" then
        ns.db.bankCache[key].items = {}
    end
    return ns.db.bankCache[key]
end

-- Returns the list of container bagIDs belonging to the player's Character Bank.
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

    -- Fallback: check Enum.BagIndex.CharacterBankTab_1..6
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
    return bankOpen
end

-- Scans open Character Bank containers and refreshes the per-character cache.
function ShoppingList.ScanOpenBank()
    if not bankOpen then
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

-- Builds the grouped shopping report from all active ReagentManager specs.
function ShoppingList.BuildReport()
    local report = {
        fromBank = {},
        toAcquire = {},
        stocked = {},
        disabled = {},
        totalMissingItems = 0,
        totalBankPullUnits = 0,
        hasBankCache = ShoppingList.HasBankCache(),
    }

    if not (ns.ReagentManager and type(ns.ReagentManager.GetActiveSpecs) == "function"
        and type(ns.ReagentManager.EvaluateSpec) == "function")
    then
        return report
    end

    local specs = ns.ReagentManager.GetActiveSpecs() or {}
    for i = 1, #specs do
        local ev = ns.ReagentManager.EvaluateSpec(specs[i])
        if ev then
            local target = ev.target or 0
            local missing = math.max(0, target - ev.count)
            local inBank = ShoppingList.GetBankCount(ev.itemID)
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
                local needAcquire = missing - pullFromBank
                if needAcquire > 0 then
                    local acqEntry = ns.CopyTable(entry)
                    acqEntry.needCount = needAcquire
                    report.toAcquire[#report.toAcquire + 1] = acqEntry
                end
            end
        end
    end

    return report
end

-- =============================================================================
-- 1-Click Bank Withdrawal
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
    -- Pass 1: specialized quiver/pouch for ammo first, then normal bags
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

function ShoppingList.WithdrawMissingFromBank()
    if ns.IsInCombat and ns.IsInCombat() then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    if not bankOpen then
        ns.Print(L.SHOP_BANK_NOT_OPEN)
        return false
    end
    if activeWithdrawJob then
        return false
    end
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo
        and C_Container.PickupContainerItem)
    then
        return false
    end

    ShoppingList.ScanOpenBank()
    local report = ShoppingList.BuildReport()
    if #report.fromBank == 0 then
        ns.Print(L.SHOP_BANK_NOTHING)
        return false
    end

    local remainingByItem = {}
    local nameByItem = {}
    for i = 1, #report.fromBank do
        local e = report.fromBank[i]
        remainingByItem[e.itemID] = e.pullCount
        nameByItem[e.itemID] = e.name
    end

    -- Plan concrete slot operations across purchased character bank tabs.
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
    activeWithdrawJob = job

    local function Finish()
        activeWithdrawJob = nil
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
        if activeWithdrawJob ~= job or not bankOpen or (ns.IsInCombat and ns.IsInCombat()) then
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
-- Auction House Quick Search (Retail AuctionHouseFrame in Forever 16001)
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

-- =============================================================================
-- Bank Frame 1-Click Attach Button
-- =============================================================================

local function PaintBankAttachButton(btn)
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
        if ns.Theme and ns.Theme.ApplyFont then
            ns.Theme.ApplyFont(btn.label, 11)
        end
    end
end

local function EnsureBankAttachButton()
    if bankAttachBtn or not BankFrame or type(CreateFrame) ~= "function" then
        return bankAttachBtn
    end
    local btn
    if ns.Theme and type(ns.Theme.CreateThemedButton) == "function" then
        btn = ns.Theme.CreateThemedButton(BankFrame, 154, 28, L.SHOP_BANK_BTN_EMPTY, function()
            ShoppingList.WithdrawMissingFromBank()
        end)
    else
        btn = CreateFrame("Button", "MajordomoBankPullButton", BankFrame, "UIPanelButtonTemplate")
        btn:SetSize(154, 28)
        btn:SetScript("OnClick", function()
            ShoppingList.WithdrawMissingFromBank()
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
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.SHOP_BANK_TIP_TITLE)
        local rep = ShoppingList.BuildReport()
        for i = 1, #rep.fromBank do
            local e = rep.fromBank[i]
            GameTooltip:AddLine(string.format("%s: %d/%d (+%d)", e.name, e.owned, e.target, e.pullCount), 0.95, 0.85, 0.45)
        end
        if #rep.fromBank == 0 then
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
    bankAttachBtn = btn
    PaintBankAttachButton(btn)
    return btn
end

function ShoppingList.UpdateBankButton()
    if not bankOpen then
        if bankAttachBtn then
            bankAttachBtn:Hide()
        end
        return
    end
    local rep = ShoppingList.BuildReport()
    if #rep.fromBank == 0 and #rep.toAcquire == 0 then
        if bankAttachBtn then
            bankAttachBtn:Hide()
        end
        return
    end
    local btn = EnsureBankAttachButton()
    if not btn then
        return
    end
    if rep.totalBankPullUnits > 0 then
        btn._mdCanPull = true
        btn:SetText(string.format(L.SHOP_BANK_BTN_PULL, rep.totalBankPullUnits))
    else
        btn._mdCanPull = false
        btn:SetText(L.SHOP_BANK_BTN_EMPTY)
    end
    PaintBankAttachButton(btn)
    btn:Show()
end

-- =============================================================================
-- Compact Shopping List Window (/md list | /md shop)
-- =============================================================================

local function EnsureRow(idx)
    if rowPool[idx] then
        return rowPool[idx]
    end
    local row = CreateFrame("Button", nil, scrollChild, "BackdropTemplate")
    row:SetSize(LIST_WIDTH - 46, ROW_HEIGHT)
    row:SetBackdrop(FLAT_BACKDROP)

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.08)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local removeBtn = ns.Theme.CreateThemedButton(row, 18, 18, "x", function()
        if row._mdItemID and ns.ReagentManager and ns.ReagentManager.RemoveCustomItem then
            ns.ReagentManager.RemoveCustomItem(row._mdItemID)
            ShoppingList.Refresh()
        end
    end)
    removeBtn:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    removeBtn:Hide()
    row.removeBtn = removeBtn

    local targetEB = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    targetEB:SetSize(44, 20)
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
            if row._mdItemID and ns.ReagentManager and ns.ReagentManager.SetItemConfig then
                ns.ReagentManager.SetItemConfig(row._mdItemID, nil, n, maxVal)
                ShoppingList.Refresh()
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
    titleFS:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    titleFS:SetPoint("RIGHT", deltaFS, "LEFT", -6, 0)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetWordWrap(false)
    row.titleFS = titleFS

    local headerFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    headerFS:SetPoint("LEFT", row, "LEFT", 4, 0)
    headerFS:SetJustifyH("LEFT")
    headerFS:Hide()
    row.headerFS = headerFS

    row:SetScript("OnClick", function(self)
        if self._mdItemName and self._mdSearchable then
            if ShoppingList.SearchInAuctionHouse(self._mdItemName) then
                ns.Print(string.format(L.SHOP_AH_SEARCHED, self._mdItemName))
            end
        end
    end)
    row:SetScript("OnEnter", function(self)
        if not GameTooltip or not self._mdItemID then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(self._mdItemID)
        else
            GameTooltip:SetText(self._mdItemName or "")
        end
        if self._mdSearchable and AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.SHOP_TIP_AH_CLICK, 0.6, 0.9, 0.6)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    rowPool[idx] = row
    return row
end

local function ApplyListTheme()
    if not listFrame then
        return
    end
    local p = (ns.Theme and ns.Theme.GetPalette) and ns.Theme.GetPalette() or {
        isBlizzard = false,
        bg = { 0.07, 0.09, 0.13, 0.95 },
        border = { 0.24, 0.34, 0.48, 0.95 },
        accent = { 0.42, 0.76, 1.00 },
        titleColor = { 0.94, 0.97, 1.00 },
        textMuted = { 0.74, 0.79, 0.88 },
    }
    if ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(listFrame, {
            isPopup = true,
            blizzChrome = true,
            title = L.SHOP_WINDOW_TITLE,
            titleAlign = "LEFT",
            onClose = function() listFrame:Hide() end,
        })
    end
    if listFrame.titleFS then
        if p.isBlizzard then
            listFrame.titleFS:Hide()
        else
            listFrame.titleFS:Show()
            listFrame.titleFS:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            if ns.Theme and ns.Theme.ApplyFont then ns.Theme.ApplyFont(listFrame.titleFS, 13) end
        end
    end
    if listFrame.closeBtn and listFrame.configBtn then
        if p.isBlizzard then
            listFrame.closeBtn:Hide()
            listFrame.configBtn:ClearAllPoints()
            listFrame.configBtn:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", -30, -4)
        else
            listFrame.closeBtn:Show()
            listFrame.configBtn:ClearAllPoints()
            listFrame.configBtn:SetPoint("RIGHT", listFrame.closeBtn, "LEFT", -6, 0)
            if ns.Theme and ns.Theme.PaintThemedButton then
                ns.Theme.PaintThemedButton(listFrame.closeBtn, false, false)
            end
        end
        if ns.Theme and ns.Theme.PaintThemedButton then
            ns.Theme.PaintThemedButton(listFrame.configBtn, false, false)
        end
    end
    if pullBankBtn and ns.Theme and ns.Theme.PaintThemedButton then
        local canPull = pullBankBtn._mdCanPull and true or false
        ns.Theme.PaintThemedButton(pullBankBtn, canPull, not canPull)
    end
    if dropZoneBtn then
        dropZoneBtn:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.55)
        dropZoneBtn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 0.55)
    end
    if dropZoneFS then
        dropZoneFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        if ns.Theme and ns.Theme.ApplyFont then ns.Theme.ApplyFont(dropZoneFS, 10) end
    end
    if bankStatusFS then
        bankStatusFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        if ns.Theme and ns.Theme.ApplyFont then ns.Theme.ApplyFont(bankStatusFS, 10) end
    end
    if emptyFS then
        emptyFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
    end
    for i = 1, #rowPool do
        local r = rowPool[i]
        if r._mdIsHeader then
            r:SetBackdropColor(0, 0, 0, 0)
            r:SetBackdropBorderColor(0, 0, 0, 0)
            r.headerFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
        else
            r:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.72)
            r:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.55)
            r.ownedFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
            r.targetEB:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
            r.targetEB:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.90)
            r.targetEB:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
            if ns.Theme and ns.Theme.ApplyFont then
                ns.Theme.ApplyFont(r.targetEB, 11)
            end
            if r.removeBtn and ns.Theme and ns.Theme.PaintThemedButton then
                ns.Theme.PaintThemedButton(r.removeBtn, false, false)
            end
        end
    end
end

local function EnsureListFrame()
    if listFrame or type(CreateFrame) ~= "function" then
        return listFrame
    end
    local f = CreateFrame("Frame", "MajordomoShoppingListFrame", UIParent, "BackdropTemplate")
    f:SetSize(LIST_WIDTH, LIST_HEIGHT)
    f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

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

    -- Drag-and-drop bar right inside the Shopping List window
    dropZoneBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    dropZoneBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -36)
    dropZoneBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -36)
    dropZoneBtn:SetHeight(26)
    dropZoneBtn:SetBackdrop(FLAT_BACKDROP)
    dropZoneBtn:RegisterForDrag("LeftButton")
    local function TryAcceptDrop()
        if ns.ReagentManager and ns.ReagentManager.AddCursorItem then
            if ns.ReagentManager.AddCursorItem() then
                ShoppingList.Refresh()
            end
        end
    end
    dropZoneBtn:SetScript("OnReceiveDrag", TryAcceptDrop)
    dropZoneBtn:SetScript("OnClick", TryAcceptDrop)

    dropZoneFS = dropZoneBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dropZoneFS:SetPoint("CENTER", dropZoneBtn, "CENTER", 0, 0)
    dropZoneFS:SetText(L.REAGENT_DROP_ZONE_TEXT)

    local sf = CreateFrame("ScrollFrame", "MajordomoShoppingListScroll", f, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -68)
    sf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 52)
    scrollFrame = sf

    local sc = CreateFrame("Frame", nil, sf)
    sc:SetSize(LIST_WIDTH - 46, 200)
    sf:SetScrollChild(sc)
    scrollChild = sc

    emptyFS = sc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyFS:SetPoint("TOPLEFT", sc, "TOPLEFT", 6, -8)
    emptyFS:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -6, -8)
    emptyFS:SetJustifyH("LEFT")
    emptyFS:SetWordWrap(true)
    emptyFS:SetText(L.SHOP_ALL_STOCKED)
    emptyFS:Hide()

    bankStatusFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bankStatusFS:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 16)
    bankStatusFS:SetPoint("RIGHT", f, "BOTTOMRIGHT", -150, 16)
    bankStatusFS:SetJustifyH("LEFT")
    bankStatusFS:SetWordWrap(false)

    pullBankBtn = ns.Theme.CreateThemedButton(f, 134, 24, L.SHOP_BANK_BTN_EMPTY, function()
        ShoppingList.WithdrawMissingFromBank()
    end)
    pullBankBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)

    listFrame = f
    ApplyListTheme()
    return f
end

function ShoppingList.Refresh()
    if not (listFrame and listFrame:IsShown()) then
        return
    end
    local rep = ShoppingList.BuildReport()
    local rows = {}

    if #rep.fromBank > 0 then
        rows[#rows + 1] = { isHeader = true, text = string.format(L.SHOP_SEC_BANK, #rep.fromBank) }
        for i = 1, #rep.fromBank do
            local e = rep.fromBank[i]
            rows[#rows + 1] = {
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
                searchable = false,
            }
        end
    end

    if #rep.toAcquire > 0 then
        rows[#rows + 1] = { isHeader = true, text = string.format(L.SHOP_SEC_BUY, #rep.toAcquire) }
        for i = 1, #rep.toAcquire do
            local e = rep.toAcquire[i]
            rows[#rows + 1] = {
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
                searchable = true,
            }
        end
    end

    if #rep.stocked > 0 then
        rows[#rows + 1] = { isHeader = true, text = string.format(L.SHOP_SEC_STOCKED, #rep.stocked) }
        for i = 1, #rep.stocked do
            local e = rep.stocked[i]
            rows[#rows + 1] = {
                itemID = e.itemID,
                name = e.name,
                iconID = e.iconID,
                owned = e.owned,
                target = e.target,
                maxLimit = e.maxLimit,
                isCustom = (e.source == "custom"),
                isAmmo = (e.source == "ammo"),
                deltaText = "OK",
                deltaColor = { 0.55, 0.88, 0.65 },
                searchable = false,
            }
        end
    end

    if #rep.disabled > 0 then
        rows[#rows + 1] = { isHeader = true, text = string.format(L.SHOP_SEC_DISABLED, #rep.disabled) }
        for i = 1, #rep.disabled do
            local e = rep.disabled[i]
            rows[#rows + 1] = {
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
                searchable = false,
            }
        end
    end

    for i = 1, #rowPool do
        rowPool[i]:Hide()
    end

    local yOff = 0
    if #rows == 0 then
        emptyFS:Show()
        yOff = 36
    else
        emptyFS:Hide()
        for i = 1, #rows do
            local rData = rows[i]
            local row = EnsureRow(i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -yOff)

            if rData.isHeader then
                row._mdIsHeader = true
                row._mdItemID = nil
                row._mdItemName = nil
                row._mdSearchable = false
                row:SetHeight(20)
                row.icon:Hide()
                row.titleFS:Hide()
                row.deltaFS:Hide()
                row.ownedFS:Hide()
                row.targetEB:Hide()
                row.removeBtn:Hide()
                row.headerFS:SetText(rData.text)
                row.headerFS:Show()
                yOff = yOff + 22
            else
                row._mdIsHeader = false
                row._mdItemID = rData.itemID
                row._mdItemName = rData.name
                row._mdSearchable = rData.searchable
                row._mdIsAmmo = rData.isAmmo
                row:SetHeight(ROW_HEIGHT)
                row.headerFS:Hide()
                row.icon:SetTexture(rData.iconID or 134400)
                row.icon:Show()
                row.titleFS:SetText(rData.name or "")
                row.titleFS:Show()

                if rData.isCustom then
                    row.removeBtn:Show()
                    row.targetEB:ClearAllPoints()
                    row.targetEB:SetPoint("RIGHT", row.removeBtn, "LEFT", -4, 0)
                else
                    row.removeBtn:Hide()
                    row.targetEB:ClearAllPoints()
                    row.targetEB:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                end

                row.targetEB._mdMax = rData.maxLimit or 999
                row.targetEB._mdValue = rData.target or 0
                if not row.targetEB:HasFocus() then
                    row.targetEB:SetText(tostring(rData.target or 0))
                end
                row.targetEB:Show()

                row.ownedFS:SetText(string.format("%d /", rData.owned or 0))
                row.ownedFS:Show()

                row.deltaFS:SetText(rData.deltaText or "")
                if rData.deltaColor then
                    row.deltaFS:SetTextColor(rData.deltaColor[1], rData.deltaColor[2], rData.deltaColor[3])
                end
                row.deltaFS:Show()
                yOff = yOff + ROW_HEIGHT + 4
            end
            row:Show()
        end
    end
    scrollChild:SetHeight(math.max(40, yOff + 8))

    if bankStatusFS then
        if bankOpen then
            bankStatusFS:SetText(L.SHOP_BANK_STATUS_OPEN)
        elseif rep.hasBankCache then
            bankStatusFS:SetText(L.SHOP_BANK_STATUS_CACHED)
        else
            bankStatusFS:SetText(L.SHOP_BANK_STATUS_UNSCANNED)
        end
    end

    if pullBankBtn then
        local canPull = bankOpen and (rep.totalBankPullUnits > 0)
        pullBankBtn._mdCanPull = canPull
        if rep.totalBankPullUnits > 0 then
            pullBankBtn:SetText(string.format(L.SHOP_BANK_BTN_PULL, rep.totalBankPullUnits))
        else
            pullBankBtn:SetText(L.SHOP_BANK_BTN_EMPTY)
        end
        if ns.Theme and ns.Theme.PaintThemedButton then
            ns.Theme.PaintThemedButton(pullBankBtn, canPull, not canPull)
        end
    end

    ApplyListTheme()
end

function ShoppingList.Toggle()
    local f = EnsureListFrame()
    if not f then
        return
    end
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
        ShoppingList.Refresh()
    end
end

function ShoppingList.Open()
    local f = EnsureListFrame()
    if not f then
        return
    end
    f:Show()
    ShoppingList.Refresh()
end

function ShoppingList.HandleSlashCommand(arg)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))
    if sub == "pull" or sub == "bank" then
        ShoppingList.WithdrawMissingFromBank()
        return
    end
    ShoppingList.Toggle()
end

function ShoppingList.Init()
    if initialized then
        return
    end
    initialized = true

    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(function()
            ApplyListTheme()
            if bankAttachBtn then
                PaintBankAttachButton(bankAttachBtn)
            end
        end)
    end

    local frame = CreateFrame("Frame")
    frame:RegisterEvent("BANKFRAME_OPENED")
    frame:RegisterEvent("BANKFRAME_CLOSED")
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:SetScript("OnEvent", function(_, event)
        if event == "BANKFRAME_OPENED" then
            bankOpen = true
            local function AfterBankReady()
                if not bankOpen then
                    return
                end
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
            bankOpen = false
            activeWithdrawJob = nil
            if bankAttachBtn then
                bankAttachBtn:Hide()
            end
            ShoppingList.Refresh()
        elseif event == "BAG_UPDATE_DELAYED" then
            if bankOpen then
                ShoppingList.ScanOpenBank()
                ShoppingList.UpdateBankButton()
            end
            ShoppingList.Refresh()
        end
    end)
end
