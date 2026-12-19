local _, ns = ...
local L = ns.L

local VersionCheck = {}
ns.VersionCheck = VersionCheck

local ADDON_PREFIX = "Majordomo"
local SEND_COOLDOWN = 300 -- seconds per channel (sparse, no spam)
local LOGIN_DELAY = 5

local initialized = false
local eventFrame = nil
local lastSentAt = {}
local lastGroupChannel = nil
local highestSeenVersion = nil
local notifiedVersion = nil

local function ParseVersion(str)
    if type(str) ~= "string" then
        return nil
    end
    local maj, min, pat = string.match(str, "^v?(%d+)%.(%d+)%.(%d+)$")
    if not maj then
        return nil
    end
    maj, min, pat = tonumber(maj), tonumber(min), tonumber(pat)
    if not (maj and min and pat) then
        return nil
    end
    if maj > 99 or min > 999 or pat > 9999 then
        return nil
    end
    return maj, min, pat, string.format("%d.%d.%d", maj, min, pat)
end

function VersionCheck.Compare(verA, verB)
    local a1, a2, a3 = ParseVersion(verA)
    local b1, b2, b3 = ParseVersion(verB)
    if not a1 or not b1 then
        return nil
    end
    if a1 ~= b1 then
        return (a1 > b1) and 1 or -1
    end
    if a2 ~= b2 then
        return (a2 > b2) and 1 or -1
    end
    if a3 ~= b3 then
        return (a3 > b3) and 1 or -1
    end
    return 0
end

function VersionCheck.GetHighestSeen()
    return highestSeenVersion
end

local function StripRealm(name)
    if type(name) ~= "string" then
        return ""
    end
    return string.match(name, "^([^%-]+)") or name
end

local function IsMessagingLocked()
    if ns.IsInCombat and ns.IsInCombat() then
        return true
    end
    if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and locked then
            return true
        end
    end
    return false
end

local function GetActiveGroupChannel()
    if IsInRaid and IsInRaid() then
        return "RAID"
    end
    if IsInGroup and IsInGroup() then
        return "PARTY"
    end
    return nil
end

local function SendVersionToChannel(channel)
    if not channel or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
        return
    end
    if IsMessagingLocked() then
        return
    end

    local _, _, _, cleanVer = ParseVersion(ns.GetVersion and ns.GetVersion() or "")
    if not cleanVer then
        return
    end

    local now = GetTime and GetTime() or 0
    local prev = lastSentAt[channel]
    if prev and (now - prev) < SEND_COOLDOWN then
        return
    end

    local ok, result = pcall(C_ChatInfo.SendAddonMessage, ADDON_PREFIX, "V:" .. cleanVer, channel)
    if ok and (result == nil or result == 0 or result == true) then
        lastSentAt[channel] = now
    end
end

local function BroadcastLogin()
    if IsInGuild and IsInGuild() then
        SendVersionToChannel("GUILD")
    end
    local groupCh = GetActiveGroupChannel()
    lastGroupChannel = groupCh
    if groupCh then
        SendVersionToChannel(groupCh)
    end
end

local function OnAddonMessage(prefix, message, _, sender)
    if prefix ~= ADDON_PREFIX or type(message) ~= "string" then
        return
    end

    local myName = UnitName and UnitName("player") or ""
    if sender and myName ~= "" and StripRealm(sender) == StripRealm(myName) then
        return
    end

    local payloadVer = string.match(message, "^V:(%d+%.%d+%.%d+)$")
    if not payloadVer then
        return
    end

    local _, _, _, cleanRemote = ParseVersion(payloadVer)
    local _, _, _, cleanLocal = ParseVersion(ns.GetVersion and ns.GetVersion() or "")
    if not (cleanRemote and cleanLocal) then
        return
    end

    if VersionCheck.Compare(cleanRemote, cleanLocal) == 1 then
        if (not highestSeenVersion) or VersionCheck.Compare(cleanRemote, highestSeenVersion) == 1 then
            highestSeenVersion = cleanRemote
        end
        if (not notifiedVersion) or VersionCheck.Compare(cleanRemote, notifiedVersion) == 1 then
            notifiedVersion = cleanRemote
            ns.Print(string.format(L.VERSION_UPDATE_AVAILABLE, cleanRemote, cleanLocal))
        end
    end
end

function VersionCheck.Init()
    if initialized then
        return
    end
    initialized = true

    if C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, ADDON_PREFIX)
    end

    eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    eventFrame:RegisterEvent("CHAT_MSG_ADDON")
    eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
        if event == "CHAT_MSG_ADDON" then
            OnAddonMessage(arg1, arg2, arg3, arg4)
        elseif event == "PLAYER_ENTERING_WORLD" then
            if C_Timer and C_Timer.After then
                C_Timer.After(LOGIN_DELAY, BroadcastLogin)
            else
                BroadcastLogin()
            end
        elseif event == "GROUP_ROSTER_UPDATE" then
            local groupCh = GetActiveGroupChannel()
            if groupCh and groupCh ~= lastGroupChannel then
                lastGroupChannel = groupCh
                SendVersionToChannel(groupCh)
            elseif not groupCh then
                lastGroupChannel = nil
            end
        end
    end)
end
