local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Rogue Module
-- =============================================================================
-- Empirically verified in WoW Forever 1.60.1 (Build 71619, 01.01.2027) via
-- ForeverProbe v0.10.0:
--   - Poisons (class 0/8, stack 20, 30m duration): Instant I-VI (6947..8928),
--     Deadly I-V (2892..20844), Crippling I-II (3775..3776), Mind-numbing I-III
--     (5237..9186), Wound I-IV (10918..10922). TBC ranks absent.
--   - Weapon enchants & charges via C_Item.GetWeaponEnchantInfo(0/1) and
--     C_PaperDollInfo.GetTemporaryEnchantmentInfo(16/17) are 100% plain even in combat.
--   - Stealth R1-R4 (1784..1787): IsStealthed() and GetShapeshiftForm() /
--     GetShapeshiftFormInfo(1) are 100% plain even in combat.
--   - Reagents & Tools: Flash Powder (5140, Vanish 1856/1857), Blinding Powder
--     (5530, Blind 2094), Thieves' Tools (5060, Pick Lock 1804 / Disarm Trap 1842).
--   - Lockboxes: C_TooltipInfo.GetBagItem + LOCKED global cleanly distinguish
--     still-locked boxes from unlocked ones; TradeRecipientItem7ItemButton exists
--     for 1-click "Will not be traded" lockpicking in TradeFrame.
--   - Thrown weapons (class 2/16) have maxStack=1 and use durability (slot 18),
--     tracked centrally via Core/AmmoTracker.lua.
--   - C_Traits talent trees verified: 253 Assassination, 38 Combat, 39 Subtlety.
-- =============================================================================

local INVSLOT_MH = 16
local INVSLOT_OH = 17

local FLASH_POWDER_ID = 5140
local BLINDING_POWDER_ID = 5530
local THIEVES_TOOLS_ID = 5060

local PICK_LOCK_SPELL_ID = 1804
local DISARM_TRAP_SPELL_ID = 1842
local POISONS_PROF_SPELL_ID = 2842
local BLIND_SPELL_ID = 2094
local THROW_SPELL_ID = 2764

local DEFAULT_POISON_MH_ICON = 132273 -- Instant Poison
local DEFAULT_POISON_OH_ICON = 132290 -- Deadly Poison
local STEALTH_ICON_IDLE = 132320
local STEALTH_ICON_ACTIVE = 136047
local PICK_LOCK_ICON = 136058
local THIEVES_TOOLS_ICON = 134065
local DEFAULT_AMMO_ICON = 132382
local DEFAULT_THROWN_ICON = 132324

-- Verified Classic/Forever Rogue poison item IDs (class 0/8, stack 20).
local KNOWN_POISONS = {
    -- Instant Poison I-VI
    [6947]  = { family = "instant",   rank = 1, tier = 110, label = "Instant Poison" },
    [6949]  = { family = "instant",   rank = 2, tier = 120, label = "Instant Poison II" },
    [6950]  = { family = "instant",   rank = 3, tier = 130, label = "Instant Poison III" },
    [8926]  = { family = "instant",   rank = 4, tier = 140, label = "Instant Poison IV" },
    [8927]  = { family = "instant",   rank = 5, tier = 150, label = "Instant Poison V" },
    [8928]  = { family = "instant",   rank = 6, tier = 160, label = "Instant Poison VI" },
    -- Deadly Poison I-V
    [2892]  = { family = "deadly",    rank = 1, tier = 112, label = "Deadly Poison" },
    [2893]  = { family = "deadly",    rank = 2, tier = 122, label = "Deadly Poison II" },
    [8984]  = { family = "deadly",    rank = 3, tier = 132, label = "Deadly Poison III" },
    [8985]  = { family = "deadly",    rank = 4, tier = 142, label = "Deadly Poison IV" },
    [20844] = { family = "deadly",    rank = 5, tier = 152, label = "Deadly Poison V" },
    -- Wound Poison I-IV
    [10918] = { family = "wound",     rank = 1, tier = 104, label = "Wound Poison" },
    [10920] = { family = "wound",     rank = 2, tier = 114, label = "Wound Poison II" },
    [10921] = { family = "wound",     rank = 3, tier = 124, label = "Wound Poison III" },
    [10922] = { family = "wound",     rank = 4, tier = 134, label = "Wound Poison IV" },
    -- Crippling Poison I-II
    [3775]  = { family = "crippling", rank = 1, tier = 95,  label = "Crippling Poison" },
    [3776]  = { family = "crippling", rank = 2, tier = 105, label = "Crippling Poison II" },
    -- Mind-numbing Poison I-III
    [5237]  = { family = "mind",      rank = 1, tier = 92,  label = "Mind-numbing Poison" },
    [6951]  = { family = "mind",      rank = 2, tier = 102, label = "Mind-numbing Poison II" },
    [9186]  = { family = "mind",      rank = 3, tier = 112, label = "Mind-numbing Poison III" },
}

-- Known Classic/Forever lockboxes & junkboxes (fallback when C_TooltipInfo is unavailable).
local KNOWN_LOCKBOX_IDS = {
    [4632] = true, [4633] = true, [4634] = true, [4636] = true, [4637] = true,
    [4638] = true, [5758] = true, [5759] = true, [5760] = true,
    [16882] = true, [16883] = true, [16884] = true, [16885] = true,
}

local rogueModule = {
    id = "ROGUE",
    displayName = L.MODULE_ROGUE_NAME,
    -- Suppresses the generic Core/WeaponEnhancement button (except when a Fishing Pole is equipped)
    -- because Rogue manages separate Main-Hand and Off-Hand poisons/stones with charge tracking.
    handlesWeaponEnhancements = true,

    spells = {
        stealth = {
            { rank = 1, spellID = 1784 },
            { rank = 2, spellID = 1785 },
            { rank = 3, spellID = 1786 },
            { rank = 4, spellID = 1787 },
        },
        vanish = {
            { rank = 1, spellID = 1856 },
            { rank = 2, spellID = 1857 },
        },
        blind = {
            { rank = 1, spellID = BLIND_SPELL_ID },
        },
        pickLock = {
            { rank = 1, spellID = PICK_LOCK_SPELL_ID },
        },
        disarmTrap = {
            { rank = 1, spellID = DISARM_TRAP_SPELL_ID },
        },
        poisons = {
            { rank = 1, spellID = POISONS_PROF_SPELL_ID },
        },
    },
}

local state = {
    isDualWield = false,
    knowsPoisons = false,
    knowsVanish = false,
    knowsBlind = false,
    knowsPickLock = false,
    knowsDisarmTrap = false,
    mh = { active = false, remaining = 0, expirationTime = 0, duration = 1800, charges = 0, enchantID = 0, iconID = nil },
    oh = { active = false, remaining = 0, expirationTime = 0, duration = 1800, charges = 0, enchantID = 0, iconID = nil },
    bagPoisons = {},
    selectedMH = nil, -- { itemID, name, iconID, count, kind, family, isPinned }
    selectedOH = nil,
    stealth = {
        best = nil,
        active = false,
        castable = true,
    },
    pickLock = {
        thievesTools = 0,
        lockboxes = {}, -- list of { bag, slot, itemID, name, iconID }
    },
    ammo = nil,
}

local tradePickLockBtn = nil
local tradeHooked = false

