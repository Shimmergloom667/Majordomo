local units = {
    player = { class = "PALADIN", role = "HEALER", guid = "player-guid", name = "Player" },
    party1 = { class = "ROGUE", guid = "party1-guid", name = "One" },
    party2 = { class = "WARRIOR", role = "TANK", guid = "party2-guid", name = "Two" },
    party3 = { class = "PRIEST", guid = "party3-guid", name = "Three" },
    party4 = { class = "MAGE", guid = "party4-guid", name = "Four" },
}
local buffs = {}
local known = { [465] = true, [19740] = true, [19742] = true, [20217] = true }
local frames = {}
local timers = {}
local clock = 100
local inCombat = false
local inRaid = false
local inGroup = true
local invisible = {}
local inspectUnit
local raidCount = 0

function GetLocale() return "enUS" end
function GetTime() return clock end
function IsInGroup() return inGroup end
function IsInRaid() return inRaid end
function GetNumSubgroupMembers() return 4 end
function GetNumGroupMembers() return raidCount end
function UnitExists(unit) return units[unit] ~= nil end
function UnitClass(unit) return units[unit].class, units[unit].class end
function UnitName(unit) return units[unit].name end
function UnitGUID(unit) return units[unit].guid end
function UnitIsUnit(first, second) return units[first] ~= nil and units[second] ~= nil and units[first].guid == units[second].guid end
function UnitGroupRolesAssigned(unit) return units[unit].role or "NONE" end
function UnitIsVisible(unit) return not invisible[unit] end
function UnitIsDeadOrGhost(unit) return units[unit].dead or false end
function UnitIsConnected() return true end
function IsSpellKnown(id) return known[id] or false end
function CanInspect() return true end
function CheckInteractDistance() return true end
function NotifyInspect(unit) inspectUnit = unit end
function CreateFrame()
    local frame = {}
    function frame.RegisterEvent() end
    function frame:SetScript(_, handler) self.handler = handler end
    frames[#frames + 1] = frame
    return frame
end
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
C_UnitAuras = {
    GetBuffDataByIndex = function(unit, index)
        if buffs[unit] == "error" then error("aura unavailable") end
        return buffs[unit] and buffs[unit][index]
    end,
}

local ns = {
    db = { moduleConfig = {}, buffRefreshThreshold = 300 },
    IsInCombat = function() return inCombat end,
    CopyTable = function(t)
        local copy = {}
        for key, value in pairs(t) do copy[key] = value end
        return copy
    end,
    FormatDuration = tostring,
    Print = function() end,
}
function ns.RegisterModule(_, module) ns.activeModule = module end
function ns.RequestRefresh() end

local sep = string.sub(package.config, 1, 1)
assert(loadfile("Locale.lua"))("Majordomo", ns)
assert(loadfile("Core" .. sep .. "SpellUtil.lua"))("Majordomo", ns)
assert(loadfile("Core" .. sep .. "BuffScanner.lua"))("Majordomo", ns)
assert(loadfile("Core" .. sep .. "SpecInspector.lua"))("Majordomo", ns)
assert(loadfile("Core" .. sep .. "ActionUtil.lua"))("Majordomo", ns)
assert(loadfile("Modules" .. sep .. "Paladin.lua"))("Majordomo", ns)

local paladin = ns.activeModule
paladin.OnInitialize(ns)
local cfg = ns.db.moduleConfig.PALADIN

local function buff(unit, id, remaining, source)
    buffs[unit] = { { spellId = id, expirationTime = clock + (remaining or 600), sourceUnit = source or "player" } }
end

local function blessing()
    paladin.RefreshState(ns)
    for _, action in ipairs(paladin.GetActionDescriptors(ns)) do
        if action.key == "blessing" then return action end
    end
    error("missing blessing action")
end

local action = blessing()
assert(action.unit == "player" and action.spellID == 19742, "holy paladin needs Wisdom")
for _, option in ipairs(action.options) do
    assert(option.unit == "target", "manual blessing casts must use the current target")
    assert(option.extraLine == ns.L.TIP_PALADIN_BLESSING_TARGET,
        "manual blessing options must explain their target")
end
local preferredBlessing = cfg.preferredBlessing
action.onSelectOption({ key = "MIGHT", label = "Might" }, true)
assert(cfg.preferredBlessing == preferredBlessing, "a one-off cast must not change the saved preference")
action.onSelectOption({ key = "MIGHT", label = "Might" }, false)
assert(cfg.preferredBlessing == "MIGHT", "right-click selection must still update the saved preference")
cfg.preferredBlessing = preferredBlessing
buff("player", 19742)
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740, "rogue needs Might")
buff("party1", 20217)
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740,
    "own unexpired non-preferred blessing is replaced")
