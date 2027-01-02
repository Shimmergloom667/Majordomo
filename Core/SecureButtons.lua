local _, ns = ...

local SecureButtons = {}
ns.SecureButtons = SecureButtons

local BORDER_COLORS = {
    normal = { 0.30, 0.34, 0.42, 0.95 },
    ok = { 0.20, 0.72, 0.38, 0.95 },
    warn = { 0.92, 0.68, 0.16, 1.00 },
    alert = { 0.88, 0.24, 0.24, 1.00 },
    selected = { 0.35, 0.72, 1.00, 1.00 },
    disabled = { 0.22, 0.22, 0.25, 0.70 },
}

local FALLBACK_CLASS_COLORS = {
    WARRIOR = { 0.78, 0.61, 0.43 },
    PALADIN = { 0.96, 0.55, 0.73 },
    HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1.00, 0.96, 0.41 },
    PRIEST = { 1.00, 1.00, 1.00 },
    SHAMAN = { 0.00, 0.44, 0.87 },
    MAGE = { 0.25, 0.78, 0.92 },
    WARLOCK = { 0.53, 0.53, 0.93 },
    DRUID = { 1.00, 0.49, 0.04 },
}

local DOT_CORNERS = {
    { point = "TOPLEFT", x = 3, y = -3 },
    { point = "TOPRIGHT", x = -3, y = -3 },
    { point = "BOTTOMLEFT", x = 3, y = 5 },
    { point = "BOTTOMRIGHT", x = -3, y = 5 },
}

local function GetClassRGB(classFile)
    if classFile and type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[classFile] then
        local c = RAID_CLASS_COLORS[classFile]
        return c.r or 0.75, c.g or 0.85, c.b or 1.0
    end
    local fb = classFile and FALLBACK_CLASS_COLORS[classFile]
    if fb then
        return fb[1], fb[2], fb[3]
    end
    return 0.45, 0.85, 0.55
end

local function CreateBorderEdges(frame)
    local edges = {}
    local function MakeEdge()
        local tex = frame:CreateTexture(nil, "OVERLAY")
        tex:SetColorTexture(0.30, 0.34, 0.42, 0.95)
        return tex
    end

    edges.top = MakeEdge()
    edges.top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    edges.top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    edges.top:SetHeight(1.5)

    edges.bottom = MakeEdge()
    edges.bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    edges.bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    edges.bottom:SetHeight(1.5)

    edges.left = MakeEdge()
    edges.left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    edges.left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    edges.left:SetWidth(1.5)

    edges.right = MakeEdge()
    edges.right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    edges.right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    edges.right:SetWidth(1.5)

    return edges
end

local function CreatePartyDots(btn)
    local dots = {}
    for i = 1, 4 do
        local c = DOT_CORNERS[i]
        local holder = CreateFrame("Frame", nil, btn)
        holder:SetFrameLevel(btn:GetFrameLevel() + 4)
        holder:SetSize(7, 7)
        holder:SetPoint(c.point, btn, c.point, c.x, c.y)
        holder:EnableMouse(false)

        local rim = holder:CreateTexture(nil, "BACKGROUND")
        rim:SetAllPoints()
        rim:SetColorTexture(0.03, 0.03, 0.04, 0.95)

        local fill = holder:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
        fill:SetColorTexture(0.95, 0.25, 0.25, 1.0)

        holder.rim = rim
        holder.fill = fill
        holder:Hide()
        dots[i] = holder
    end
    return dots
end

