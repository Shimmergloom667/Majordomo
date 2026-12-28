-- Unit tests for lightweight second-accurate Core buff timer updates in Core/UI.lua.

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ locale = "enUS", clock = 1000 })
env:LoadFile("Locale.lua")
env:LoadFile("Core/ActionUtil.lua")

-- Track created FontStrings and ActionButtons so we can inspect live text & write counts.
local trackedButtons = {}
local trackedFooters = {}

local function MakeFontString()
    local fs = { text = "", writes = 0 }
    function fs.ClearAllPoints() end
    function fs.SetPoint() end
    function fs.SetJustifyH() end
    function fs.SetTextColor() end
    function fs.Show() end
    function fs.Hide() end
    function fs:SetText(t)
        self.text = tostring(t or "")
        self.writes = self.writes + 1
    end
    return fs
end

local function MakeTexture()
    local tex = {}
    function tex.SetAllPoints() end
    function tex.SetPoint() end
    function tex.SetHeight() end
    function tex.SetSize() end
    function tex.SetColorTexture() end
    function tex.Show() end
    function tex.Hide() end
    function tex.IsShown() return false end
    return tex
end

local function MakeRichFrame(_, name)
    local f = {
        name = name,
        shown = false,
        scale = 1,
        level = 10,
        point = { "CENTER", nil, "CENTER", 0, 0 },
        scripts = {},
        fontStrings = {},
    }
    function f.SetSize() end
    function f.SetHeight() end
    function f:SetFrameLevel(l) self.level = l end
    function f:GetFrameLevel() return self.level end
    function f.SetClampedToScreen() end
    function f.SetMovable() end
    function f.EnableMouse() end
    function f.RegisterForDrag() end
    function f.RegisterForClicks() end
    function f:SetScript(ev, fn) self.scripts[ev] = fn end
    function f.SetAllPoints() end
    function f.ClearAllPoints() end
    function f:SetPoint(p, rel, rp, x, y) self.point = { p, rel, rp, x or 0, y or 0 } end
    function f:GetPoint() return unpack(self.point) end
    function f:SetScale(s) self.scale = s end
    function f:GetScale() return self.scale end
    function f.SetParent() end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f.CreateTexture() return MakeTexture() end
    function f:CreateFontString()
        local fs = MakeFontString()
        self.fontStrings[#self.fontStrings + 1] = fs
        return fs
    end
    return f
end

_G.CreateFrame = MakeRichFrame

env.ns.Theme = {
    GetPalette = function()
        return {
            isBlizzard = false,
            inset = 1,
            headerBg = { 0, 0, 0, 1 },
            sep = { 0, 0, 0, 1 },
            titleColor = { 1, 1, 1 },
            footerBg = { 0, 0, 0, 1 },
            gripBg = { 0, 0, 0, 1 },
            gripPip = { 1, 1, 1, 1 },
            accent = { 0.4, 0.7, 1.0 },
        }
    end,
    ApplyBackdrop = function() end,
    ApplyFont = function() end,
    CreateThemedButton = function()
        local b = MakeRichFrame()
        function b.SetEnabledState() end
        return b
    end,
    PaintThemedButton = function() end,
    CreateThemedCheckbox = function()
        local c = MakeRichFrame()
        function c.SetChecked() end
        return c
    end,
    PaintThemedCheckbox = function() end,
    RegisterListener = function() end,
}

env.ns.SecureButtons = {
    CreateActionButton = function(parent, globalName)
        local btn = MakeRichFrame(parent, globalName)
        btn.badge = ""
        btn.badgeWrites = 0
        function btn.SetSpellAction() end
        function btn.SetBorderState() end
        function btn:SetBadge(text)
            self.badge = tostring(text or "")
            self.badgeWrites = self.badgeWrites + 1
        end
        function btn.SetTopBadge() end
        function btn.SetHasMenu() end
        function btn.SetButtonSize() end
        trackedButtons[globalName] = { button = btn, row = parent }
        return btn
    end,
}

env:LoadFile("Core/UI.lua")
local UI = env.ns.UI
local L = env.ns.L

-- Mock module with:
--  1. selfBuff: expires at t=1061 (starts at 61s = "1m")
--  2. groupBuff: expires at t=1010 (starts at 10s = "10s")
--  3. staticBtn: no timer
local currentDescs
local currentSummary
env.ns.activeModule = {
    displayName = "Test",
    GetActionDescriptors = function()
        return currentDescs
    end,
    GetSummaryStatus = function()
        return currentSummary
    end,
}

currentDescs = {
    {
        key = "selfBuff",
        globalName = "TestBtnSelfBuff",
        section = "buffs",
        label = "Armor",
        spellID = 168,
        badge = "1m",
        statusText = string.format("%s (%s)", L.LABEL_ACTIVE, "1m"),
        borderState = "warn",
        timer = { expirationTime = 1061, statusBase = L.LABEL_ACTIVE },
    },
    {
        key = "groupBuff",
        globalName = "TestBtnGroupBuff",
        section = "buffs",
        label = "Intellect",
        spellID = 1459,
        badge = "10s",
        statusText = string.format("%s (%s)", L.LABEL_ALL_BUFFED, "10s"),
        borderState = "ok",
        timer = { expirationTime = 1010, statusBase = L.LABEL_ALL_BUFFED },
    },
    {
        key = "staticBtn",
        globalName = "TestBtnStatic",
        section = "utility",
        label = "Water",
        spellID = 5504,
        badge = "20",
        statusText = "20 in bags",
        borderState = "ok",
    },
}
currentSummary = {
    text = "Armor: 1m",
    color = { 0.95, 0.78, 0.30 },
    timer = { expirationTime = 1061, prefix = "Armor" },
}

-- Capture footerText FontString via the frame created with LABEL_READY during UI.Init()
local origCreateFrame = _G.CreateFrame
_G.CreateFrame = function(ft, name, parent)
    local f = origCreateFrame(ft, name, parent)
    local origCreateFS = f.CreateFontString
    function f:CreateFontString(...)
        local fs = origCreateFS(self, ...)
        trackedFooters[#trackedFooters + 1] = fs
        return fs
    end
    return f
end

UI.Init()
UI.Refresh()

local selfEntry = trackedButtons.TestBtnSelfBuff
local groupEntry = trackedButtons.TestBtnGroupBuff
local staticEntry = trackedButtons.TestBtnStatic
local selfStatusFS = selfEntry.row.fontStrings[2]
local groupStatusFS = groupEntry.row.fontStrings[2]

local footerFS = nil
for i = 1, #trackedFooters do
    if trackedFooters[i].text == "Armor: 1m" then
        footerFS = trackedFooters[i]
        break
    end
end
assert(footerFS ~= nil, "Expected to locate footer FontString")

-- 1. Calling UpdateTimers at same timestamp does ZERO writes
local selfBadgeWrites0 = selfEntry.button.badgeWrites
local selfStatusWrites0 = selfStatusFS.writes
local groupBadgeWrites0 = groupEntry.button.badgeWrites
local staticBadgeWrites0 = staticEntry.button.badgeWrites
local footerWrites0 = footerFS.writes

UI.UpdateTimers()
assert(selfEntry.button.badgeWrites == selfBadgeWrites0, "No badge write expected when bucket unchanged")
assert(selfStatusFS.writes == selfStatusWrites0, "No status write expected when bucket unchanged")
assert(groupEntry.button.badgeWrites == groupBadgeWrites0, "No group badge write expected when bucket unchanged")
assert(footerFS.writes == footerWrites0, "No footer write expected when bucket unchanged")

-- 2. Half-second tick at t=1000.5 (groupBuff = 9.5s -> 9s; selfBuff = 60.5s -> still 1m)
env.clock = 1000.5
UI.UpdateTimers()
assert(selfEntry.button.badge == "1m" and selfEntry.button.badgeWrites == selfBadgeWrites0,
    "selfBuff at 60.5s must stay at 1m without writing")
assert(groupEntry.button.badge == "9s" and groupStatusFS.text == "All buffed (9s)",
    "groupBuff at 9.5s should update to 9s, got: " .. groupEntry.button.badge .. " / " .. groupStatusFS.text)
assert(staticEntry.button.badge == "20" and staticEntry.button.badgeWrites == staticBadgeWrites0,
    "Static button without timer must never be touched")

-- 3. At t=1001.0 (groupBuff = 9.0s -> still 9s; selfBuff = 60.0s -> still 1m): zero writes!
local groupWritesAfter9 = groupEntry.button.badgeWrites
env.clock = 1001.0
UI.UpdateTimers()
assert(groupEntry.button.badgeWrites == groupWritesAfter9, "Same integer second must not rewrite badge")

-- 4. Transition 60s -> 59s at t=1001.5 (selfBuff = 59.5s -> 59s; footer = "Armor: 59s")
env.clock = 1001.5
UI.UpdateTimers()
assert(selfEntry.button.badge == "59s" and selfStatusFS.text == "Active (59s)",
    "selfBuff must transition cleanly from 1m to 59s, got: " .. selfEntry.button.badge)
assert(footerFS.text == "Armor: 59s", "Footer summary timer must transition to 59s, got: " .. footerFS.text)
assert(groupEntry.button.badge == "8s", "groupBuff should count down to 8s, got: " .. groupEntry.button.badge)

-- 5. Combat safety: button timers continue ticking in combat without aura API calls,
--    and combat-paused footer is NEVER overwritten!
env.inCombat = true
env.auraApiCalls = 0
UI.UpdateCombatIndicator(true)
assert(footerFS.text == L.LABEL_COMBAT_PAUSED)
local combatFooterWrites = footerFS.writes

env.clock = 1002.5 -- selfBuff = 58.5s -> 58s, groupBuff = 7.5s -> 7s
UI.UpdateTimers()
assert(env.auraApiCalls == 0, "UpdateTimers must never call C_UnitAuras")
assert(selfEntry.button.badge == "58s" and selfStatusFS.text == "Active (58s)",
    "Button timer should keep ticking in combat")
assert(groupEntry.button.badge == "7s", "Group timer should keep ticking in combat")
assert(footerFS.text == L.LABEL_COMBAT_PAUSED and footerFS.writes == combatFooterWrites,
    "UpdateTimers must never overwrite combat-paused footer during combat")
env.inCombat = false

-- 6. Clamps cleanly at 0s after expiration without negative values or extra writes
env.clock = 1012.0 -- groupBuff expired 2s ago
UI.UpdateTimers()
assert(groupEntry.button.badge == "0s" and groupStatusFS.text == "All buffed (0s)",
    "Expired timer must clamp cleanly to 0s")
local groupWritesAtZero = groupEntry.button.badgeWrites
env.clock = 1015.0
UI.UpdateTimers()
assert(groupEntry.button.badgeWrites == groupWritesAtZero, "Clamped 0s timer must not keep rewriting")

-- 7. Hidden window skips updates; SetShown(true) snaps timers immediately
UI.SetShown(false)
local writesWhileHidden = selfEntry.button.badgeWrites
env.clock = 1020.0 -- selfBuff = 41s
UI.UpdateTimers()
assert(selfEntry.button.badgeWrites == writesWhileHidden, "Hidden window must skip timer updates")
UI.SetShown(true)
assert(selfEntry.button.badge == "41s" and selfStatusFS.text == "Active (41s)",
    "Showing window must snap timers to current remaining seconds immediately")

print("UI timer countdown tests passed")