local function GetConfig(core)
    if not (core and core.db and core.db.moduleConfig) then
        return nil
    end
    if type(core.db.moduleConfig.ROGUE) ~= "table" then
        core.db.moduleConfig.ROGUE = {}
    end
    local cfg = core.db.moduleConfig.ROGUE
    if cfg.mhPoisonID ~= nil and (type(cfg.mhPoisonID) ~= "number" or cfg.mhPoisonID <= 0) then
        cfg.mhPoisonID = nil
    end
    if cfg.ohPoisonID ~= nil and (type(cfg.ohPoisonID) ~= "number" or cfg.ohPoisonID <= 0) then
        cfg.ohPoisonID = nil
    end
    if type(cfg.lowChargeThreshold) ~= "number" or cfg.lowChargeThreshold < 0 then
        cfg.lowChargeThreshold = 15
    end
    if cfg.trackPoisonsInSupplies == nil then
        cfg.trackPoisonsInSupplies = true
    end
    if cfg.showStealthButton == nil then
        cfg.showStealthButton = true
    end
    if cfg.showPickLockButton == nil then
        cfg.showPickLockButton = true
    end
    if cfg.showTradePickLock == nil then
        cfg.showTradePickLock = true
    end
    return cfg
end

local function IsSecretSafe(core, val)
    return (core and core.IsSecret and core.IsSecret(val)) and true or false
end

-- Reads temporary weapon enchant (poison / stone / oil) including charges for slot 16 (MH) or 17 (OH).
-- Empirically verified 100% plain both out of and in combat in WoW Forever 1.60.1 (Build 71619).
local function ReadWeaponEnchantSlot(core, invSlot)
    local result = {
        active = false,
        remaining = 0,
        expirationTime = 0,
        duration = 1800,
        charges = 0,
        enchantID = 0,
        iconID = nil,
    }
    local now = (type(GetTime) == "function") and GetTime() or 0
    local cSlot = (invSlot == INVSLOT_OH) and 1 or 0

    local hasDetailedList = false
    if C_Item and type(C_Item.GetWeaponEnchantInfo) == "function" then
        local okL, list = pcall(C_Item.GetWeaponEnchantInfo, cSlot)
        if okL and type(list) == "table" and #list > 0 then
            hasDetailedList = true
            for i = 1, #list do
                local e = list[i]
                if type(e) == "table" and e.hasEnchant and e.type ~= 3 and not IsSecretSafe(core, e.hasEnchant) then
                    result.active = true
                    if type(e.enchantID) == "number" and not IsSecretSafe(core, e.enchantID) then
                        result.enchantID = e.enchantID
                    end
                    if type(e.enchantIconID) == "number" and e.enchantIconID > 0 and not IsSecretSafe(core, e.enchantIconID) then
                        result.iconID = e.enchantIconID
                    end
                    if type(e.charges) == "number" and e.charges > 0 and not IsSecretSafe(core, e.charges) then
                        result.charges = e.charges
                    end
                    if type(e.expiration) == "number" and e.expiration > 0 and not IsSecretSafe(core, e.expiration) then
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

    if C_PaperDollInfo and type(C_PaperDollInfo.GetTemporaryEnchantmentInfo) == "function" then
        local ok, info = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, invSlot)
        if ok and type(info) == "table" and type(info.enchantID) == "number" and info.enchantID > 0
            and not IsSecretSafe(core, info.enchantID)
        then
            local matches = (not hasDetailedList)
                or (result.active and (result.enchantID == 0 or result.enchantID == info.enchantID))
            if matches then
                result.active = true
                result.enchantID = info.enchantID
                if type(info.remainingTimeMs) == "number" and info.remainingTimeMs > 0 and not IsSecretSafe(core, info.remainingTimeMs) then
                    local remSec = math.max(0, info.remainingTimeMs / 1000)
                    result.remaining = remSec
                    result.expirationTime = now + remSec
                    result.duration = (remSec > 1800) and 3600 or 1800
                end
                if type(info.chargesRemaining) == "number" and info.chargesRemaining > 0 and not IsSecretSafe(core, info.chargesRemaining) then
                    result.charges = info.chargesRemaining
                end
            end
        end
    end

    if ((not hasDetailedList and not result.active) or (result.active and result.remaining <= 0))
        and type(GetWeaponEnchantInfo) == "function"
    then
        local ok, hasMH, mhExp, mhChg, mhId, hasOH, ohExp, ohChg, ohId = pcall(GetWeaponEnchantInfo)
        if ok then
            local has = (invSlot == INVSLOT_OH) and hasOH or hasMH
            local expMs = (invSlot == INVSLOT_OH) and ohExp or mhExp
            local chg = (invSlot == INVSLOT_OH) and ohChg or mhChg
            local eid = (invSlot == INVSLOT_OH) and ohId or mhId
            if has and not IsSecretSafe(core, has) then
                local eidNum = (type(eid) == "number" and not IsSecretSafe(core, eid)) and eid or 0
                local matches = (not hasDetailedList)
                    or (result.active and (result.enchantID == 0 or result.enchantID == eidNum))
                if matches then
                    result.active = true
                    if eidNum > 0 then
                        result.enchantID = eidNum
                    end
                    if type(expMs) == "number" and expMs > 0 and not IsSecretSafe(core, expMs) then
                        local remSec = math.max(0, expMs / 1000)
                        result.remaining = remSec
                        result.expirationTime = now + remSec
                        result.duration = (remSec > 1800) and 3600 or 1800
                    end
                    if type(chg) == "number" and chg > 0 and not IsSecretSafe(core, chg) and result.charges <= 0 then
                        result.charges = chg
                    end
                end
            end
        end
    end

    return result
end