local function CreatePulseOverlay(btn)
    local glow = CreateFrame("Frame", nil, btn)
    glow:SetAllPoints(btn)
    glow:SetFrameLevel(btn:GetFrameLevel() + 5)
    glow:EnableMouse(false)
    glow:Hide()

    local t = glow:CreateTexture(nil, "OVERLAY")
    t:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, 0)
    t:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, 0)
    t:SetHeight(2.5)
    t:SetBlendMode("ADD")

    local b = glow:CreateTexture(nil, "OVERLAY")
    b:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, 0)
    b:SetHeight(2.5)
    b:SetBlendMode("ADD")

    local l = glow:CreateTexture(nil, "OVERLAY")
    l:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, 0)
    l:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, 0)
    l:SetWidth(2.5)
    l:SetBlendMode("ADD")

    local r = glow:CreateTexture(nil, "OVERLAY")
    r:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, 0)
    r:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, 0)
    r:SetWidth(2.5)
    r:SetBlendMode("ADD")

    glow.edges = { t, b, l, r }

    if glow.CreateAnimationGroup then
        local okAg, ag = pcall(glow.CreateAnimationGroup, glow)
        if okAg and ag then
            ag:SetLooping("REPEAT")
            local a1 = ag:CreateAnimation("Alpha")
            a1:SetFromAlpha(0.18)
            a1:SetToAlpha(0.92)
            a1:SetDuration(0.70)
            a1:SetOrder(1)
            a1:SetSmoothing("IN_OUT")

            local a2 = ag:CreateAnimation("Alpha")
            a2:SetFromAlpha(0.92)
            a2:SetToAlpha(0.18)
            a2:SetDuration(0.70)
            a2:SetOrder(2)
            a2:SetSmoothing("IN_OUT")

            glow.anim = ag
        end
    end

    return glow
end

