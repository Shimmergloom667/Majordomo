-- Verifies UI layout & scaling getters, setters, clamping, combat protection,
-- and ResetLayout behavior without requiring a live WoW client.

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ locale = "enUS" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/FlyoutMenu.lua")
env:LoadFile("Core/UI.lua")

local UI = env.ns.UI
local FlyoutMenu = env.ns.FlyoutMenu
local ui = env.ns.db.ui

-- Defaults match legacy behavior
assert(UI.GetMiniButtonSize() == 32, "Default miniButtonSize should be 32")
assert(UI.GetMiniGap() == 5, "Default miniGap should be 5")
assert(UI.GetMiniPad() == 7, "Default miniPad should be 7")
assert(UI.GetFullScale() == 1.0, "Default fullScale should be 1.0")
assert(UI.GetFullScalePercent() == 100, "Default fullScalePercent should be 100")

-- Clamping on getters when DB holds out-of-range or invalid values
ui.miniButtonSize = 10
assert(UI.GetMiniButtonSize() == 24, "miniButtonSize must clamp to min 24")
ui.miniButtonSize = 120
assert(UI.GetMiniButtonSize() == 64, "miniButtonSize must clamp to max 64")
ui.miniButtonSize = "bad"
assert(UI.GetMiniButtonSize() == 32, "invalid miniButtonSize must fall back to 32")

ui.miniGap = -5
assert(UI.GetMiniGap() == 0, "miniGap must clamp to min 0")
ui.miniGap = 99
assert(UI.GetMiniGap() == 16, "miniGap must clamp to max 16")

ui.miniPad = -1
assert(UI.GetMiniPad() == 0, "miniPad must clamp to min 0")
ui.miniPad = 50
assert(UI.GetMiniPad() == 16, "miniPad must clamp to max 16")

ui.fullScale = 0.2
assert(UI.GetFullScale() == 0.70, "fullScale must clamp to min 0.70")
assert(UI.GetFullScalePercent() == 70, "fullScalePercent must clamp to 70")
ui.fullScale = 3.0
assert(UI.GetFullScale() == 1.50, "fullScale must clamp to max 1.50")
assert(UI.GetFullScalePercent() == 150, "fullScalePercent must clamp to 150")

-- Setters apply clamped 1px / 1% precision values out of combat
UI.SetMiniButtonSize(50, false)
assert(ui.miniButtonSize == 50 and UI.GetMiniButtonSize() == 50, "SetMiniButtonSize(50) should store 50")
UI.SetMiniButtonSize(45, false)
assert(ui.miniButtonSize == 45 and UI.GetMiniButtonSize() == 45, "SetMiniButtonSize(45) should store 45")
UI.SetMiniButtonSize(5, false)
assert(ui.miniButtonSize == 24, "SetMiniButtonSize(5) should clamp to 24")

UI.SetMiniGap(2, false)
assert(ui.miniGap == 2 and UI.GetMiniGap() == 2, "SetMiniGap(2) should store 2")
UI.SetMiniPad(0, false)
assert(ui.miniPad == 0 and UI.GetMiniPad() == 0, "SetMiniPad(0) should store 0")

UI.SetFullScalePercent(125, false)
assert(UI.GetFullScalePercent() == 125 and math.abs(ui.fullScale - 1.25) < 0.0001, "SetFullScalePercent(125) should store 1.25")
UI.SetFullScalePercent(200, false)
assert(UI.GetFullScalePercent() == 150, "SetFullScalePercent(200) should clamp to 150")

-- Combat lockdown blocks active-mode layout changes and triggers Settings.Refresh to revert widgets
local settingsRefreshCount = 0
env.ns.Settings = {
    Refresh = function()
        settingsRefreshCount = settingsRefreshCount + 1
    end,
}

ui.minimized = true
env.inCombat = true
UI.SetMiniButtonSize(40, false)
assert(ui.miniButtonSize == 24, "miniButtonSize must not change during combat while minimized")
assert(settingsRefreshCount == 1, "Settings.Refresh should run when combat blocks slider change")

UI.SetMiniGap(10, false)
assert(ui.miniGap == 2, "miniGap must not change during combat while minimized")

UI.SetMiniPad(12, false)
assert(ui.miniPad == 0, "miniPad must not change during combat while minimized")

ui.minimized = false
UI.SetFullScalePercent(85, false)
assert(UI.GetFullScalePercent() == 150, "fullScale must not change during combat while expanded")

UI.ResetLayout(false)
assert(ui.miniButtonSize == 24, "ResetLayout must be blocked during combat")

-- ResetLayout restores layout defaults while preserving separate full/mini positions & theme
env.inCombat = false
ui.fullPos = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 123, y = -45 }
ui.miniPos = { point = "BOTTOMRIGHT", relativePoint = "BOTTOMRIGHT", x = -220, y = 40 }
ui.theme = "ellesmere"
ui.miniOrientation = "vertical"
ui.miniMaxPerLine = 4
UI.SetMiniButtonSize(50, false)
UI.SetMiniGap(2, false)
UI.SetMiniPad(0, false)
UI.SetFullScalePercent(130, false)

-- Menu direction defaults, setters, validation, and reset
assert(FlyoutMenu.GetDirection("full") == "left", "Default full direction should be left")
assert(FlyoutMenu.GetDirection("miniH") == "up", "Default horizontal mini-bar direction should be up")
assert(FlyoutMenu.GetDirection("miniV") == "left", "Default vertical mini-bar direction should be left")