-- Scans bags for Rogue poisons plus compatible sharpening/weightstones & oils (excludes fishing lures).
local function ScanBagPoisonsAndStones(core)
    local byId = {}
    local list = {}

    if C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerItemInfo) == "function"
    then
        local maxBag = NUM_BAG_SLOTS or 4
        for bag = 0, maxBag do
            local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
            if okS and type(numSlots) == "number" and numSlots > 0 then
                for slot = 1, numSlots do
                    local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                    if okI and type(info) == "table" and type(info.itemID) == "number" then
                        local id = info.itemID
                        local pDef = KNOWN_POISONS[id]
                        if pDef then
                            local entry = byId[id]
                            if not entry then
                                local meta = core.ReagentManager and core.ReagentManager.GetItemMeta
                                    and core.ReagentManager.GetItemMeta(id, pDef.label, 20)
                                    or { name = pDef.label, iconID = DEFAULT_POISON_MH_ICON, stackSize = 20 }
                                entry = {
                                    itemID = id,
                                    name = meta.name,
                                    iconID = meta.iconID or DEFAULT_POISON_MH_ICON,
                                    kind = "poison",
                                    family = pDef.family,
                                    rank = pDef.rank,
                                    tier = pDef.tier,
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
    end

    -- Also include sharpening/weightstones & oils (e.g. MH stone + OH poison in raids), skipping fishing lures.
    if core.WeaponEnhancement and type(core.WeaponEnhancement.ScanBagEnhancements) == "function" then
        local enhList = core.WeaponEnhancement.ScanBagEnhancements()
        for i = 1, #enhList do
            local e = enhList[i]
            if e and e.kind ~= "lure" and not byId[e.itemID] then
                local entry = {
                    itemID = e.itemID,
                    name = e.name,
                    iconID = e.iconID,
                    kind = e.kind or "other",
                    family = e.kind or "other",
                    rank = 0,
                    tier = e.tier or 20,
                    count = e.count or 0,
                }
                byId[e.itemID] = entry
                list[#list + 1] = entry
            end
        end
    end

    table.sort(list, function(a, b)
        local aPoison = (a.kind == "poison") and 1 or 0
        local bPoison = (b.kind == "poison") and 1 or 0
        if aPoison ~= bPoison then
            return aPoison > bPoison
        end
        if a.tier ~= b.tier then
            return a.tier > b.tier
        end
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.itemID > b.itemID
    end)

    return list, byId
end

local function ScorePoisonCandidate(item, hand, mhFamily)
    if item.kind == "poison" then
        if hand == "OH" then
            -- Prefer Deadly Poison on Off-Hand when Main-Hand already uses Instant (classic Rogue pairing).
            if item.family == "deadly" then
                return (mhFamily == "instant") and (700 + item.tier) or (620 + item.tier)
            elseif item.family == "instant" then
                return 640 + item.tier
            elseif item.family == "wound" then
                return 540 + item.tier
            elseif item.family == "crippling" then
                return 480 + item.tier
            elseif item.family == "mind" then
                return 460 + item.tier
            end
            return 400 + item.tier
        else
            -- Main-Hand prefers Instant > Deadly > Wound > Crippling > Mind-numbing.
            if item.family == "instant" then
                return 700 + item.tier
            elseif item.family == "deadly" then
                return 620 + item.tier
            elseif item.family == "wound" then
                return 540 + item.tier
            elseif item.family == "crippling" then
                return 480 + item.tier
            elseif item.family == "mind" then
                return 460 + item.tier
            end
            return 400 + item.tier
        end
    end
    if item.kind == "blade" or item.kind == "blunt" then
        return 250 + (item.tier or 0)
    end
    if item.kind == "oil" then
        return 180 + (item.tier or 0)
    end
    return 100 + (item.tier or 0)
end

local function ResolveHandSelection(core, hand, pinnedID, bagList, bagById, mhFamily)
    if type(pinnedID) == "number" and pinnedID > 0 then
        local inBag = bagById[pinnedID]
        if inBag then
            return {
                itemID = inBag.itemID,
                name = inBag.name,
                iconID = inBag.iconID,
                count = inBag.count or 0,
                kind = inBag.kind,
                family = inBag.family,
                isPinned = true,
            }
        end
        local pDef = KNOWN_POISONS[pinnedID]
        local fallbackIcon = (hand == "OH") and DEFAULT_POISON_OH_ICON or DEFAULT_POISON_MH_ICON
        local meta = core.ReagentManager and core.ReagentManager.GetItemMeta
            and core.ReagentManager.GetItemMeta(pinnedID, pDef and pDef.label, 20)
            or { name = (pDef and pDef.label) or tostring(pinnedID), iconID = fallbackIcon }
        return {
            itemID = pinnedID,
            name = meta.name,
            iconID = meta.iconID or fallbackIcon,
            count = 0,
            kind = pDef and "poison" or "other",
            family = pDef and pDef.family or "other",
            isPinned = true,
        }
    end

    local best, bestScore = nil, -1
    for i = 1, #bagList do
        local sc = ScorePoisonCandidate(bagList[i], hand, mhFamily)
        if sc > bestScore then
            bestScore = sc
            best = bagList[i]
        end
    end
    if best then
        return {
            itemID = best.itemID,
            name = best.name,
            iconID = best.iconID,
            count = best.count or 0,
            kind = best.kind,
            family = best.family,
            isPinned = false,
        }
    end
    return nil
end

local function RefreshStealthState(core)
    local best = core.SpellUtil and core.SpellUtil.GetHighestKnownSpell
        and core.SpellUtil.GetHighestKnownSpell(rogueModule.spells.stealth) or nil
    state.stealth.best = best

    local active = false
    local castable = true

    if type(IsStealthed) == "function" then
        local ok, val = pcall(IsStealthed)
        if ok and val and not IsSecretSafe(core, val) then
            active = true
        end
    end

    if type(GetShapeshiftForm) == "function" and type(GetShapeshiftFormInfo) == "function" then
        local okIdx, idx = pcall(GetShapeshiftForm)
        if okIdx and type(idx) == "number" and not IsSecretSafe(core, idx) then
            if idx > 0 then
                local okI, _, isActive, isCastable = pcall(GetShapeshiftFormInfo, idx)
                if okI then
                    if isActive and not IsSecretSafe(core, isActive) then
                        active = true
                    end
                    if type(isCastable) == "boolean" and not IsSecretSafe(core, isCastable) then
                        castable = isCastable
                    end
                end
            else
                local okI, _, _, isCastable = pcall(GetShapeshiftFormInfo, 1)
                if okI and type(isCastable) == "boolean" and not IsSecretSafe(core, isCastable) then
                    castable = isCastable
                end
            end
        end
    end

    state.stealth.active = active
    state.stealth.castable = castable
end

local function RefreshWeaponStates(core)
    local isDW = false
    if C_PaperDollInfo and type(C_PaperDollInfo.OffhandHasWeapon) == "function" then
        local okW, val = pcall(C_PaperDollInfo.OffhandHasWeapon)
        if okW and val and not IsSecretSafe(core, val) then
            isDW = true
        end
    end
    state.isDualWield = isDW
    state.mh = ReadWeaponEnchantSlot(core, INVSLOT_MH)
    state.oh = isDW and ReadWeaponEnchantSlot(core, INVSLOT_OH)
        or { active = false, remaining = 0, expirationTime = 0, duration = 1800, charges = 0, enchantID = 0, iconID = nil }
end

local function IsBagSlotLockedBox(core, bag, slot, itemID)
    if C_TooltipInfo and type(C_TooltipInfo.GetBagItem) == "function" then
        local okTip, tip = pcall(C_TooltipInfo.GetBagItem, bag, slot)
        if okTip and type(tip) == "table" and type(tip.lines) == "table" then
            local lockedText = _G.LOCKED
            for i = 1, #tip.lines do
                local txt = tip.lines[i] and tip.lines[i].leftText
                if type(txt) == "string" and not IsSecretSafe(core, txt) then
                    if lockedText and txt == lockedText then
                        return true
                    end
                    local lower = string.lower(txt)
                    if lower == "locked" or lower == "verschlossen" then
                        return true
                    end
                end
            end
            -- Tooltip was readable and had no Locked line -> already unlocked or not a lockbox.
            return false
        end
    end
    return KNOWN_LOCKBOX_IDS[itemID] == true
end

local function ScanBagLockboxes(core)
    local boxes = {}
    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerItemInfo) == "function")
    then
        return boxes
    end

    local maxBag = NUM_BAG_SLOTS or 4
    for bag = 0, maxBag do
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and type(info) == "table" and type(info.itemID) == "number" then
                    local id = info.itemID
                    local checkCandidate = KNOWN_LOCKBOX_IDS[id]
                    if not checkCandidate and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
                        local okInst, _, _, _, _, _, cId, scId = pcall(C_Item.GetItemInfoInstant, id)
                        if okInst and cId == 15 and scId == 0 then
                            checkCandidate = true
                        end
                    end
                    if checkCandidate and IsBagSlotLockedBox(core, bag, slot, id) then
                        local meta = core.ReagentManager and core.ReagentManager.GetItemMeta
                            and core.ReagentManager.GetItemMeta(id, nil, 1)
                            or { name = tostring(id), iconID = 134344 }
                        boxes[#boxes + 1] = {
                            bag = bag,
                            slot = slot,
                            itemID = id,
                            name = meta.name,
                            iconID = meta.iconID or 134344,
                        }
                    end
                end
            end
        end
    end

    return boxes
