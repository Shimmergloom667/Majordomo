local _, ns = ...
local L = ns.L

-- =============================================================================
-- Majordomo Core Pet Manager (Shared Infrastructure for Hunter & Warlock)
-- =============================================================================
-- Empirically verified in WoW Forever 1.60.1 (Build 71619, 02.01.2027) via
-- ForeverProbe v0.11.0 & wow-ui-source-forever:
--   - Global GetPetHappiness() is MISSING; use C_PetInfo.GetPetHappiness(),
--     C_PetInfo.GetPetFoodTypes(), C_PetInfo.CanPetEatItem(itemID),
--     C_PetInfo.GetPetLoyalty(), C_PetInfo.GetPetTrainingPoints().
--   - UnitHealth("pet") / UnitHealthMax("pet") are SECRET even out of combat
--     and MUST NOT be used for comparisons or arithmetic.
--   - UnitExists("pet"), UnitIsDead("pet"), UnitIsDeadOrGhost("pet"),
--     UnitLevel("pet"), HasPetUI(), PetHasActionBar(), IsPetActive() and
--     C_PetInfo.GetPetTrainingPoints() are plain both out of and in combat.
--   - Shared Taunt spell IDs verified in live client DB:
--       Hunter Growl R1-R7 (2649, 14916..14921)
--       Warlock Voidwalker Torment R1-R6 (3716, 7809..7811, 11774..11775)
--       Warlock Voidwalker Suffering R1-R4 (17735, 17750..17752)
-- =============================================================================

local PetManager = {}
ns.PetManager = PetManager

local FEED_PET_EFFECT_SPELL_ID = 1539
local DEFAULT_PET_FOOD_ICON = 133972 -- Tough Jerky

-- Shared Taunt spell IDs across Hunter (Growl) and Warlock (Voidwalker Torment / Suffering).
local TAUNT_SPELL_IDS = {
    -- Hunter Growl R1-R7
    [2649]  = "GROWL",
    [14916] = "GROWL",
    [14917] = "GROWL",
    [14918] = "GROWL",
    [14919] = "GROWL",
    [14920] = "GROWL",
    [14921] = "GROWL",
    -- Warlock Voidwalker Torment R1-R6
    [3716]  = "TORMENT",
    [7809]  = "TORMENT",
    [7810]  = "TORMENT",
    [7811]  = "TORMENT",
    [11774] = "TORMENT",
    [11775] = "TORMENT",
    -- Warlock Voidwalker Suffering R1-R4
    [17735] = "SUFFERING",
    [17750] = "SUFFERING",
    [17751] = "SUFFERING",
    [17752] = "SUFFERING",
}

-- Shared CC-breaker / unwanted-in-group autocast spells (Hunter & Warlock).
local CC_BREAKER_SPELL_IDS = {
    -- Hunter Gorilla Thunderstomp R1-R3 (AoE breaks Sheep/Trap)
    [26090] = "THUNDERSTOMP",
    [26187] = "THUNDERSTOMP",
    [26188] = "THUNDERSTOMP",
    -- Warlock Succubus Seduction & Felhunter Spell Lock (CC / Kick should be manual in dungeons)
    [6358]  = "SEDUCTION",
    [19244] = "SPELL_LOCK",
    [19647] = "SPELL_LOCK",
}

local STANCE_TOKEN_MAP = {
    PET_MODE_PASSIVE = "PASSIVE",
    PET_MODE_DEFENSIVE = "DEFENSIVE",
    PET_MODE_DEFENSIVEASSIST = "DEFENSIVE",
    PET_MODE_AGGRESSIVE = "AGGRESSIVE",
    PET_MODE_ASSIST = "ASSIST",
}

PetManager.CONST = {
    FEED_PET_EFFECT_SPELL_ID = FEED_PET_EFFECT_SPELL_ID,
    TAUNT_SPELL_IDS = TAUNT_SPELL_IDS,
    CC_BREAKER_SPELL_IDS = CC_BREAKER_SPELL_IDS,
}