function SecureButtons.CreateActionButton(parent, globalName, size)
    local btnSize = size or 36
    local btn = CreateFrame("Button", globalName, parent, "SecureActionButtonTemplate")
    btn:SetSize(btnSize, btnSize)
    -- Critical for WoW Forever / Midnight where ActionButtonUseKeyDown is true by default.
    btn:RegisterForClicks("AnyDown", "AnyUp")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.09, 0.12, 0.92)
    btn.bg = bg

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(134400)
    btn.icon = icon

    -- Native Blizzard Cooldown clock sweep (kept below badges/borders).
    local okCd, cd = pcall(CreateFrame, "Cooldown", nil, btn, "CooldownFrameTemplate")
    if okCd and cd then
        cd:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
        cd:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        cd:SetFrameLevel(btn:GetFrameLevel() + 1)
        if cd.SetDrawEdge then
            cd:SetDrawEdge(false)
        end
        if cd.SetHideCountdownNumbers then
            cd:SetHideCountdownNumbers(true)
        end
        btn.cooldown = cd
    end

    -- Slim 3-px duration progress bar along the bottom edge.
    local durBarFrame = CreateFrame("Frame", nil, btn)
    durBarFrame:SetFrameLevel(btn:GetFrameLevel() + 3)
    durBarFrame:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 2)
    durBarFrame:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    durBarFrame:SetHeight(3)
    durBarFrame:EnableMouse(false)
    durBarFrame:Hide()

    local durBarBg = durBarFrame:CreateTexture(nil, "BACKGROUND")
    durBarBg:SetAllPoints()
    durBarBg:SetColorTexture(0.03, 0.03, 0.04, 0.80)

    local durBarFill = durBarFrame:CreateTexture(nil, "ARTWORK")
    durBarFill:SetPoint("TOPLEFT", durBarFrame, "TOPLEFT", 0, 0)
    durBarFill:SetPoint("BOTTOMLEFT", durBarFrame, "BOTTOMLEFT", 0, 0)
    durBarFill:SetWidth(1)
    durBarFill:SetColorTexture(0.24, 0.78, 0.44, 0.95)

    btn.durBarFrame = durBarFrame
    btn.durBarFill = durBarFill

    -- Overlay container above cooldown & duration bar for crisp text badges & pips.
    local overlay = CreateFrame("Frame", nil, btn)
    overlay:SetAllPoints(btn)
    overlay:SetFrameLevel(btn:GetFrameLevel() + 4)
    overlay:EnableMouse(false)
    btn.overlay = overlay

    -- Classic Blizzard ActionButton slot bezel (shown only in Blizzard theme)
    local blizzSlot = overlay:CreateTexture(nil, "OVERLAY")
    blizzSlot:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    blizzSlot:SetPoint("CENTER", btn, "CENTER", 0, -1)
    blizzSlot:SetSize(btnSize * 1.66, btnSize * 1.66)
    blizzSlot:Hide()
    btn.blizzSlot = blizzSlot

    local highlight = btn:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    highlight:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    highlight:SetColorTexture(1, 1, 1, 0.18)
    highlight:SetBlendMode("ADD")

    local countText = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    countText:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 3)
    countText:SetJustifyH("RIGHT")
    btn.countText = countText

    local topText = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topText:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -2)
    topText:SetJustifyH("LEFT")
    btn.topText = topText

    local keybindText = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    keybindText:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 3, 5)
    keybindText:SetJustifyH("LEFT")
    keybindText:SetTextColor(1.0, 0.92, 0.58)
    btn.keybindText = keybindText

    -- Subtle corner pip indicating that right-click opens a selection menu (top-right stays clear of badges).
    local menuPip = overlay:CreateTexture(nil, "OVERLAY")
    menuPip:SetSize(5, 5)
    menuPip:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -3, -3)
    menuPip:SetColorTexture(0.55, 0.78, 1.0, 0.95)
    menuPip:Hide()
    btn.menuPip = menuPip

    btn.partyDots = CreatePartyDots(btn)
    btn.pulseOverlay = CreatePulseOverlay(btn)
    btn.borders = CreateBorderEdges(overlay)
    btn.buttonSize = btnSize
    btn.currentSpellID = nil
    btn.displaySpellID = nil
    btn.trackCooldown = false
    btn.tooltipBuilder = nil
    btn.onRightClick = nil
    btn.onLeftPostClick = nil
    btn.dragTarget = nil
    btn.onDragStop = nil
    btn.onHoverChange = nil

    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function(self)
        if not self.dragTarget or not IsAltKeyDown or not IsAltKeyDown() then
            return
        end
        if ns.db and ns.db.ui and ns.db.ui.locked then
            return
        end
        if ns.IsInCombat() then
            return
        end
        self.dragTarget:StartMoving()
        self.isDraggingTarget = true
    end)
    btn:SetScript("OnDragStop", function(self)
        if self.isDraggingTarget and self.dragTarget then
            self.dragTarget:StopMovingOrSizing()
            self.isDraggingTarget = false
            if type(self.onDragStop) == "function" then
                self.onDragStop()
            end
        end
    end)

    function btn:SetBorderState(state)
        self.borderState = state or "normal"
        local c = BORDER_COLORS[state] or BORDER_COLORS.normal
        if state == "selected" and ns.Theme and ns.Theme.GetPalette then
            local p = ns.Theme.GetPalette()
            c = { p.accent[1], p.accent[2], p.accent[3], 1.0 }
        end
        self.borders.top:SetColorTexture(c[1], c[2], c[3], c[4])
        self.borders.bottom:SetColorTexture(c[1], c[2], c[3], c[4])
        self.borders.left:SetColorTexture(c[1], c[2], c[3], c[4])
        self.borders.right:SetColorTexture(c[1], c[2], c[3], c[4])
    end

    function btn:SetHasMenu(hasMenu)
        if hasMenu then
            if ns.Theme and ns.Theme.GetPalette then
                local p = ns.Theme.GetPalette()
                self.menuPip:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.95)
            end
            self.menuPip:Show()
        else
            self.menuPip:Hide()
        end
    end

    function btn:SetDurationBar(fraction, r, g, b)
        if not (self.durBarFrame and self.durBarFill) then
            return
        end
        if type(fraction) ~= "number" or fraction <= 0 then
            self.durBarFrame:Hide()
            return
        end
        if fraction > 1 then
            fraction = 1
        end
        local innerW = math.max(4, (self.buttonSize or btnSize) - 4)
        self.durBarFill:SetWidth(math.max(1, math.floor((innerW * fraction) + 0.5)))
        if r and g and b then
            self.durBarFill:SetColorTexture(r, g, b, 0.96)
        else
            self.durBarFill:SetColorTexture(0.24, 0.78, 0.44, 0.96)
        end
        self.durBarFrame:Show()
    end

    function btn:UpdateCooldown(enabled)
        local cdFrame = self.cooldown
        if not cdFrame then
            return
        end
        local cdSpellID = self.currentSpellID or (self.trackCooldown and self.displaySpellID or nil)
        local cdItemID = (not cdSpellID) and self.trackCooldown and self.currentItemID or nil
        if not enabled or (not cdSpellID and not cdItemID) then
            if cdFrame.Clear then
                cdFrame:Clear()
            end
            return
        end
        if cdItemID then
            local fn = (C_Container and type(C_Container.GetItemCooldown) == "function" and C_Container.GetItemCooldown)
                or (C_Item and type(C_Item.GetItemCooldown) == "function" and C_Item.GetItemCooldown)
            if not fn then
                return
            end
            local ok, startTime, duration = pcall(fn, cdItemID)
            if not ok then
                return
            end
            local isStartSecret = ns.IsSecret and ns.IsSecret(startTime)
            local isDurSecret = ns.IsSecret and ns.IsSecret(duration)
            if isStartSecret or isDurSecret then
                if cdFrame.SetCooldown then
                    pcall(cdFrame.SetCooldown, cdFrame, startTime, duration)
                end
                return
            end
            if type(startTime) == "number" and type(duration) == "number" and startTime > 0 and duration > 1.5 then
                if cdFrame.SetCooldown then
                    pcall(cdFrame.SetCooldown, cdFrame, startTime, duration)
                end
            elseif cdFrame.Clear then
                cdFrame:Clear()
            end
            return
        end
        if not (C_Spell and type(C_Spell.GetSpellCooldown) == "function") then
            return
        end
        local ok, info = pcall(C_Spell.GetSpellCooldown, cdSpellID)
        if not ok or type(info) ~= "table" or (ns.IsSecret and ns.IsSecret(info)) then
            return
        end
        local startTime = info.startTime
        local duration = info.duration
        local isStartSecret = ns.IsSecret and ns.IsSecret(startTime)
        local isDurSecret = ns.IsSecret and ns.IsSecret(duration)
        if isStartSecret or isDurSecret then
            if self.trackCooldown and cdFrame.SetCooldown then
                pcall(cdFrame.SetCooldown, cdFrame, startTime, duration)
            end
            return
        end
        if type(startTime) == "number" and type(duration) == "number" and startTime > 0 and duration > 1.5 then
            if cdFrame.SetCooldown then
                pcall(cdFrame.SetCooldown, cdFrame, startTime, duration)
            end
        elseif cdFrame.Clear then
            cdFrame:Clear()
        end
    end

    function btn:SetPartyDots(partyStates, mode)
        if not self.partyDots then
            return
        end
        if mode == "off" or type(partyStates) ~= "table" then
            for i = 1, 4 do
                self.partyDots[i]:Hide()
            end
            return
        end
        for i = 1, 4 do
            local dot = self.partyDots[i]
            local entry = partyStates[i]
            if entry then
                if entry.covered then
                    if mode == "all" then
                        local r, g, b = GetClassRGB(entry.classFile)
                        dot.fill:SetColorTexture(r, g, b, 1.0)
                        dot:Show()
                    else
                        dot:Hide()
                    end
                else
                    dot.fill:SetColorTexture(0.95, 0.22, 0.22, 1.0)
                    dot:Show()
                end
            else
                dot:Hide()
            end
        end
    end

    function btn:SetPulse(enabled, state)
        local glow = self.pulseOverlay
        if not glow then
            return
        end
        local shouldPulse = enabled and (state == "warn" or state == "alert")
        if shouldPulse then
            local c = (state == "alert") and BORDER_COLORS.alert or BORDER_COLORS.warn
            for i = 1, #glow.edges do
                glow.edges[i]:SetColorTexture(c[1], c[2], c[3], 0.95)
            end
            glow:Show()
            if glow.anim and glow.anim.IsPlaying and not glow.anim:IsPlaying() then
                glow.anim:Play()
            end
        else
            if glow.anim and glow.anim.IsPlaying and glow.anim:IsPlaying() then
                glow.anim:Stop()
            end
            glow:Hide()
        end
    end

    -- iconSpellID is optional: lets an unlearned spell still show its desaturated icon.
    -- iconTextureOverride is optional: lets a button show an active enchant/totem icon directly.
    function btn:SetSpellAction(spellID, unit, iconSpellID, iconTextureOverride)
        self.currentSpellID = spellID
        self.displaySpellID = spellID or iconSpellID
        self.currentItemID = nil
        local meta = ns.SpellUtil.GetSpellMeta(self.displaySpellID)
        self.icon:SetTexture(iconTextureOverride or meta.iconID)
        self.icon:SetDesaturated(spellID == nil)

        if not ns.IsInCombat() then
            self:SetAttribute("item1", nil)
            self:SetAttribute("target-slot1", nil)
            self:SetAttribute("macrotext1", nil)
            if spellID then
                self:SetAttribute("type1", "spell")
                self:SetAttribute("spell1", spellID)
                self:SetAttribute("unit1", unit)
            else
                self:SetAttribute("type1", nil)
                self:SetAttribute("spell1", nil)
                self:SetAttribute("unit1", nil)
            end
            self:SetAttribute("type2", nil)
            -- Prevent Alt+LeftClick from casting so Alt+Drag can move the window cleanly.
            self:SetAttribute("alt-type1", "none")
        else
            ns.pendingCombatRefresh = true
        end
    end

    -- Configures a SecureActionButton to use an item (optionally targeting an inventory slot, e.g. 16=MH, 17=OH).
    function btn:SetItemAction(itemID, targetSlot, iconTextureOverride)
        self.currentSpellID = nil
        self.displaySpellID = nil
        self.currentItemID = itemID
        local tex = iconTextureOverride
        if (not tex) and itemID and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
            local ok, _, _, _, _, instIcon = pcall(C_Item.GetItemInfoInstant, itemID)
            if ok and instIcon then
                tex = instIcon
            end
        end
        self.icon:SetTexture(tex or 134400)
        self.icon:SetDesaturated(itemID == nil)

        if not ns.IsInCombat() then
            self:SetAttribute("spell1", nil)
            self:SetAttribute("unit1", nil)
            self:SetAttribute("macrotext1", nil)
            if itemID then
                self:SetAttribute("type1", "item")
                self:SetAttribute("item1", "item:" .. tostring(itemID))
                self:SetAttribute("target-slot1", targetSlot and tostring(targetSlot) or nil)
            else
                self:SetAttribute("type1", nil)
                self:SetAttribute("item1", nil)
                self:SetAttribute("target-slot1", nil)
            end
            self:SetAttribute("type2", nil)
            self:SetAttribute("alt-type1", "none")
        else
            ns.pendingCombatRefresh = true
        end
    end

    -- Configures a SecureActionButton to execute a macrotext (e.g. Pick Lock on a bag slot).
    function btn:SetMacroAction(macrotext, iconTextureOverride, iconSpellID, displayItemID)
        self.currentSpellID = nil
        self.displaySpellID = iconSpellID
        self.currentItemID = displayItemID
        local tex = iconTextureOverride
        if (not tex) and iconSpellID and ns.SpellUtil and ns.SpellUtil.GetSpellMeta then
            local meta = ns.SpellUtil.GetSpellMeta(iconSpellID)
            tex = meta and meta.iconID
        end
        if (not tex) and displayItemID and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
            local ok, _, _, _, _, instIcon = pcall(C_Item.GetItemInfoInstant, displayItemID)
            if ok and instIcon then
                tex = instIcon
            end
        end
        self.icon:SetTexture(tex or 134400)
        self.icon:SetDesaturated((type(macrotext) ~= "string") or (macrotext == ""))

        if not ns.IsInCombat() then
            self:SetAttribute("spell1", nil)
            self:SetAttribute("unit1", nil)
            self:SetAttribute("item1", nil)
            self:SetAttribute("target-slot1", nil)
            if type(macrotext) == "string" and macrotext ~= "" then
                self:SetAttribute("type1", "macro")
                self:SetAttribute("macrotext1", macrotext)
            else
                self:SetAttribute("type1", nil)
                self:SetAttribute("macrotext1", nil)
            end
            self:SetAttribute("type2", nil)
            self:SetAttribute("alt-type1", "none")
        else
            ns.pendingCombatRefresh = true
        end
    end

    function btn:SetBadge(text, r, g, b)
        self.countText:SetText(text or "")
        if r and g and b then
            self.countText:SetTextColor(r, g, b)
        else
            self.countText:SetTextColor(1, 1, 1)
        end
    end

    function btn:SetTopBadge(text, r, g, b)
        self.topText:SetText(text or "")
        if r and g and b then
            self.topText:SetTextColor(r, g, b)
        else
            self.topText:SetTextColor(0.85, 0.90, 1.0)
        end
    end

    function btn:SetKeybindText(text)
        if self.keybindText then
            self.keybindText:SetText(text or "")
        end
    end

    btn:HookScript("PostClick", function(self, mouseButton, down)
        if mouseButton == "RightButton" and not down and type(self.onRightClick) == "function" then
            if ns.IsInCombat() then
                ns.Print(ns.L.COMBAT_BLOCKED)
                return
            end
            self.onRightClick(self)
        elseif mouseButton == "LeftButton" and type(self.onLeftPostClick) == "function" then
            -- Respect ActionButtonUseKeyDown so the callback fires once on the triggering click phase.
            local useKeyDown = (C_CVar and C_CVar.GetCVarBool and C_CVar.GetCVarBool("ActionButtonUseKeyDown"))
                or (GetCVarBool and GetCVarBool("ActionButtonUseKeyDown"))
            if (useKeyDown and down) or ((not useKeyDown) and (not down)) then
                self.onLeftPostClick(self)
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if type(self.onHoverChange) == "function" then
            self.onHoverChange(true)
        end
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local tipSpell = self.displaySpellID or self.currentSpellID
        if tipSpell and GameTooltip.SetSpellByID then
            GameTooltip:SetSpellByID(tipSpell)
        elseif self.currentItemID and GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(self.currentItemID)
        end
        if type(self.tooltipBuilder) == "function" then
            self.tooltipBuilder(self, GameTooltip)
        end
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function(self)
        if type(self.onHoverChange) == "function" then
            self.onHoverChange(false)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local function ApplyScaledMetrics(self, sz)
        local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
        local fontOverride = (p and p.id == "ellesmere" and p.fontPath) or nil

        local countSize = math.max(9, math.min(18, math.floor((sz * 0.34) + 0.5)))
        if self.countText and self.countText.GetFont and self.countText.SetFont then
            local curPath, _, curFlags = self.countText:GetFont()
            local path = fontOverride or curPath
            local flags = (curFlags and curFlags ~= "" and curFlags) or "OUTLINE"
            if path then
                pcall(self.countText.SetFont, self.countText, path, countSize, flags)
            end
        end

        local topSize = math.max(8, math.min(15, math.floor((sz * 0.28) + 0.5)))
        if self.topText and self.topText.GetFont and self.topText.SetFont then
            local curPath, _, curFlags = self.topText:GetFont()
            local path = fontOverride or curPath
            local flags = (curFlags and curFlags ~= "" and curFlags) or "OUTLINE"
            if path then
                pcall(self.topText.SetFont, self.topText, path, topSize, flags)
            end
        end

        if self.keybindText and self.keybindText.GetFont and self.keybindText.SetFont then
            local curPath, _, curFlags = self.keybindText:GetFont()
            local path = fontOverride or curPath
            local flags = (curFlags and curFlags ~= "" and curFlags) or "OUTLINE"
            if path then
                pcall(self.keybindText.SetFont, self.keybindText, path, topSize, flags)
            end
        end

        if self.menuPip then
            local pipSize = math.max(4, math.min(8, math.floor((sz * 0.14) + 0.5)))
            self.menuPip:SetSize(pipSize, pipSize)
        end

        if self.partyDots then
            local dotSize = math.max(5, math.min(9, math.floor((sz * 0.18) + 0.5)))
            for i = 1, 4 do
                self.partyDots[i]:SetSize(dotSize, dotSize)
            end
        end
    end

    function btn:SetButtonSize(newSize)
        local sz = tonumber(newSize) or self.buttonSize or btnSize
        if sz < 16 then
            sz = 16
        end
        self.buttonSize = sz
        self:SetSize(sz, sz)
        if self.blizzSlot then
            self.blizzSlot:SetSize(sz * 1.66, sz * 1.66)
        end
        ApplyScaledMetrics(self, sz)
    end

    function btn:ApplyTheme()
        local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette()
        local isBlizz = p and p.isBlizzard
        local sz = self.buttonSize or (self.GetWidth and self:GetWidth()) or btnSize
        if isBlizz then
            self.icon:SetTexCoord(0, 1, 0, 1)
            self.blizzSlot:SetSize(sz * 1.66, sz * 1.66)
            self.blizzSlot:Show()
        else
            self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            self.blizzSlot:Hide()
        end
        ApplyScaledMetrics(self, sz)
    end

    btn:SetBorderState("normal")
    btn:ApplyTheme()
    return btn
end
