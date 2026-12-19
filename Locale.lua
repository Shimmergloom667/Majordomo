local addonName, ns = ...

local enUS = {
    ADDON_LOADED = "%s v%s loaded. Type /md to toggle or /md help.",
    HELP_HEADER = "%s commands:",
    HELP_TOGGLE = "/md - Toggle helper window",
    HELP_SHOW_HIDE = "/md show | hide | mini - Show, hide, or minimize window",
    HELP_LOCK = "/md lock - Lock or unlock window position",
    HELP_RESET = "/md reset - Reset window position",
    HELP_AUTOTRADE = "/md autotrade - Toggle automatic trade filling",
    HELP_ARMOR = "/md armor - Switch preferred Mage armor (Frost/Ice vs. Mage Armor)",
    HELP_STATUS = "/md status - Show loaded module and schema status",
    HELP_VERSION = "/md version - Show addon version",
    STATUS_TEXT = "Status: ready (DB schema v%d, active module: %s, auto-trade: %s).",
    NO_ACTIVE_MODULE = "none",
    VERSION_TEXT = "%s version %s",
    UNKNOWN_COMMAND = "Unknown command. Type /md help.",
    ON = "on",
    OFF = "off",
    COMBAT_BLOCKED = "Cannot change window or secure actions during combat.",
    WINDOW_LOCKED = "Window position locked.",
    WINDOW_UNLOCKED = "Window position unlocked.",
    WINDOW_RESET = "Window position reset.",
    AUTOTRADE_ON = "Automatic trade filling enabled.",
    AUTOTRADE_OFF = "Automatic trade filling disabled.",

    -- Module names
    MODULE_MAGE_NAME = "Mage",

    -- UI sections & labels
    SECTION_CONJURE = "Conjure",
    SECTION_BUFFS = "Buffs",
    SECTION_GROUP = "Group & Trade",
    LABEL_WATER = "Water",
    LABEL_FOOD = "Food",
    LABEL_ARMOR = "Armor",
    LABEL_GROUP_BUFF = "Intellect",
    LABEL_BAG_COUNT = "In bags: %d",
    LABEL_NOT_LEARNED = "Not learned",
    LABEL_ACTIVE = "Active",
    LABEL_MISSING = "Missing",
    LABEL_MISSING_COUNT = "%d missing",
    LABEL_ALL_BUFFED = "All buffed",
    LABEL_NEXT_TARGET = "Next: %s",
    LABEL_OUT_OF_RANGE = "Target out of range",
    LABEL_COMBAT_PAUSED = "In combat (scan paused)",
    LABEL_READY = "Ready",
    LABEL_NO_GROUP = "Solo",

    -- Controls & buttons
    BTN_ANNOUNCE = "Announce",
    CHK_AUTOTRADE = "Auto-fill trade (group/whisper)",
    BTN_TRADE_FILL = "Majordomo",
    TIP_MINIMIZE = "Minimize to compact bar",
    TIP_EXPAND = "Expand full window",
    TIP_DRAG_HANDLE = "Drag to move (or Alt+Drag on any icon)",
    TIP_LOCK = "Toggle window lock",
    TIP_CLOSE = "Hide window (/md to reopen)",
    TIP_ANNOUNCE = "Send a short offer message to your party or raid.",
    TIP_ANNOUNCE_SOLO = "Join a party or raid to announce.",
    TIP_ARMOR_RIGHTCLICK = "Right-click to switch between Frost/Ice Armor and Mage Armor.",
    TIP_ARMOR_MODE = "Armor mode: %s",
    TIP_TRADE_BUTTON = "Fill trade window for %s (%s).",
    TIP_TRADE_PLAN_ENTRY = "%s: %d",
    TIP_TRADE_NONE = "No preset items configured for %s.",
    TIP_GROUP_MISSING_HEADER = "Missing (%d):",
    TIP_CLICK_TO_CAST = "Left-click to cast.",
    TIP_CLICK_TO_BUFF = "Left-click to buff %s.",

    -- Armor modes
    ARMOR_MODE_FROST = "Frost / Ice Armor",
    ARMOR_MODE_MAGE = "Mage Armor",
    ARMOR_SWITCHED = "Preferred armor switched to: %s.",
    ARMOR_MAGE_NOT_LEARNED = "Mage Armor is not learned yet; using Frost/Ice Armor as fallback.",

    -- Announce & Trade messages
    ANNOUNCE_MAGE_MESSAGE = "[Majordomo] Conjured water & food ready! Trade me or whisper !water / !bread.",
    ANNOUNCE_NEED_GROUP = "Announce is only available in a party or raid.",
    TRADE_FILLED = "Added %s to trade for %s.",
    TRADE_PARTIAL = "Partially filled trade for %s (low stock: %s).",
    TRADE_NO_STOCK = "No matching conjured items in bags for %s.",
    TRADE_NO_FREE_SLOTS = "No free trade slots available.",
    TRADE_WHISPER_NOTED = "Noted conjured item request from %s (valid for 3 min).",
}

