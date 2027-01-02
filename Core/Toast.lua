local _, ns = ...
local L = ns.L

local Toast = {}
ns.Toast = Toast

local TOAST_WIDTH = 310
local TOAST_HEIGHT = 62
local TOAST_FADE_IN = 0.18
local TOAST_FADE_OUT = 0.45
local TOAST_HOLD_DEFAULT = 5.0
local FALLBACK_ICON_ID = 134400

local SEVERITY_COLORS = {
    info = { 0.42, 0.76, 1.00 },
    ok = { 0.36, 0.88, 0.52 },
    warn = { 0.95, 0.78, 0.30 },
    alert = { 0.95, 0.38, 0.38 },
    empty = { 0.95, 0.38, 0.38 },
    poison = { 0.28, 0.88, 0.36 },
    disease = { 0.86, 0.68, 0.24 },
    curse = { 0.74, 0.40, 0.96 },
    magic = { 0.32, 0.74, 1.00 },
}

Toast.SEVERITY_COLORS = SEVERITY_COLORS

local toastFrame = nil

local function GetToastPosDB()
    if ns.db and type(ns.db.reagents) == "table" then
        if type(ns.db.reagents.toastPos) ~= "table" then
            ns.db.reagents.toastPos = { point = "TOP", relativePoint = "TOP", x = 0, y = -180 }
        end
        return ns.db.reagents.toastPos
    end
    return nil
end

local function SaveToastPosition()
    local pos = GetToastPosDB()
    if not (toastFrame and pos) then
        return
    end
    local point, _, relativePoint, x, y = toastFrame:GetPoint(1)
    if point then
        pos.point = point
        pos.relativePoint = relativePoint or point
        pos.x = math.floor((x or 0) + 0.5)
        pos.y = math.floor((y or 0) + 0.5)
        if ns.DispelAlert and ns.DispelAlert.SyncBannerPosition then
            ns.DispelAlert.SyncBannerPosition()
        end
    end
end

function Toast.RestorePosition()
    if ns.DispelAlert and ns.DispelAlert.SyncBannerPosition then
        ns.DispelAlert.SyncBannerPosition()
    end
    if not toastFrame then
        return
    end
    local pos = GetToastPosDB() or { point = "TOP", relativePoint = "TOP", x = 0, y = -180 }
    toastFrame:ClearAllPoints()
    toastFrame:SetPoint(pos.point or "TOP", UIParent, pos.relativePoint or "TOP", pos.x or 0, pos.y or -180)
end

function Toast.ResetPosition(silent)
    if ns.db and type(ns.db.reagents) == "table" then
        ns.db.reagents.toastPos = { point = "TOP", relativePoint = "TOP", x = 0, y = -180 }
    end
    Toast.RestorePosition()
    if not silent then
        ns.Print(L.REAGENT_TOAST_RESET)
    end
end

local function ApplyToastTheme()
    if not toastFrame then
        return
    end
    local p = ns.Theme and ns.Theme.GetPalette and ns.Theme.GetPalette() or {
        titleColor = { 0.95, 0.97, 1.0 },
        textMuted = { 0.78, 0.82, 0.90 },
    }
    if ns.Theme and ns.Theme.ApplyBackdrop then
        ns.Theme.ApplyBackdrop(toastFrame, { isPopup = true })
    end
    if toastFrame.titleFS then
        if ns.Theme and ns.Theme.ApplyFont then
            ns.Theme.ApplyFont(toastFrame.titleFS, 12)
        end
    end
    if toastFrame.msgFS then
        toastFrame.msgFS:SetTextColor(p.textMuted[1], p.textMuted[2], p.textMuted[3])
        if ns.Theme and ns.Theme.ApplyFont then
            ns.Theme.ApplyFont(toastFrame.msgFS, 11)
        end
    end
end

local function EnsureToastFrame()
    if toastFrame then
        return toastFrame
    end
    if type(CreateFrame) ~= "function" or not UIParent then
        return nil
    end

    local frame = CreateFrame("Frame", "MajordomoReagentToastFrame", UIParent)
    frame:SetSize(TOAST_WIDTH, TOAST_HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(25)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        self._mdDragging = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self._mdDragging = false
        SaveToastPosition()
    end)
    frame:SetScript("OnEnter", function(self)
        self._mdHovered = true
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(L.TIP_TOAST_DRAG)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function(self)
        self._mdHovered = false
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    frame:Hide()

    local content = CreateFrame("Frame", nil, frame)
    content:SetAllPoints(frame)
    content:SetFrameLevel(frame:GetFrameLevel() + 5)

    local accent = content:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -2)
    accent:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 2, 2)
    accent:SetWidth(4)
    accent:SetColorTexture(0.95, 0.78, 0.30, 1.0)
    frame.accent = accent

    local icon = content:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30)
    icon:SetPoint("LEFT", accent, "RIGHT", 9, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(FALLBACK_ICON_ID)
    frame.icon = icon

    local titleFS = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    titleFS:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    titleFS:SetPoint("TOPRIGHT", content, "TOPRIGHT", -10, -2)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetWordWrap(false)
    frame.titleFS = titleFS

    local msgFS = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    msgFS:SetPoint("TOPLEFT", titleFS, "BOTTOMLEFT", 0, -2)
    msgFS:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -10, 5)
    msgFS:SetJustifyH("LEFT")
    msgFS:SetJustifyV("TOP")
    msgFS:SetWordWrap(true)
    if msgFS.SetMaxLines then
        msgFS:SetMaxLines(2)
    end
    frame.msgFS = msgFS

    toastFrame = frame
    Toast.RestorePosition()
    ApplyToastTheme()
    return frame
