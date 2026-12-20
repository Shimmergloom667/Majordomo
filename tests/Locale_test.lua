-- Verifies enUS / deDE key parity, format specifier compatibility, and fallback behavior.

local WowMock = require("tests.helpers.wow_mock")

local function ExtractLocaleKeys(filename)
    local f = assert(io.open(filename, "r"))
    local text = f:read("*a")
    f:close()

    local enBlock = assert(string.match(text, "local enUS = %{(.-)\n%}"), "enUS table not found")
    local deBlock = assert(string.match(text, "local deDE = %{(.-)\n%}"), "deDE table not found")

    local function ParseKeys(block)
        local keys = {}
        for key in string.gmatch(block, "\n%s*([A-Z0-9_]+)%s*=") do
            keys[key] = true
        end
        return keys
    end

    return ParseKeys(enBlock), ParseKeys(deBlock)
end

local function ExtractSpecifiers(str)
    local specs = {}
    -- Match printf-style placeholders like %s, %d, %.1f (skip escaped %%)
    local cleaned = string.gsub(str, "%%%%", "")
    for spec in string.gmatch(cleaned, "%%[%-+%d%.]*[a-zA-Z]") do
        specs[#specs + 1] = spec
    end
    return table.concat(specs, ",")
end

local enKeys, deKeys = ExtractLocaleKeys("Locale.lua")

local enCount = 0
for k in pairs(enKeys) do
    enCount = enCount + 1
    assert(deKeys[k], "Missing deDE translation for key: " .. k)
end
for k in pairs(deKeys) do
    assert(enKeys[k], "Extra deDE key missing from enUS: " .. k)
end
assert(enCount > 50, "Expected substantial locale table, got " .. tostring(enCount))

-- Load both locales and verify format placeholder compatibility + fallback.
local envEn = WowMock.New({ locale = "enUS" })
envEn:LoadFile("Locale.lua")

local envDe = WowMock.New({ locale = "deDE" })
envDe:LoadFile("Locale.lua")

for k in pairs(enKeys) do
    local sEn = envEn.ns.L[k]
    local sDe = envDe.ns.L[k]
    assert(type(sEn) == "string" and sEn ~= "", "Empty enUS value for " .. k)
    assert(type(sDe) == "string" and sDe ~= "", "Empty deDE value for " .. k)
    local pEn = ExtractSpecifiers(sEn)
    local pDe = ExtractSpecifiers(sDe)
    assert(pEn == pDe, string.format("Format specifier mismatch for %s: enUS=[%s] vs deDE=[%s]", k, pEn, pDe))
end

-- Unknown key falls back to key name without error.
assert(envEn.ns.L.NON_EXISTENT_TEST_KEY == "NON_EXISTENT_TEST_KEY", "Fallback must return raw key")

-- Unknown client locale falls back to enUS.
local envFr = WowMock.New({ locale = "frFR" })
envFr:LoadFile("Locale.lua")
assert(envFr.ns.L.LABEL_READY == envEn.ns.L.LABEL_READY, "Unsupported locale must fall back to enUS")

print("Locale tests passed (" .. tostring(enCount) .. " keys verified)")
