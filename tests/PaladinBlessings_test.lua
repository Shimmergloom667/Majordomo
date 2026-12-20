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
local inspectUnit

function GetLocale() return "enUS" end
function GetTime() return clock end
function IsInGroup() return true end
function IsInRaid() return inRaid end
function GetNumSubgroupMembers() return 4 end
function UnitExists(unit) return units[unit] ~= nil end
function UnitClass(unit) return units[unit].class, units[unit].class end
function UnitName(unit) return units[unit].name end
function UnitGUID(unit) return units[unit].guid end
function UnitIsUnit(first, second) return units[first].guid == units[second].guid end
function UnitGroupRolesAssigned(unit) return units[unit].role or "NONE" end
function UnitIsVisible() return true end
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

local function buff(unit, id, remaining)
    buffs[unit] = { { spellId = id, expirationTime = clock + (remaining or 600) } }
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
buff("player", 19742)
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740, "rogue needs Might")
buff("party1", 20217)
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740, "wrong blessing is not sufficient")
buff("party1", 19740)
action = blessing()
assert(action.unit == "party2" and action.spellID == 20217, "warrior tank needs Kings")
buff("party2", 20217)
buff("party3", 19742)
buff("party4", 19742)
action = blessing()
assert(not action.spellID and action.statusText == ns.L.LABEL_ALL_BUFFED, "complete group is not recast")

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
blessing()
assert(inspectUnit == "party1", "ambiguous player is inspected")
frames[1].handler(frames[1], "INSPECT_READY", "party1-guid")
action = blessing()
assert(action.unit == "party1" and action.spellID == 19740, "C_Traits inspect result selects enhancement (Might)")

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
assert(ns.PaladinBlessings.Scan(ns, cfg, {}, {}, 300) == nil, "raid keeps existing behavior")
inRaid = false
units.party4.class = "PALADIN"
assert(ns.PaladinBlessings.Scan(ns, cfg, {}, {}, 300) == nil, "multiple paladins keep existing behavior")
units.party4.class = "MAGE"

local cases = {
    { "WARRIOR", "damage", 19740 }, { "WARRIOR", "tank", 20217 },
    { "PALADIN", "retribution", 20217 }, { "PALADIN", "protection", 20217 },
    { "PALADIN", "holy", 19742 }, { "HUNTER", nil, 20217 },
    { "ROGUE", nil, 19740 }, { "PRIEST", nil, 19742 },
    { "SHAMAN", "restoration", 19742 }, { "SHAMAN", "elemental", 19742 },
    { "SHAMAN", "enhancement", 19740 }, { "MAGE", nil, 19742 },
    { "WARLOCK", nil, 20217 }, { "DRUID", "restoration", 19742 },
    { "DRUID", "balance", 19742 }, { "DRUID", "feral", 20217 },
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

print("Paladin blessing tests passed")