buff("party1", 19740)
action = blessing()
assert(action.unit == "party2" and action.spellID == 20217, "warrior tank needs Kings")
buff("party2", 20217)
buff("party3", 19742)
buff("party4", 19742)
action = blessing()
assert(not action.spellID and action.statusText == ns.L.LABEL_ALL_BUFFED, "complete group is not recast")
assert(inspectUnit == nil, "uniform classes and unambiguous roles must not trigger inspect")

buff("party3", 19742, 100)
action = blessing()
assert(action.unit == "party3" and action.spellID == 19742, "expiring blessing is refreshed")
buff("party3", 19742)

known[20217] = nil
buffs.party2 = nil
action = blessing()
assert(not action.spellID and string.find(action.statusText, "not learned", 1, true),
    "unlearned best blessing must not fall back")
known[20217] = true
buff("party2", 20217)

units.party1.class = "SHAMAN"
units.party1.role = "DAMAGER"
buffs.party1 = nil
action = blessing()
assert(not action.spellID and string.find(action.statusText, "unknown specialization", 1, true),
    "ambiguous shaman must not be guessed")
assert(ns.PaladinBlessings.SetSpec(ns, cfg, "party1", "enhancement"))
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740, "manual specialization selects Might")
assert(not ns.PaladinBlessings.SetSpec(ns, cfg, "party1", "holy"), "reject invalid class specialization")
units.target = { class = "SHAMAN", guid = "outsider-guid", name = "Outside" }
assert(not ns.PaladinBlessings.SetSpec(ns, cfg, "target", "enhancement"), "reject target outside the group")
units.target = units.party1
assert(ns.PaladinBlessings.SetSpec(ns, cfg, "target", "enhancement"), "accept group member as target")
assert(ns.PaladinBlessings.SetSpec(ns, cfg, "party1", "auto"))

Constants = { TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 } }
C_Traits = {
    HasValidInspectData = function() return true end,
    GetConfigInfo = function(configID)
        if configID == -1 then return { ID = -1, treeIDs = { 1200 } } end
    end,
    GetGroupDisplayInfoByTreeID = function(treeID)
        if treeID == 1200 then
            return {
                { groupID = 1, skillLineID = 375, displayName = "Elemental Combat" },
                { groupID = 2, skillLineID = 373, displayName = "Enhancement" },
                { groupID = 3, skillLineID = 374, displayName = "Restoration" },
            }
        end
        return {}
    end,
    GetGroupCurrencyInfo = function()
        -- Mimic Forever behavior: 0-point Restoration tree omitted (spent = nil -> 0).
        return {
            { traitNodeGroupID = 1, currencyInfos = { { spent = 2 } } },
            { traitNodeGroupID = 2, currencyInfos = { { spent = 20 } } },
        }
    end,
}
clock = 200
for _, callback in ipairs(timers) do callback() end
timers = {}
inspectUnit = nil
blessing()
assert(inspectUnit == "party1", "ambiguous player is inspected")
frames[1].handler(frames[1], "INSPECT_READY", "party1-guid")
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740, "C_Traits inspect result selects enhancement (Might)")
units.party1.role = "HEALER"
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740,
    "inspected enhancement remains Might when assigned the healer role")

buffs.party1 = "error"
action = blessing()
assert(not action.spellID and string.find(action.statusText, "buff scan unavailable", 1, true),
    "failed scan does not claim missing buff")

buffs.party1 = {}
for i = 1, 40 do buffs.party1[i] = { spellId = 1234, expirationTime = 500 } end
action = blessing()
assert(not action.spellID and string.find(action.statusText, "buff scan unavailable", 1, true),
    "an incomplete buff scan does not claim a blessing is missing")

local secret = {}
function issecretvalue(value) return value == secret end
buffs.party1 = { { spellId = secret, expirationTime = 500 } }
action = blessing()
assert(not action.spellID and string.find(action.statusText, "buff scan unavailable", 1, true),
    "a secret spell ID does not become a missing blessing")
issecretvalue = nil

