local addonName, ns = ...

local enUS = {
    ADDON_LOADED = "%s v%s loaded. Type /md for help.",
    HELP_HEADER = "%s commands:",
    HELP_STATUS = "/md status - Show loaded module and schema status",
    HELP_VERSION = "/md version - Show addon version",
    STATUS_TEXT = "Status: ready (DB schema v%d, active module: %s).",
    NO_ACTIVE_MODULE = "none",
    VERSION_TEXT = "%s version %s",
    UNKNOWN_COMMAND = "Unknown command. Type /md for help.",
    MODULE_MAGE_NAME = "Mage",
}

local deDE = {
    ADDON_LOADED = "%s v%s geladen. Tippe /md für Hilfe.",
    HELP_HEADER = "%s Befehle:",
    HELP_STATUS = "/md status - Geladenes Modul und Schema-Status anzeigen",
    HELP_VERSION = "/md version - Addon-Version anzeigen",
    STATUS_TEXT = "Status: bereit (DB-Schema v%d, aktives Modul: %s).",
    NO_ACTIVE_MODULE = "keins",
    VERSION_TEXT = "%s Version %s",
    UNKNOWN_COMMAND = "Unbekannter Befehl. Tippe /md für Hilfe.",
    MODULE_MAGE_NAME = "Magier",
}

local clientLocale = GetLocale and GetLocale() or "enUS"
local activeTranslations = (clientLocale == "deDE") and deDE or enUS

ns.L = setmetatable({}, {
    __index = function(_, key)
        local value = activeTranslations[key]
        if value ~= nil then
            return value
        end
        if enUS[key] ~= nil then
            return enUS[key]
        end
        return tostring(key)
    end,
})
