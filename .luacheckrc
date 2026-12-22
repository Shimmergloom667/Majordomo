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
    "C_ClassTalents",
    "C_Container",
    "C_CVar",
    "C_EncodingUtil",
    "C_Item",
    "C_Map",
    "C_MerchantFrame",
    "C_PartyInfo",
    "C_PvP",
    "C_SpecializationInfo",
    "C_Spell",
    "C_SpellBook",
    "C_Timer",
    "C_Traits",
    "C_UnitAuras",
    "Constants",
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
    "MerchantFrame",
    "Minimap",
    "RaidNotice_AddMessage",
    "RaidWarningFrame",
    "RaidWarningUtil",
    "TradeFrame",
    "UIErrorsFrame",
    "UIParent",
    "UISpecialFrames",

    -- Standard WoW globals & utility helpers
    "BuyMerchantItem",
    "CanInspect",
    "CheckInteractDistance",
    "ClearCursor",
    "ClickTradeButton",
    "EnumerateServerChannels",
    "GetBuildInfo",
    "GetCursorInfo",
    "GetCursorPosition",
    "GetCVarBool",
    "GetLocale",
    "GetMerchantItemID",
    "GetMerchantItemMaxStack",
    "GetMerchantNumItems",
    "GetMoney",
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
    "IsResting",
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
    "UnitInRange",
    "UnitIsConnected",
    "UnitIsDeadOrGhost",
    "UnitIsGhost",
    "UnitIsPlayer",
    "UnitIsUnit",
    "UnitIsVisible",
    "UnitName",
    "wipe",
}

-- Standalone Lua 5.1 unit tests and mock helpers may define WoW API stubs as globals.
files["tests/*"] = {
    read_globals = { "arg" },
    ignore = { "111", "112", "121", "122" },
}