inCombat = true
assert(ns.PaladinBlessings.Scan(ns, cfg, {}, {}, 300) == nil, "combat scan is blocked")
inCombat = false
inRaid = true
units.raid1, units.raid2 = units.player, units.party1
raidCount = 2
assert(ns.PaladinBlessings.Scan(ns, cfg, {}, {}, 300) ~= nil, "raid uses priority blessing logic")
inRaid = false
units.party4.class = "PALADIN"
assert(ns.PaladinBlessings.Scan(ns, cfg, {}, {}, 300) ~= nil, "multiple paladins use priority blessing logic")
units.party4.class = "MAGE"

local cases = {
    { "WARRIOR", "arms", 19740 }, { "WARRIOR", "protection", 20217 },
    { "PALADIN", "retribution", 19740 }, { "PALADIN", "protection", 20217 },
    { "PALADIN", "holy", 19742 }, { "HUNTER", "beastmastery", 19740 },
    { "ROGUE", "combat", 19740 }, { "PRIEST", "holy", 19742 },
    { "SHAMAN", "restoration", 19742 }, { "SHAMAN", "elemental", 19742 },
    { "SHAMAN", "enhancement", 19740 }, { "MAGE", "fire", 19742 },
    { "WARLOCK", "affliction", 20217 }, { "DRUID", "restoration", 19742 },
    { "DRUID", "balance", 19742 }, { "DRUID", "feraldps", 19740 },
    { "DRUID", "feraltank", 20217 },
}
units.party2.dead, units.party3.dead, units.party4.dead = true, true, true
for _, case in ipairs(cases) do
    units.party1.class = case[1]
    units.party1.role = "NONE"
    cfg.blessingSpecializations["party1-guid"] = case[2]
    buffs.party1 = nil
    local expectedUnit = "party1"
    if case[1] == "PALADIN" then
        units.party1.class = "MAGE"
        cfg.blessingSpecializations["player-guid"] = case[2]
        buffs.player = nil
        buff("party1", 19742)
        expectedUnit = "player"
    else
        cfg.blessingSpecializations["player-guid"] = nil
        buff("player", 19742)
    end
    action = blessing()
    assert(action.unit == expectedUnit and action.spellID == case[3],
        "incorrect priority for " .. case[1] .. " " .. tostring(case[2]))
end

units.player.dead, units.party1.dead = true, true
buff("player", 465)
action = blessing()
assert(not action.spellID and action.statusText == ns.L.PALADIN_BLESSING_NO_TARGET,
    "no eligible members must not be reported as buffed")
assert(paladin.GetSummaryStatus(ns).text == ns.L.PALADIN_BLESSING_NO_TARGET,
    "the summary must not report ready without eligible members")

units.player.dead, units.party1.dead, units.party2.dead = false, false, false
units.party1.class, units.party1.role = "WARRIOR", "TANK"
units.party2.class, units.party2.role = "WARRIOR", "DAMAGER"
local points = { 0, 0, 0 }
C_ClassTalents = { GetActiveConfigID = function() return 1 end }
C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 1 } } end,
    GetGroupDisplayInfoByTreeID = function()
        return {
            { displayName = "localized holy", groupID = 1, skillLineID = 594 },
            { displayName = "localized protection", groupID = 2, skillLineID = 267 },
            { displayName = "localized retribution", groupID = 3, skillLineID = 184 },
        }
    end,
    GetGroupCurrencyInfo = function(_, groups)
        local result = {}
        for _, group in ipairs(groups) do
            local value = points[group]
            if value ~= nil then
                result[#result + 1] = { traitNodeGroupID = group, currencyInfos = { { spent = value } } }
            end
        end
        return result
    end,
}
local function reminder()
    paladin.RefreshState(ns)
    for _, item in ipairs(paladin.GetActionDescriptors(ns)) do
        if item.key == "righteousFury" then return item end
    end
    error("missing reminder")
end
known[25780], known[1328548] = true, true
cfg.trackRighteousFury = true
points = { 14, nil, 31 }
assert(reminder().visible == false, "31 points identifies retribution despite an unreadable tree")
points = { 15, 20, 10 }
local r = reminder()
assert(r.visible and r.label == ns.L.LABEL_RIGHTEOUS_FURY and r.borderState == "alert",
    "protection warns about missing fury")