end

local function ResolveColor(severity, accentColor)
    if type(accentColor) == "table" and accentColor[1] and accentColor[2] and accentColor[3] then
        return accentColor[1], accentColor[2], accentColor[3]
    end
    local c = (severity and SEVERITY_COLORS[severity]) or SEVERITY_COLORS.warn
    return c[1], c[2], c[3]
end

local function ToColorHex(r, g, b)
    local ri = math.max(0, math.min(255, math.floor((r or 1) * 255 + 0.5)))
    local gi = math.max(0, math.min(255, math.floor((g or 1) * 255 + 0.5)))
    local bi = math.max(0, math.min(255, math.floor((b or 1) * 255 + 0.5)))
    return string.format("|cff%02x%02x%02x", ri, gi, bi)
end

-- Shows the draggable Majordomo toast directly.
-- opts: { title, message, iconID, severity, accentColor, holdSeconds }
function Toast.Show(opts)
    opts = opts or {}
    local frame = EnsureToastFrame()
    if not frame then
        return false
    end

    local r, g, b = ResolveColor(opts.severity, opts.accentColor)
    frame.accent:SetColorTexture(r, g, b, 1.0)
    frame.icon:SetTexture(opts.iconID or FALLBACK_ICON_ID)
    frame.titleFS:SetText(opts.title or "Majordomo")
    frame.titleFS:SetTextColor(r, g, b)
    frame.msgFS:SetText(opts.message or "")

    local hold = opts.holdSeconds or TOAST_HOLD_DEFAULT
    frame._mdElapsed = 0
    frame._mdHold = hold
    frame:SetAlpha(0)
    frame:Show()
    frame:SetScript("OnUpdate", function(self, dt)
        if self._mdDragging or self._mdHovered then
            self:SetAlpha(1)
            return
        end
        self._mdElapsed = (self._mdElapsed or 0) + (dt or 0)
        local t = self._mdElapsed
        if t < TOAST_FADE_IN then
            self:SetAlpha(math.min(1, t / TOAST_FADE_IN))
        elseif t < (TOAST_FADE_IN + self._mdHold) then
            self:SetAlpha(1)
        elseif t < (TOAST_FADE_IN + self._mdHold + TOAST_FADE_OUT) then
            local fadeT = (t - TOAST_FADE_IN - self._mdHold) / TOAST_FADE_OUT
            self:SetAlpha(math.max(0, 1 - fadeT))
        else
            self:SetAlpha(0)
            self:SetScript("OnUpdate", nil)
            self:Hide()
        end
    end)
    return true
end

-- Dispatches a notification across configured channels (chat + toast/banner/errors/off).
-- opts: { title, message, iconID, severity, accentColor, holdSeconds, channel, chat }
function Toast.Emit(opts)
    opts = opts or {}
    local r, g, b = ResolveColor(opts.severity, opts.accentColor)
    local msg = tostring(opts.message or "")

    if opts.chat then
        ns.Print(ToColorHex(r, g, b) .. msg .. "|r")
    end

    local mode = opts.channel or "toast"
    if mode == "toast" then
        Toast.Show(opts)
    elseif mode == "banner" then
        if RaidWarningUtil and type(RaidWarningUtil.AddMessage) == "function" then
            pcall(RaidWarningUtil.AddMessage, "[Majordomo] " .. msg, { r = r, g = g, b = b }, 5)
        elseif type(RaidNotice_AddMessage) == "function" and RaidWarningFrame then
            pcall(RaidNotice_AddMessage, RaidWarningFrame, "[Majordomo] " .. msg, { r = r, g = g, b = b })
        end
    elseif mode == "errors" then
        if UIErrorsFrame and type(UIErrorsFrame.AddMessage) == "function" then
            pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, "[Majordomo] " .. msg, r, g, b)
        end
    end
end

function Toast.Init()
    if ns.Theme and ns.Theme.RegisterListener then
        ns.Theme.RegisterListener(ApplyToastTheme)
    end
end