local deDE = {
    ADDON_LOADED = "%s v%s geladen. Tippe /md zum Umschalten oder /md help.",
    HELP_HEADER = "%s Befehle:",
    HELP_TOGGLE = "/md - Helfer-Fenster ein-/ausblenden",
    HELP_SHOW_HIDE = "/md show | hide | mini - Fenster anzeigen, ausblenden oder minimieren",
    HELP_LOCK = "/md lock - Fensterposition sperren/entsperren",
    HELP_RESET = "/md reset - Fensterposition zurücksetzen",
    HELP_AUTOTRADE = "/md autotrade - Automatisches Handelsbefüllen umschalten",
    HELP_ARMOR = "/md armor - Bevorzugte Magier-Rüstung wechseln (Frost/Eis vs. Magische Rüstung)",
    HELP_STATUS = "/md status - Geladenes Modul und Schema-Status anzeigen",
    HELP_VERSION = "/md version - Addon-Version anzeigen",
    STATUS_TEXT = "Status: bereit (DB-Schema v%d, aktives Modul: %s, Auto-Handel: %s).",
    NO_ACTIVE_MODULE = "keins",
    VERSION_TEXT = "%s Version %s",
    UNKNOWN_COMMAND = "Unbekannter Befehl. Tippe /md help.",
    ON = "an",
    OFF = "aus",
    COMBAT_BLOCKED = "Fenster und geschützte Aktionen können im Kampf nicht geändert werden.",
    WINDOW_LOCKED = "Fensterposition gesperrt.",
    WINDOW_UNLOCKED = "Fensterposition entsperrt.",
    WINDOW_RESET = "Fensterposition zurückgesetzt.",
    AUTOTRADE_ON = "Automatisches Handelsbefüllen aktiviert.",
    AUTOTRADE_OFF = "Automatisches Handelsbefüllen deaktiviert.",

    -- Module names
    MODULE_MAGE_NAME = "Magier",

    -- UI sections & labels
    SECTION_CONJURE = "Beschwören",
    SECTION_BUFFS = "Buffs",
    SECTION_GROUP = "Gruppe & Handel",
    LABEL_WATER = "Wasser",
    LABEL_FOOD = "Brot",
    LABEL_ARMOR = "Rüstung",
    LABEL_GROUP_BUFF = "Intelligenz",
    LABEL_BAG_COUNT = "Taschen: %d",
    LABEL_NOT_LEARNED = "Nicht gelernt",
    LABEL_ACTIVE = "Aktiv",
    LABEL_MISSING = "Fehlt",
    LABEL_MISSING_COUNT = "%d fehlen",
    LABEL_ALL_BUFFED = "Alle gebufft",
    LABEL_NEXT_TARGET = "Nächstes Ziel: %s",
    LABEL_OUT_OF_RANGE = "Ziel außer Sichtweite",
    LABEL_COMBAT_PAUSED = "Im Kampf (Scan pausiert)",
    LABEL_READY = "Bereit",
    LABEL_NO_GROUP = "Solo",

    -- Controls & buttons
    BTN_ANNOUNCE = "Ankündigen",
    CHK_AUTOTRADE = "Auto-Handel (Gruppe/Whisper)",
    BTN_TRADE_FILL = "Majordomo",
    TIP_MINIMIZE = "Zur Mini-Leiste minimieren",
    TIP_EXPAND = "Volles Fenster aufklappen",
    TIP_DRAG_HANDLE = "Ziehen zum Verschieben (oder Alt+Ziehen auf einem Icon)",
    TIP_LOCK = "Fensterposition sperren/entsperren",
    TIP_CLOSE = "Fenster ausblenden (/md zum Öffnen)",
    TIP_ANNOUNCE = "Sendet eine kurze Angebots-Nachricht in Gruppe oder Schlachtzug.",
    TIP_ANNOUNCE_SOLO = "Nur in Gruppe oder Schlachtzug verfügbar.",
    TIP_ARMOR_RIGHTCLICK = "Rechtsklick wechselt zwischen Frost-/Eisrüstung und Magischer Rüstung.",
    TIP_ARMOR_MODE = "Rüstungs-Modus: %s",
    TIP_TRADE_BUTTON = "Handelsfenster für %s füllen (%s).",
    TIP_TRADE_PLAN_ENTRY = "%s: %d",
    TIP_TRADE_NONE = "Keine Standard-Items für %s konfiguriert.",
    TIP_GROUP_MISSING_HEADER = "Fehlend (%d):",
    TIP_CLICK_TO_CAST = "Linksklick zum Zaubern.",
    TIP_CLICK_TO_BUFF = "Linksklick zum Buffen von %s.",

    -- Armor modes
    ARMOR_MODE_FROST = "Frost- / Eisrüstung",
    ARMOR_MODE_MAGE = "Magische Rüstung",
    ARMOR_SWITCHED = "Bevorzugte Rüstung gewechselt auf: %s.",
    ARMOR_MAGE_NOT_LEARNED = "Magische Rüstung noch nicht gelernt; nutze Frost-/Eisrüstung als Fallback.",

    -- Announce & Trade messages
    ANNOUNCE_MAGE_MESSAGE = "[Majordomo] Beschworenes Wasser & Brot bereit! Einfach anhandeln oder !wasser / !brot flüstern.",
    ANNOUNCE_NEED_GROUP = "Ankündigung ist nur in Gruppe oder Schlachtzug verfügbar.",
    TRADE_FILLED = "%s für %s ins Handelsfenster gelegt.",
    TRADE_PARTIAL = "Handel für %s teilweise gefüllt (wenig Vorrat: %s).",
    TRADE_NO_STOCK = "Keine passenden beschworenen Items für %s in den Taschen.",
    TRADE_NO_FREE_SLOTS = "Keine freien Handelsslots verfügbar.",
    TRADE_WHISPER_NOTED = "Anfrage von %s vorgemerkt (gültig für 3 Min.).",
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