end

local function GetSpellNameByID(core, spellID, fallback)
    if core and core.SpellUtil and type(core.SpellUtil.GetSpellMeta) == "function" then
        local meta = core.SpellUtil.GetSpellMeta(spellID)
        if meta and type(meta.name) == "string" and meta.name ~= "" then
            return meta.name
        end
    end
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
            return info.name
        end
    end
    return fallback or tostring(spellID)
end

local function GetPickLockSpellName(core)
    return GetSpellNameByID(core, PICK_LOCK_SPELL_ID, "Pick Lock")
end

-- =============================================================================
-- TradeFrame Slot 7 ("Will not be traded") 1-Click Pick Lock Button
-- =============================================================================

local function UpdateTradePickLockButton(core)
    core = core or ns
    if core.IsInCombat and core.IsInCombat() then
        return
    end
    local cfg = GetConfig(core)
    if not (TradeFrame and TradeFrame.IsShown and TradeFrame:IsShown()) then
        if tradePickLockBtn then
            tradePickLockBtn:Hide()
        end
        return
    end
    if not (cfg and cfg.showTradePickLock ~= false and state.knowsPickLock) then
        if tradePickLockBtn then
            tradePickLockBtn:Hide()
        end
        return
    end

    local slot7Name = nil
    if type(GetTradeTargetItemInfo) == "function" then
        local ok, itemName = pcall(GetTradeTargetItemInfo, 7)
        if ok and type(itemName) == "string" and itemName ~= "" and not IsSecretSafe(core, itemName) then
            slot7Name = itemName
        end
    end

    if not slot7Name then
        if tradePickLockBtn then
            tradePickLockBtn:Hide()
        end
        return
    end

    if not tradePickLockBtn then
        local btn = CreateFrame("Button", "MajordomoTradePickLockBtn", TradeFrame, "UIPanelButtonTemplate,SecureActionButtonTemplate")
        btn:SetSize(130, 22)
        btn:SetPoint("TOPLEFT", TradeFrame, "BOTTOMLEFT", 4, -2)
        btn:RegisterForClicks("AnyDown", "AnyUp")
        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.ROGUE_TRADE_PICKLOCK_TITLE)
            if self.slot7ItemName then
                GameTooltip:AddLine(self.slot7ItemName, 0.90, 0.94, 1.0)
            end
            if state.pickLock.thievesTools <= 0 then
                GameTooltip:AddLine(L.ROGUE_NO_THIEVES_TOOLS, 0.95, 0.35, 0.35)
            else
                GameTooltip:AddLine(L.ROGUE_TRADE_PICKLOCK_TIP, 0.60, 0.90, 0.65)
            end
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        tradePickLockBtn = btn
    end

    local spellName = GetPickLockSpellName(core)
    tradePickLockBtn.slot7ItemName = slot7Name
    tradePickLockBtn:SetAttribute("type", "macro")
    tradePickLockBtn:SetAttribute("macrotext", string.format("/cast %s\n/click TradeRecipientItem7ItemButton", spellName))
    tradePickLockBtn:SetText(L.ROGUE_BTN_TRADE_PICKLOCK)
    tradePickLockBtn:Show()
end

local function InitTradePickLockHook(core)
    if tradeHooked or type(CreateFrame) ~= "function" then
        return
    end
    tradeHooked = true
    local f = CreateFrame("Frame")
    f:RegisterEvent("TRADE_SHOW")
    f:RegisterEvent("TRADE_TARGET_ITEM_CHANGED")
    f:RegisterEvent("TRADE_CLOSED")
    f:SetScript("OnEvent", function(_, event)
        if event == "TRADE_CLOSED" then
            if tradePickLockBtn and not (core.IsInCombat and core.IsInCombat()) then
                tradePickLockBtn:Hide()
            end
            return
        end
        UpdateTradePickLockButton(core)
    end)
end

-- =============================================================================
-- Module Lifecycle & State Refresh
-- =============================================================================

function rogueModule.OnInitialize(core)
    GetConfig(core)
    InitTradePickLockHook(core)
end

function rogueModule.RefreshState(core)
    local cfg = GetConfig(core)
    local inCombat = core.IsInCombat and core.IsInCombat()
    local isKnown = core.SpellUtil and core.SpellUtil.IsSpellKnownSafe

    -- 1. Live combat-safe checks (Stealth, Weapons, Poisons & Charges)
    RefreshStealthState(core)
    RefreshWeaponStates(core)

    -- 2. Ammo & Thrown durability
    if core.AmmoTracker and type(core.AmmoTracker.GetPrimaryStatus) == "function" then
        state.ammo = core.AmmoTracker.GetPrimaryStatus()
    else
        state.ammo = nil
    end

    -- 3. Known utility & reagent spells
    state.knowsPoisons = (isKnown and isKnown(POISONS_PROF_SPELL_ID)) and true or false
    state.knowsVanish = (core.SpellUtil and core.SpellUtil.GetHighestKnownSpell
        and core.SpellUtil.GetHighestKnownSpell(rogueModule.spells.vanish) ~= nil) and true or false
    state.knowsBlind = (isKnown and isKnown(BLIND_SPELL_ID)) and true or false
    state.knowsPickLock = (isKnown and isKnown(PICK_LOCK_SPELL_ID)) and true or false
    state.knowsDisarmTrap = (isKnown and isKnown(DISARM_TRAP_SPELL_ID)) and true or false

    -- 4. Bag poisons, lockboxes & thieves' tools (out of combat)
    if not inCombat then
        local bagList, bagById = ScanBagPoisonsAndStones(core)
        state.bagPoisons = bagList
        local mhSel = ResolveHandSelection(core, "MH", cfg and cfg.mhPoisonID, bagList, bagById, nil)
        local ohSel = ResolveHandSelection(core, "OH", cfg and cfg.ohPoisonID, bagList, bagById, mhSel and mhSel.family or nil)
        state.selectedMH = mhSel
        state.selectedOH = ohSel

        state.pickLock.thievesTools = (core.SpellUtil and core.SpellUtil.CountItemSafe
            and core.SpellUtil.CountItemSafe(THIEVES_TOOLS_ID)) or 0
        if state.knowsPickLock then
            state.pickLock.lockboxes = ScanBagLockboxes(core)
        else
            state.pickLock.lockboxes = {}
        end

        UpdateTradePickLockButton(core)
    end
end

function rogueModule.OnCombatStateChange(core, event)
    if event == "UPDATE_SHAPESHIFT_FORM" or event == "UPDATE_STEALTH" then
        RefreshStealthState(core)
        return true
    elseif event == "UNIT_INVENTORY_CHANGED" then
        RefreshWeaponStates(core)
        return true
    end
    return false
end

-- =============================================================================
-- Supplies / ReagentManager Integration
-- =============================================================================

