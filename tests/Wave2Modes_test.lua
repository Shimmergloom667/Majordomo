-- Verifies Wave 2 features:
-- - UI.BuildVisibilityDriver (solo / group / combat combinations)
-- - UI.IsActionHidden / UI.SetActionHidden (per-module + combat protection)
-- - LayoutMode.SnapValue (grid snapping)
-- - KeybindMode (NormalizeKey, FormatKeyShort, SetBind dedup, ClearBind, ApplyAll, combat guard)

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ locale = "enUS" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/FlyoutMenu.lua")
env:LoadFile("Core/KeybindMode.lua")
env:LoadFile("Core/LayoutMode.lua")
env:LoadFile("Core/UI.lua")

local UI = env.ns.UI
local KeybindMode = env.ns.KeybindMode
local LayoutMode = env.ns.LayoutMode
local ui = env.ns.db.ui

-- 1. Visibility driver combinations
ui.shown = true
ui.showSolo = true
ui.showGroup = true
ui.hideInCombat = false
assert(UI.BuildVisibilityDriver() == nil, "All visible without combat hide should return nil")

ui.hideInCombat = true
assert(UI.BuildVisibilityDriver() == "[combat] hide; show", "Combat hide only should produce [combat] hide; show")

ui.showSolo = false
ui.showGroup = true
ui.hideInCombat = false
assert(UI.BuildVisibilityDriver() == "[group] show; hide", "Group-only should produce [group] show; hide")

ui.hideInCombat = true
assert(UI.BuildVisibilityDriver() == "[combat] hide; [group] show; hide", "Group-only + combat hide mismatch")

ui.showSolo = true
ui.showGroup = false
ui.hideInCombat = false
assert(UI.BuildVisibilityDriver() == "[group] hide; show", "Solo-only should produce [group] hide; show")

ui.showSolo = false
ui.showGroup = false
assert(UI.BuildVisibilityDriver() == "hide", "Neither solo nor group should return hide")

ui.showSolo = true
ui.showGroup = true
ui.shown = false
assert(UI.BuildVisibilityDriver() == "hide", "User hidden window must always return hide")
ui.shown = true

-- Combat blocks visibility setters
ui.hideInCombat = true
env.inCombat = true
UI.SetHideInCombat(false)
assert(UI.IsHideInCombat() == true, "SetHideInCombat must be blocked in combat")
env.inCombat = false
UI.SetHideInCombat(false)
assert(UI.IsHideInCombat() == false, "SetHideInCombat should succeed out of combat")

-- 2. Hidden actions per module
assert(UI.IsActionHidden("SHAMAN", "recall") == false, "Default action must not be hidden")
UI.SetActionHidden("SHAMAN", "recall", true)
assert(UI.IsActionHidden("SHAMAN", "recall") == true, "Action should be marked hidden")
assert(UI.IsActionHidden("MAGE", "recall") == false, "Hidden actions must be scoped per module")

env.inCombat = true
UI.SetActionHidden("SHAMAN", "recall", false)
assert(UI.IsActionHidden("SHAMAN", "recall") == true, "SetActionHidden must be blocked in combat")
env.inCombat = false
UI.SetActionHidden("SHAMAN", "recall", false)
assert(UI.IsActionHidden("SHAMAN", "recall") == false, "Action should be unhidden out of combat")

-- 3. LayoutMode snapping
assert(LayoutMode.SnapValue(23, 16, true) == 16, "23 snaps to 16")
assert(LayoutMode.SnapValue(25, 16, true) == 32, "25 snaps to 32")
assert(LayoutMode.SnapValue(-25, 16, true) == -32, "-25 snaps to -32")
assert(LayoutMode.SnapValue(23.4, 16, false) == 23, "Snap disabled rounds to nearest integer")