points = { 31, 0, 0 }
buffs.party1 = nil
r = reminder()
assert(r.label == ns.L.PALADIN_OATH_NAME and r.unit == "party1" and r.spellID == 1328548
    and r.borderState == "alert", "holy warns about missing oath on the tank")
buff("party1", 1328548)
assert(reminder().borderState == "ok", "active oath removes warning")
units.party2.role = "TANK"
r = reminder()
assert(not r.spellID and r.statusText == ns.L.PALADIN_OATH_TANK_UNKNOWN,
    "multiple tanks require manual selection")
units.target = units.party2
assert(paladin.HandleSlashCommand(ns, "oath", "target"))
assert(reminder().unit == "party2", "manual tank selection targets the selected member")
assert(paladin.HandleSlashCommand(ns, "oath", "auto"))
assert(not reminder().spellID, "auto clears the manual selection")
points = { 20, nil, 5 }
r = reminder()
assert(r.label == ns.L.PALADIN_OATH_NAME and r.statusText == ns.L.PALADIN_OATH_TANK_UNKNOWN,
    "an omitted zero-point tree is recognized below 31 points")
points = { 20, 20, 5 }
assert(reminder().statusText == ns.L.PALADIN_SPEC_UNKNOWN, "tied trees do not guess a specialization")
points = { 0, 0, 0 }
assert(reminder().statusText == ns.L.PALADIN_SPEC_UNKNOWN, "zero points do not guess a specialization")
points = { 0, 31, 0 }
cfg.trackRighteousFury = false
r = reminder()
assert(r.borderState ~= "alert" and r.statusText == ns.L.LABEL_OPTIONAL_OFF,
    "protection respects the fury tracking toggle")
points = { 31, 0, 0 }
units.party2.role = "DAMAGER"
known[1328548] = nil
buffs.party1 = nil
r = reminder()
assert(not r.spellID and r.statusText == ns.L.LABEL_NOT_LEARNED,
    "an unlearned oath is not reported as missing")
known[1328548] = true
invisible.party1 = true
r = reminder()
assert(not r.spellID and r.statusText == ns.L.PALADIN_BLESSING_SCAN_FAILED,
    "an invisible tank does not offer a blind cast")
invisible.party1 = nil
buffs.party1 = "error"
r = reminder()
assert(not r.spellID and r.statusText == ns.L.PALADIN_BLESSING_SCAN_FAILED,
    "an unreadable tank buff does not offer a blind cast")
buffs.party1 = nil
inGroup = false
r = reminder()
assert(not r.spellID and r.statusText == ns.L.PALADIN_OATH_TANK_UNKNOWN,
    "no group does not select a tank")
inGroup = true
units.target = units.party1
assert(paladin.HandleSlashCommand(ns, "oath", "target"))
units.party1.dead = true
assert(not reminder().spellID, "a dead manually selected tank is not targeted")
units.party1.dead = false
local originalGuid = units.party1.guid
units.party1.guid = "new-member-guid"
units.party1.role = "DAMAGER"
assert(not reminder().spellID, "a stored selection does not follow a reused party slot")
units.party1.guid = originalGuid

units.player.dead, units.party2.dead, units.party3.dead, units.party4.dead = true, true, true, true
units.party1.class, units.party1.role, units.party1.dead = "ROGUE", "DAMAGER", false
units.party2.class = "PALADIN"
cfg.blessingSpecializations["party1-guid"] = "combat"
local sets = {
    MIGHT = { [19740] = true, [25782] = true },
    WISDOM = { [19742] = true, [25894] = true },
    KINGS = { [20217] = true, [25898] = true },
}
local learned = { MIGHT = { spellID = 19740 }, WISDOM = { spellID = 19742 }, KINGS = { spellID = 20217 } }
local function scan()
    return assert(ns.PaladinBlessings.Scan(ns, cfg, learned, sets, 300))
end
buff("party1", 19740, 600, "party2")
local result = scan()
assert(result.nextBlessingKey == "KINGS", "foreign preferred blessing selects the next free blessing")
buffs.party1[2] = { spellId = 25898, expirationTime = clock + 600, sourceUnit = "party2" }
result = scan()
assert(not result.nextUnit and result.problems[1].reason == ns.L.PALADIN_BLESSING_ALL_COVERED,
    "both supported foreign blessings produce a warning instead of a third blessing")
buff("party1", 20217, 600)
result = scan()
assert(result.nextBlessingKey == "MIGHT",
    "fresh own lower-priority blessing is replaced when the preferred blessing is free")
