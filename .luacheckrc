-- Luacheck configuration for Majordomo (WoW Forever, Interface 16001, Lua 5.1).
-- Run `luacheck .` from the repository root.

std = "lua51"
max_line_length = false

-- WoW Forever (Midnight Retail client, Interface 16001) read-only API globals.
-- Writing to any global outside `_G` (except in tests/) remains an error to prevent taint.
read_globals = {
    -- C_* namespaces
    "C_AddOns",
    "C_ChatInfo",
    "C_Container",
    "C_CVar",
    "C_EncodingUtil",
    "C_Item",
    "C_PartyInfo",
    "C_SpecializationInfo",
    "C_Spell",
    "C_SpellBook",
    "C_Timer",
    "C_UnitAuras",
    "Enum",

    -- Secret-value helpers (Midnight / Forever)
    "canaccessvalue",
    "issecretvalue",

    -- FrameXML, UI & optional third-party skins
    "AddonCompartmentFrame",
    "CreateFrame",
    "DEFAULT_CHAT_FRAME",
    "EllesmereUI",
    "GameFontHighlight",
    "GameTooltip",
    "InspectFrame",
    "Minimap",
    "TradeFrame",
    "UIParent",
    "UISpecialFrames",

    -- Standard WoW globals & utility helpers
    "CanInspect",
    "CheckInteractDistance",
    "ClearCursor",
    "ClickTradeButton",
    "GetBuildInfo",
    "GetCursorInfo",
    "GetCursorPosition",
    "GetCVarBool",
    "GetLocale",
    "GetNumGroupMembers",
    "GetNumSubgroupMembers",
    "GetTime",
    "GetTradePlayerItemInfo",
    "InCombatLockdown",
    "IsAltKeyDown",
    "IsInGroup",
    "IsInGuild",
    "IsInRaid",
    "IsLoggedIn",
    "IsShiftKeyDown",
    "IsSpellKnown",
    "NUM_BAG_SLOTS",
    "NotifyInspect",
    "SendChatMessage",
    "strtrim",
    "UnitClass",
    "UnitExists",
    "UnitGroupRolesAssigned",
    "UnitGUID",
    "UnitInParty",
    "UnitInRaid",
    "UnitIsConnected",
    "UnitIsDeadOrGhost",
    "UnitIsPlayer",
    "UnitIsUnit",
    "UnitIsVisible",
    "UnitName",
    "wipe",
}

-- Standalone Lua 5.1 unit tests define WoW API stubs as globals.
files["tests/*"] = {
    globals = {
        "C_SpecializationInfo",
        "C_Timer",
        "C_UnitAuras",
        "CanInspect",
        "CheckInteractDistance",
        "CreateFrame",
        "GetLocale",
        "GetNumSubgroupMembers",
        "GetTime",
        "IsInGroup",
        "IsInRaid",
        "IsSpellKnown",
        "NotifyInspect",
        "UnitClass",
        "UnitExists",
        "UnitGroupRolesAssigned",
        "UnitGUID",
        "UnitIsConnected",
        "UnitIsDeadOrGhost",
        "UnitIsUnit",
        "UnitIsVisible",
        "UnitName",
        "issecretvalue",
    },
}
