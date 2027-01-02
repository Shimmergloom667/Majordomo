-- Reusable WoW Forever (Interface 16001, Lua 5.1) API mock helper for standalone unit tests.
-- Never shipped into the game AddOns directory.

local WowMock = {}

local SEP = string.sub(package.config, 1, 1)

local function NormalizePath(relPath)
    return (string.gsub(relPath, "[/\\]", SEP))
end

local function DeepCopy(src)
    if type(src) ~= "table" then
        return src
    end
    local copy = {}
    for k, v in pairs(src) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

local function FormatDuration(seconds)
    if type(seconds) ~= "number" then
        return ""
    end
    if seconds == math.huge then
        return "--"
    end
    if seconds <= 0 then
        return "0s"
    end
    if seconds >= 3600 then
        return string.format("%dh", math.floor(seconds / 3600))
    end
    if seconds >= 60 then
        return string.format("%dm", math.floor(seconds / 60))
    end
    return string.format("%ds", math.floor(seconds))
end

function WowMock.New(opts)
    opts = opts or {}

    local env = {
        locale = opts.locale or "enUS",
        version = opts.version or "0.6.0",
        clock = opts.clock or 1000,
        inCombat = opts.inCombat or false,
        inGroup = opts.inGroup or false,
        inRaid = opts.inRaid or false,
        inGuild = opts.inGuild or false,
        chatLockdown = opts.chatLockdown or false,
        units = opts.units or {
            player = {
                class = opts.playerClass or "MAGE",
                name = "Testplayer",
                guid = "Player-0001-00000001",
                isPlayer = true,
                visible = true,
                connected = true,
                dead = false,
            },
        },
        buffs = {},
        knownSpells = {},
        spellMeta = {},
        spellBook = {},
        itemCounts = {},
        itemMeta = {},
        bags = {}, -- bags[bag] = { numSlots = N, slots = { [slot] = { itemID=..., stackCount=..., isBound=..., isLocked=... } } }
        freeBagSlots = 20,
        money = 100000,
        shiftDown = false,
        resting = false,
        mapID = 1412, -- Mulgore (non-capital default)
        mapInfos = {},
        serverChannels = {},
        merchantItems = {},
        buyCalls = {},
        uiErrors = {},
        raidWarnings = {},
        tradeShown = false,
        tradeSlots = {}, -- [1..6] = itemName or nil
        cursor = nil,    -- { kind = "item", bag = ..., slot = ..., amount = ... }
        tradeActions = {},
        frames = {},
        timers = {},
        prints = {},
        refreshes = {},
        sentAddonMessages = {},
        registeredPrefixes = {},
        auraApiCalls = 0,
        secretSet = {},
        canInspect = false,
        inInspectRange = false,
        notifiedInspects = {},
        hasValidInspectData = false,
        activeTraitConfigID = nil,
        traitConfigs = {}, -- [configID] = { treeID = N, groups = { { groupID=..., skillLineID=..., name=..., spent=N, omitIfZero=bool }, ... } }
    }

    local ns = {
        modules = {},
        activeModule = nil,
        db = {
            schemaVersion = 14,
            lastSeenTourVersion = 0,
            buffRefreshThreshold = 300,
            enabledModules = {},
            moduleConfig = {},
            hiddenActions = {},
            keybinds = {},
            alerts = {
                dispelEnabled = true,
                dispelScope = "group",
                dispelChannel = "toast",
                dispelChat = false,
                dispelSound = true,
                readyCheckEnabled = true,
                readyCheckChannel = "toast",
                readyCheckChat = false,
                dispelGridEnabled = true,
                dispelGridSize = 24,
                dispelGridIdleOpacity = 35,
                dispelGridPos = { point = "CENTER", relativePoint = "CENTER", x = -220, y = -80 },
            },
            reagents = {
                autoBuy = false,
                showVendorButton = true,
                warnVisual = true,
                warnOnThresholdCross = true,
                warnOnCapitalEnter = true,
                warnOnLowCast = true,
                notifyChat = true,
                notifyScreen = "toast",
                toastPos = { point = "TOP", relativePoint = "TOP", x = 0, y = -180 },
                items = {},
            },
            ui = {
                shown = true,
                minimized = false,
                menuStyle = "radial",
                menuDirFull = "left",
                menuDirMiniH = "up",
                menuDirMiniV = "left",
                menuTrigger = "rightclick",
                hideAssignedInFlyout = false,
                theme = "modern",
                miniOrientation = "horizontal",
                miniMaxPerLine = 0,
                miniButtonSize = 32,
                miniGap = 5,
                miniPad = 7,
                fullScale = 1.0,
                miniFrameless = false,
                idleOpacity = 100,
                autoHighlight = true,
                showDurationBar = true,
                showCooldownSweep = true,
                partyDotsMode = "all",
                pulseOnWarn = false,
                showSolo = true,
                showGroup = true,
                hideInCombat = false,
                snapToGrid = true,
                showGrid = false,
                fullPos = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 },
                miniPos = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 },
            },
        },
    }

    function ns.CopyTable(src)
        return DeepCopy(src)
    end

    function ns.FormatDuration(seconds)
        return FormatDuration(seconds)
    end

    function ns.IsInCombat()
        return env.inCombat and true or false
    end

    function ns.IsSecret(val)
        return env.secretSet[val] == true
    end

    function ns.GetVersion()
        return env.version
    end

    function ns.Print(text)
        env.prints[#env.prints + 1] = tostring(text)
    end

    function ns.RequestRefresh(reason)
        env.refreshes[#env.refreshes + 1] = tostring(reason or "")
    end

    function ns.RegisterModule(classFile, modDef)
        ns.modules[classFile] = modDef
        ns.activeModule = modDef
    end

    env.ns = ns

    local function MakeMockFrame()
        local f = {
            shown = false,
            events = {},
            scripts = {},
            attrs = {},
            text = "",
        }
        function f:RegisterEvent(ev)
            self.events[ev] = true
        end
        function f:UnregisterEvent(ev)
            self.events[ev] = nil
        end
        function f:SetScript(name, fn)
            self.scripts[name] = fn
        end
        function f:Show()
            self.shown = true
        end
        function f:Hide()
            self.shown = false
        end
        function f:IsShown()
            return self.shown
        end
        function f.SetSize() end
        function f.SetPoint() end
        function f:SetText(t)
            self.text = tostring(t or "")
        end
        function f:SetAttribute(k, v)
            self.attrs[k] = v
        end
        function f:GetAttribute(k)
            return self.attrs[k]
        end
        function f:SetEnabledState(enabled)
            self.enabled = enabled ~= false
        end
        function f:SetChecked(checked)
            self.checked = checked and true or false
        end
        env.frames[#env.frames + 1] = f
        return f
    end

    ns.Theme = {
        GetPalette = function()
            return {
                isBlizzard = false,
                inset = 1,
                headerBg = { 0, 0, 0, 1 },
                sep = { 0, 0, 0, 1 },
                titleColor = { 1, 1, 1 },
                footerBg = { 0, 0, 0, 1 },
                gripBg = { 0, 0, 0, 1 },
                gripPip = { 1, 1, 1, 1 },
                accent = { 0.4, 0.7, 1.0 },
            }
        end,
        ApplyBackdrop = function() end,
        ApplyFont = function() end,
        CreateThemedButton = function(_, width, height, text, onClick)
            local button = MakeMockFrame()
            button:SetSize(width or 0, height or 0)
            button:SetText(text)
            if onClick then
                button:SetScript("OnClick", onClick)
            end
            button.label = {
                SetText = function(_, value)
                    button.text = tostring(value or "")
                end,
                SetTextColor = function() end,
            }
            return button
        end,
        PaintThemedButton = function() end,
        CreateThemedCheckbox = function(_, text, onChange)
            local checkbox = MakeMockFrame()
            checkbox:SetText(text)
            if onChange then
                checkbox:SetScript("OnClick", function()
                    onChange(checkbox, checkbox.checked and true or false)
                end)
            end
            return checkbox
        end,
        PaintThemedCheckbox = function() end,
        RegisterListener = function() end,
    }

    function env.InstallGlobals()
        _G.GetLocale = function()
            return env.locale
        end
        _G.GetTime = function()
            return env.clock
        end
        _G.InCombatLockdown = function()
            return env.inCombat
        end
        _G.IsInGroup = function()
            return env.inGroup or env.inRaid
        end
        _G.IsInRaid = function()
            return env.inRaid
        end
        _G.IsInGuild = function()
            return env.inGuild
        end
        _G.GetNumGroupMembers = function()
            if env.inRaid then
                local n = 0
                for k in pairs(env.units) do
                    if string.match(k, "^raid%d+$") then
                        n = n + 1
                    end
                end
                return n
            end
            return env.inGroup and 5 or 0
        end
        _G.GetNumSubgroupMembers = function()
            local n = 0
            for k in pairs(env.units) do
                if string.match(k, "^party%d+$") then
                    n = n + 1
                end
            end
            return n
        end
        _G.UnitExists = function(unit)
            return env.units[unit] ~= nil
        end
        _G.UnitClass = function(unit)
            local u = env.units[unit]
            if not u then
                return nil, nil
            end
            return u.localizedClass or u.class, u.class
        end
        _G.UnitName = function(unit)
            local u = env.units[unit]
            return u and u.name or nil
        end
        _G.UnitGUID = function(unit)
            local u = env.units[unit]
            return u and u.guid or nil
        end
        _G.UnitIsPlayer = function(unit)
            local u = env.units[unit]
            return u and (u.isPlayer ~= false) or false
        end
        _G.UnitIsVisible = function(unit)
            local u = env.units[unit]
            return u and (u.visible ~= false) or false
        end
        _G.UnitIsConnected = function(unit)
            local u = env.units[unit]
            return u and (u.connected ~= false) or false
        end
        _G.UnitIsDeadOrGhost = function(unit)
            local u = env.units[unit]
            return u and (u.dead == true or u.ghost == true) or false
        end
        _G.UnitIsGhost = function(unit)
            local u = env.units[unit]
            return u and (u.ghost == true) or false
        end
        _G.UnitInParty = function(unit)
            local u = env.units[unit]
            return u and (u.inParty == true) or false
        end
        _G.UnitInRaid = function(unit)
            local u = env.units[unit]
            return u and (u.inRaid == true) or false
        end
        _G.UnitInRange = function(unit)
            local u = env.units[unit]
            if u and u.inRange ~= nil then
                return u.inRange, true
            end
            return true, false
        end
        _G.UnitIsUnit = function(a, b)
            local ua, ub = env.units[a], env.units[b]
            if not ua or not ub then
                return false
            end
            return (ua == ub) or (ua.guid ~= nil and ua.guid == ub.guid)
        end
        _G.UnitGroupRolesAssigned = function(unit)
            local u = env.units[unit]
            return u and u.role or "NONE"
        end
        _G.IsSpellKnown = function(spellID)
            return env.knownSpells[spellID] == true
        end
        _G.issecretvalue = function(val)
            return env.secretSet[val] == true
        end
        _G.strtrim = function(s)
            if type(s) ~= "string" then
                return ""
            end
            return (string.match(s, "^%s*(.-)%s*$"))
        end
        _G.NUM_BAG_SLOTS = 4
        _G.CreateFrame = function()
            return MakeMockFrame()
        end
        _G.TradeFrame = {
            IsShown = function()
                return env.tradeShown
            end,
        }
        _G.GetTradePlayerItemInfo = function(slot)
            return env.tradeSlots[slot]
        end
        _G.ClearCursor = function()
            env.cursor = nil
        end
        _G.GetCursorInfo = function()
            if env.cursor then
                return env.cursor.kind, env.cursor.itemID
            end
            return nil
        end
        _G.ClickTradeButton = function(tradeSlot)
            if not env.cursor then
                return
            end
            env.tradeSlots[tradeSlot] = "Item#" .. tostring(env.cursor.itemID)
            env.tradeActions[#env.tradeActions + 1] = {
                action = env.cursor.action,
                bag = env.cursor.bag,
                slot = env.cursor.slot,
                itemID = env.cursor.itemID,
                amount = env.cursor.amount,
                tradeSlot = tradeSlot,
            }
            env.cursor = nil
        end
        _G.Enum = {
            SpellBookSpellBank = { Player = 0 },
        }
        _G.C_Timer = {
            After = function(delay, fn)
                env.timers[#env.timers + 1] = { delay = delay, fn = fn }
            end,
        }
        _G.C_Spell = {
            GetSpellInfo = function(spellID)
                local m = env.spellMeta[spellID]
                if m then
                    return m
                end
                return { name = "Spell#" .. tostring(spellID), iconID = 134400 }
            end,
            IsSpellInRange = function(_, unit)
                local u = env.units[unit]
                if u and u.inRange ~= nil then
                    return u.inRange
                end
                return nil
            end,
        }
        _G.C_SpellBook = {
            GetNumSpellBookSkillLines = function()
                return #env.spellBook > 0 and 1 or 0
            end,
            GetSpellBookSkillLineInfo = function(idx)
                if idx == 1 then
                    return { itemIndexOffset = 0, numSpellBookItems = #env.spellBook }
                end
                return nil
            end,
            GetSpellBookItemInfo = function(slot)
                return env.spellBook[slot]
            end,
        }
        _G.C_UnitAuras = {
            GetBuffDataByIndex = function(unit, idx)
                env.auraApiCalls = env.auraApiCalls + 1
                if env.inCombat then
                    error("GetBuffDataByIndex(): Auras cannot be accessed when secret")
                end
                local list = env.buffs[unit]
                if list == "error" then
                    error("simulated aura error")
                end
                return list and list[idx] or nil
            end,
        }
        _G.C_Item = {
            GetItemCount = function(itemID)
                return env.itemCounts[itemID] or 0
            end,
            GetItemInfo = function(itemID)
                local m = env.itemMeta[itemID]
                if not m then
                    return nil
                end
                return m.name, nil, nil, nil, nil, nil, nil, m.stackSize or 20, nil, m.iconID or 134400
            end,
            GetItemInfoInstant = function(itemID)
                local m = env.itemMeta[itemID]
                return itemID, nil, nil, nil, (m and m.iconID) or 134400, 0, 0
            end,
        }
        _G.C_Container = {
            CalculateTotalNumberOfFreeBagSlots = function()
                return env.freeBagSlots
            end,
            GetContainerNumSlots = function(bag)
                local b = env.bags[bag]
                return b and b.numSlots or 0
            end,
            GetContainerItemInfo = function(bag, slot)
                local b = env.bags[bag]
                return b and b.slots and b.slots[slot] or nil
            end,
            PickupContainerItem = function(bag, slot)
                local b = env.bags[bag]
                local info = b and b.slots and b.slots[slot]
                if info then
                    env.cursor = {
                        kind = "item",
                        action = "pickup",
                        bag = bag,
                        slot = slot,
                        itemID = info.itemID,
                        amount = info.stackCount or 1,
                    }
                end
            end,
            SplitContainerItem = function(bag, slot, amount)
                local b = env.bags[bag]
                local info = b and b.slots and b.slots[slot]
                if info then
                    env.cursor = {
                        kind = "item",
                        action = "split",
                        bag = bag,
                        slot = slot,
                        itemID = info.itemID,
                        amount = amount,
                    }
                end
            end,
        }
        _G.C_ChatInfo = {
            RegisterAddonMessagePrefix = function(prefix)
                env.registeredPrefixes[prefix] = true
                return true
            end,
            InChatMessagingLockdown = function()
                return env.chatLockdown
            end,
            SendAddonMessage = function(prefix, msg, channel)
                if env.chatLockdown then
                    return 11
                end
                env.sentAddonMessages[#env.sentAddonMessages + 1] = {
                    prefix = prefix,
                    message = msg,
                    channel = channel,
                }
                return 0
            end,
        }
        _G.C_SpecializationInfo = nil
        _G.Constants = {
            TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 },
        }
        _G.C_ClassTalents = {
            GetActiveConfigID = function()
                return env.activeTraitConfigID
            end,
        }
        _G.C_Traits = {
            HasValidInspectData = function()
                return env.hasValidInspectData
            end,
            GetConfigInfo = function(configID)
                local cfg = env.traitConfigs[configID]
                if not cfg then
                    return nil
                end
                return { ID = configID, treeIDs = { cfg.treeID } }
            end,
            GetGroupDisplayInfoByTreeID = function(treeID)
                for _, cfg in pairs(env.traitConfigs) do
                    if cfg.treeID == treeID then
                        local out = {}
                        for i = 1, #cfg.groups do
                            local g = cfg.groups[i]
                            out[#out + 1] = {
                                groupID = g.groupID,
                                treeID = treeID,
                                skillLineID = g.skillLineID,
                                orderIndex = i - 1,
                                displayName = g.name or ("Tree#" .. tostring(g.skillLineID)),
                            }
                        end
                        return out
                    end
                end
                return {}
            end,
            GetGroupCurrencyInfo = function(configID, groupIDs)
                local cfg = env.traitConfigs[configID]
                if not cfg then
                    return {}
                end
                local wanted = {}
                for i = 1, #groupIDs do
                    wanted[groupIDs[i]] = true
                end
                local out = {}
                for i = 1, #cfg.groups do
                    local g = cfg.groups[i]
                    if wanted[g.groupID] then
                        local omit = (g.omitIfZero ~= false) and (g.spent == 0 or g.spent == nil)
                        if not omit then
                            out[#out + 1] = {
                                traitNodeGroupID = g.groupID,
                                currencyInfos = {
                                    { traitCurrencyID = 1, spent = g.spent },
                                },
                            }
                        end
                    end
                end
                return out
            end,
        }
        _G.CanInspect = function()
            return env.canInspect
        end
        _G.CheckInteractDistance = function()
            return env.inInspectRange
        end
        _G.NotifyInspect = function(unit)
            env.notifiedInspects[#env.notifiedInspects + 1] = unit
        end
        _G.InspectFrame = nil
        _G.GameTooltip = nil
        _G.MerchantFrame = nil
        _G.UIParent = nil
        _G.GetMoney = function()
            return env.money
        end
        _G.IsShiftKeyDown = function()
            return env.shiftDown and true or false
        end
        _G.IsResting = function()
            return env.resting and true or false
        end
        _G.C_Map = {
            GetBestMapForUnit = function()
                return env.mapID
            end,
            GetMapInfo = function(id)
                return env.mapInfos[id]
            end,
        }
        _G.EnumerateServerChannels = function()
            return unpack(env.serverChannels)
        end
        _G.GetMerchantNumItems = function()
            return #env.merchantItems
        end
        _G.GetMerchantItemID = function(idx)
            local it = env.merchantItems[idx]
            return it and it.itemID or nil
        end
        _G.GetMerchantItemMaxStack = function(idx)
            local it = env.merchantItems[idx]
            return it and (it.maxStack or it.stackCount or 20) or 1
        end
        _G.C_MerchantFrame = {
            GetItemInfo = function(idx)
                local it = env.merchantItems[idx]
                if not it then
                    return nil
                end
                return {
                    name = it.name or ("Item#" .. tostring(it.itemID)),
                    texture = it.iconID or 134400,
                    price = it.price or 0,
                    stackCount = it.stackCount or 1,
                    numAvailable = (it.numAvailable ~= nil) and it.numAvailable or -1,
                    isPurchasable = (it.isPurchasable ~= false),
                    isUsable = true,
                    hasExtendedCost = (it.hasExtendedCost == true),
                }
            end,
        }
        _G.BuyMerchantItem = function(idx, qty)
            local it = env.merchantItems[idx]
            env.buyCalls[#env.buyCalls + 1] = { index = idx, itemID = it and it.itemID or nil, qty = qty }
            if it and it.itemID then
                local pack = it.stackCount or 1
                local units = qty or pack
                env.itemCounts[it.itemID] = (env.itemCounts[it.itemID] or 0) + units
                env.money = math.max(0, env.money - math.floor((units / pack) * (it.price or 0) + 0.5))
            end
        end
        _G.UIErrorsFrame = {
            AddMessage = function(_, msg, r, g, b)
                env.uiErrors[#env.uiErrors + 1] = { msg = msg, r = r, g = g, b = b }
            end,
        }
        _G.RaidWarningUtil = {
            AddMessage = function(msg, color, dur)
                env.raidWarnings[#env.raidWarnings + 1] = { msg = msg, color = color, dur = dur }
            end,
        }
    end

    function env.LoadFile(_, relPath)
        local path = NormalizePath(relPath)
        local chunk, err = loadfile(path)
        assert(chunk, "Failed to load " .. path .. ": " .. tostring(err))
        return chunk("Majordomo", env.ns)
    end

    function env.FireEvent(_, event, a1, a2, a3, a4)
        for i = 1, #env.frames do
            local f = env.frames[i]
            if f.events[event] and type(f.scripts.OnEvent) == "function" then
                f.scripts.OnEvent(f, event, a1, a2, a3, a4)
            end
        end
    end

    function env.FlushTimers()
        local pending = env.timers
        env.timers = {}
        for i = 1, #pending do
            pending[i].fn()
        end
    end

    function env.SetBuff(_, unit, spellId, remainingSeconds, durationSeconds)
        if not env.buffs[unit] then
            env.buffs[unit] = {}
        end
        local exp = 0
        if remainingSeconds ~= nil and remainingSeconds ~= math.huge then
            exp = env.clock + remainingSeconds
        end
        env.buffs[unit][#env.buffs[unit] + 1] = {
            spellId = spellId,
            expirationTime = exp,
            duration = durationSeconds or 0,
        }
    end

    function env.SetTraitConfig(_, configID, treeID, groups)
        env.traitConfigs[configID] = {
            treeID = treeID,
            groups = groups,
        }
    end

    function env.ReadTocFiles(_, pattern)
        local f = assert(io.open("Majordomo.toc", "r"), "Could not open Majordomo.toc (run tests from Majordomo repo root)")
        local result = {}
        for line in f:lines() do
            local clean = (string.match(line, "^%s*(.-)%s*$"))
            if clean ~= "" and string.sub(clean, 1, 1) ~= "#" then
                local normalized = string.gsub(clean, "\\", "/")
                if (not pattern) or string.match(normalized, pattern) then
                    result[#result + 1] = normalized
                end
            end
        end
        f:close()
        return result
    end

    env:InstallGlobals()
    return env
end

return WowMock
