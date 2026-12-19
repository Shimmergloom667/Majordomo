local _, ns = ...
local L = ns.L

local TradeManager = {}
ns.TradeManager = TradeManager

local WHISPER_TTL_SECONDS = 180
local MAX_TRADE_SLOTS = 6

local recentWhispers = {}
local tradeFillButton = nil
local tradeEventsRegistered = false

local function NormalizeName(name)
    if type(name) ~= "string" then
        return ""
    end
    local trimmed = strtrim and strtrim(name) or name
    return string.lower(trimmed)
end

local function PruneWhispers(now)
    for key, expiresAt in pairs(recentWhispers) do
        if expiresAt <= now then
            recentWhispers[key] = nil
        end
    end
end

local function MatchesWhisperTrigger(msg, triggers)
    if type(msg) ~= "string" or type(triggers) ~= "table" then
        return false
    end
    local lower = string.lower(msg)
    for i = 1, #triggers do
        local trigger = triggers[i]
        if type(trigger) == "string" and trigger ~= "" then
            if string.find(lower, string.lower(trigger), 1, true) then
                return true
            end
        end
    end
    return false
end

local function GetModuleTradeConfig()
    if ns.activeModule and type(ns.activeModule.GetTradeConfig) == "function" then
        return ns.activeModule.GetTradeConfig(ns)
    end
    return nil
end

function TradeManager.IsAutoTradeEnabled()
    local cfg = GetModuleTradeConfig()
    return cfg and cfg.autoTradeEnabled and true or false
end

function TradeManager.SetAutoTradeEnabled(enabled)
    if ns.activeModule and type(ns.activeModule.SetAutoTradeEnabled) == "function" then
        ns.activeModule.SetAutoTradeEnabled(ns, enabled and true or false)
    end
    if ns.UI and ns.UI.Refresh then
        ns.UI.Refresh("AUTOTRADE_TOGGLE")
    end
end

function TradeManager.ToggleAutoTrade()
    local newState = not TradeManager.IsAutoTradeEnabled()
    TradeManager.SetAutoTradeEnabled(newState)
    ns.Print(newState and L.AUTOTRADE_ON or L.AUTOTRADE_OFF)
end

local function FindNextFreeTradeSlot(startSlot)
    for slot = (startSlot or 1), MAX_TRADE_SLOTS do
        local name = GetTradePlayerItemInfo and GetTradePlayerItemInfo(slot) or nil
        if not name then
            return slot
        end
    end
    return nil
end

local function PlaceStackInTrade(bag, slot, amountToPlace, stackCount, tradeSlot)
    if ClearCursor then
        pcall(ClearCursor)
    end

    local okPick
    if amountToPlace < stackCount and C_Container and C_Container.SplitContainerItem then
        okPick = pcall(C_Container.SplitContainerItem, bag, slot, amountToPlace)
    elseif C_Container and C_Container.PickupContainerItem then
        okPick = pcall(C_Container.PickupContainerItem, bag, slot)
    else
        return false
    end

    if not okPick then
        if ClearCursor then
            pcall(ClearCursor)
        end
        return false
    end

    local cursorType = GetCursorInfo and select(1, GetCursorInfo()) or nil
    if cursorType ~= "item" then
        if ClearCursor then
            pcall(ClearCursor)
        end
        return false
    end

    local okClick = pcall(ClickTradeButton, tradeSlot)
    if ClearCursor then
        pcall(ClearCursor)
    end
    return okClick and true or false
end

