local _, ns = ...
local L = ns.L

local ReadyCheck = {}
ns.ReadyCheck = ReadyCheck

local READY_ICON_FALLBACK = 136814 -- ReadyCheck-Ready fallback / Spell icon

local function GetAlertsDB()
    return ns.db and ns.db.alerts or nil
end

function ReadyCheck.CollectIssues(core)
    core = core or ns
    local issues = {}
    local seen = {}

    local function PushIssue(key, text, severity, iconID)
        if not text or text == "" then
            return
        end
        local dedup = key or text
        if seen[dedup] then
            return
        end
        seen[dedup] = true
        issues[#issues + 1] = {
            key = dedup,
            text = text,
            severity = (severity == "alert") and "alert" or "warn",
            iconID = iconID,
        }
    end

    local mod = core.activeModule
    if mod then
        -- 1. Optional explicit module-specific ready-check hook
        if type(mod.GetReadyCheckIssues) == "function" then
            local ok, extra = pcall(mod.GetReadyCheckIssues, core)
            if ok and type(extra) == "table" then
                for i = 1, #extra do
                    local e = extra[i]
                    if type(e) == "table" and e.text then
                        PushIssue(e.key, e.text, e.severity, e.iconID)
                    end
                end
            end
        end

        -- 2. Generic check of active module + core descriptors in warn/alert state
        local descs = nil
        if core.UI and type(core.UI.GetAllActionDescriptors) == "function" then
            local ok, list = pcall(core.UI.GetAllActionDescriptors)
            if ok and type(list) == "table" then
                descs = list
            end
        elseif type(mod.GetActionDescriptors) == "function" then
            local ok, list = pcall(mod.GetActionDescriptors, core)
            if ok and type(list) == "table" then
                descs = list
            end
        end
        if type(descs) == "table" then
            local modId = mod.id
            for i = 1, #descs do
                local d = descs[i]
                local userHidden = (d and modId and core.UI and core.UI.IsActionHidden)
                    and core.UI.IsActionHidden(modId, d.key) or false
                if d and d.visible ~= false and not userHidden
                    and (d.borderState == "alert" or d.borderState == "warn")
                then
                    local iconID = d.iconTexture
                    if not iconID and core.SpellUtil and core.SpellUtil.GetSpellMeta then
                        local meta = core.SpellUtil.GetSpellMeta(d.spellID or d.iconSpellID)
                        iconID = meta and meta.iconID
                    end
                    local lbl = d.label or d.key
                    local st = d.statusText
                    local line = (type(st) == "string" and st ~= "")
                        and string.format("%s (%s)", lbl, st)
                        or lbl
                    PushIssue("action:" .. tostring(d.key), line, d.borderState, iconID)
                end
            end
        end
    end

    -- 3. Active reagent & supply stock check (empty or low)
    if core.ReagentManager and type(core.ReagentManager.GetActiveSpecs) == "function"
        and type(core.ReagentManager.EvaluateSpec) == "function"
    then
        local specs = core.ReagentManager.GetActiveSpecs() or {}
        for i = 1, #specs do
            local ev = core.ReagentManager.EvaluateSpec(specs[i])
            if ev and (ev.state == "empty" or ev.state == "low") then
                local sev = (ev.state == "empty") and "alert" or "warn"
                local line = string.format("%s (%d/%d)", ev.name, ev.count, ev.target)
                PushIssue("reagent:" .. tostring(ev.itemID), line, sev, ev.iconID)
            end
        end

        -- 4. Durability check (optional, enabled by default)
        local rdb = core.db and core.db.reagents
        if (not rdb or rdb.warnDurability ~= false) and type(core.ReagentManager.GetDurabilityStatus) == "function" then
            local dur = core.ReagentManager.GetDurabilityStatus()
            if dur and dur.isLow then
                local sev = (dur.minPct <= 10) and "alert" or "warn"
                PushIssue("durability", string.format(L.READYCHECK_DURABILITY_LOW, dur.minPct), sev, 136241)
            end
        end
    end

    -- 5. Wardrobe Ready-Check Guard (active Riding/Fishing layer or Spec mismatch)
    if core.Wardrobe and type(core.Wardrobe.GetReadyCheckIssues) == "function" then
        local okW, wIssues = pcall(core.Wardrobe.GetReadyCheckIssues)
        if okW and type(wIssues) == "table" then
            for i = 1, #wIssues do
                local wi = wIssues[i]
                if type(wi) == "table" and wi.text then
                    PushIssue(wi.key, wi.text, wi.severity, wi.iconID)
                end
            end
        end
    end

    -- 6. Ammo slot & quiver/pouch mismatch guard (Hunter, Warrior, Rogue)
    if core.AmmoTracker and type(core.AmmoTracker.GetReadyCheckIssues) == "function" then
        local checkQuiver = (mod and mod.id == "HUNTER") and true or false
        local okA, aIssues = pcall(core.AmmoTracker.GetReadyCheckIssues, core, { checkQuiver = checkQuiver })
        if okA and type(aIssues) == "table" then
            for i = 1, #aIssues do
                local ai = aIssues[i]
                if type(ai) == "table" and ai.text then
                    PushIssue(ai.key, ai.text, ai.severity, ai.iconID)
                end
            end
        end
    end

    return issues
end

function ReadyCheck.Run(isTest)
    if ns.IsInCombat and ns.IsInCombat() then
        return nil
    end

    local adb = GetAlertsDB()
    if (not isTest) and adb and adb.readyCheckEnabled == false then
        return nil
    end

    if (not isTest) and ns.RequestRefresh then
        ns.RequestRefresh("READY_CHECK")
    end

    local issues = ReadyCheck.CollectIssues(ns)
    local channel = (adb and adb.readyCheckChannel) or "toast"
    local toChat = (adb and adb.readyCheckChat) and true or false
    if isTest and channel == "off" then
        channel = "toast"
    end

    if #issues == 0 then
        if isTest and ns.Toast and ns.Toast.Emit then
            ns.Toast.Emit({
                title = L.READYCHECK_OK_TITLE,
                message = L.READYCHECK_OK_MSG,
                iconID = READY_ICON_FALLBACK,
                severity = "ok",
                holdSeconds = 4.0,
                channel = channel,
                chat = toChat,
            })
        end
        return issues
    end

    local hasAlert = false
    local parts = {}
    local limit = math.min(#issues, 4)
    for i = 1, limit do
        parts[#parts + 1] = issues[i].text
    end
    for i = 1, #issues do
        if issues[i].severity == "alert" then
            hasAlert = true
            break
        end
    end
    local msg = table.concat(parts, ", ")
    if #issues > limit then
        msg = msg .. string.format(" (+%d)", #issues - limit)
    end

    if ns.Toast and ns.Toast.Emit then
        ns.Toast.Emit({
            title = string.format(L.READYCHECK_ISSUES_TITLE, #issues),
            message = msg,
            iconID = issues[1].iconID or READY_ICON_FALLBACK,
            severity = hasAlert and "alert" or "warn",
            holdSeconds = 6.0,
            channel = channel,
            chat = toChat,
        })
    end

    return issues
end

function ReadyCheck.Init()
    -- Event wiring is handled centrally by Core/Init.lua (READY_CHECK).
end