function rogueModule.GetReagentSpecs(core)
    local cfg = GetConfig(core)
    local specs = {}
    local seen = {}

    local function AddSpec(spec)
        if spec and type(spec.itemID) == "number" and not seen[spec.itemID] then
            seen[spec.itemID] = true
            specs[#specs + 1] = spec
        end
    end

    if state.knowsVanish then
        AddSpec({
            itemID = FLASH_POWDER_ID,
            label = L.REAGENT_NAME_FLASH_POWDER,
            stackSize = 20,
            defaultLow = 5,
            defaultTarget = 20,
            learned = true,
            spellIDs = { 1856, 1857 },
        })
    end

    if state.knowsBlind then
        AddSpec({
            itemID = BLINDING_POWDER_ID,
            label = L.REAGENT_NAME_BLINDING_POWDER,
            stackSize = 20,
            defaultLow = 5,
            defaultTarget = 20,
            learned = true,
            spellIDs = { BLIND_SPELL_ID },
        })
    end

    if state.knowsPickLock or state.knowsDisarmTrap then
        AddSpec({
            itemID = THIEVES_TOOLS_ID,
            label = L.REAGENT_NAME_THIEVES_TOOLS,
            stackSize = 1,
            defaultLow = 1,
            defaultTarget = 1,
            learned = true,
        })
    end

    if (not cfg) or (cfg.trackPoisonsInSupplies ~= false) then
        local function TrackHand(sel)
            if sel and type(sel.itemID) == "number" and (sel.isPinned or KNOWN_POISONS[sel.itemID] or sel.kind == "blade" or sel.kind == "blunt") then
                AddSpec({
                    itemID = sel.itemID,
                    label = sel.name,
                    stackSize = 20,
                    defaultLow = 5,
                    defaultTarget = 20,
                    learned = true,
                    source = "weapon",
                })
            end
        end
        TrackHand(state.selectedMH)
        if state.isDualWield or (cfg and cfg.ohPoisonID) then
            TrackHand(state.selectedOH)
        end
    end

    return specs
end

-- =============================================================================
-- Hand Poison Evaluation Helpers
-- =============================================================================

local function EvaluatePoisonHand(core, hand)
    local cfg = GetConfig(core)
    local C = core.ActionUtil.COLORS
    local ench = (hand == "OH") and state.oh or state.mh
    local sel = (hand == "OH") and state.selectedOH or state.selectedMH
    local threshold = (core.db and core.db.buffRefreshThreshold) or 300
    local lowCharges = (cfg and cfg.lowChargeThreshold) or 15
    local slotLabel = (hand == "OH") and L.WARRIOR_SLOT_OH or L.WARRIOR_SLOT_MH

    local hasLowCharges = ench.active and lowCharges > 0 and ench.charges > 0 and ench.charges <= lowCharges
    local isExpiring = ench.active and ench.remaining > 0 and ench.remaining <= threshold
    local isOk = ench.active and (not isExpiring) and (not hasLowCharges)

    local borderState, statusText, statusColor = "normal", L.ROGUE_POISON_NONE, C.muted
    local timer = nil

    local function FormatActiveStr()
        local timeStr = (ench.remaining > 0) and core.FormatDuration(ench.remaining) or nil
        local chgStr = (ench.charges > 0) and string.format("%dx", ench.charges) or nil
        if timeStr and chgStr then
            return timeStr .. " · " .. chgStr
        elseif timeStr then
            return string.format(L.LABEL_ACTIVE_TIME, timeStr)
        elseif chgStr then
            return chgStr
        end
        return L.LABEL_ACTIVE
    end

    if isOk then
        borderState = "ok"
        statusColor = C.ok
        statusText = FormatActiveStr()
        if ench.expirationTime > 0 then
            timer = { expirationTime = ench.expirationTime, duration = ench.duration or 1800, keepBadge = true }
        end
    elseif ench.active then
        borderState = "warn"
        statusColor = C.warn
        statusText = hasLowCharges and string.format(L.ROGUE_POISON_LOW_CHARGES, ench.charges) or FormatActiveStr()
        if ench.expirationTime > 0 then
            timer = { expirationTime = ench.expirationTime, duration = ench.duration or 1800, keepBadge = true }
        end
    elseif sel and sel.count > 0 then
        borderState = "warn"
        statusColor = C.warn
        statusText = L.LABEL_MISSING
    elseif sel then
        borderState = "alert"
        statusColor = C.alert
        statusText = L.ROGUE_POISON_OUT
    elseif state.knowsPoisons then
        borderState = "warn"
        statusColor = C.warn
        statusText = L.ROGUE_POISON_NONE
    end

    return {
        ench = ench,
        sel = sel,
        slotLabel = slotLabel,
        isOk = isOk,
        isExpiring = isExpiring,
        hasLowCharges = hasLowCharges,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        timer = timer,
    }
end

-- =============================================================================
-- Ready Check & Summary Status
-- =============================================================================

function rogueModule.GetReadyCheckIssues(core)
    local issues = {}
    local isHidden = (core.UI and core.UI.IsActionHidden) or nil

    local mhHasPoisonContext = state.knowsPoisons or (state.selectedMH ~= nil) or state.mh.active or (#state.bagPoisons > 0)
    if mhHasPoisonContext and not (isHidden and isHidden("ROGUE", "poisonMH")) then
        local mhEv = EvaluatePoisonHand(core, "MH")
        if mhEv.borderState == "alert" or mhEv.borderState == "warn" then
            issues[#issues + 1] = {
                key = "action:poisonMH",
                text = string.format("%s: %s", L.LABEL_ROGUE_POISON_MH, mhEv.statusText),
                severity = (mhEv.borderState == "alert") and "alert" or "warn",
                iconID = (mhEv.sel and mhEv.sel.iconID) or mhEv.ench.iconID or DEFAULT_POISON_MH_ICON,
            }
        end
    end

    local ohRelevant = state.isDualWield and (state.knowsPoisons or (state.selectedOH ~= nil) or state.oh.active or (#state.bagPoisons > 0))
    if ohRelevant and not (isHidden and isHidden("ROGUE", "poisonOH")) then
        local ohEv = EvaluatePoisonHand(core, "OH")
        if ohEv.borderState == "alert" or ohEv.borderState == "warn" then
            issues[#issues + 1] = {
                key = "action:poisonOH",
                text = string.format("%s: %s", L.LABEL_ROGUE_POISON_OH, ohEv.statusText),
                severity = (ohEv.borderState == "alert") and "alert" or "warn",
                iconID = (ohEv.sel and ohEv.sel.iconID) or ohEv.ench.iconID or DEFAULT_POISON_OH_ICON,
            }
        end
    end

    if state.knowsPickLock and state.pickLock.thievesTools <= 0 and not (isHidden and isHidden("ROGUE", "picklock")) then
        issues[#issues + 1] = {
            key = "action:picklock",
            text = L.ROGUE_NO_THIEVES_TOOLS,
            severity = "warn",
            iconID = THIEVES_TOOLS_ICON,
        }
    end

    return issues
end

function rogueModule.GetSummaryStatus(core)
    local C = core.ActionUtil.COLORS

    local mhContext = state.knowsPoisons or (state.selectedMH ~= nil) or state.mh.active
    if mhContext then
        local mhEv = EvaluatePoisonHand(core, "MH")
        if not state.mh.active then
            return { text = L.ROGUE_SUMMARY_MH_MISSING, color = (mhEv.borderState == "alert") and C.summaryAlert or C.warn }
        elseif mhEv.hasLowCharges then
            return { text = string.format(L.ROGUE_SUMMARY_MH_CHARGES, state.mh.charges), color = C.warn }
        elseif mhEv.isExpiring then
            return {
                text = string.format(L.ROGUE_SUMMARY_MH_EXPIRING, core.FormatDuration(state.mh.remaining)),
                color = C.warn,
                timer = (state.mh.expirationTime > 0) and {
                    expirationTime = state.mh.expirationTime,
                    prefix = "MH: ",
                } or nil,
            }
        end
    end

    if state.isDualWield and (state.knowsPoisons or (state.selectedOH ~= nil) or state.oh.active) then
        local ohEv = EvaluatePoisonHand(core, "OH")
        if not state.oh.active then
            return { text = L.ROGUE_SUMMARY_OH_MISSING, color = (ohEv.borderState == "alert") and C.summaryAlert or C.warn }
        elseif ohEv.hasLowCharges then
            return { text = string.format(L.ROGUE_SUMMARY_OH_CHARGES, state.oh.charges), color = C.warn }
        elseif ohEv.isExpiring then
            return {
                text = string.format(L.ROGUE_SUMMARY_OH_EXPIRING, core.FormatDuration(state.oh.remaining)),
                color = C.warn,
                timer = (state.oh.expirationTime > 0) and {
                    expirationTime = state.oh.expirationTime,
                    prefix = "OH: ",
                } or nil,
            }
        end
    end

    if state.ammo and (state.ammo.state == "empty" or state.ammo.state == "low") then
        if state.ammo.kind == "thrown" then
            return {
                text = (state.ammo.state == "empty") and L.THROWN_BROKEN
                    or string.format(L.THROWN_DURABILITY_LOW, state.ammo.count, state.ammo.maxCount or 0),
                color = (state.ammo.state == "empty") and C.summaryAlert or C.warn,
            }
        end
        return {
            text = (state.ammo.state == "empty") and L.WARRIOR_AMMO_EMPTY
                or string.format(L.WARRIOR_AMMO_LOW, state.ammo.count),
            color = (state.ammo.state == "empty") and C.summaryAlert or C.warn,
        }
    end

    if core.ReagentManager and core.ReagentManager.GetSummaryAlert then
        local alert = core.ReagentManager.GetSummaryAlert()
        if alert then
            return alert
        end
    end

    if state.knowsPickLock and #state.pickLock.lockboxes > 0 then
        return {
            text = string.format(L.ROGUE_LOCKBOXES_READY, #state.pickLock.lockboxes),
            color = C.warn,
        }
    end

    return { text = L.LABEL_READY, color = C.ok }
end

-- =============================================================================
-- Action Button Descriptors
-- =============================================================================

local function BuildPoisonDescriptor(core, hand)
    local cfg = GetConfig(core)
    local C = core.ActionUtil.COLORS
    local isOH = (hand == "OH")
    local invSlot = isOH and INVSLOT_OH or INVSLOT_MH
    local defaultIcon = isOH and DEFAULT_POISON_OH_ICON or DEFAULT_POISON_MH_ICON
    local ev = EvaluatePoisonHand(core, hand)
    local sel = ev.sel
    local ench = ev.ench

    local hasContext = state.knowsPoisons or (sel ~= nil) or ench.active or (#state.bagPoisons > 0)
    local visible = hasContext and ((not isOH) or state.isDualWield or (cfg and cfg.ohPoisonID ~= nil) or ench.active)

    local options = {}
    for i = 1, #state.bagPoisons do
        local p = state.bagPoisons[i]
        options[#options + 1] = {
            key = "poison_" .. hand .. "_" .. tostring(p.itemID),
            itemID = p.itemID,
            targetSlot = invSlot,
            iconTexture = p.iconID,
            label = string.format("%s (%d)", p.name, p.count),
            badge = tostring(p.count),
            selected = (sel and sel.itemID == p.itemID) and true or false,
            poisonItemID = p.itemID,
            hand = hand,
        }
    end
    local pinnedID = cfg and (isOH and cfg.ohPoisonID or cfg.mhPoisonID) or nil
    if pinnedID then
        options[#options + 1] = {
            key = "poison_" .. hand .. "_auto",
            label = L.BUFF_FOOD_AUTO_SELECT,
            iconTexture = defaultIcon,
            shortLabel = "AUTO",
            selectOnly = true,
            poisonItemID = false,
            hand = hand,
        }
    end
    if state.knowsPoisons then
        options[#options + 1] = {
            key = "poison_" .. hand .. "_craft",
            spellID = POISONS_PROF_SPELL_ID,
            label = L.ROGUE_POISONS_CRAFT,
            shortLabel = "MIX",
            isCraftAction = true,
        }
    end

    local activeIcon = ench.iconID or (sel and sel.iconID) or defaultIcon
    local label = (sel and sel.name) or (isOH and L.LABEL_ROGUE_POISON_OH or L.LABEL_ROGUE_POISON_MH)
    local badge = ""
    local badgeColor = nil
    if sel then
        badge = tostring(sel.count)
        if sel.count <= 0 then
            badgeColor = C.alert
        end
    end

    return {
        key = isOH and "poisonOH" or "poisonMH",
        globalName = isOH and "MajordomoBtnRoguePoisonOH" or "MajordomoBtnRoguePoisonMH",
        section = "buffs",
        sectionTitle = L.SECTION_ROGUE_POISONS,
        label = label,
        actionType = "item",
        itemID = (sel and sel.count > 0) and sel.itemID or nil,
        targetSlot = invSlot,
        iconTexture = activeIcon,
        visible = visible,
        borderState = ev.borderState,
        statusText = ev.statusText,
        statusColor = ev.statusColor,
        badge = badge,
        badgeColor = badgeColor,
        topBadge = isOH and "OH" or "MH",
        timer = ev.timer,
        options = (#options > 0) and options or nil,
        menuTitle = isOH and L.MENU_ROGUE_POISON_OH or L.MENU_ROGUE_POISON_MH,
        onSelectOption = function(opt)
            if not cfg or opt.isCraftAction then
                return
            end
            local field = (opt.hand == "OH") and "ohPoisonID" or "mhPoisonID"
            if opt.poisonItemID == false then
                cfg[field] = nil
            elseif type(opt.poisonItemID) == "number" then
                cfg[field] = opt.poisonItemID
            end
            core.RequestRefresh("ROGUE_POISON_SELECT")
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s (%s): %s", label, ev.slotLabel, ev.statusText), ev.statusColor[1], ev.statusColor[2], ev.statusColor[3])
            if ench.active and ench.charges > 0 then
                tooltip:AddLine(string.format(L.ROGUE_POISON_TIP_CHARGES, ench.charges), 0.78, 0.88, 1.0)
            end
            if #options > 0 then
                tooltip:AddLine(L.TIP_ROGUE_POISON_RIGHTCLICK, 0.65, 0.78, 0.95)
            end
        end,
    }
end

local function BuildStealthDescriptor(core)
    local cfg = GetConfig(core)
    local C = core.ActionUtil.COLORS
    local st = state.stealth
    local best = st.best
    local visible = ((not cfg) or (cfg.showStealthButton ~= false)) and (best ~= nil)

    local borderState, statusText, statusColor
    if st.active then
        borderState = "ok"
        statusColor = C.ok
        statusText = L.LABEL_ACTIVE
    elseif core.IsInCombat and core.IsInCombat() then
        borderState = "normal"
        statusColor = C.muted
        statusText = L.ROGUE_STEALTH_COMBAT
    elseif best then
        borderState = "normal"
        statusColor = C.muted
        statusText = L.LABEL_READY
    else
        borderState = "normal"
        statusColor = C.muted
        statusText = L.LABEL_NOT_LEARNED
    end

    local stealthName = best and GetSpellNameByID(core, best.spellID, "Stealth") or nil
    local macrotext = stealthName and string.format(
        "/cast [nostealth] %s\n/stopmacro [nostealth]\n/cancelaura [stealth] %s",
        stealthName, stealthName
    ) or nil

    return {
        key = "stealth",
        globalName = "MajordomoBtnRogueStealth",
        section = "utility",
        label = L.LABEL_ROGUE_STEALTH,
        actionType = "macro",
        macrotext = macrotext,
        iconSpellID = (best and best.spellID) or 1784,
        iconTexture = st.active and STEALTH_ICON_ACTIVE or STEALTH_ICON_IDLE,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        topBadge = best and ("R" .. best.rank) or "",
        trackCooldown = true,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_ROGUE_STEALTH, statusText), statusColor[1], statusColor[2], statusColor[3])
        end,
    }
end

local function BuildPickLockDescriptor(core)
    local cfg = GetConfig(core)
    local C = core.ActionUtil.COLORS
    local pl = state.pickLock
    local boxes = pl.lockboxes or {}
    local visible = ((not cfg) or (cfg.showPickLockButton ~= false)) and state.knowsPickLock
    local spellName = GetPickLockSpellName(core)

    local borderState, statusText, statusColor = "normal", L.LABEL_READY, C.ok
    local badge, badgeColor = "", nil
    local actionType = "spell"
    local macrotext = nil
    local firstBox = boxes[1]

    if pl.thievesTools <= 0 then
        borderState = "alert"
        statusColor = C.alert
        statusText = L.ROGUE_NO_THIEVES_TOOLS
        badge = "!"
        badgeColor = C.alert
    elseif #boxes > 0 then
        borderState = "warn"
        statusColor = C.warn
        statusText = string.format(L.ROGUE_LOCKBOXES_READY, #boxes)
        badge = tostring(#boxes)
        badgeColor = C.warn
        actionType = "macro"
        macrotext = string.format("/cast %s\n/use %d %d", spellName, firstBox.bag, firstBox.slot)
    end

    local options = {}
    local maxBoxes = math.min(#boxes, 8)
    for i = 1, maxBoxes do
        local b = boxes[i]
        options[#options + 1] = {
            key = string.format("lockbox_%d_%d", b.bag, b.slot),
            itemID = b.itemID,
            iconTexture = b.iconID,
            macrotext = string.format("/cast %s\n/use %d %d", spellName, b.bag, b.slot),
            label = b.name,
            extraLine = L.ROGUE_TIP_CLICK_UNLOCK_BOX,
            shortLabel = "BOX",
        }
    end
    if #boxes > 0 then
        options[#options + 1] = {
            key = "picklock_free",
            spellID = PICK_LOCK_SPELL_ID,
            label = L.ROGUE_PICKLOCK_FREE,
            shortLabel = "FREE",
        }
    end
    if state.knowsDisarmTrap then
        options[#options + 1] = {
            key = "disarm_trap",
            spellID = DISARM_TRAP_SPELL_ID,
            label = L.ROGUE_DISARM_TRAP,
            shortLabel = "TRAP",
        }
    end

    return {
        key = "picklock",
        globalName = "MajordomoBtnRoguePickLock",
        section = "utility",
        label = L.LABEL_ROGUE_PICKLOCK,
        actionType = actionType,
        spellID = (actionType == "spell") and PICK_LOCK_SPELL_ID or nil,
        macrotext = macrotext,
        iconSpellID = PICK_LOCK_SPELL_ID,
        iconTexture = (firstBox and pl.thievesTools > 0) and firstBox.iconID or PICK_LOCK_ICON,
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        options = (#options > 0) and options or nil,
        menuTitle = L.MENU_ROGUE_PICKLOCK,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", L.LABEL_ROGUE_PICKLOCK, statusText), statusColor[1], statusColor[2], statusColor[3])
            if pl.thievesTools > 0 then
                tooltip:AddLine(string.format("%s: %d", L.REAGENT_NAME_THIEVES_TOOLS, pl.thievesTools), 0.78, 0.88, 1.0)
            end
            if firstBox and pl.thievesTools > 0 then
                tooltip:AddLine(string.format(L.ROGUE_TIP_NEXT_BOX, firstBox.name), 0.60, 0.90, 0.65)
            end
        end,
    }
end

local function BuildAmmoDescriptor(core)
    local C = core.ActionUtil.COLORS
    local ammo = state.ammo
    local visible = (ammo ~= nil)
    local isThrown = (ammo and ammo.kind == "thrown")

    local borderState, statusText, statusColor = "normal", L.LABEL_NONE, C.muted
    local badge, badgeColor = "", nil
    if ammo then
        borderState = ammo.borderState or "normal"
        if isThrown then
            if ammo.state == "empty" then
                statusColor = C.alert
                statusText = L.THROWN_BROKEN
                badgeColor = C.alert
            elseif ammo.state == "low" then
                statusColor = C.warn
                statusText = (ammo.maxCount and ammo.maxCount > 0)
                    and string.format(L.THROWN_DURABILITY_LOW, ammo.count, ammo.maxCount)
                    or string.format(L.WARRIOR_AMMO_LOW, ammo.count)
                badgeColor = C.warn
            else
                statusColor = C.ok
                statusText = (ammo.maxCount and ammo.maxCount > 0)
                    and string.format(L.THROWN_DURABILITY_OK, ammo.count, ammo.maxCount)
                    or L.LABEL_READY
            end
            badge = (ammo.maxCount and ammo.maxCount > 0) and tostring(ammo.count) or ""
        else
            if ammo.state == "empty" then
                statusColor = C.alert
                statusText = L.WARRIOR_AMMO_EMPTY
                badgeColor = C.alert
            elseif ammo.state == "low" then
                statusColor = C.warn
                statusText = string.format(L.WARRIOR_AMMO_LOW, ammo.count)
                badgeColor = C.warn
            else
                statusColor = C.ok
                statusText = string.format(L.WARRIOR_AMMO_OK, ammo.count)
            end
            badge = tostring(ammo.count)
        end
    end

    local options = {}
    if ammo and isThrown and core.AmmoTracker and type(core.AmmoTracker.ScanBagThrown) == "function" then
        local bagThrown = core.AmmoTracker.ScanBagThrown()
        for i = 1, #bagThrown do
            local t = bagThrown[i]
            options[#options + 1] = {
                key = "thrown_" .. tostring(t.itemID),
                itemID = t.itemID,
                iconTexture = t.iconID,
                label = t.name,
                selected = (ammo.itemID == t.itemID),
                selectOnly = true,
                thrownItemID = t.itemID,
            }
        end
    elseif ammo and core.AmmoTracker and type(core.AmmoTracker.ScanBagAmmo) == "function" then
        local bagAmmo = core.AmmoTracker.ScanBagAmmo(ammo.subClassID)
        for i = 1, #bagAmmo do
            local a = bagAmmo[i]
            options[#options + 1] = {
                key = "ammo_" .. tostring(a.itemID),
                itemID = a.itemID,
                iconTexture = a.iconID,
                label = string.format("%s (%d)", a.name, a.count),
                badge = tostring(a.count),
                selected = (ammo.itemID == a.itemID),
                selectOnly = true,
                ammoItemID = a.itemID,
                ammoKind = ammo.kind,
            }
        end
        if ammo.isManualPin then
            options[#options + 1] = {
                key = "ammo_auto",
                label = L.BUFF_FOOD_AUTO_SELECT,
                iconTexture = DEFAULT_AMMO_ICON,
                shortLabel = "AUTO",
                selectOnly = true,
                ammoItemID = false,
                ammoKind = ammo.kind,
            }
        end
    end

    return {
        key = "ammo",
        globalName = "MajordomoBtnRogueAmmo",
        section = "utility",
        label = (ammo and ammo.name) or (isThrown and L.LABEL_THROWN or L.LABEL_AMMO),
        actionType = isThrown and "spell" or "item",
        spellID = isThrown and THROW_SPELL_ID or nil,
        itemID = (not isThrown and ammo and ammo.count > 0) and ammo.itemID or nil,
        iconTexture = (ammo and ammo.iconID) or (isThrown and DEFAULT_THROWN_ICON or DEFAULT_AMMO_ICON),
        visible = visible,
        borderState = borderState,
        statusText = statusText,
        statusColor = statusColor,
        badge = badge,
        badgeColor = badgeColor,
        options = (#options > 0) and options or nil,
        menuTitle = isThrown and L.MENU_THROWN_SELECT or L.MENU_AMMO_SELECT,
        onSelectOption = function(opt)
            if not core.AmmoTracker then
                return
            end
            if type(opt.thrownItemID) == "number" then
                core.AmmoTracker.EquipThrownItem(opt.thrownItemID)
            elseif opt.ammoKind then
                if opt.ammoItemID == false then
                    core.AmmoTracker.SetManualPin(opt.ammoKind, nil)
                elseif type(opt.ammoItemID) == "number" then
                    core.AmmoTracker.SetManualPin(opt.ammoKind, opt.ammoItemID)
                    core.AmmoTracker.EquipAmmoItem(opt.ammoItemID)
                end
            end
        end,
        tooltipBuilder = function(_, tooltip)
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("%s: %s", isThrown and L.LABEL_THROWN or L.LABEL_AMMO, statusText), statusColor[1], statusColor[2], statusColor[3])
            if isThrown then
                tooltip:AddLine(L.TIP_THROWN_REPAIR, 0.65, 0.78, 0.95)
            else
                tooltip:AddLine(L.TIP_AMMO_RIGHTCLICK, 0.65, 0.78, 0.95)
            end
        end,
    }
end

function rogueModule.GetActionDescriptors(core)
    return {
        BuildPoisonDescriptor(core, "MH"),
        BuildPoisonDescriptor(core, "OH"),
        BuildStealthDescriptor(core),
        BuildPickLockDescriptor(core),
        BuildAmmoDescriptor(core),
    }
end

-- =============================================================================
-- Settings Controls & Slash Commands
-- =============================================================================

function rogueModule.GetSettingsControls(core)
    local cfg = GetConfig(core)
    return {
        {
            type = "choice",
            section = L.MODULE_ROGUE_NAME,
            label = L.ROGUE_OPT_CHARGES_LABEL,
            options = {
                { id = "0",  label = L.OFF },
                { id = "10", label = "10" },
                { id = "15", label = "15" },
                { id = "25", label = "25" },
                { id = "40", label = "40" },
            },
            get = function()
                return tostring((cfg and cfg.lowChargeThreshold) or 15)
            end,
            set = function(val)
                if cfg then
                    cfg.lowChargeThreshold = tonumber(val) or 15
                    core.RequestRefresh("ROGUE_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_ROGUE_NAME,
            label = L.ROGUE_OPT_TRACK_POISONS,
            get = function()
                return (not cfg) or (cfg.trackPoisonsInSupplies ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.trackPoisonsInSupplies = checked and true or false
                    core.RequestRefresh("ROGUE_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_ROGUE_NAME,
            label = L.ROGUE_OPT_SHOW_STEALTH,
            get = function()
                return (not cfg) or (cfg.showStealthButton ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.showStealthButton = checked and true or false
                    core.RequestRefresh("ROGUE_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_ROGUE_NAME,
            label = L.ROGUE_OPT_SHOW_PICKLOCK,
            get = function()
                return (not cfg) or (cfg.showPickLockButton ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.showPickLockButton = checked and true or false
                    core.RequestRefresh("ROGUE_SETTINGS")
                end
            end,
        },
        {
            type = "toggle",
            section = L.MODULE_ROGUE_NAME,
            label = L.ROGUE_OPT_TRADE_PICKLOCK,
            get = function()
                return (not cfg) or (cfg.showTradePickLock ~= false)
            end,
            set = function(checked)
                if cfg then
                    cfg.showTradePickLock = checked and true or false
                    core.RequestRefresh("ROGUE_SETTINGS")
                end
            end,
        },
    }
end

function rogueModule.ResetModuleSettings(core)
    local cfg = GetConfig(core)
    if not cfg then
        return
    end
    cfg.mhPoisonID = nil
    cfg.ohPoisonID = nil
    cfg.lowChargeThreshold = 15
    cfg.trackPoisonsInSupplies = true
    cfg.showStealthButton = true
    cfg.showPickLockButton = true
    cfg.showTradePickLock = true
    core.RequestRefresh("ROGUE_RESET")
end

function rogueModule.GetHelpLines()
    return {
        L.HELP_ROGUE_POISON,
        L.HELP_ROGUE_CHARGES,
    }
end

function rogueModule.HandleSlashCommand(core, cmd, arg)
    local cfg = GetConfig(core)
    local sub = string.lower(strtrim and strtrim(arg or "") or (arg or ""))

    if cmd == "poison" or cmd == "poisons" then
        local hand, val = string.match(sub, "^(%S+)%s*(.*)$")
        if (hand == "mh" or hand == "oh") and cfg then
            local field = (hand == "oh") and "ohPoisonID" or "mhPoisonID"
            if val == "auto" or val == "reset" or val == "" then
                cfg[field] = nil
                core.RequestRefresh("ROGUE_CMD")
                core.Print(string.format("%s (%s): %s", L.SECTION_ROGUE_POISONS, string.upper(hand), L.BUFF_FOOD_AUTO_SELECT))
                return true
            end
            local id = tonumber(val)
            if id and id > 0 then
                cfg[field] = id
                core.RequestRefresh("ROGUE_CMD")
                core.Print(string.format("%s (%s): #%d", L.SECTION_ROGUE_POISONS, string.upper(hand), id))
                return true
            end
        elseif hand == "auto" or hand == "reset" then
            if cfg then
                cfg.mhPoisonID = nil
                cfg.ohPoisonID = nil
            end
            core.RequestRefresh("ROGUE_CMD")
            core.Print(L.BUFF_FOOD_AUTO_SELECT)
            return true
        end
        core.Print(L.HELP_ROGUE_POISON)
        return true
    end

    if cmd == "charges" then
        local n = tonumber(sub)
        if n and n >= 0 and n <= 100 and cfg then
            cfg.lowChargeThreshold = math.floor(n)
            core.RequestRefresh("ROGUE_CMD")
            core.Print(string.format("%s: %d", L.ROGUE_OPT_CHARGES_LABEL, cfg.lowChargeThreshold))
            return true
        end
        core.Print(L.HELP_ROGUE_CHARGES)
        return true
    end

    return false
end

ns.RegisterModule("ROGUE", rogueModule)
