local addonName, ns = ...
local L = ns.L

local DB_SCHEMA_VERSION = 1
ns.modules = {}
ns.activeModule = nil

function ns.Print(text)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(string.format("|cff33ccff[%s]|r %s", addonName, tostring(text)))
    end
end

function ns.GetVersion()
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        return C_AddOns.GetAddOnMetadata(addonName, "Version") or "0.0.0"
    end
    return "0.0.0"
end

function ns.RegisterModule(classFile, moduleDef)
    if type(classFile) ~= "string" or type(moduleDef) ~= "table" then
        return
    end
    ns.modules[classFile] = moduleDef
end

local function InitSavedVariables()
    if type(_G.MajordomoDB) ~= "table" then
        _G.MajordomoDB = {}
    end

    local db = _G.MajordomoDB
    if type(db.schemaVersion) ~= "number" then
        db.schemaVersion = DB_SCHEMA_VERSION
    end
    if type(db.enabledModules) ~= "table" then
        db.enabledModules = {}
    end
    if type(db.moduleConfig) ~= "table" then
        db.moduleConfig = {}
    end

    if db.schemaVersion < DB_SCHEMA_VERSION then
        db.schemaVersion = DB_SCHEMA_VERSION
    end

    ns.db = db
end

local function ActivatePlayerModule()
    local _, playerClass = UnitClass("player")
    local mod = playerClass and ns.modules[playerClass]
    if not mod then
        return
    end

    if ns.db.enabledModules[playerClass] == nil then
        ns.db.enabledModules[playerClass] = true
    end
    if not ns.db.enabledModules[playerClass] then
        return
    end

    ns.activeModule = mod
    if type(mod.OnInitialize) == "function" then
        mod.OnInitialize(ns)
    end
end

local function PrintHelp()
    ns.Print(string.format(L.HELP_HEADER, addonName))
    ns.Print(L.HELP_STATUS)
    ns.Print(L.HELP_VERSION)
end

local function HandleSlashCommand(input)
    local cmd = string.lower(strtrim(input or ""))
    if cmd == "" or cmd == "help" then
        PrintHelp()
        return
    end
    if cmd == "status" then
        local schema = (ns.db and ns.db.schemaVersion) or DB_SCHEMA_VERSION
        local modName = (ns.activeModule and ns.activeModule.displayName) or L.NO_ACTIVE_MODULE
        ns.Print(string.format(L.STATUS_TEXT, schema, modName))
        return
    end
    if cmd == "version" then
        ns.Print(string.format(L.VERSION_TEXT, addonName, ns.GetVersion()))
        return
    end

    ns.Print(L.UNKNOWN_COMMAND)
end

local function RegisterSlashCommands()
    _G.SLASH_MAJORDOMO1 = "/majordomo"
    _G.SLASH_MAJORDOMO2 = "/md"
    _G.SlashCmdList["MAJORDOMO"] = HandleSlashCommand
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(self, event, loadedAddonName)
    if event == "ADDON_LOADED" and loadedAddonName == addonName then
        self:UnregisterEvent("ADDON_LOADED")
        InitSavedVariables()
        RegisterSlashCommands()
        ActivatePlayerModule()
        ns.Print(string.format(L.ADDON_LOADED, addonName, ns.GetVersion()))
    end
end)
