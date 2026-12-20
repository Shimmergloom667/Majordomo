local _, ns = ...

local SpecInspector = {}
ns.SpecInspector = SpecInspector

-- Language-independent talent tree mapping via Forever DB2 skillLineID (Build 1.60.1.71542).
-- WARRIOR (26/256/257) and PALADIN (594/267/184) verified live via `/fp inspect`;
-- remaining classes verified against Forever DB2 SkillLine.csv (CategoryID = 7).
local SKILL_LINE_SPECS = {
    WARRIOR = { [26] = "arms", [256] = "fury", [257] = "protection" },
    PALADIN = { [594] = "holy", [267] = "protection", [184] = "retribution" },
    DRUID   = { [574] = "balance", [134] = "feral", [573] = "restoration" },
    SHAMAN  = { [375] = "elemental", [373] = "enhancement", [374] = "restoration" },
    PRIEST  = { [613] = "discipline", [56] = "holy", [78] = "shadow" },
    MAGE    = { [237] = "arcane", [8] = "fire", [6] = "frost" },
    WARLOCK = { [355] = "affliction", [354] = "demonology", [593] = "destruction" },
    HUNTER  = { [50] = "beastmastery", [163] = "marksmanship", [51] = "survival" },
    ROGUE   = { [253] = "assassination", [38] = "combat", [39] = "subtlety" },
}

local CACHE_TTL_SECONDS = 60
local INSPECT_THROTTLE_SECONDS = 5
local INSPECT_RETRY_SECONDS = 60
local INSPECT_TIMEOUT_SECONDS = 6

local cachedSpecs = {}   -- [guid] = { spec = string, points = table, expires = number }
local nextInspectAt = {} -- [guid] = number
local pendingInspect = nil
local lastInspectAt = 0
local initialized = false

local function IsSecret(value)
    if type(ns.IsSecret) == "function" then
        return ns.IsSecret(value)
    end
    if type(issecretvalue) ~= "function" then
        return false
    end
    local ok, secret = pcall(issecretvalue, value)
    return (not ok) or (secret and true or false)
end

local function Now()
    if type(GetTime) == "function" then
        return GetTime()
    end
    return 0
end

function SpecInspector.GetSkillLineMap()
    return SKILL_LINE_SPECS
end

function SpecInspector.GetGuid(unit)
    if type(unit) ~= "string" or type(UnitGUID) ~= "function" then
        return nil
    end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or IsSecret(guid) or type(guid) ~= "string" then
        return nil
    end
    return guid
end

function SpecInspector.GetAssignedRole(unit)
    if type(unit) ~= "string" or type(UnitGroupRolesAssigned) ~= "function" then
        return nil
    end
    local ok, role = pcall(UnitGroupRolesAssigned, unit)
    if not ok or IsSecret(role) or type(role) ~= "string" or role == "NONE" or role == "" then
        return nil
    end
    return role
end

local function GetTraitConfigID(isInspect)
    if not C_Traits then
        return nil
    end
    if isInspect then
        if type(C_Traits.HasValidInspectData) ~= "function" then
            return nil
        end
        local okValid, valid = pcall(C_Traits.HasValidInspectData)
        if not okValid or IsSecret(valid) or not valid then
            return nil
        end
        return (Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID) or -1
    end

    if C_ClassTalents and type(C_ClassTalents.GetActiveConfigID) == "function" then
        local okCfg, cfgID = pcall(C_ClassTalents.GetActiveConfigID)
        if okCfg and not IsSecret(cfgID) and type(cfgID) == "number" then
            return cfgID
        end
    end

    if C_SpecializationInfo
        and type(C_SpecializationInfo.GetActiveSpecGroup) == "function"
        and type(C_SpecializationInfo.GetCombatConfigIDForSpecGroup) == "function"
    then
        local okGrp, grp = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if okGrp and not IsSecret(grp) and type(grp) == "number" then
            local okCid, cid = pcall(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, grp)
            if okCid and not IsSecret(cid) and type(cid) == "number" then
                return cid
            end
        end
    end

    return nil
end