local state = {
    exists = false,
    dead = false,
    name = nil,
    family = nil,
    level = 0,
    hasPetUI = false,
    isHunterPet = false,
    hasActionBar = false,
    stance = nil, -- "PASSIVE" | "DEFENSIVE" | "AGGRESSIVE" | "ASSIST" | nil
    happiness = nil, -- 1 (Unhappy) | 2 (Content) | 3 (Happy) | nil
    damagePct = nil,
    loyaltyRate = nil,
    loyaltyName = nil,
    foodTypes = {},
    trainingTotal = 0,
    trainingUsed = 0,
    trainingFree = 0,
    feeding = {
        active = false,
        remaining = 0,
        expirationTime = 0,
        duration = 20,
    },
    taunt = {
        slot = nil,
        spellID = nil,
        kind = nil,
        name = nil,
        autoAllowed = false,
        autoEnabled = false,
    },
    ccBreaker = {
        slot = nil,
        spellID = nil,
        kind = nil,
        name = nil,
        autoAllowed = false,
        autoEnabled = false,
    },
    actions = {},          -- list of { slot, name, texture, isToken, isActive, autoAllowed, autoEnabled, spellID }
    actionsBySpellID = {}, -- [spellID] = actionEntry
}

local function IsSecretSafe(core, val)
    if core and type(core.IsSecret) == "function" then
        return core.IsSecret(val) and true or false
    end
    if type(ns.IsSecret) == "function" then
        return ns.IsSecret(val) and true or false
    end
    return false
end

local function SafeBool(core, val)
    if IsSecretSafe(core, val) then
        return nil
    end
    return val and true or false
end

local function SafeNumber(core, val)
    if type(val) ~= "number" or IsSecretSafe(core, val) then
        return nil
    end
    return val
end

local function SafeString(core, val)
    if type(val) ~= "string" or val == "" or IsSecretSafe(core, val) then
        return nil
    end
    return val
end

function PetManager.IsInGroupOrInstance()
    if type(IsInRaid) == "function" and IsInRaid() then
        return true
    end
    if type(IsInGroup) == "function" and IsInGroup() then
        return true
    end
    if type(IsInInstance) == "function" then
        local ok, inInst = pcall(IsInInstance)
        if ok and inInst and not IsSecretSafe(ns, inInst) then
            return true
        end
    end
    return false
end

local function RefreshPetActionBar(core)
    state.stance = nil
    state.taunt = {
        slot = nil,
        spellID = nil,
        kind = nil,
        name = nil,
        autoAllowed = false,
        autoEnabled = false,
    }
    state.ccBreaker = {
        slot = nil,
        spellID = nil,
        kind = nil,
        name = nil,
        autoAllowed = false,
        autoEnabled = false,
    }
    state.actions = {}
    state.actionsBySpellID = {}

    if not state.exists or type(GetPetActionInfo) ~= "function" then
        return
    end

    for slot = 1, 10 do
        local ok, name, texture, isToken, isActive, autoAllowed, autoEnabled, spellID = pcall(GetPetActionInfo, slot)
        if ok then
            local sName = SafeString(core, name)
            local sTex = (not IsSecretSafe(core, texture)) and texture or nil
            local sTok = SafeBool(core, isToken)
            local sAct = SafeBool(core, isActive)
            local sAutoAllow = SafeBool(core, autoAllowed)
            local sAutoOn = SafeBool(core, autoEnabled)
            local sId = SafeNumber(core, spellID)

            if sName or sId then
                local entry = {
                    slot = slot,
                    name = sName,
                    texture = sTex,
                    isToken = sTok == true,
                    isActive = sAct == true,
                    autoAllowed = sAutoAllow == true,
                    autoEnabled = sAutoOn == true,
                    spellID = sId,
                }
                state.actions[#state.actions + 1] = entry
                if sId then
                    state.actionsBySpellID[sId] = entry
                end

                if sTok and sAct and sName and STANCE_TOKEN_MAP[sName] then
                    state.stance = STANCE_TOKEN_MAP[sName]
                end

                if sId and TAUNT_SPELL_IDS[sId] then
                    state.taunt = {
                        slot = slot,
                        spellID = sId,
                        kind = TAUNT_SPELL_IDS[sId],
                        name = sName or TAUNT_SPELL_IDS[sId],
                        autoAllowed = sAutoAllow == true,
                        autoEnabled = sAutoOn == true,
                    }
                end

                if sId and CC_BREAKER_SPELL_IDS[sId] and sAutoOn == true and not state.ccBreaker.slot then
                    state.ccBreaker = {
                        slot = slot,
                        spellID = sId,
                        kind = CC_BREAKER_SPELL_IDS[sId],
                        name = sName or CC_BREAKER_SPELL_IDS[sId],
                        autoAllowed = sAutoAllow == true,
                        autoEnabled = true,
                    }
                end
            end
        end
    end
end

local function RefreshFeedingBuff(core)
    if core and core.IsInCombat and core.IsInCombat() then
        -- Preserve timer state during combat (C_UnitAuras is blocked in combat).
        if state.feeding.active and state.feeding.expirationTime > 0 then
            local now = (type(GetTime) == "function") and GetTime() or 0
            local rem = math.max(0, state.feeding.expirationTime - now)
            state.feeding.remaining = rem
            if rem <= 0 then
                state.feeding.active = false
                state.feeding.expirationTime = 0
            end
        end
        return
    end

    state.feeding = {
        active = false,
        remaining = 0,
        expirationTime = 0,
        duration = 20,
    }
    if not state.exists or state.dead then
        return
    end
    if not (C_UnitAuras and type(C_UnitAuras.GetBuffDataByIndex) == "function") then
        return
    end

    local now = (type(GetTime) == "function") and GetTime() or 0
    for idx = 1, 30 do
        local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "pet", idx)
        if not ok or not aura then
            break
        end
        if not IsSecretSafe(core, aura) then
            local sid = SafeNumber(core, aura.spellId)
            if sid == FEED_PET_EFFECT_SPELL_ID then
                local exp = SafeNumber(core, aura.expirationTime) or 0
                local dur = SafeNumber(core, aura.duration) or 20
                local rem = (exp > 0) and math.max(0, exp - now) or 0
                state.feeding = {
                    active = true,
                    remaining = rem,
                    expirationTime = exp,
                    duration = (dur > 0) and dur or 20,
                }
                return
            end
        end
    end