function TradeManager.FillTradeForCurrentPartner(isManual)
    if ns.IsInCombat() then
        if isManual then
            ns.Print(L.COMBAT_BLOCKED)
        end
        return
    end
    if not (TradeFrame and TradeFrame:IsShown()) then
        return
    end
    if not (ns.activeModule and type(ns.activeModule.GetTradePlan) == "function") then
        return
    end
    if not (UnitIsPlayer and UnitIsPlayer("NPC")) then
        return
    end

    local localizedClass, classFile = UnitClass("NPC")
    if not classFile then
        return
    end

    local plan = ns.activeModule.GetTradePlan(ns, classFile)
    if type(plan) ~= "table" or #plan == 0 then
        if isManual then
            ns.Print(string.format(L.TIP_TRADE_NONE, tostring(localizedClass or classFile)))
        end
        return
    end

    local nextFreeSlot = FindNextFreeTradeSlot(1)
    if not nextFreeSlot then
        if isManual then
            ns.Print(L.TRADE_NO_FREE_SLOTS)
        end
        return
    end

    local usedBagSlots = {}
    local addedSummary = {}
    local missingSummary = {}
    local totalPlacedItems = 0

    for i = 1, #plan do
        local req = plan[i]
        local needed = type(req.amount) == "number" and req.amount or 0
        if needed > 0 and type(req.spellList) == "table" then
            local stacks = ns.SpellUtil.FindBagStacksForSpellList(req.spellList)
            local placedForCategory = 0

            for j = 1, #stacks do
                if placedForCategory >= needed then
                    break
                end
                local st = stacks[j]
                local bagKey = st.bag .. ":" .. st.slot
                if not usedBagSlots[bagKey] then
                    local tradeSlot = FindNextFreeTradeSlot(nextFreeSlot)
                    if not tradeSlot then
                        break
                    end
                    local remainingNeed = needed - placedForCategory
                    local take = math.min(remainingNeed, st.stackCount)
                    if take > 0 and PlaceStackInTrade(st.bag, st.slot, take, st.stackCount, tradeSlot) then
                        usedBagSlots[bagKey] = true
                        placedForCategory = placedForCategory + take
                        totalPlacedItems = totalPlacedItems + take
                        nextFreeSlot = tradeSlot + 1
                    end
                end
            end

            if placedForCategory > 0 then
                addedSummary[#addedSummary + 1] = string.format("%dx %s", placedForCategory, tostring(req.label))
            end
            if placedForCategory < needed then
                missingSummary[#missingSummary + 1] = string.format("%s (%d/%d)", tostring(req.label), placedForCategory, needed)
            end
        end
    end

    local partnerLabel = tostring(localizedClass or classFile)
    if totalPlacedItems == 0 then
        if isManual then
            ns.Print(string.format(L.TRADE_NO_STOCK, partnerLabel))
        end
    elseif #missingSummary > 0 then
        ns.Print(string.format(L.TRADE_PARTIAL, partnerLabel, table.concat(missingSummary, ", ")))
    else
        ns.Print(string.format(L.TRADE_FILLED, table.concat(addedSummary, ", "), partnerLabel))
    end
end

local function EnsureTradeButton()
    if tradeFillButton or not TradeFrame then
        return tradeFillButton
    end

    local btn = CreateFrame("Button", "MajordomoTradeFillButton", TradeFrame, "UIPanelButtonTemplate")
    btn:SetSize(110, 22)
    -- Anchored below TradeFrame to avoid overlapping Blizzard or skinned trade UI elements.
    btn:SetPoint("TOPLEFT", TradeFrame, "BOTTOMLEFT", 4, -2)
    btn:SetText(L.BTN_TRADE_FILL)
    btn:SetScript("OnClick", function()
        TradeManager.FillTradeForCurrentPartner(true)
    end)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local localizedClass, classFile = UnitClass("NPC")
        local partnerName = UnitName and UnitName("NPC") or ""
        GameTooltip:SetText(string.format(L.TIP_TRADE_BUTTON, partnerName, tostring(localizedClass or classFile or "?")))
        if ns.activeModule and type(ns.activeModule.GetTradePlan) == "function" and classFile then
            local plan = ns.activeModule.GetTradePlan(ns, classFile)
            local hasAny = false
            if type(plan) == "table" then
                for i = 1, #plan do
                    local req = plan[i]
                    if req.amount and req.amount > 0 then
                        hasAny = true
                        GameTooltip:AddLine(string.format(L.TIP_TRADE_PLAN_ENTRY, tostring(req.label), req.amount), 0.85, 0.92, 1.0)
                    end
                end
            end
            if not hasAny then
                GameTooltip:AddLine(string.format(L.TIP_TRADE_NONE, tostring(localizedClass or classFile)), 0.7, 0.7, 0.7)
            end
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    tradeFillButton = btn
    return btn
end

local function ShouldAutoFillCurrentTrade()
    local cfg = GetModuleTradeConfig()
    if not cfg or not cfg.autoTradeEnabled then
        return false
    end
    if not (UnitIsPlayer and UnitIsPlayer("NPC")) then
        return false
    end

    local inGroup = (UnitInParty and UnitInParty("NPC")) or (UnitInRaid and UnitInRaid("NPC"))
    if inGroup and cfg.allowGroupTrade then
        return true
    end

    local now = GetTime and GetTime() or 0
    PruneWhispers(now)
    local npcName = UnitName and UnitName("NPC") or ""
    local key = NormalizeName(npcName)
    if key ~= "" and recentWhispers[key] and recentWhispers[key] > now then
        return true
    end

    if cfg.allowNonGroupTrade then
        return true
    end

    return false
end

local function HandleTradeShow()
    if not (ns.activeModule and type(ns.activeModule.GetTradePlan) == "function") then
        if tradeFillButton then
            tradeFillButton:Hide()
        end
        return
    end

    local isPlayer = UnitIsPlayer and UnitIsPlayer("NPC")
    local btn = EnsureTradeButton()
    if btn then
        if isPlayer then
            btn:Show()
        else
            btn:Hide()
        end
    end

    if isPlayer and ShouldAutoFillCurrentTrade() then
        local npcName = UnitName and UnitName("NPC") or ""
        local key = NormalizeName(npcName)
        if C_Timer and C_Timer.After then
            C_Timer.After(0.15, function()
                if TradeFrame and TradeFrame:IsShown() then
                    TradeManager.FillTradeForCurrentPartner(false)
                    if key ~= "" then
                        recentWhispers[key] = nil
                    end
                end
            end)
        else
            TradeManager.FillTradeForCurrentPartner(false)
            if key ~= "" then
                recentWhispers[key] = nil
            end
        end
    end
end

local function HandleWhisper(msg, sender)
    local cfg = GetModuleTradeConfig()
    if not cfg or type(cfg.whisperTriggers) ~= "table" then
        return
    end
    if not MatchesWhisperTrigger(msg, cfg.whisperTriggers) then
        return
    end

    local now = GetTime and GetTime() or 0
    PruneWhispers(now)
    local key = NormalizeName(sender)
    if key ~= "" then
        recentWhispers[key] = now + WHISPER_TTL_SECONDS
        ns.Print(string.format(L.TRADE_WHISPER_NOTED, tostring(sender)))
    end
end

function TradeManager.Init()
    if tradeEventsRegistered then
        return
    end
    tradeEventsRegistered = true

    local frame = CreateFrame("Frame")
    frame:RegisterEvent("TRADE_SHOW")
    frame:RegisterEvent("TRADE_CLOSED")
    frame:RegisterEvent("CHAT_MSG_WHISPER")
    frame:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "TRADE_SHOW" then
            HandleTradeShow()
        elseif event == "TRADE_CLOSED" then
            if tradeFillButton then
                tradeFillButton:Hide()
            end
        elseif event == "CHAT_MSG_WHISPER" then
            HandleWhisper(arg1, arg2)
        end
    end)
end