-- Reads the dominant talent tree for a unit via WoW Forever's C_Traits API.
-- Returns (dominantSpec, pointsBySpec) or (nil, nil) if unavailable, empty, or tied.
function SpecInspector.ReadTalentTree(classFile, isInspect)
    local classLines = classFile and SKILL_LINE_SPECS[classFile]
    if not classLines or not C_Traits then
        return nil, nil
    end
    if type(C_Traits.GetConfigInfo) ~= "function"
        or type(C_Traits.GetGroupDisplayInfoByTreeID) ~= "function"
        or type(C_Traits.GetGroupCurrencyInfo) ~= "function"
    then
        return nil, nil
    end

    local configID = GetTraitConfigID(isInspect and true or false)
    if not configID then
        return nil, nil
    end

    local okCfg, cfgInfo = pcall(C_Traits.GetConfigInfo, configID)
    if not okCfg or IsSecret(cfgInfo) or type(cfgInfo) ~= "table"
        or type(cfgInfo.treeIDs) ~= "table" or type(cfgInfo.treeIDs[1]) ~= "number"
    then
        return nil, nil
    end

    local treeID = cfgInfo.treeIDs[1]
    local okDisp, dispInfos = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
    if not okDisp or IsSecret(dispInfos) or type(dispInfos) ~= "table" or #dispInfos == 0 then
        return nil, nil
    end

    local groupIDs = {}
    for i = 1, #dispInfos do
        local d = dispInfos[i]
        if type(d) ~= "table" or IsSecret(d.groupID) or type(d.groupID) ~= "number" then
            return nil, nil
        end
        groupIDs[#groupIDs + 1] = d.groupID
    end

    local okCur, grpInfos = pcall(C_Traits.GetGroupCurrencyInfo, configID, groupIDs)
    if not okCur or IsSecret(grpInfos) or type(grpInfos) ~= "table" then
        return nil, nil
    end

    -- Note: In WoW Forever, trees with 0 spent points are omitted from GetGroupCurrencyInfo
    -- (so spentByGroup[groupID] is nil and must be treated as 0).
    local spentByGroup = {}
    for i = 1, #grpInfos do
        local gi = grpInfos[i]
        if IsSecret(gi) or type(gi) ~= "table" or IsSecret(gi.traitNodeGroupID)
            or type(gi.traitNodeGroupID) ~= "number" or IsSecret(gi.currencyInfos)
            or type(gi.currencyInfos) ~= "table" then
            return nil, nil
        end
        local sum = 0
        for j = 1, #gi.currencyInfos do
            local ci = gi.currencyInfos[j]
            if IsSecret(ci) or type(ci) ~= "table" or IsSecret(ci.spent)
                or (ci.spent ~= nil and type(ci.spent) ~= "number") then
                return nil, nil
            end
            sum = sum + (ci.spent or 0)
        end
        spentByGroup[gi.traitNodeGroupID] = sum
    end

    local bestSpec = nil
    local bestPoints = 0
    local tied = false
    local pointsBySpec = {}

    for i = 1, #dispInfos do
        local d = dispInfos[i]
        if IsSecret(d.skillLineID) or type(d.skillLineID) ~= "number" then
            return nil, nil
        end
        local spec = classLines[d.skillLineID]
        if not spec then
            return nil, nil
        end
        local points = spentByGroup[d.groupID] or 0
        pointsBySpec[spec] = points
        if points > bestPoints then
            bestSpec = spec
            bestPoints = points
            tied = false
        elseif points > 0 and points == bestPoints then
            tied = true
        end
    end

    if tied or bestPoints <= 0 then
        return nil, pointsBySpec
    end
    return bestSpec, pointsBySpec
end

local function RequestInspect(unit, guid)
    if ns.IsInCombat and ns.IsInCombat() then
        return
    end
    if pendingInspect or not guid or not C_Timer or not C_Timer.After
        or type(GetTime) ~= "function" or type(NotifyInspect) ~= "function"
        or type(CanInspect) ~= "function" or type(CheckInteractDistance) ~= "function"
    then
        return
    end
    local now = Now()
    if (lastInspectAt > 0 and (now - lastInspectAt) < INSPECT_THROTTLE_SECONDS)
        or (nextInspectAt[guid] and now < nextInspectAt[guid])
    then
        return
    end
    if InspectFrame and InspectFrame.IsShown and InspectFrame:IsShown() then
        return
    end

    local okInspect, canInspect = pcall(CanInspect, unit)
    local okRange, inRange = pcall(CheckInteractDistance, unit, 1)
    if not okInspect or IsSecret(canInspect) or not canInspect
        or not okRange or IsSecret(inRange) or not inRange
    then
        return
    end

    local request = { guid = guid, unit = unit }
    pendingInspect = request
    lastInspectAt = now
    nextInspectAt[guid] = now + INSPECT_RETRY_SECONDS

    local ok = pcall(NotifyInspect, unit)
    if not ok then
        pendingInspect = nil
        return
    end

    C_Timer.After(INSPECT_TIMEOUT_SECONDS, function()
        if pendingInspect == request then
            pendingInspect = nil
            if type(ns.RequestRefresh) == "function" then
                ns.RequestRefresh("SPEC_INSPECT_TIMEOUT")
            end
        end
    end)
end

-- Returns the detected talent-tree spec key for a unit (e.g. "protection", "holy", "feral"),
-- or nil if unknown (and schedules a throttled background inspect when appropriate).
-- opts: { requestInspect = bool (default true) }
function SpecInspector.GetUnitSpec(unit, classFile, opts)
    if type(unit) ~= "string" then
        return nil
    end
    if not classFile and type(UnitClass) == "function" then
        local okCls, _, cls = pcall(UnitClass, unit)
        if okCls and not IsSecret(cls) then
            classFile = cls
        end
    end
    if not classFile or not SKILL_LINE_SPECS[classFile] then
        return nil
    end

    local isSelf = (unit == "player") or (UnitIsUnit and UnitIsUnit(unit, "player"))
    if isSelf then
        local spec = SpecInspector.ReadTalentTree(classFile, false)
        return spec
    end

    local guid = SpecInspector.GetGuid(unit)
    if not guid then
        return nil
    end

    local cached = cachedSpecs[guid]
    if cached and cached.expires > Now() then
        return cached.spec
    end

    if (not opts or opts.requestInspect ~= false) and not (ns.IsInCombat and ns.IsInCombat()) then
        RequestInspect(unit, guid)
    end
    return nil
end

-- Convenience helper for tank detection (e.g. Druid Thorns TANK mode).
-- Checks assigned group role first, then falls back to inspected Protection spec for Warrior/Paladin.
function SpecInspector.IsTank(unit)
    local role = SpecInspector.GetAssignedRole(unit)
    if role == "TANK" then
        return true
    end
    if role == "HEALER" or role == "DAMAGER" then
        return false
    end

    if type(UnitClass) ~= "function" then
        return false
    end
    local okCls, _, classFile = pcall(UnitClass, unit)
    if not okCls or IsSecret(classFile) then
        return false
    end
    if classFile == "WARRIOR" or classFile == "PALADIN" then
        local spec = SpecInspector.GetUnitSpec(unit, classFile)
        return spec == "protection"
    end
    return false
end

function SpecInspector.InvalidateGuid(guid)
    if type(guid) ~= "string" then
        return
    end
    cachedSpecs[guid] = nil
    nextInspectAt[guid] = nil
    if pendingInspect and pendingInspect.guid == guid then
        pendingInspect = nil
    end
end

function SpecInspector.ResetCache()
    cachedSpecs = {}
    nextInspectAt = {}
    pendingInspect = nil
    lastInspectAt = 0
end

function SpecInspector.Init()
    if initialized then
        return
    end
    initialized = true
    if type(CreateFrame) ~= "function" then
        return
    end

    local frame = CreateFrame("Frame")
    frame:RegisterEvent("INSPECT_READY")
    frame:RegisterEvent("GROUP_ROSTER_UPDATE")
    frame:RegisterEvent("TRAIT_CONFIG_UPDATED")
    frame:RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED")
    frame:RegisterEvent("PLAYER_ROLES_ASSIGNED")
    frame:SetScript("OnEvent", function(_, event, arg1)
        if event == "GROUP_ROSTER_UPDATE" then
            cachedSpecs = {}
            nextInspectAt = {}
            pendingInspect = nil
        elseif event == "TRAIT_CONFIG_UPDATED" or event == "ACTIVE_COMBAT_CONFIG_CHANGED"
            or event == "PLAYER_ROLES_ASSIGNED" then
            if type(ns.RequestRefresh) == "function" then
                ns.RequestRefresh(event)
            end
        elseif event == "INSPECT_READY" then
            if pendingInspect and not IsSecret(arg1) and arg1 == pendingInspect.guid then
                if ns.IsInCombat and ns.IsInCombat() then
                    pendingInspect = nil
                    return
                end
                local unit = pendingInspect.unit
                if SpecInspector.GetGuid(unit) == arg1 and type(UnitClass) == "function" then
                    local okCls, _, classFile = pcall(UnitClass, unit)
                    if okCls and not IsSecret(classFile) and classFile then
                        local spec, points = SpecInspector.ReadTalentTree(classFile, true)
                        if spec then
                            cachedSpecs[arg1] = {
                                spec = spec,
                                points = points,
                                expires = Now() + CACHE_TTL_SECONDS,
                            }
                        end
                    end
                end
                pendingInspect = nil
                if type(ns.RequestRefresh) == "function" then
                    ns.RequestRefresh("SPEC_INSPECT_READY")
                end
            end
        end
    end)
end