-- 4. KeybindMode key normalization & short formatting
assert(KeybindMode.NormalizeKey("LSHIFT", true, false, false) == nil, "Pure modifier must be ignored")
assert(KeybindMode.NormalizeKey("LeftButton", false, false, false) == nil, "LeftButton must be ignored")
assert(KeybindMode.NormalizeKey("q", true, false, false) == "SHIFT-Q", "Shift+q normalizes to SHIFT-Q")
assert(KeybindMode.NormalizeKey("1", true, true, true) == "ALT-CTRL-SHIFT-1", "Modifier order must be ALT-CTRL-SHIFT")
assert(KeybindMode.NormalizeKey("Button4", false, true, false) == "CTRL-BUTTON4", "Button4 maps to BUTTON4")
assert(KeybindMode.NormalizeKey("MiddleButton", false, false, false) == "BUTTON3", "MiddleButton maps to BUTTON3")
assert(KeybindMode.NormalizeKey("ESCAPE", true, false, false) == "ESCAPE", "Escape stays ESCAPE")

assert(KeybindMode.FormatKeyShort("SHIFT-Q") == "S-Q", "SHIFT-Q -> S-Q")
assert(KeybindMode.FormatKeyShort("CTRL-ALT-1") == "C-A-1", "CTRL-ALT-1 -> C-A-1")
assert(KeybindMode.FormatKeyShort("MOUSEWHEELUP") == "WU", "MOUSEWHEELUP -> WU")
assert(KeybindMode.FormatKeyShort("BUTTON4") == "M4", "BUTTON4 -> M4")
assert(KeybindMode.FormatKeyShort("NUMPAD5") == "N5", "NUMPAD5 -> N5")

-- 5. Keybind storage, deduplication, and override binding application
KeybindMode.SetBind("SHAMAN", "totem_earth", "SHIFT-Q")
assert(KeybindMode.GetBind("SHAMAN", "totem_earth") == "SHIFT-Q", "Bind should be stored")

-- Binding the same key to another action in the same module moves it cleanly
KeybindMode.SetBind("SHAMAN", "totem_fire", "SHIFT-Q")
assert(KeybindMode.GetBind("SHAMAN", "totem_earth") == nil, "Duplicate keybind must be removed from previous action")
assert(KeybindMode.GetBind("SHAMAN", "totem_fire") == "SHIFT-Q", "New action must receive keybind")

-- ClearBind and ClearModuleBinds
assert(KeybindMode.ClearBind("SHAMAN", "totem_fire") == true, "ClearBind should return true when removing")
assert(KeybindMode.GetBind("SHAMAN", "totem_fire") == nil, "Bind must be cleared")

KeybindMode.SetBind("SHAMAN", "totem_earth", "F1")
KeybindMode.SetBind("SHAMAN", "totem_fire", "F2")
KeybindMode.ClearModuleBinds("SHAMAN")
assert(KeybindMode.GetBind("SHAMAN", "totem_earth") == nil and KeybindMode.GetBind("SHAMAN", "totem_fire") == nil,
    "ClearModuleBinds must clear all binds for module")

-- ApplyAll sets override bindings out of combat and defers during combat
local cleared = 0
local applied = {}
_G.ClearOverrideBindings = function()
    cleared = cleared + 1
end
_G.SetOverrideBindingClick = function(_, _, key, btnName, mouseBtn)
    applied[key] = btnName .. ":" .. tostring(mouseBtn)
end
_G.UIParent = {}

env.ns.activeModule = { id = "SHAMAN" }
local mockKeyText = ""
env.ns.UI.GetActionButtons = function()
    return {
        {
            key = "totem_earth",
            globalName = "MajordomoBtnShamanTotemEarth",
            button = {
                SetKeybindText = function(_, txt)
                    mockKeyText = txt
                end,
            },
        },
    }
end

KeybindMode.SetBind("SHAMAN", "totem_earth", "SHIFT-E")
env.inCombat = true
assert(KeybindMode.ApplyAll() == false and KeybindMode.HasPendingApply() == true, "ApplyAll must defer in combat")
env.inCombat = false
assert(KeybindMode.ApplyAll() == true and KeybindMode.HasPendingApply() == false, "ApplyAll should run out of combat")
assert(cleared == 1, "ClearOverrideBindings should be called once")
assert(applied["SHIFT-E"] == "MajordomoBtnShamanTotemEarth:LeftButton", "SetOverrideBindingClick target mismatch")
assert(mockKeyText == "S-E", "Short keybind text must be set on button")

print("Wave 2 modes (visibility, hiddenActions, layout, keybinds) tests passed")