assert(result.missingUnits[1].isExpiring == false and result.actuallyMissingCount == 1,
    "a fresh non-preferred own blessing is counted as actually missing the desired blessing")
buff("party1", 20217, 10)
result = scan()
assert(result.nextBlessingKey == "MIGHT" and result.expiringCount == 1,
    "expiring own blessing permits the best free blessing")
assert(result.missingUnits[1] and result.missingUnits[1].remaining == 10
    and result.missingUnits[1].expirationTime == clock + 10,
    "expiring own blessing preserves remaining and expirationTime")
buffs.party1[2] = { spellId = 19740, expirationTime = clock + 600, sourceUnit = "party2" }
result = scan()
assert(result.nextBlessingKey == "KINGS", "expiring own blessing is refreshed when the better blessing is foreign")
buff("party1", 19740, 600)
buffs.party1[1].sourceUnit = nil
result = scan()
assert(not result.nextUnit and result.problems[1].reason == ns.L.PALADIN_BLESSING_SCAN_FAILED,
    "an unknown caster never triggers a guessed blessing")
buffs.party1[1].sourceUnit = "not-a-unit"
assert(not scan().nextUnit, "an unavailable caster never triggers a guessed blessing")
buff("party1", 19740, 600, "party3")
assert(not scan().nextUnit, "a non-paladin caster must not be mistaken for another paladin")
buff("party1", 19740, 600, "party2")
learned.KINGS = nil
result = scan()
assert(not result.nextUnit and string.find(result.problems[1].reason, "not learned", 1, true),
    "an unlearned next priority does not silently fall back")
learned.KINGS = { spellID = 20217 }
inRaid, raidCount = true, 2
units.raid1, units.raid2 = units.player, units.party1
buffs.raid2 = buffs.party1
result = scan()
assert(result.nextUnit == "raid2" and result.nextBlessingKey == "KINGS",
    "raid uses the same caster-aware priorities with the raid unit as target")
units.target = units.party1
units.party1.class = "WARRIOR"
assert(ns.PaladinBlessings.SetSpec(ns, cfg, "target", "tank"), "raid target can receive a manual specialization")
assert(ns.PaladinBlessings.SetSpec(ns, cfg, "raid2", "damage"), "raid unit can receive a manual specialization")
assert(not ns.PaladinBlessings.SetSpec(ns, cfg, "raid3", "damage"), "raid unit outside the roster is rejected")

inRaid = false
local spellIds = { MIGHT = 19740, WISDOM = 19742, KINGS = 20217 }
local priorityCases = {
    { "WARRIOR", "arms", "MIGHT", "KINGS" }, { "WARRIOR", "fury", "MIGHT", "KINGS" },
    { "WARRIOR", "protection", "KINGS", "MIGHT" },
    { "PALADIN", "holy", "WISDOM", "KINGS" }, { "PALADIN", "protection", "KINGS", "WISDOM" },
    { "PALADIN", "retribution", "MIGHT", "KINGS" },
    { "HUNTER", "beastmastery", "MIGHT", "KINGS" },
    { "HUNTER", "marksmanship", "MIGHT", "KINGS" }, { "HUNTER", "survival", "MIGHT", "KINGS" },
    { "ROGUE", "assassination", "MIGHT", "KINGS" }, { "ROGUE", "combat", "MIGHT", "KINGS" },
    { "ROGUE", "subtlety", "MIGHT", "KINGS" },
    { "PRIEST", "discipline", "WISDOM", "KINGS" }, { "PRIEST", "holy", "WISDOM", "KINGS" },
    { "PRIEST", "shadow", "WISDOM", "KINGS" },
    { "MAGE", "arcane", "WISDOM", "KINGS" }, { "MAGE", "fire", "WISDOM", "KINGS" },
    { "MAGE", "frost", "WISDOM", "KINGS" },
    { "WARLOCK", "affliction", "KINGS", "WISDOM" }, { "WARLOCK", "demonology", "KINGS", "WISDOM" },
    { "WARLOCK", "destruction", "KINGS", "WISDOM" },
    { "SHAMAN", "restoration", "WISDOM", "KINGS" }, { "SHAMAN", "elemental", "WISDOM", "KINGS" },
    { "SHAMAN", "enhancement", "MIGHT", "KINGS" },
    { "DRUID", "restoration", "WISDOM", "KINGS" }, { "DRUID", "balance", "WISDOM", "KINGS" },
    { "DRUID", "feraldps", "MIGHT", "KINGS" }, { "DRUID", "feraltank", "KINGS", "MIGHT" },
}
for _, case in ipairs(priorityCases) do
    units.party1.class, units.party1.role = case[1], "NONE"
    cfg.blessingSpecializations["party1-guid"] = case[2]
    buff("party1", spellIds[case[3]], 600, "party2")
    assert(scan().nextBlessingKey == case[4], "incorrect second priority for " .. case[1])
    buffs.party1[2] = { spellId = spellIds[case[4]], expirationTime = clock + 600, sourceUnit = "party2" }
    local caseResult = scan()
    assert(not caseResult.nextUnit and caseResult.problems[1].reason == ns.L.PALADIN_BLESSING_ALL_COVERED,
        "both supported foreign priorities must suppress a third blessing for " .. case[1])
