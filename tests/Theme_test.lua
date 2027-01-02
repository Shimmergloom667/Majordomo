-- Verifies Theme default (Blizzard), Modern color schemes (including WoW, Bright, Class),
-- palette overrides, and Init.lua schema migration (fresh install -> blizzard/wow; legacy modern -> blue).

local WowMock = require("tests.helpers.wow_mock")

-- 1. Theme module defaults & Modern color schemes
local env = WowMock.New({ locale = "deDE", playerClass = "DRUID" })
env.ns.db.ui.theme = nil
env.ns.db.ui.modernScheme = nil
env:LoadFile("Locale.lua")
env:LoadFile("Core/Theme.lua")

local Theme = env.ns.Theme

assert(Theme.GetSelectedTheme() == "blizzard", "Default selected theme must be blizzard")
assert(Theme.GetEffectiveTheme() == "blizzard", "Default effective theme must be blizzard")
assert(Theme.GetModernScheme() == "wow", "Default Modern color scheme must be wow")

local pBlizz = Theme.GetPalette()
assert(pBlizz.id == "blizzard" and pBlizz.isBlizzard == true, "Default palette must be Blizzard")

-- All 9 schemes in exact order
local expectedOrder = { "wow", "red", "yellow", "blue", "green", "purple", "dark", "bright", "class" }
local schemes = Theme.GetModernSchemes()
assert(#schemes == #expectedOrder, "Must expose 9 Modern color schemes")
for i = 1, #expectedOrder do
    local sid = expectedOrder[i]
    assert(schemes[i].id == sid, "Scheme order mismatch at index " .. i .. ": " .. tostring(schemes[i].id))
    assert(Theme.IsValidModernScheme(sid), "Scheme must be valid: " .. sid)
    local p = Theme.GetPalette("modern", sid)
    assert(p.id == "modern" and p.scheme == sid and p.isBlizzard == false, "Palette override must return modern/" .. sid)
    assert(type(p.bg) == "table" and type(p.accent) == "table" and type(p.btnActive) == "table", "Palette must include required color tables")
end

-- Localized labels (deDE)
assert(Theme.GetModernSchemeLabel("wow") == "WoW")
assert(Theme.GetModernSchemeLabel("red") == "Rot")
assert(Theme.GetModernSchemeLabel("green") == "Grün")
assert(Theme.GetModernSchemeLabel("class") == "Klasse")

-- Dynamic Class scheme reflects player class (DRUID -> orange)
local cr, cg, cb = Theme.GetModernSchemeSwatch("class")
assert(cr > 0.9 and cg > 0.4 and cb < 0.2, "Class scheme swatch for DRUID should be orange")

-- Bright scheme is noticeably lighter than Dark while staying high-contrast for bright text
local pDark = Theme.GetPalette("modern", "dark")
local pBright = Theme.GetPalette("modern", "bright")
assert(pBright.bg[1] > pDark.bg[1] + 0.12, "Bright background must be lighter than Dark")
assert(pBright.bg[1] < 0.35 and pBright.titleColor[1] > 0.9, "Bright must keep readable contrast for light text")

-- SetModernScheme updates DB, notifies listeners, and optionally switches to Modern
local notified = 0
Theme.RegisterListener(function()
    notified = notified + 1
end)
assert(Theme.SetModernScheme("green", false, true) == true)
assert(env.ns.db.ui.theme == "modern" and env.ns.db.ui.modernScheme == "green", "SetModernScheme with switchToModern must activate modern/green")
assert(notified == 1, "Theme listener must be notified on scheme change")
assert(Theme.SetModernScheme("nonexistent", false, true) == false, "Invalid scheme must be rejected")
assert(env.ns.db.ui.modernScheme == "green", "Invalid scheme must not overwrite current scheme")

-- 2. Init.lua first-run & schema migration tests
local function RunInitWithDB(initialDB, withEllesmere)
    local envInit = WowMock.New({ locale = "enUS", playerClass = "MAGE" })
    _G.MajordomoDB = initialDB
    _G.SlashCmdList = {}
    if withEllesmere then
        _G.EllesmereUI = { RegisterSkin = function() end }
    else
        _G.EllesmereUI = nil
    end
    envInit:LoadFile("Locale.lua")
    envInit:LoadFile("Core/Theme.lua")
    envInit:LoadFile("Core/Init.lua")
    envInit:FireEvent("ADDON_LOADED", "Majordomo")
    return envInit.ns.db, envInit
end

-- 2a. Fresh install even WITH EllesmereUI loaded -> blizzard + wow
local freshDB = RunInitWithDB(nil, true)
assert(freshDB.schemaVersion == 19, "Schema version must be 19")
assert(freshDB.ui.menuTrigger == "rightclick", "Fresh install must default menuTrigger to rightclick")
assert(freshDB.ui.hideAssignedInFlyout == false, "Fresh install must default hideAssignedInFlyout to false")
assert(freshDB.ui.theme == "blizzard", "Fresh install must default to blizzard even when EllesmereUI is present")
assert(freshDB.ui.modernScheme == "wow", "Fresh install must default modernScheme to wow")

-- 2b. Legacy v17 user on Modern -> keeps modern + migrates to classic blue
local legacyModernDB = RunInitWithDB({ schemaVersion = 17, ui = { theme = "modern" } }, false)
assert(legacyModernDB.ui.theme == "modern", "Existing Modern user must keep Modern")
assert(legacyModernDB.ui.modernScheme == "blue", "Existing v17 Modern user must migrate to classic blue scheme")

-- 2c. Legacy v17 user on EllesmereUI -> keeps ellesmere + gets wow as default Modern scheme
local legacyEuiDB = RunInitWithDB({ schemaVersion = 17, ui = { theme = "ellesmere" } }, true)
assert(legacyEuiDB.ui.theme == "ellesmere", "Existing EllesmereUI user must keep ellesmere")
assert(legacyEuiDB.ui.modernScheme == "wow", "Non-modern v17 user should get wow as default modernScheme")

-- 2d. Slash commands: /md theme modern red, /md theme blizzard, /md theme purple
local _, envSlash = RunInitWithDB(nil, false)
local handler = _G.SlashCmdList["MAJORDOMO"]
assert(type(handler) == "function", "Slash command handler must be registered")
handler("theme modern red")
assert(envSlash.ns.db.ui.theme == "modern" and envSlash.ns.db.ui.modernScheme == "red", "/md theme modern red should switch to modern/red")
handler("theme blizzard")
assert(envSlash.ns.db.ui.theme == "blizzard", "/md theme blizzard should switch to blizzard")
handler("theme purple")
assert(envSlash.ns.db.ui.theme == "modern" and envSlash.ns.db.ui.modernScheme == "purple", "/md theme purple should switch to modern/purple")

_G.EllesmereUI = nil

-- 3. Compile check (Lua 5.1 syntax & 200-local limit) for all theme-related files
local compileFiles = {
    "Locale.lua",
    "Core/Init.lua",
    "Core/Theme.lua",
    "Core/Settings.lua",
    "Core/Onboarding.lua",
    "Core/ProfileUtil.lua",
}
for i = 1, #compileFiles do
    local fn, loadErr = loadfile(compileFiles[i])
    assert(fn, "Failed to compile " .. compileFiles[i] .. ": " .. tostring(loadErr))
end

print("Theme tests passed")