FlyoutMenu.SetDirection("full", "right", false)
FlyoutMenu.SetDirection("miniH", "down", false)
FlyoutMenu.SetDirection("miniV", "right", false)
assert(FlyoutMenu.GetDirection("full") == "right", "full direction should update to right")
assert(FlyoutMenu.GetDirection("miniH") == "down", "miniH direction should update to down")
assert(FlyoutMenu.GetDirection("miniV") == "right", "miniV direction should update to right")

-- Invalid values must be ignored
FlyoutMenu.SetDirection("full", "up", false)
assert(FlyoutMenu.GetDirection("full") == "right", "Invalid direction for full must be ignored")
FlyoutMenu.SetDirection("miniH", "left", false)
assert(FlyoutMenu.GetDirection("miniH") == "down", "Invalid direction for miniH must be ignored")

UI.ResetLayout(true)
assert(ui.miniOrientation == "horizontal", "ResetLayout should reset orientation")
assert(ui.miniMaxPerLine == 0, "ResetLayout should reset wrap")
assert(ui.miniButtonSize == 32, "ResetLayout should reset miniButtonSize")
assert(ui.miniGap == 5, "ResetLayout should reset miniGap")
assert(ui.miniPad == 7, "ResetLayout should reset miniPad")
assert(UI.GetFullScalePercent() == 100, "ResetLayout should reset fullScale")
assert(FlyoutMenu.GetDirection("full") == "left", "ResetLayout should reset full direction")
assert(FlyoutMenu.GetDirection("miniH") == "up", "ResetLayout should reset miniH direction")
assert(FlyoutMenu.GetDirection("miniV") == "left", "ResetLayout should reset miniV direction")
assert(ui.fullPos.point == "TOPLEFT" and ui.fullPos.x == 123 and ui.fullPos.y == -45, "ResetLayout must preserve fullPos")
assert(ui.miniPos.point == "BOTTOMRIGHT" and ui.miniPos.x == -220 and ui.miniPos.y == 40, "ResetLayout must preserve miniPos")
assert(ui.theme == "ellesmere", "ResetLayout must preserve theme")

-- ResetPosition resets both fullPos and miniPos to CENTER
UI.ResetPosition()
assert(ui.fullPos.point == "CENTER" and ui.fullPos.x == 0 and ui.fullPos.y == 0, "ResetPosition should reset fullPos")
assert(ui.miniPos.point == "CENTER" and ui.miniPos.x == 0 and ui.miniPos.y == 0, "ResetPosition should reset miniPos")

-- Wave 1 options: frameless, idleOpacity clamping, autoHighlight, durationBar, cooldownSweep, partyDotsMode, pulseOnWarn
assert(UI.IsMiniFrameless() == false, "Default miniFrameless should be false")
assert(UI.GetIdleOpacity() == 100, "Default idleOpacity should be 100")
assert(UI.IsAutoHighlightEnabled() == true, "Default autoHighlight should be true")
assert(UI.IsDurationBarEnabled() == true, "Default showDurationBar should be true")
assert(UI.IsCooldownSweepEnabled() == true, "Default showCooldownSweep should be true")
assert(UI.GetPartyDotsMode() == "all", "Default partyDotsMode should be all")
assert(UI.IsPulseOnWarnEnabled() == false, "Default pulseOnWarn should be false")

UI.SetMiniFrameless(true)
assert(UI.IsMiniFrameless() == true, "SetMiniFrameless(true) should persist")
UI.SetIdleOpacity(10)
assert(UI.GetIdleOpacity() == 30, "idleOpacity must clamp to min 30")
UI.SetIdleOpacity(150)
assert(UI.GetIdleOpacity() == 100, "idleOpacity must clamp to max 100")
UI.SetIdleOpacity(65)
assert(UI.GetIdleOpacity() == 65, "idleOpacity should store 65")
UI.SetAutoHighlight(false)
assert(UI.IsAutoHighlightEnabled() == false, "SetAutoHighlight(false) should persist")
UI.SetDurationBar(false)
assert(UI.IsDurationBarEnabled() == false, "SetDurationBar(false) should persist")
UI.SetCooldownSweep(false)
assert(UI.IsCooldownSweepEnabled() == false, "SetCooldownSweep(false) should persist")
UI.SetPartyDotsMode("missing")
assert(UI.GetPartyDotsMode() == "missing", "SetPartyDotsMode('missing') should persist")
UI.SetPartyDotsMode("invalid_mode")
assert(UI.GetPartyDotsMode() == "missing", "Invalid partyDotsMode must be ignored")
UI.SetPulseOnWarn(true)
assert(UI.IsPulseOnWarnEnabled() == true, "SetPulseOnWarn(true) should persist")

-- Combat lockdown blocks frameless change while minimized
ui.minimized = true
env.inCombat = true
UI.SetMiniFrameless(false)
assert(UI.IsMiniFrameless() == true, "SetMiniFrameless must be blocked in combat while minimized")
env.inCombat = false

UI.ResetLayout(false)
assert(UI.IsMiniFrameless() == false, "ResetLayout should reset miniFrameless")
assert(UI.GetIdleOpacity() == 100, "ResetLayout should reset idleOpacity")
assert(UI.IsAutoHighlightEnabled() == true, "ResetLayout should reset autoHighlight")
assert(UI.IsDurationBarEnabled() == true, "ResetLayout should reset showDurationBar")
assert(UI.IsCooldownSweepEnabled() == true, "ResetLayout should reset showCooldownSweep")
assert(UI.GetPartyDotsMode() == "all", "ResetLayout should reset partyDotsMode")
assert(UI.IsPulseOnWarnEnabled() == false, "ResetLayout should reset pulseOnWarn")

print("UI layout & scaling tests passed")