end

units.party1.class, units.party1.role = "ROGUE", "DAMAGER"
cfg.blessingSpecializations["party1-guid"] = "combat"
buff("party1", 19740, 600, "party2")
action = blessing()
assert(action.unit == "party1" and action.spellID == 20217,
    "main button offers Kings when another paladin supplies Might")
buffs.party1[1].sourceUnit = nil
action = blessing()
assert(not action.spellID and string.find(action.statusText, "buff scan unavailable", 1, true),
    "main button does not cast when the caster cannot be read")

-- Uniform classes (same priority across all specs) and unambiguous roles must resolve without inspect.
ns.SpecInspector.ResetCache()
cfg.blessingSpecializations = {}
timers = {}
inspectUnit = nil
local noInspectCases = {
    { "HUNTER", "NONE", 19740 },
    { "ROGUE", "NONE", 19740 },
    { "PRIEST", "NONE", 19742 },
    { "MAGE", "NONE", 19742 },
    { "WARLOCK", "NONE", 20217 },
    { "WARRIOR", "DAMAGER", 19740 },
    { "WARRIOR", "TANK", 20217 },
}
for _, case in ipairs(noInspectCases) do
    units.party1.class, units.party1.role = case[1], case[2]
    buffs.party1 = nil
    action = blessing()
    assert(action.unit == "party1" and action.spellID == case[3],
        "expected blessing without inspect for " .. case[1] .. " " .. case[2])
    assert(inspectUnit == nil, "unexpected inspect for " .. case[1] .. " " .. case[2])
end

-- Ambiguous Druid DAMAGER inspects talent tree; feral + DAMAGER -> Might, feral + NONE -> unknown.
Constants = { TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 } }
C_Traits = {
    HasValidInspectData = function() return true end,
    GetConfigInfo = function(configID)
        if configID == -1 then return { ID = -1, treeIDs = { 1300 } } end
    end,
    GetGroupDisplayInfoByTreeID = function(treeID)
        if treeID == 1300 then
            return {
                { groupID = 1, skillLineID = 574, displayName = "Balance" },
                { groupID = 2, skillLineID = 134, displayName = "Feral Combat" },
                { groupID = 3, skillLineID = 573, displayName = "Restoration" },
            }
        end
        return {}
    end,
    GetGroupCurrencyInfo = function()
        return {
            { traitNodeGroupID = 2, currencyInfos = { { spent = 31 } } },
        }
    end,
}
clock = 400
units.party1.class, units.party1.role = "DRUID", "DAMAGER"
buffs.party1 = nil
action = blessing()
assert(not action.spellID and string.find(action.statusText, "unknown specialization", 1, true),
    "uninspected druid damager must not be guessed")
assert(inspectUnit == "party1", "ambiguous druid damager triggers inspect")
frames[1].handler(frames[1], "INSPECT_READY", "party1-guid")
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740,
    "inspected feral druid with DAMAGER role selects Might")
units.party1.role = "NONE"
action = blessing()
assert(not action.spellID and string.find(action.statusText, "unknown specialization", 1, true),
    "inspected feral druid without role must not guess tank vs dps")
assert(not ns.PaladinBlessings.SetSpec(ns, cfg, "party1", "feral"),
    "legacy feral specialization must not guess dps without a role")
units.party1.role = "DAMAGER"
assert(ns.PaladinBlessings.SetSpec(ns, cfg, "party1", "feral"),
    "legacy feral specialization uses an explicit damager role")

print("Paladin blessing tests passed")
