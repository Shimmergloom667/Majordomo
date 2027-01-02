-- Verifies ProfileUtil export/import roundtrip, sanitization, clamping,
-- corruption rejection, optional positions, and combat lockdown protection.

local WowMock = require("tests.helpers.wow_mock")

local function SerializeTable(val)
    local t = type(val)
    if t == "nil" then
        return "nil"
    elseif t == "boolean" then
        return val and "true" or "false"
    elseif t == "number" then
        return tostring(val)
    elseif t == "string" then
        return string.format("%q", val)
    elseif t == "table" then
        local parts = {}
        for k, v in pairs(val) do
            parts[#parts + 1] = "[" .. SerializeTable(k) .. "]=" .. SerializeTable(v)
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    error("Unsupported type: " .. t)
end

local function InstallMockEncodingUtil()
    _G.Enum = {
        CompressionMethod = { Deflate = 0, Zlib = 1, Gzip = 2 },
    }
    _G.C_EncodingUtil = {
        SerializeCBOR = function(tbl)
            return SerializeTable(tbl)
        end,
        DeserializeCBOR = function(str)
            local fn, err = loadstring("return " .. str)
            if not fn then
                error(err)
            end
            return fn()
        end,
        CompressString = function(src, method)
            assert(method == 1, "ProfileUtil should use Zlib compression")
            return "ZLIB:" .. src
        end,
        DecompressString = function(src, method)
            assert(method == 1, "ProfileUtil should decompress with Zlib")
            if string.sub(src, 1, 5) ~= "ZLIB:" then
                error("Corrupted zlib payload")
            end
            return string.sub(src, 6)
        end,
        EncodeBase64 = function(src)
            local out = {}
            for i = 1, #src do
                out[i] = string.format("%02X", string.byte(src, i))
            end
            return table.concat(out)
        end,
        DecodeBase64 = function(hex)
            if (#hex % 2) ~= 0 or string.match(hex, "[^0-9A-Fa-f]") then
                error("Invalid base64 mock payload")
            end
            local out = {}
            for i = 1, #hex, 2 do
                out[#out + 1] = string.char(tonumber(string.sub(hex, i, i + 1), 16))
            end
            return table.concat(out)
        end,
    }
end

local env = WowMock.New({ locale = "enUS" })
InstallMockEncodingUtil()
env:LoadFile("Locale.lua")
env:LoadFile("Core/ProfileUtil.lua")

local ProfileUtil = env.ns.ProfileUtil
assert(ProfileUtil.IsAvailable(), "ProfileUtil must report available with C_EncodingUtil")

-- 1. Export without positions, import into fresh DB
local srcDb = env.ns.db
srcDb.ui.theme = "blizzard"
srcDb.ui.modernScheme = "purple"
srcDb.ui.minimized = true
srcDb.ui.menuStyle = "flyout"
srcDb.ui.menuDirFull = "right"
srcDb.ui.menuDirMiniH = "down"
srcDb.ui.menuDirMiniV = "right"
srcDb.ui.menuTrigger = "hover"
srcDb.ui.hideAssignedInFlyout = true
srcDb.ui.miniOrientation = "vertical"
srcDb.ui.miniMaxPerLine = 4
srcDb.ui.miniButtonSize = 44
srcDb.ui.miniGap = 3
srcDb.ui.miniPad = 2
srcDb.ui.fullScale = 1.25
srcDb.ui.miniFrameless = true
srcDb.ui.idleOpacity = 60
srcDb.ui.autoHighlight = false
srcDb.ui.showDurationBar = false
srcDb.ui.showCooldownSweep = false
srcDb.ui.partyDotsMode = "missing"
srcDb.ui.pulseOnWarn = true
srcDb.ui.showSolo = false
srcDb.ui.showGroup = true
srcDb.ui.hideInCombat = true
srcDb.hiddenActions = { SHAMAN = { recall = true } }
srcDb.keybinds = { SHAMAN = { totem_earth = "SHIFT-Q" } }
srcDb.alerts = {
    dispelEnabled = false,
    dispelScope = "self",
    dispelChannel = "banner",
    dispelChat = true,
    dispelSound = false,
    readyCheckEnabled = false,
    readyCheckChannel = "errors",
    readyCheckChat = true,
    dispelGridEnabled = false,
    dispelGridSize = 30,
    dispelGridIdleOpacity = 50,
}
srcDb.ui.minimap = { hide = true, minimapPos = 180 }
srcDb.ui.fullPos = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 111, y = -222 }
srcDb.ui.miniPos = { point = "BOTTOMRIGHT", relativePoint = "BOTTOMRIGHT", x = -50, y = 80 }
srcDb.buffRefreshThreshold = 600
srcDb.reagents.autoBuy = true
srcDb.reagents.notifyScreen = "banner"
srcDb.reagents.items[17030] = { low = 3, target = 10 }

local exported, err = ProfileUtil.Export(srcDb, { includePositions = false })
assert(type(exported) == "string" and string.sub(exported, 1, 4) == "MD1:", "Export must start with MD1:, got: " .. tostring(err))

-- Reset destination DB to defaults with custom positions that must survive import without positions
local env2 = WowMock.New({ locale = "enUS" })
InstallMockEncodingUtil()
env2:LoadFile("Locale.lua")
env2:LoadFile("Core/ProfileUtil.lua")
local dstDb = env2.ns.db
dstDb.ui.fullPos = { point = "RIGHT", relativePoint = "RIGHT", x = -10, y = 20 }
dstDb.ui.miniPos = { point = "LEFT", relativePoint = "LEFT", x = 15, y = -25 }

local appliedCount = 0
env2.ns.UI = {
    ApplyImportedLayout = function()
        appliedCount = appliedCount + 1
    end,
}

local ok, impErr = env2.ns.ProfileUtil.Import("  \n" .. exported .. " \t", { applyPositions = true })
assert(ok, "Import should succeed, err: " .. tostring(impErr))
assert(appliedCount == 1, "Import should trigger UI.ApplyImportedLayout")
assert(dstDb.ui.theme == "blizzard", "Theme must be imported")
assert(dstDb.ui.modernScheme == "purple", "Modern color scheme must be imported")
assert(dstDb.ui.minimized == true, "Minimized flag must be imported")
assert(dstDb.ui.menuStyle == "flyout", "Menu style must be imported")
assert(dstDb.ui.menuDirFull == "right", "Full menu dir must be imported")
assert(dstDb.ui.menuDirMiniH == "down", "Mini H dir must be imported")
assert(dstDb.ui.menuDirMiniV == "right", "Mini V dir must be imported")
assert(dstDb.ui.menuTrigger == "hover", "Menu trigger must be imported")
assert(dstDb.ui.hideAssignedInFlyout == true, "Hide assigned flag must be imported")
assert(dstDb.ui.miniOrientation == "vertical", "Mini orientation must be imported")
assert(dstDb.ui.miniMaxPerLine == 4, "Mini wrap must be imported")
assert(dstDb.ui.miniButtonSize == 44, "Mini button size must be imported")
assert(dstDb.ui.miniGap == 3, "Mini gap must be imported")
assert(dstDb.ui.miniPad == 2, "Mini pad must be imported")
assert(math.abs(dstDb.ui.fullScale - 1.25) < 0.0001, "Full scale must be imported")
assert(dstDb.ui.miniFrameless == true, "miniFrameless must be imported")
assert(dstDb.ui.idleOpacity == 60, "idleOpacity must be imported")
assert(dstDb.ui.autoHighlight == false, "autoHighlight must be imported")
assert(dstDb.ui.showDurationBar == false, "showDurationBar must be imported")
assert(dstDb.ui.showCooldownSweep == false, "showCooldownSweep must be imported")
assert(dstDb.ui.partyDotsMode == "missing", "partyDotsMode must be imported")
assert(dstDb.ui.pulseOnWarn == true, "pulseOnWarn must be imported")
assert(dstDb.ui.showSolo == false, "showSolo must be imported")
assert(dstDb.ui.showGroup == true, "showGroup must be imported")
assert(dstDb.ui.hideInCombat == true, "hideInCombat must be imported")
assert(dstDb.hiddenActions.SHAMAN and dstDb.hiddenActions.SHAMAN.recall == true, "hiddenActions must be imported")
assert(dstDb.keybinds.SHAMAN and dstDb.keybinds.SHAMAN.totem_earth == "SHIFT-Q", "keybinds must be imported")
assert(dstDb.alerts.dispelEnabled == false and dstDb.alerts.dispelScope == "self", "dispel alert config must be imported")
assert(dstDb.alerts.dispelChannel == "banner" and dstDb.alerts.dispelSound == false, "dispel channel/sound must be imported")
assert(dstDb.alerts.readyCheckEnabled == false and dstDb.alerts.readyCheckChannel == "errors", "readyCheck config must be imported")
assert(dstDb.alerts.dispelGridEnabled == false and dstDb.alerts.dispelGridSize == 30 and dstDb.alerts.dispelGridIdleOpacity == 50,
    "dispelGrid config must be imported")
assert(dstDb.ui.minimap.hide == true, "Minimap hide must be imported")
assert(dstDb.buffRefreshThreshold == 600, "Buff threshold must be imported")
assert(dstDb.reagents.autoBuy == true, "Reagent autoBuy must be imported")
assert(dstDb.reagents.notifyScreen == "banner", "Reagent screen mode must be imported")
assert(dstDb.reagents.items[17030].low == 3 and dstDb.reagents.items[17030].target == 10, "Reagent item thresholds must be imported")
assert(dstDb.ui.fullPos.point == "RIGHT" and dstDb.ui.fullPos.x == -10, "Positions omitted at export must preserve target fullPos")
assert(dstDb.ui.miniPos.point == "LEFT" and dstDb.ui.miniPos.x == 15, "Positions omitted at export must preserve target miniPos")

-- 2. Export WITH positions and import WITH positions
local exportedWithPos = ProfileUtil.Export(srcDb, { includePositions = true })
local okPos = env2.ns.ProfileUtil.Import(exportedWithPos, { applyPositions = true })
assert(okPos, "Import with positions should succeed")
assert(dstDb.ui.fullPos.point == "TOPLEFT" and dstDb.ui.fullPos.x == 111 and dstDb.ui.fullPos.y == -222, "fullPos should be applied")
assert(dstDb.ui.miniPos.point == "BOTTOMRIGHT" and dstDb.ui.miniPos.x == -50 and dstDb.ui.miniPos.y == 80, "miniPos should be applied")

-- 3. Rejection of bad prefix / corrupted payload / wrong version
local d1, e1 = ProfileUtil.Decode("BAD:1234")
assert(d1 == nil and e1 == "INVALID_PREFIX", "Wrong prefix must be rejected")

local d2, e2 = ProfileUtil.Decode("MD1:ZZZZNOTVALID")
assert(d2 == nil and e2 == "DECODE_FAILED", "Corrupted base64 must be rejected")

local badZlib = "MD1:" .. _G.C_EncodingUtil.EncodeBase64("BROKEN")
local d3, e3 = ProfileUtil.Decode(badZlib)
assert(d3 == nil and e3 == "DECOMPRESS_FAILED", "Corrupted zlib must be rejected")

-- 4. Combat lockdown blocks import
env2.inCombat = true
local okCombat, errCombat = env2.ns.ProfileUtil.Import(exported)
assert(not okCombat and errCombat == "COMBAT", "Import must be blocked during combat")
env2.inCombat = false

-- 5. Out-of-range numeric values are clamped safely on ApplySnapshot
local clampOk = ProfileUtil.ApplySnapshot(dstDb, {
    v = 1,
    ui = {
        miniButtonSize = 999,
        miniGap = -50,
        miniPad = 999,
        miniMaxPerLine = 1,
        fullScalePct = 500,
    },
})
assert(clampOk, "ApplySnapshot with out-of-range values should clamp cleanly")
assert(dstDb.ui.miniButtonSize == 64, "miniButtonSize must clamp to 64")
assert(dstDb.ui.miniGap == 0, "miniGap must clamp to 0")
assert(dstDb.ui.miniPad == 16, "miniPad must clamp to 16")
assert(dstDb.ui.miniMaxPerLine == 0, "miniMaxPerLine < 2 must normalize to 0")
assert(math.abs(dstDb.ui.fullScale - 1.5) < 0.0001, "fullScalePct must clamp to 150%")

print("ProfileUtil tests passed")