end

function PetManager.Refresh(core)
    core = core or ns
    local exists = false
    if type(UnitExists) == "function" then
        local ok, val = pcall(UnitExists, "pet")
        if ok then
            exists = (SafeBool(core, val) == true)
        end
    end
    state.exists = exists

    local dead = false
    if exists then
        if type(UnitIsDeadOrGhost) == "function" then
            local ok, val = pcall(UnitIsDeadOrGhost, "pet")
            if ok and SafeBool(core, val) == true then
                dead = true
            end
        elseif type(UnitIsDead) == "function" then
            local ok, val = pcall(UnitIsDead, "pet")
            if ok and SafeBool(core, val) == true then
                dead = true
            end
        end
    end
    state.dead = dead

    if exists then
        if type(UnitName) == "function" then
            local ok, val = pcall(UnitName, "pet")
            state.name = ok and SafeString(core, val) or nil
        else
            state.name = nil
        end
        if type(UnitCreatureFamily) == "function" then
            local ok, val = pcall(UnitCreatureFamily, "pet")
            state.family = ok and SafeString(core, val) or nil
        else
            state.family = nil
        end
        if type(UnitLevel) == "function" then
            local ok, val = pcall(UnitLevel, "pet")
            state.level = (ok and SafeNumber(core, val)) or 0
        else
            state.level = 0
        end
    else
        state.name = nil
        state.family = nil
        state.level = 0
    end

    state.hasPetUI = false
    state.isHunterPet = false
    if type(HasPetUI) == "function" then
        local ok, hasUI, isHunter = pcall(HasPetUI)
        if ok then
            state.hasPetUI = (SafeBool(core, hasUI) == true)
            state.isHunterPet = (SafeBool(core, isHunter) == true)
        end
    end

    state.hasActionBar = false
    if type(PetHasActionBar) == "function" then
        local ok, val = pcall(PetHasActionBar)
        if ok then
            state.hasActionBar = (SafeBool(core, val) == true)
        end
    end

    -- Hunter pet happiness, loyalty, diet & training points via C_PetInfo (plain or nil for Warlock).
    state.happiness = nil
    state.damagePct = nil
    state.loyaltyRate = nil
    state.loyaltyName = nil
    state.foodTypes = {}
    state.trainingTotal = 0
    state.trainingUsed = 0
    state.trainingFree = 0

    if exists and C_PetInfo then
        if type(C_PetInfo.GetPetHappiness) == "function" then
            local ok, hap, dmgPct, loyRate = pcall(C_PetInfo.GetPetHappiness)
            if ok then
                state.happiness = SafeNumber(core, hap)
                state.damagePct = SafeNumber(core, dmgPct)
                state.loyaltyRate = SafeNumber(core, loyRate)
            end
        end
        if type(C_PetInfo.GetPetLoyalty) == "function" then
            local ok, loy = pcall(C_PetInfo.GetPetLoyalty)
            if ok then
                state.loyaltyName = SafeString(core, loy)
            end
        end
        if type(C_PetInfo.GetPetFoodTypes) == "function" then
            local ok, foods = pcall(C_PetInfo.GetPetFoodTypes)
            if ok and type(foods) == "table" and not IsSecretSafe(core, foods) then
                local list = {}
                for i = 1, #foods do
                    local f = SafeString(core, foods[i])
                    if f then
                        list[#list + 1] = f
                    end
                end
                state.foodTypes = list
            end
        end
        if type(C_PetInfo.GetPetTrainingPoints) == "function" then
            local ok, total, used = pcall(C_PetInfo.GetPetTrainingPoints)
            if ok then
                local t = SafeNumber(core, total) or 0
                local u = SafeNumber(core, used) or 0
                state.trainingTotal = t
                state.trainingUsed = u
                state.trainingFree = math.max(0, t - u)
            end
        end
    end

    RefreshPetActionBar(core)
    RefreshFeedingBuff(core)
    return state
end

function PetManager.GetState()
    return state
end

-- Marks Feed Pet Effect active immediately after a cast succeeds (even if aura scan lags).
function PetManager.NotifyFeedPetCast()
    local now = (type(GetTime) == "function") and GetTime() or 0
    state.feeding = {
        active = true,
        remaining = 20,
        expirationTime = now + 20,
        duration = 20,
    }
end

-- Returns all autocast-capable pet bar actions (Slots 1..10) for Hunter & Warlock menus.
function PetManager.GetAutocastActions()
    local list = {}
    if not state.exists or state.dead then
        return list
    end
    for i = 1, #state.actions do
        local a = state.actions[i]
        if a and a.autoAllowed and (not a.isToken) then
            list[#list + 1] = a
        end
    end
    return list
end

function PetManager.ToggleActionAutocast(slot)
    if ns.IsInCombat and ns.IsInCombat() then
        if ns.Print then
            ns.Print(L.COMBAT_BLOCKED)
        end
        return false
    end
    if type(slot) ~= "number" or slot < 1 or slot > 10 or type(TogglePetAutocast) ~= "function" then
        return false
    end
    local ok = pcall(TogglePetAutocast, slot)
    if ok and ns.RequestRefresh then
        ns.RequestRefresh("PET_AUTOCAST_TOGGLE")
    end
    return ok and true or false
end

function PetManager.ToggleTauntAutocast()
    local slot = state.taunt and state.taunt.slot
    return PetManager.ToggleActionAutocast(slot)
end

function PetManager.GetGroupWarnings(opts)
    opts = opts or {}
    local inGroup = PetManager.IsInGroupOrInstance()
    local alive = state.exists and (not state.dead)
    local tauntWarn = alive and inGroup and (opts.warnTauntInGroup ~= false)
        and state.taunt and state.taunt.autoEnabled and true or false
    local aggroWarn = alive and inGroup and (opts.warnAggressiveInGroup ~= false)
        and (state.stance == "AGGRESSIVE") and true or false
    local ccWarn = alive and inGroup and (opts.warnCCBreakerInGroup ~= false)
        and state.ccBreaker and state.ccBreaker.autoEnabled and true or false
    local passiveWarn = alive and inGroup and (opts.warnPassiveInGroup ~= false)
        and (state.stance == "PASSIVE") and true or false
    return {
        inGroup = inGroup,
        tauntInGroup = tauntWarn,
        aggressiveInGroup = aggroWarn,
        ccBreakerInGroup = ccWarn,
        passiveInGroup = passiveWarn,
    }
end

function PetManager.GetReadyCheckIssues(core, opts)
    opts = opts or {}
    local issues = {}
    local icon = opts.iconID or 132161

    if state.exists and state.dead then
        issues[#issues + 1] = {
            key = "pet:dead",
            text = L.PET_RC_DEAD,
            severity = "alert",
            iconID = opts.reviveIconID or 132163,
        }
    elseif (not state.exists) and opts.expectPet then
        issues[#issues + 1] = {
            key = "pet:missing",
            text = L.PET_RC_MISSING,
            severity = "warn",
            iconID = icon,
        }
    end

    local gw = PetManager.GetGroupWarnings(opts)
    if gw.tauntInGroup then
        local tauntName = (state.taunt and state.taunt.name) or L.PET_TAUNT_GENERIC
        issues[#issues + 1] = {
            key = "pet:taunt_autocast",
            text = string.format(L.PET_RC_TAUNT_ON, tauntName),
            severity = "alert",
            iconID = opts.tauntIconID or 132270,
        }
    end
    if gw.ccBreakerInGroup then
        local ccName = (state.ccBreaker and state.ccBreaker.name) or L.PET_TAUNT_GENERIC
        issues[#issues + 1] = {
            key = "pet:cc_autocast",
            text = string.format(L.PET_RC_CC_ON, ccName),
            severity = "warn",
            iconID = icon,
        }
    end
    if gw.aggressiveInGroup then
        issues[#issues + 1] = {
            key = "pet:aggressive",
            text = L.PET_RC_AGGRESSIVE,
            severity = "warn",
            iconID = icon,
        }
    elseif gw.passiveInGroup then
        issues[#issues + 1] = {
            key = "pet:passive",
            text = L.PET_RC_PASSIVE,
            severity = "warn",
            iconID = icon,
        }
    end

    if opts.checkHappiness and state.exists and (not state.dead) and state.isHunterPet and type(state.happiness) == "number" then
        if state.happiness <= 1 then
            issues[#issues + 1] = {
                key = "pet:unhappy",
                text = L.HUNTER_RC_PET_UNHAPPY,
                severity = "alert",
                iconID = 132165,
            }
        elseif opts.warnContent and state.happiness == 2 then
            issues[#issues + 1] = {
                key = "pet:content",
                text = L.HUNTER_RC_PET_CONTENT,
                severity = "warn",
                iconID = 132165,
            }
        end
    end

    return issues
end

-- Scans bags for items edible by the active Hunter pet via C_PetInfo.CanPetEatItem(itemID).
-- Prioritizes non-player-buff-food items closest to (and <=) pet level so valuable player
-- Well Fed food is not fed to the pet unless explicitly chosen.
function PetManager.ScanBagPetFood(core)
    core = core or ns
    local list = {}
    local byId = {}

    if not (C_PetInfo and type(C_PetInfo.CanPetEatItem) == "function") then
        return list, byId
    end
    if not (C_Container and type(C_Container.GetContainerNumSlots) == "function"
        and type(C_Container.GetContainerItemInfo) == "function")
    then
        return list, byId
    end

    local selectedBuffFoodID = core.BuffFood and type(core.BuffFood.GetSelectedFoodID) == "function"
        and core.BuffFood.GetSelectedFoodID() or nil
    local petLevel = (type(state.level) == "number" and state.level > 0) and state.level or 60

    local maxBag = NUM_BAG_SLOTS or 4
    for bag = 0, maxBag do
        local okS, numSlots = pcall(C_Container.GetContainerNumSlots, bag)
        if okS and type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and type(info) == "table" and type(info.itemID) == "number" then
                    local id = info.itemID
                    local entry = byId[id]
                    if entry then
                        entry.count = entry.count + (info.stackCount or 1)
                    else
                        local okInst, _, _, _, _, iconID, cId, scId = pcall(
                            C_Item and C_Item.GetItemInfoInstant or function() end,
                            id
                        )
                        -- Pet food can be Consumable (class 0) or Trade Goods (class 7, e.g. raw meat/fish).
                        if okInst and (cId == 0 or cId == 7) then
                            local okEat, canEat = pcall(C_PetInfo.CanPetEatItem, id)
                            if okEat and SafeBool(core, canEat) == true then
                                local meta = core.ReagentManager and core.ReagentManager.GetItemMeta
                                    and core.ReagentManager.GetItemMeta(id, nil, 20)
                                    or { name = tostring(id), iconID = iconID or DEFAULT_PET_FOOD_ICON, stackSize = 20 }
                                local reqLevel, itemLevel = 0, 1
                                if C_Item and type(C_Item.GetItemInfo) == "function" then
                                    local okInfo, _, _, _, iLvl, minLvl = pcall(C_Item.GetItemInfo, id)
                                    if okInfo then
                                        if type(iLvl) == "number" and not IsSecretSafe(core, iLvl) then
                                            itemLevel = iLvl
                                        end
                                        if type(minLvl) == "number" and not IsSecretSafe(core, minLvl) then
                                            reqLevel = minLvl
                                        end
                                    end
                                end
                                local isPlayerBuffFood = (selectedBuffFoodID ~= nil and id == selectedBuffFoodID)
                                entry = {
                                    itemID = id,
                                    name = meta.name,
                                    iconID = meta.iconID or iconID or DEFAULT_PET_FOOD_ICON,
                                    stackSize = meta.stackSize or 20,
                                    classID = cId,
                                    subClassID = scId,
                                    reqLevel = reqLevel,
                                    itemLevel = itemLevel,
                                    isPlayerBuffFood = isPlayerBuffFood,
                                    count = info.stackCount or 1,
                                }
                                byId[id] = entry
                                list[#list + 1] = entry
                            end
                        end
                    end
                end
            end
        end
    end

    -- Score edible candidates: avoid pinned player buff food, prefer food near petLevel without exceeding it.
    local function ScoreFood(e)
        local score = 0
        if not e.isPlayerBuffFood then
            score = score + 1000
        end
        -- Raw meat/fish (class 7) is cheap pet food -> slight bonus over cooked consumables.
        if e.classID == 7 then
            score = score + 120
        end
        local effLvl = (e.reqLevel > 0) and e.reqLevel or e.itemLevel
        if effLvl <= petLevel then
            -- Closer to pet level yields more happiness per feed.
            score = score + 400 - math.min(300, (petLevel - effLvl) * 4)
        else
            -- Above pet level cannot be fed effectively -> push down.
            score = score - 500
        end
        score = score + math.min(50, e.count or 0)
        return score
    end

    table.sort(list, function(a, b)
        local sa, sb = ScoreFood(a), ScoreFood(b)
        if sa ~= sb then
            return sa > sb
        end
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.itemID > b.itemID
    end)

    return list, byId
end

function PetManager.ResolvePetFood(core, pinnedItemID)
    core = core or ns
    local bagList, bagById = PetManager.ScanBagPetFood(core)

    if type(pinnedItemID) == "number" and pinnedItemID > 0 then
        local inBag = bagById[pinnedItemID]
        if inBag then
            return {
                itemID = inBag.itemID,
                name = inBag.name,
                iconID = inBag.iconID,
                count = inBag.count or 0,
                stackSize = inBag.stackSize or 20,
                isPinned = true,
                canEat = true,
            }, bagList
        end
        local count = (core.SpellUtil and core.SpellUtil.CountItemSafe and core.SpellUtil.CountItemSafe(pinnedItemID)) or 0
        local canEat = true
        if C_PetInfo and type(C_PetInfo.CanPetEatItem) == "function" and state.exists and state.isHunterPet then
            local okE, res = pcall(C_PetInfo.CanPetEatItem, pinnedItemID)
            if okE and SafeBool(core, res) == false then
                canEat = false
            end
        end
        local meta = core.ReagentManager and core.ReagentManager.GetItemMeta
            and core.ReagentManager.GetItemMeta(pinnedItemID, nil, 20)
            or { name = tostring(pinnedItemID), iconID = DEFAULT_PET_FOOD_ICON, stackSize = 20 }
        return {
            itemID = pinnedItemID,
            name = meta.name,
            iconID = meta.iconID or DEFAULT_PET_FOOD_ICON,
            count = count,
            stackSize = meta.stackSize or 20,
            isPinned = true,
            canEat = canEat,
        }, bagList
    end

    if #bagList > 0 then
        local top = bagList[1]
        return {
            itemID = top.itemID,
            name = top.name,
            iconID = top.iconID,
            count = top.count or 0,
            stackSize = top.stackSize or 20,
            isPinned = false,
            canEat = true,
        }, bagList
    end

    return nil, bagList
end
