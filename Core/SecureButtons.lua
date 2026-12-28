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

    -- Classic Blizzard ActionButton slot bezel (shown only in Blizzard theme)
    local blizzSlot = btn:CreateTexture(nil, "OVERLAY")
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

    local countText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    countText:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 2)
    countText:SetJustifyH("RIGHT")
    btn.countText = countText

    local topText = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topText:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -2)
    topText:SetJustifyH("LEFT")
    btn.topText = topText

    -- Subtle corner pip indicating that right-click opens a selection menu (top-right stays clear of badges).
    local menuPip = btn:CreateTexture(nil, "OVERLAY")
    menuPip:SetSize(5, 5)
    menuPip:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -3, -3)
    menuPip:SetColorTexture(0.55, 0.78, 1.0, 0.95)
    menuPip:Hide()
    btn.menuPip = menuPip

    btn.borders = CreateBorderEdges(btn)
    btn.buttonSize = btnSize
    btn.currentSpellID = nil
    btn.displaySpellID = nil
    btn.tooltipBuilder = nil
    btn.onRightClick = nil
    btn.onLeftPostClick = nil
    btn.dragTarget = nil
    btn.onDragStop = nil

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

    -- iconSpellID is optional: lets an unlearned spell still show its desaturated icon.
    -- iconTextureOverride is optional: lets a button show an active enchant/totem icon directly.
    function btn:SetSpellAction(spellID, unit, iconSpellID, iconTextureOverride)
        self.currentSpellID = spellID
        self.displaySpellID = spellID or iconSpellID
        local meta = ns.SpellUtil.GetSpellMeta(self.displaySpellID)
        self.icon:SetTexture(iconTextureOverride or meta.iconID)
        self.icon:SetDesaturated(spellID == nil)

        if not ns.IsInCombat() then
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
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local tipSpell = self.displaySpellID or self.currentSpellID
        if tipSpell and GameTooltip.SetSpellByID then
            GameTooltip:SetSpellByID(tipSpell)
        end
        if type(self.tooltipBuilder) == "function" then
            self.tooltipBuilder(self, GameTooltip)
        end
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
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

        if self.menuPip then
            local pipSize = math.max(4, math.min(8, math.floor((sz * 0.14) + 0.5)))
            self.menuPip:SetSize(pipSize, pipSize)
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
