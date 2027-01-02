-- Verifies combat-safe FlyoutMenu filtering, trigger & hide-assigned settings,
-- secure container syncing, and combat-vs-out-of-combat click callbacks.

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ locale = "deDE" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/SpellUtil.lua")

-- Provide a lightweight mock of SecureButtons.CreateActionButton
local createdButtons = {}
env.ns.SecureButtons = {
    CreateActionButton = function(parent, globalName, size)
        local btn = _G.CreateFrame("Button", globalName, parent, "SecureActionButtonTemplate")
        btn.name = globalName
        btn.size = size
        btn.icon = {
            SetTexture = function() end,
            SetDesaturated = function(self, v) self.desaturated = v end,
        }
        function btn:SetButtonSize(sz) self.size = sz end
        function btn:SetSpellAction(spellID, unit, iconSpellID, iconTexture)
            self.currentSpellID = spellID
            self.unit = unit
            self.iconSpellID = iconSpellID
            self.iconTexture = iconTexture
            self:SetAttribute("type1", spellID and "spell" or nil)
            self:SetAttribute("spell1", spellID)
        end
        function btn:SetTopBadge(t) self.topBadge = t end
        function btn:SetBadge(t) self.badge = t end
        function btn:SetHasMenu(v) self.hasMenu = v end
        function btn:SetBorderState(s) self.borderState = s end
        btn.ApplyTheme = function() end
        createdButtons[#createdButtons + 1] = btn
        return btn
    end,
}

-- Track SecureHandlerWrapScript / SetFrameRef calls
local wrappedCalls = {}
local frameRefs = {}
_G.SecureHandlerSetFrameRef = function(frame, label, refFrame)
    frameRefs[frame] = frameRefs[frame] or {}
    frameRefs[frame][label] = refFrame
end

local origCreateFrame = _G.CreateFrame
_G.CreateFrame = function(frameType, name, parent, template)
    local f = origCreateFrame(frameType, name, parent, template)
    f.name = name
    f.template = template
    if template and string.find(template, "SecureHandler", 1, true) then
        function f:Execute(body)
            self.lastExecute = body
        end
        function f:SetFrameRef(label, refFrame)
            _G.SecureHandlerSetFrameRef(self, label, refFrame)
        end
        f.WrapScript = function(_, target, script, preBody, postBody)
            wrappedCalls[#wrappedCalls + 1] = {
                target = target,
                script = script,
                pre = preBody,
                post = postBody,
            }
        end
    end
    return f
end

env:LoadFile("Core/FlyoutMenu.lua")
local FlyoutMenu = env.ns.FlyoutMenu
FlyoutMenu.Init()

-- 1. Default settings
assert(FlyoutMenu.GetTrigger() == "rightclick", "Default trigger must be rightclick")
assert(FlyoutMenu.IsHideAssignedEnabled() == false, "Default hideAssignedInFlyout must be false")

-- 2. FilterOptions: disabled returns full list
local shamanEarthOpts = {
    { key = "8071", label = "Stoneskin", spellID = 8071, selected = false },
    { key = "8075", label = "Strength of Earth", spellID = 8075, selected = true },
    { key = "2484", label = "Earthbind", spellID = 2484, selected = false },
    { key = "8143", label = "Tremor", spellID = 8143, selected = false },
}
local full = FlyoutMenu.FilterOptions(shamanEarthOpts, 8075, false)
assert(#full == 4, "With hideAssigned=false all 4 totems must remain")

-- 3. FilterOptions: enabled removes assigned Shaman totem (keeps all situational alternatives)
local filteredShaman = FlyoutMenu.FilterOptions(shamanEarthOpts, 8075, true)
assert(#filteredShaman == 3, "With hideAssigned=true 3 alternative Earth totems must remain")
for i = 1, #filteredShaman do
    assert(filteredShaman[i].spellID ~= 8075, "Assigned default totem must be filtered out")
end

-- 4. FilterOptions: Warrior in Battle Stance (selected=true) with Prot expected Defensive (71).
-- Main button shows the active Battle icon & badge, so hiding the active/selected option removes
-- Battle (2457) and shows the two alternative stances (Defensive 71 & Berserker 2458) in the flyout.
local warriorStances = {
    { key = "stance_BATTLE", label = "Battle", spellID = 2457, selected = true },
    { key = "stance_DEFENSIVE", label = "Defensive", spellID = 71, selected = false },
    { key = "stance_BERSERKER", label = "Berserker", spellID = 2458, selected = false },
}
local filteredProt = FlyoutMenu.FilterOptions(warriorStances, 71, true)
assert(#filteredProt == 2, "Prot warrior flyout must contain the 2 non-active stances")
assert(filteredProt[1].spellID == 71 and filteredProt[2].spellID == 2458,
    "Active stance (Battle 2457) must be hidden while Defensive & Berserker remain in the flyout")

-- 5. FilterOptions: single learned totem hides redundant 1-item menu when hideAssigned=true
local singleTotem = {
    { key = "8071", label = "Stoneskin", spellID = 8071, selected = true },
}
local filteredSingle = FlyoutMenu.FilterOptions(singleTotem, 8071, true)
assert(#filteredSingle == 0, "Single identical option should produce empty flyout when hideAssigned=true")

-- 6. FilterOptions: fallback to opt.selected when options have no spellID (selectOnly)
local modeOpts = {
    { key = "SELF", label = "Self", selectOnly = true, selected = true },
    { key = "TANK", label = "Tank", selectOnly = true, selected = false },
    { key = "OFF", label = "Off", selectOnly = true, selected = false },
}
local filteredModes = FlyoutMenu.FilterOptions(modeOpts, nil, true)
assert(#filteredModes == 2, "selectOnly fallback must filter opt.selected=true")
assert(filteredModes[1].key == "TANK" and filteredModes[2].key == "OFF")

-- 7. SyncButton pre-builds secure container, wraps scripts, and binds child attributes
local anchorBtn = _G.CreateFrame("Button", "TestAnchorEarth", nil, "SecureActionButtonTemplate")
local hostFrame = _G.CreateFrame("Frame", "TestHostFrame", nil)
local selectCalls = {}
local hasMenu = FlyoutMenu.SyncButton(anchorBtn, hostFrame, "totemEarth", "Earth Totems", shamanEarthOpts, function(opt, didCast)
    selectCalls[#selectCalls + 1] = { key = opt.key, didCast = didCast }
end, 8075)
assert(hasMenu == true, "SyncButton must report hasMenu=true when options exist")
assert(#createdButtons == 4, "Should pre-build 4 child action buttons")
assert(createdButtons[4]:GetAttribute("spell1") == 8143, "Child button 4 must bind Tremor Totem (8143)")

-- Verify secure wrappers were registered on anchor (OnClick + OnEnter with RegisterAutoHide) and children (OnClick)
local anchorClickWrapped, anchorEnterWrapped, anchorEnterUsesAutoHide = false, false, false
for i = 1, #wrappedCalls do
    local w = wrappedCalls[i]
    if w.target == anchorBtn then
        if w.script == "OnClick" then anchorClickWrapped = true end
        if w.script == "OnEnter" then
            anchorEnterWrapped = true
            if type(w.pre) == "string" and string.find(w.pre, "RegisterAutoHide", 1, true) then
                anchorEnterUsesAutoHide = true
            end
        end
    end
end
assert(anchorClickWrapped and anchorEnterWrapped and anchorEnterUsesAutoHide,
    "Anchor button must wrap OnClick and OnEnter using SecureHoverDriver RegisterAutoHide")

local childClickWrapped = false
for i = 1, #wrappedCalls do
    local w = wrappedCalls[i]
    if w.target == createdButtons[1] and w.script == "OnClick" then
        childClickWrapped = true
    end
end
assert(childClickWrapped, "Flyout child buttons must wrap OnClick to auto-close after casting")

-- 8. Combat vs Out-of-Combat Left-Click callback on flyout child button
env.inCombat = true
createdButtons[4].onLeftPostClick()
assert(#selectCalls == 0, "In-combat situational cast must NOT overwrite default assignment via onSelect")

env.inCombat = false
createdButtons[4].onLeftPostClick()
assert(#selectCalls == 1 and selectCalls[1].key == "8143" and selectCalls[1].didCast == true,
    "Out-of-combat left-click must invoke onSelect(opt, true)")

-- 9. Trigger & hideAssigned setters update DB and header attributes cleanly
FlyoutMenu.SetTrigger("hover", true)
assert(FlyoutMenu.GetTrigger() == "hover", "SetTrigger('hover') must persist")
FlyoutMenu.SetTrigger("invalid", false)
assert(FlyoutMenu.GetTrigger() == "hover", "Invalid trigger must be ignored")

FlyoutMenu.SetHideAssigned(true, true)
assert(FlyoutMenu.IsHideAssignedEnabled() == true, "SetHideAssigned(true) must persist")

-- Re-sync with hideAssigned=true: Tremor/Stoneskin/Earthbind (3 buttons)
local hasMenuFiltered = FlyoutMenu.SyncButton(anchorBtn, hostFrame, "totemEarth", "Earth Totems", shamanEarthOpts, nil, 8075)
assert(hasMenuFiltered == true, "Filtered sync must still have menu")
local flyoutFrame = frameRefs[anchorBtn] and frameRefs[anchorBtn]["md_flyout"]
assert(flyoutFrame ~= nil, "Anchor must hold md_flyout frame reference")
assert(flyoutFrame:GetAttribute("md_count") == 3, "Filtered flyout md_count must be 3")
assert(flyoutFrame:GetAttribute("md_enabled") == true, "Filtered flyout md_enabled must be true")

-- UnbindButton disables flyout cleanly
FlyoutMenu.UnbindButton(anchorBtn, "totemEarth")
assert(flyoutFrame:GetAttribute("md_enabled") == false, "UnbindButton must set md_enabled=false")

print("OK")
