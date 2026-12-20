-- Unit tests for Core/VersionCheck.lua (SemVer compare, lockdown guard, cooldown, self-filter, notifications).

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ version = "0.4.2", clock = 1000, inGuild = true, inGroup = true })
env:LoadFile("Locale.lua")
env:LoadFile("Core/VersionCheck.lua")
local VersionCheck = env.ns.VersionCheck

-- 1. SemVer Compare
assert(VersionCheck.Compare("0.4.2", "0.4.2") == 0)
assert(VersionCheck.Compare("0.4.10", "0.4.2") == 1, "Numeric compare must treat 0.4.10 > 0.4.2")
assert(VersionCheck.Compare("0.4.2", "0.4.10") == -1)
assert(VersionCheck.Compare("v1.0.0", "0.9.99") == 1)
assert(VersionCheck.Compare("invalid", "0.4.2") == nil)
assert(VersionCheck.Compare("100.0.0", "0.4.2") == nil, "Out-of-range major version rejected")

-- 2. Init registers prefix and broadcasts on PLAYER_ENTERING_WORLD after timer
VersionCheck.Init()
assert(env.registeredPrefixes["Majordomo"] == true, "Addon message prefix must be registered")

env:FireEvent("PLAYER_ENTERING_WORLD")
assert(#env.sentAddonMessages == 0, "Login broadcast should be delayed via C_Timer")
env:FlushTimers()
assert(#env.sentAddonMessages == 2, "Expected GUILD + PARTY broadcasts, got " .. tostring(#env.sentAddonMessages))
assert(env.sentAddonMessages[1].message == "V:0.4.2" and env.sentAddonMessages[1].channel == "GUILD")
assert(env.sentAddonMessages[2].message == "V:0.4.2" and env.sentAddonMessages[2].channel == "PARTY")

-- 3. Cooldown prevents immediate re-send on same channel; after 300s it sends again
env.inGroup = false
env:FireEvent("GROUP_ROSTER_UPDATE")
env.inGroup = true
env.clock = 1100 -- only 100s later (< 300s cooldown)
env:FireEvent("GROUP_ROSTER_UPDATE")
assert(#env.sentAddonMessages == 2, "Cooldown must block re-send within 300s")

env.inGroup = false
env:FireEvent("GROUP_ROSTER_UPDATE")
env.inGroup = true
env.clock = 1350 -- 350s later
env:FireEvent("GROUP_ROSTER_UPDATE")
assert(#env.sentAddonMessages == 3, "Must allow re-send after cooldown expires")

-- 4. No sending during combat or chat messaging lockdown
env.inGroup = false
env.inRaid = true
env.clock = 2000
env.chatLockdown = true
env:FireEvent("GROUP_ROSTER_UPDATE")
assert(#env.sentAddonMessages == 3, "Must not send during C_ChatInfo.InChatMessagingLockdown()")
env.chatLockdown = false

env.inRaid = false
env:FireEvent("GROUP_ROSTER_UPDATE")
env.inRaid = true
env.inCombat = true
env:FireEvent("GROUP_ROSTER_UPDATE")
assert(#env.sentAddonMessages == 3, "Must not send during combat")
env.inCombat = false

-- 5. Incoming messages: ignore own sender, ignore older/equal, notify once per newer version
env:FireEvent("CHAT_MSG_ADDON", "Majordomo", "V:0.5.0", "GUILD", "Testplayer-Forever")
assert(VersionCheck.GetHighestSeen() == nil, "Must ignore own messages (even with realm suffix)")

env:FireEvent("CHAT_MSG_ADDON", "Majordomo", "V:0.4.1", "GUILD", "Otherplayer")
assert(VersionCheck.GetHighestSeen() == nil, "Must ignore older version")
assert(#env.prints == 0)

env:FireEvent("CHAT_MSG_ADDON", "Majordomo", "V:0.5.0", "GUILD", "Otherplayer")
assert(VersionCheck.GetHighestSeen() == "0.5.0")
assert(#env.prints == 1, "Must print update notice once")

-- Duplicate notice for same version must not spam
env:FireEvent("CHAT_MSG_ADDON", "Majordomo", "V:0.5.0", "PARTY", "Thirdplayer")
assert(#env.prints == 1, "Must not spam duplicate update notice for same version")

-- Even newer version triggers one new notice
env:FireEvent("CHAT_MSG_ADDON", "Majordomo", "V:0.6.0", "GUILD", "Fourthplayer")
assert(VersionCheck.GetHighestSeen() == "0.6.0")
assert(#env.prints == 2, "Higher remote version should notify once")

print("VersionCheck tests passed")
