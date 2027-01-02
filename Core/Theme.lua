local addonName, ns = ...
local L = ns.L

local Theme = {}
ns.Theme = Theme

Theme.euiSkin = nil

local listeners = {}
local euiRegistered = false

local BACKDROP_FLAT = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local BACKDROP_BLIZZARD_COMPACT = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 24,
    edgeSize = 18,
    insets = { left = 5, right = 5, top = 5, bottom = 5 },
}

local CLASS_FALLBACK_COLORS = {
    WARRIOR     = { 0.78, 0.61, 0.43 },
    PALADIN     = { 0.96, 0.55, 0.73 },
    HUNTER      = { 0.67, 0.83, 0.45 },
    ROGUE       = { 1.00, 0.96, 0.41 },
    PRIEST      = { 1.00, 1.00, 1.00 },
    SHAMAN      = { 0.00, 0.44, 0.87 },
    MAGE        = { 0.25, 0.78, 0.92 },
    WARLOCK     = { 0.53, 0.53, 0.93 },
    DRUID       = { 1.00, 0.49, 0.04 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 },
    MONK        = { 0.00, 1.00, 0.59 },
    DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER      = { 0.20, 0.58, 0.50 },
}

local MODERN_SCHEME_ORDER = {
    "wow",
    "red",
    "yellow",
    "blue",
    "green",
    "purple",
    "dark",
    "bright",
    "class",
}

local MODERN_SCHEMES = {
    wow = {
        labelKey = "THEME_SCHEME_WOW",
        swatch = { 0.96, 0.78, 0.22 },
        bg = { 0.10, 0.08, 0.06, 0.95 },
        border = { 0.62, 0.49, 0.24, 0.95 },
        headerBg = { 0.18, 0.13, 0.08, 0.98 },
        footerBg = { 0.13, 0.10, 0.07, 0.98 },
        sep = { 0.56, 0.44, 0.22, 0.85 },
        titleColor = { 1.00, 0.93, 0.76 },
        accent = { 1.00, 0.82, 0.18 },
        textMuted = { 0.84, 0.77, 0.64 },
        btnBg = { 0.24, 0.15, 0.10, 0.94 },
        btnBorder = { 0.66, 0.52, 0.26, 0.92 },
        btnActive = { 0.56, 0.16, 0.11, 0.98 },
        btnText = { 1.00, 0.92, 0.72 },
        gripBg = { 0.17, 0.13, 0.09, 0.92 },
        gripPip = { 1.00, 0.82, 0.18, 0.95 },
    },
    red = {
        labelKey = "THEME_SCHEME_RED",
        swatch = { 0.90, 0.26, 0.26 },
        bg = { 0.11, 0.06, 0.07, 0.94 },
        border = { 0.52, 0.20, 0.22, 0.95 },
        headerBg = { 0.17, 0.08, 0.09, 0.98 },
        footerBg = { 0.13, 0.07, 0.08, 0.98 },
        sep = { 0.50, 0.20, 0.22, 0.88 },
        titleColor = { 0.98, 0.94, 0.94 },
        accent = { 0.95, 0.34, 0.34 },
        textMuted = { 0.84, 0.74, 0.75 },
        btnBg = { 0.22, 0.11, 0.12, 0.94 },
        btnBorder = { 0.56, 0.23, 0.25, 0.90 },
        btnActive = { 0.68, 0.18, 0.20, 0.98 },
        btnText = { 0.98, 0.93, 0.93 },
        gripBg = { 0.19, 0.10, 0.11, 0.92 },
        gripPip = { 0.95, 0.34, 0.34, 0.92 },
    },
    yellow = {
        labelKey = "THEME_SCHEME_YELLOW",
        swatch = { 0.96, 0.78, 0.18 },
        bg = { 0.10, 0.09, 0.06, 0.94 },
        border = { 0.56, 0.46, 0.16, 0.95 },
        headerBg = { 0.16, 0.14, 0.08, 0.98 },
        footerBg = { 0.12, 0.11, 0.07, 0.98 },
        sep = { 0.54, 0.44, 0.16, 0.88 },
        titleColor = { 0.99, 0.97, 0.88 },
        accent = { 0.98, 0.82, 0.22 },
        textMuted = { 0.84, 0.80, 0.68 },
        btnBg = { 0.21, 0.18, 0.10, 0.94 },
        btnBorder = { 0.60, 0.49, 0.18, 0.90 },
        btnActive = { 0.64, 0.48, 0.10, 0.98 },
        btnText = { 1.00, 0.96, 0.84 },
        gripBg = { 0.18, 0.16, 0.09, 0.92 },
        gripPip = { 0.98, 0.82, 0.22, 0.92 },
    },
    blue = {
        labelKey = "THEME_SCHEME_BLUE",
        swatch = { 0.42, 0.76, 1.00 },
        bg = { 0.07, 0.09, 0.13, 0.94 },
        border = { 0.24, 0.34, 0.48, 0.95 },
        headerBg = { 0.10, 0.13, 0.20, 0.98 },
        footerBg = { 0.08, 0.10, 0.16, 0.98 },
        sep = { 0.24, 0.34, 0.48, 0.90 },
        titleColor = { 0.94, 0.97, 1.00 },
        accent = { 0.42, 0.76, 1.00 },
        textMuted = { 0.74, 0.79, 0.88 },
        btnBg = { 0.15, 0.19, 0.27, 0.94 },
        btnBorder = { 0.28, 0.38, 0.54, 0.90 },
        btnActive = { 0.18, 0.46, 0.78, 0.98 },
        btnText = { 0.92, 0.96, 1.00 },
        gripBg = { 0.13, 0.17, 0.24, 0.92 },
        gripPip = { 0.45, 0.76, 1.00, 0.92 },
    },
    green = {
        labelKey = "THEME_SCHEME_GREEN",
        swatch = { 0.28, 0.82, 0.46 },
        bg = { 0.06, 0.10, 0.08, 0.94 },
        border = { 0.19, 0.46, 0.30, 0.95 },
        headerBg = { 0.08, 0.15, 0.11, 0.98 },
        footerBg = { 0.07, 0.12, 0.09, 0.98 },
        sep = { 0.19, 0.46, 0.30, 0.88 },
        titleColor = { 0.93, 0.98, 0.95 },
        accent = { 0.32, 0.86, 0.50 },
        textMuted = { 0.73, 0.84, 0.77 },
        btnBg = { 0.11, 0.20, 0.15, 0.94 },
        btnBorder = { 0.22, 0.50, 0.33, 0.90 },
        btnActive = { 0.16, 0.54, 0.30, 0.98 },
        btnText = { 0.92, 0.98, 0.94 },
        gripBg = { 0.10, 0.18, 0.13, 0.92 },
        gripPip = { 0.32, 0.86, 0.50, 0.92 },
    },
    purple = {
        labelKey = "THEME_SCHEME_PURPLE",
        swatch = { 0.72, 0.46, 0.96 },
        bg = { 0.09, 0.07, 0.13, 0.94 },
        border = { 0.42, 0.26, 0.58, 0.95 },
        headerBg = { 0.14, 0.10, 0.20, 0.98 },
        footerBg = { 0.11, 0.08, 0.16, 0.98 },
        sep = { 0.40, 0.26, 0.56, 0.88 },
        titleColor = { 0.96, 0.94, 1.00 },
        accent = { 0.76, 0.50, 1.00 },
        textMuted = { 0.80, 0.75, 0.88 },
        btnBg = { 0.18, 0.13, 0.26, 0.94 },
        btnBorder = { 0.46, 0.30, 0.62, 0.90 },
        btnActive = { 0.46, 0.24, 0.72, 0.98 },
        btnText = { 0.96, 0.93, 1.00 },
        gripBg = { 0.16, 0.12, 0.23, 0.92 },
        gripPip = { 0.76, 0.50, 1.00, 0.92 },
    },
    dark = {
        labelKey = "THEME_SCHEME_DARK",
        swatch = { 0.34, 0.36, 0.40 },
        bg = { 0.05, 0.05, 0.06, 0.96 },
        border = { 0.22, 0.23, 0.26, 0.95 },
        headerBg = { 0.08, 0.08, 0.09, 0.98 },
        footerBg = { 0.06, 0.06, 0.07, 0.98 },
        sep = { 0.22, 0.23, 0.26, 0.85 },
        titleColor = { 0.92, 0.93, 0.95 },
        accent = { 0.72, 0.75, 0.80 },
        textMuted = { 0.64, 0.66, 0.70 },
        btnBg = { 0.12, 0.12, 0.14, 0.95 },
        btnBorder = { 0.26, 0.27, 0.31, 0.90 },
        btnActive = { 0.30, 0.32, 0.37, 0.98 },
        btnText = { 0.94, 0.95, 0.97 },
        gripBg = { 0.11, 0.11, 0.13, 0.92 },
        gripPip = { 0.72, 0.75, 0.80, 0.90 },
    },
    bright = {
        labelKey = "THEME_SCHEME_BRIGHT",
        swatch = { 0.82, 0.88, 0.96 },
        bg = { 0.22, 0.26, 0.32, 0.94 },
        border = { 0.62, 0.70, 0.82, 0.95 },
        headerBg = { 0.28, 0.33, 0.41, 0.98 },
        footerBg = { 0.25, 0.29, 0.36, 0.98 },
        sep = { 0.56, 0.64, 0.76, 0.88 },
        titleColor = { 0.98, 0.99, 1.00 },
        accent = { 0.76, 0.90, 1.00 },
        textMuted = { 0.84, 0.88, 0.94 },
        btnBg = { 0.32, 0.37, 0.46, 0.95 },
        btnBorder = { 0.64, 0.73, 0.85, 0.92 },
        btnActive = { 0.36, 0.58, 0.82, 0.98 },
        btnText = { 1.00, 1.00, 1.00 },
        gripBg = { 0.30, 0.35, 0.43, 0.92 },
        gripPip = { 0.82, 0.92, 1.00, 0.95 },
    },
    class = {
        labelKey = "THEME_SCHEME_CLASS",
        isDynamicClass = true,
    },
}

Theme.MODERN_SCHEME_ORDER = MODERN_SCHEME_ORDER

local function GetPlayerClassRGB()
    local classFile = nil
    if type(UnitClass) == "function" then
        local ok, _, cf = pcall(UnitClass, "player")
        if ok and type(cf) == "string" then
            classFile = cf
        end
    end
    if classFile and type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[classFile] then
        local c = RAID_CLASS_COLORS[classFile]
        return c.r or 0.42, c.g or 0.76, c.b or 1.00
    end
    local fb = classFile and CLASS_FALLBACK_COLORS[classFile]
    if fb then
        return fb[1], fb[2], fb[3]
    end
    return 0.42, 0.76, 1.00
end

local function BuildClassModernPalette()
    local cr, cg, cb = GetPlayerClassRGB()
    local ar = math.min(1, cr * 0.82 + 0.18)
    local ag = math.min(1, cg * 0.82 + 0.18)
    local ab = math.min(1, cb * 0.82 + 0.18)
    return {
        id = "modern",
        scheme = "class",
        isBlizzard = false,
        backdrop = BACKDROP_FLAT,
        inset = 1,
        bg = { 0.06 + cr * 0.05, 0.06 + cg * 0.05, 0.07 + cb * 0.05, 0.94 },
        border = { 0.18 + cr * 0.42, 0.18 + cg * 0.42, 0.20 + cb * 0.42, 0.95 },
        headerBg = { 0.09 + cr * 0.08, 0.09 + cg * 0.08, 0.10 + cb * 0.08, 0.98 },
        footerBg = { 0.07 + cr * 0.06, 0.07 + cg * 0.06, 0.08 + cb * 0.06, 0.98 },
        sep = { 0.16 + cr * 0.38, 0.16 + cg * 0.38, 0.18 + cb * 0.38, 0.88 },
        titleColor = { 0.95, 0.97, 1.00 },
        accent = { ar, ag, ab },
        textMuted = { 0.76, 0.80, 0.86 },
        btnBg = { 0.12 + cr * 0.10, 0.12 + cg * 0.10, 0.14 + cb * 0.10, 0.94 },
        btnBorder = { 0.20 + cr * 0.42, 0.20 + cg * 0.42, 0.22 + cb * 0.42, 0.90 },
        btnActive = { 0.10 + cr * 0.44, 0.10 + cg * 0.44, 0.12 + cb * 0.44, 0.98 },
        btnText = { 0.95, 0.97, 1.00 },
        gripBg = { 0.11 + cr * 0.09, 0.11 + cg * 0.09, 0.13 + cb * 0.09, 0.92 },
        gripPip = { ar, ag, ab, 0.92 },
        fontPath = nil,
        fontFlags = nil,
    }
end

function Theme.IsValidModernScheme(schemeId)
    return (type(schemeId) == "string" and MODERN_SCHEMES[schemeId] ~= nil) and true or false
end

function Theme.GetModernScheme()
    local selected = ns.db and ns.db.ui and ns.db.ui.modernScheme
    if Theme.IsValidModernScheme(selected) then
        return selected
    end
    return "wow"
end

function Theme.GetModernSchemeLabel(schemeId)
    local id = Theme.IsValidModernScheme(schemeId) and schemeId or Theme.GetModernScheme()
    local spec = MODERN_SCHEMES[id]
    return (spec and L and L[spec.labelKey]) or id
end

function Theme.GetModernSchemeSwatch(schemeId)
    local id = Theme.IsValidModernScheme(schemeId) and schemeId or Theme.GetModernScheme()
    if id == "class" then
        local cr, cg, cb = GetPlayerClassRGB()
        return cr, cg, cb
    end
    local spec = MODERN_SCHEMES[id]
    local sw = spec and spec.swatch
    if sw then
        return sw[1], sw[2], sw[3]
    end
    return 0.42, 0.76, 1.00
end

function Theme.GetModernSchemes()
    local list = {}
    for i = 1, #MODERN_SCHEME_ORDER do
        local id = MODERN_SCHEME_ORDER[i]
        local sr, sg, sb = Theme.GetModernSchemeSwatch(id)
        list[#list + 1] = {
            id = id,
            label = Theme.GetModernSchemeLabel(id),
            swatch = { sr, sg, sb },
        }
    end
    return list
end

function Theme.IsEllesmereAvailable()
    return (EllesmereUI and type(EllesmereUI.RegisterSkin) == "function") and true or false
end

function Theme.GetSelectedTheme()
    local selected = ns.db and ns.db.ui and ns.db.ui.theme
    if selected == "blizzard" or selected == "modern" or selected == "ellesmere" then
        return selected
    end
    return "blizzard"
end

function Theme.GetEffectiveTheme()
    local selected = Theme.GetSelectedTheme()
    if selected == "ellesmere" then
        if Theme.IsEllesmereAvailable() then
            return "ellesmere"
        end
        return "modern"
    end
    return selected
end

function Theme.GetPalette(overrideTheme, overrideScheme)
    local eff = overrideTheme or Theme.GetEffectiveTheme()

    if eff == "blizzard" then
        return {
            id = "blizzard",
            isBlizzard = true,
            backdrop = BACKDROP_BLIZZARD_COMPACT,
            inset = 6,
            bg = { 0.08, 0.07, 0.06, 0.94 },
            border = { 1.00, 1.00, 1.00, 1.00 },
            headerBg = { 0.16, 0.12, 0.08, 0.00 },
            footerBg = { 0.10, 0.08, 0.06, 0.65 },
            sep = { 0.55, 0.45, 0.25, 0.70 },
            titleColor = { 1.00, 0.82, 0.00 },
            accent = { 1.00, 0.82, 0.00 },
            textMuted = { 0.85, 0.80, 0.70 },
            btnBg = { 0.36, 0.09, 0.08, 0.96 },
            btnBorder = { 0.78, 0.64, 0.34, 0.95 },
            btnActive = { 0.64, 0.15, 0.11, 1.00 },
            btnText = { 1.00, 0.88, 0.52 },
            gripBg = { 0.18, 0.14, 0.09, 0.85 },
            gripPip = { 1.00, 0.82, 0.00, 0.95 },
            fontPath = nil,
            fontFlags = nil,
        }
    end

    if eff == "ellesmere" and Theme.euiSkin then
        local S = Theme.euiSkin
        local pr, pg, pb, pa = 0.07, 0.08, 0.11, 0.92
        if type(S.GetPanelColor) == "function" then
            local ok, r, g, b, a = pcall(S.GetPanelColor)
            if ok and r and g and b then
                pr, pg, pb, pa = r, g, b, a or 0.92
            end
        end

        local ar, ag, ab = 0.45, 0.75, 1.0
        if type(S.GetAccentColor) == "function" then
            local ok, r, g, b = pcall(S.GetAccentColor)
            if ok and r and g and b then
                ar, ag, ab = r, g, b
            end
        end

        local fontPath, fontFlags = nil, nil
        if type(S.GetFont) == "function" then
            local ok, fp, ff = pcall(S.GetFont)
            if ok and type(fp) == "string" and fp ~= "" then
                fontPath, fontFlags = fp, ff
            end
        end

        return {
            id = "ellesmere",
            isBlizzard = false,
            backdrop = BACKDROP_FLAT,
            inset = 1,
            bg = { pr, pg, pb, pa },
            border = { ar * 0.55, ag * 0.55, ab * 0.55, 0.90 },
            headerBg = { pr * 0.75, pg * 0.75, pb * 0.75, math.min(1, pa + 0.05) },
            footerBg = { pr * 0.80, pg * 0.80, pb * 0.80, math.min(1, pa + 0.05) },
            sep = { ar * 0.45, ag * 0.45, ab * 0.45, 0.80 },
            titleColor = { 0.96, 0.97, 1.00 },
            accent = { ar, ag, ab },
            textMuted = { 0.76, 0.79, 0.85 },
            btnBg = { math.min(1, pr + 0.08), math.min(1, pg + 0.08), math.min(1, pb + 0.08), 0.92 },
            btnBorder = { ar * 0.45, ag * 0.45, ab * 0.45, 0.80 },
            btnActive = { ar * 0.65, ag * 0.65, ab * 0.65, 0.95 },
            btnText = { 0.95, 0.96, 1.00 },
            gripBg = { math.min(1, pr + 0.06), math.min(1, pg + 0.06), math.min(1, pb + 0.06), 0.92 },
            gripPip = { ar, ag, ab, 0.90 },
            fontPath = fontPath,
            fontFlags = fontFlags,
        }
    end

    -- "modern" (with selectable color scheme)
    local schemeId = Theme.IsValidModernScheme(overrideScheme) and overrideScheme or Theme.GetModernScheme()
    if schemeId == "class" then
        return BuildClassModernPalette()
    end
    local s = MODERN_SCHEMES[schemeId] or MODERN_SCHEMES.wow
    return {
        id = "modern",
        scheme = schemeId,
        isBlizzard = false,
        backdrop = BACKDROP_FLAT,
        inset = 1,
        bg = s.bg,
        border = s.border,
        headerBg = s.headerBg,
        footerBg = s.footerBg,
        sep = s.sep,
        titleColor = s.titleColor,
        accent = s.accent,
        textMuted = s.textMuted,
        btnBg = s.btnBg,
        btnBorder = s.btnBorder,
        btnActive = s.btnActive,
        btnText = s.btnText,
        gripBg = s.gripBg,
        gripPip = s.gripPip,
        fontPath = nil,
        fontFlags = nil,
    }
end

-- Triple-layer backdrop engine:
-- 1) _mdModernBg  -> flat BackdropTemplate (Modern)
-- 2) _mdBlizzBg   -> native BasicFrameTemplateWithInset (full window) or DialogBox-Border (compact/mini/popup)
-- 3) _mdEuiBg     -> native EllesmereUI S.Shell / S.Panel
function Theme.ApplyBackdrop(hostFrame, opts)
    if not hostFrame then
        return
    end
    opts = opts or {}
    local isPopup = opts.isPopup and true or false
    local useBlizzChrome = opts.blizzChrome and true or false
    local p = Theme.GetPalette()

    if not hostFrame._mdModernBg then
        local bg = CreateFrame("Frame", nil, hostFrame, "BackdropTemplate")
        bg:SetAllPoints(hostFrame)
        bg:SetFrameLevel(math.max(0, hostFrame:GetFrameLevel()))
        bg:EnableMouse(false)
        hostFrame._mdModernBg = bg
    end

    if not hostFrame._mdEuiBg then
        local eui = CreateFrame("Frame", nil, hostFrame)
        eui:SetAllPoints(hostFrame)
        eui:SetFrameLevel(math.max(0, hostFrame:GetFrameLevel()))
        eui:EnableMouse(false)
        eui:Hide()
        hostFrame._mdEuiBg = eui
    end

    if useBlizzChrome and not hostFrame._mdBlizzWindowBg then
        local ok, blizzWin = pcall(CreateFrame, "Frame", nil, hostFrame, "BasicFrameTemplateWithInset")
        if ok and blizzWin then
            blizzWin:SetAllPoints(hostFrame)
            blizzWin:SetFrameLevel(math.max(0, hostFrame:GetFrameLevel()))
            blizzWin:EnableMouse(false)
            -- Hide BasicFrame's built-in close button if the host manages its own header buttons,
            -- or wire it cleanly via opts.onClose.
            if blizzWin.CloseButton then
                if type(opts.onClose) == "function" then
                    blizzWin.CloseButton:SetScript("OnClick", opts.onClose)
                    blizzWin.CloseButton:SetFrameLevel(hostFrame:GetFrameLevel() + 12)
                else
                    blizzWin.CloseButton:Hide()
                end
            end
            if blizzWin.TitleText then
                blizzWin.TitleText:SetText(opts.title or "")
                if opts.titleAlign == "LEFT" then
                    blizzWin.TitleText:ClearAllPoints()
                    blizzWin.TitleText:SetPoint("LEFT", blizzWin, "TOPLEFT", 12, -11)
                    blizzWin.TitleText:SetJustifyH("LEFT")
                end
            end
            blizzWin:Hide()
            hostFrame._mdBlizzWindowBg = blizzWin
        end
    end

    if not hostFrame._mdBlizzCompactBg then
        local bc = CreateFrame("Frame", nil, hostFrame, "BackdropTemplate")
        bc:SetAllPoints(hostFrame)
        bc:SetFrameLevel(math.max(0, hostFrame:GetFrameLevel()))
        bc:EnableMouse(false)
        bc:SetBackdrop(BACKDROP_BLIZZARD_COMPACT)
        bc:SetBackdropColor(0.08, 0.07, 0.06, 0.94)
        bc:SetBackdropBorderColor(1.0, 1.0, 1.0, 1.0)
        bc:Hide()
        hostFrame._mdBlizzCompactBg = bc
    end

    -- Hide all layers first
    hostFrame._mdModernBg:Hide()
    hostFrame._mdEuiBg:Hide()
    hostFrame._mdBlizzCompactBg:Hide()
    if hostFrame._mdBlizzWindowBg then
        hostFrame._mdBlizzWindowBg:Hide()
    end

    if p.id == "blizzard" then
        if useBlizzChrome and hostFrame._mdBlizzWindowBg then
            if hostFrame._mdBlizzWindowBg.TitleText and opts.title then
                hostFrame._mdBlizzWindowBg.TitleText:SetText(opts.title)
            end
            hostFrame._mdBlizzWindowBg:Show()
        else
            hostFrame._mdBlizzCompactBg:Show()
        end
        return
    end

    if p.id == "ellesmere" and Theme.euiSkin then
        local S = Theme.euiSkin
        if not hostFrame._mdEuiSkinned then
            if isPopup and type(S.Panel) == "function" then
                pcall(S.Panel, hostFrame._mdEuiBg)
                hostFrame._mdEuiSkinned = true
            elseif (not isPopup) and type(S.Shell) == "function" then
                pcall(S.Shell, hostFrame._mdEuiBg, { noTopBar = true })
                hostFrame._mdEuiSkinned = true
            end
        end
        if hostFrame._mdEuiSkinned then
            hostFrame._mdEuiBg:Show()
            return
        end
    end

    -- Modern fallback
    hostFrame._mdModernBg:SetBackdrop(BACKDROP_FLAT)
    hostFrame._mdModernBg:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], p.bg[4])
    hostFrame._mdModernBg:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], p.border[4])
    hostFrame._mdModernBg:Show()
end

-- Keep alias for older call sites
function Theme.ApplyDualBackdrop(hostFrame, isPopup)
    Theme.ApplyBackdrop(hostFrame, { isPopup = isPopup })
end

function Theme.ApplyFont(fontString, sizeFallback)
    if not fontString then
        return
    end
    local p = Theme.GetPalette()
    if p.id == "ellesmere" and p.fontPath then
        local _, curSize, curFlags = fontString:GetFont()
        pcall(fontString.SetFont, fontString, p.fontPath, curSize or sizeFallback or 12, p.fontFlags or curFlags or "")
    else
        local defaultFont, _, defaultFlags = GameFontHighlight:GetFont()
        local _, curSize = fontString:GetFont()
        if defaultFont then
            pcall(fontString.SetFont, fontString, defaultFont, curSize or sizeFallback or 12, defaultFlags or "")
        end
    end
end

-- Themeable button: switches live between flat (Modern/EllesmereUI) and native UIPanelButtonTemplate (Blizzard).
function Theme.CreateThemedButton(parent, width, height, text, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    if width then
        btn:SetWidth(width)
    end
    btn:SetHeight(height or 22)
    btn:SetBackdrop(BACKDROP_FLAT)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(1, 1, 1, 0.14)
    hl:SetBlendMode("ADD")
    btn._mdFlatHighlight = hl

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text or "")
    btn.label = fs
    btn._mdText = text or ""
    btn._mdEnabled = true

    -- Native Blizzard visual overlay (non-interactive; parent button handles clicks)
    local okBlizz, blizzVis = pcall(CreateFrame, "Button", nil, btn, "UIPanelButtonTemplate")
    if okBlizz and blizzVis then
        blizzVis:SetAllPoints(btn)
        blizzVis:EnableMouse(false)
        blizzVis:SetText(text or "")
        blizzVis:Hide()
        btn._mdBlizzVis = blizzVis
    end

    function btn:SetText(newText)
        self._mdText = newText or ""
        self.label:SetText(self._mdText)
        if self._mdBlizzVis then
            self._mdBlizzVis:SetText(self._mdText)
        end
    end

    function btn:SetEnabledState(enabled)
        self._mdEnabled = enabled and true or false
        Theme.PaintThemedButton(self, self._mdSelected, not self._mdEnabled)
    end

    btn:SetScript("OnClick", function(self, mouseBtn)
        if not self._mdEnabled then
            return
        end
        if type(onClick) == "function" then
            onClick(self, mouseBtn)
        end
    end)

    Theme.PaintThemedButton(btn, false, false)
    return btn
end

function Theme.PaintThemedButton(btn, isSelected, isDisabled)
    if not btn then
        return
    end
    local p = Theme.GetPalette()
    btn._mdSelected = isSelected and true or false
    btn._mdEnabled = not isDisabled

    if p.isBlizzard and btn._mdBlizzVis then
        btn:SetBackdrop(nil)
        btn.label:Hide()
        btn._mdBlizzVis:Show()
        if isDisabled then
            btn._mdBlizzVis:Disable()
            btn._mdBlizzVis:UnlockHighlight()
        else
            btn._mdBlizzVis:Enable()
            if isSelected then
                btn._mdBlizzVis:LockHighlight()
            else
                btn._mdBlizzVis:UnlockHighlight()
            end
        end
        return
    end

    if btn._mdBlizzVis then
        btn._mdBlizzVis:Hide()
    end
    btn:SetBackdrop(BACKDROP_FLAT)
    btn.label:Show()

    if isDisabled then
        btn:SetBackdropColor(0.11, 0.12, 0.15, 0.55)
        btn:SetBackdropBorderColor(0.22, 0.24, 0.28, 0.55)
        btn.label:SetTextColor(0.45, 0.47, 0.52)
    elseif isSelected then
        btn:SetBackdropColor(p.btnActive[1], p.btnActive[2], p.btnActive[3], p.btnActive[4])
        btn:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
        btn.label:SetTextColor(1.0, 1.0, 1.0)
    else
        btn:SetBackdropColor(p.btnBg[1], p.btnBg[2], p.btnBg[3], p.btnBg[4])
        btn:SetBackdropBorderColor(p.btnBorder[1], p.btnBorder[2], p.btnBorder[3], p.btnBorder[4])
        btn.label:SetTextColor(p.btnText[1], p.btnText[2], p.btnText[3])
    end
    Theme.ApplyFont(btn.label, 11)
end

-- Themeable checkbox: switches live between flat box (Modern/EllesmereUI) and native UICheckButtonTemplate (Blizzard).
function Theme.CreateThemedCheckbox(parent, labelText, onToggle)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetHeight(22)

    local box = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    box:SetSize(16, 16)
    box:SetPoint("LEFT", btn, "LEFT", 0, 0)
    box:SetBackdrop(BACKDROP_FLAT)
    btn.box = box

    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    mark:Hide()
    btn.mark = mark

    local okBlizz, blizzChk = pcall(CreateFrame, "CheckButton", nil, btn, "UICheckButtonTemplate")
    if okBlizz and blizzChk then
        blizzChk:SetSize(24, 24)
        blizzChk:SetPoint("LEFT", btn, "LEFT", -4, 0)
        blizzChk:EnableMouse(false)
        blizzChk:Hide()
        btn._mdBlizzChk = blizzChk
    end

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
    fs:SetText(labelText or "")
    btn.label = fs
    btn:SetWidth(26 + (fs:GetStringWidth() or 140))

    btn._checked = false

    function btn:SetChecked(val)
        self._checked = val and true or false
        if self._checked then
            self.mark:Show()
        else
            self.mark:Hide()
        end
        if self._mdBlizzChk then
            self._mdBlizzChk:SetChecked(self._checked)
        end
    end

    function btn:GetChecked()
        return self._checked
    end

    btn:SetScript("OnClick", function(self)
        self:SetChecked(not self._checked)
        if type(onToggle) == "function" then
            onToggle(self, self._checked)
        end
    end)

    Theme.PaintThemedCheckbox(btn)
    return btn
end

function Theme.PaintThemedCheckbox(chk)
    if not chk or not chk.box then
        return
    end
    local p = Theme.GetPalette()
    if p.isBlizzard and chk._mdBlizzChk then
        chk.box:Hide()
        chk._mdBlizzChk:Show()
        chk._mdBlizzChk:SetChecked(chk._checked)
        chk.label:SetTextColor(1.0, 0.96, 0.85)
    else
        if chk._mdBlizzChk then
            chk._mdBlizzChk:Hide()
        end
        chk.box:Show()
        chk.box:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
        chk.box:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.95)
        chk.mark:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
        chk.label:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
    end
    Theme.ApplyFont(chk.label, 11)
end

-- Themeable slider + numeric EditBox row (EllesmereUI-style):
-- opts = { label, min, max, step, width, sliderWidth, editWidth, tooltip,
--          formatValue, parseValue, toSlider, fromSlider, onChange }
function Theme.CreateThemedSlider(parent, opts)
    opts = opts or {}
    local minVal = opts.min or 0
    local maxVal = opts.max or 100
    local step = opts.step or 1
    local sliderW = opts.sliderWidth or 110
    local editW = opts.editWidth or 44

    local toSlider = opts.toSlider or function(v) return v end
    local fromSlider = opts.fromSlider or function(v) return v end
    local formatValue = opts.formatValue or function(v) return tostring(v) end
    local parseValue = opts.parseValue or function(text)
        local n = tonumber(text)
        if not n then
            return nil
        end
        return math.floor(n + 0.5)
    end

    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(24)
    if opts.width then
        row:SetWidth(opts.width)
    end

    local editBox = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    editBox:SetSize(editW, 20)
    editBox:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    editBox:SetBackdrop(BACKDROP_FLAT)
    editBox:SetAutoFocus(false)
    editBox:SetJustifyH("CENTER")
    editBox:SetMaxLetters(6)
    editBox:SetTextInsets(2, 2, 0, 0)
    editBox:SetFontObject("GameFontHighlightSmall")
    row.editBox = editBox

    local slider = CreateFrame("Slider", nil, row)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(sliderW, 16)
    slider:SetPoint("RIGHT", editBox, "LEFT", -8, 0)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    slider:EnableMouse(true)
    slider:EnableMouseWheel(true)
    row.slider = slider

    local trackBg = slider:CreateTexture(nil, "BACKGROUND")
    trackBg:SetPoint("LEFT", slider, "LEFT", 0, 0)
    trackBg:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    trackBg:SetHeight(4)
    trackBg:SetColorTexture(0.24, 0.27, 0.33, 0.90)
    row.trackBg = trackBg

    local trackFill = slider:CreateTexture(nil, "ARTWORK")
    trackFill:SetPoint("LEFT", trackBg, "LEFT", 0, 0)
    trackFill:SetHeight(4)
    trackFill:SetWidth(1)
    row.trackFill = trackFill

    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(12, 12)
    thumb:SetColorTexture(1, 1, 1, 1)
    if slider.CreateMaskTexture and thumb.AddMaskTexture then
        local okMask, mask = pcall(slider.CreateMaskTexture, slider)
        if okMask and mask then
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(thumb)
            pcall(thumb.AddMaskTexture, thumb, mask)
        end
    end
    slider:SetThumbTexture(thumb)
    row.thumb = thumb

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", row, "LEFT", 0, 0)
    label:SetPoint("RIGHT", slider, "LEFT", -8, 0)
    label:SetJustifyH("LEFT")
    label:SetText(opts.label or "")
    row.label = label

    row._mdMin = minVal
    row._mdMax = maxVal
    row._mdStep = step
    row._mdSliderW = sliderW
    row._mdValue = fromSlider(minVal)
    row._mdSuppress = false

    local function ClampSlider(sv)
        if type(sv) ~= "number" then
            return minVal
        end
        local snapped = minVal + math.floor(((sv - minVal) / step) + 0.5) * step
        if snapped < minVal then
            snapped = minVal
        elseif snapped > maxVal then
            snapped = maxVal
        end
        return snapped
    end

    local function UpdateTrackFill(sv)
        local span = maxVal - minVal
        local frac = (span > 0) and ((sv - minVal) / span) or 0
        if frac <= 0.001 then
            trackFill:Hide()
        else
            local w = math.max(1, math.floor((frac * sliderW) + 0.5))
            trackFill:SetWidth(w)
            trackFill:Show()
        end
    end

    function row:SetLabel(text)
        self.label:SetText(text or "")
    end

    function row:SetValue(logicalVal)
        local sv = ClampSlider(toSlider(logicalVal))
        local normLogical = fromSlider(sv)
        self._mdValue = normLogical
        self._mdSuppress = true
        self.slider:SetValue(sv)
        self._mdSuppress = false
        UpdateTrackFill(sv)
        if not self.editBox:HasFocus() then
            self.editBox:SetText(formatValue(normLogical))
        end
    end

    function row:GetValue()
        return self._mdValue
    end

    local function CommitSliderValue(sv)
        sv = ClampSlider(sv)
        local logicalVal = fromSlider(sv)
        if logicalVal == row._mdValue then
            UpdateTrackFill(sv)
            if not editBox:HasFocus() then
                editBox:SetText(formatValue(logicalVal))
            end
            return
        end
        row._mdValue = logicalVal
        row._mdSuppress = true
        slider:SetValue(sv)
        row._mdSuppress = false
        UpdateTrackFill(sv)
        if not editBox:HasFocus() then
            editBox:SetText(formatValue(logicalVal))
        end
        if type(opts.onChange) == "function" then
            opts.onChange(logicalVal, row)
        end
    end

    slider:SetScript("OnValueChanged", function(_, value, userInput)
        if row._mdSuppress then
            return
        end
        if userInput == false then
            return
        end
        CommitSliderValue(value)
    end)

    slider:SetScript("OnMouseWheel", function(_, delta)
        local cur = slider:GetValue() or minVal
        local nextSv = cur + (delta > 0 and step or -step)
        CommitSliderValue(nextSv)
    end)

    local function CommitEditBox()
        local raw = editBox:GetText() or ""
        local parsed = parseValue(raw)
        if parsed ~= nil then
            CommitSliderValue(toSlider(parsed))
        end
        editBox:SetText(formatValue(row._mdValue))
    end

    editBox:SetScript("OnEditFocusGained", function(self)
        self._mdEscaped = false
        local p = Theme.GetPalette()
        self:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
        if self.HighlightText then
            self:HighlightText()
        end
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        self._mdEscaped = true
        self:SetText(formatValue(row._mdValue))
        self:ClearFocus()
    end)
    editBox:SetScript("OnEnterPressed", function(self)
        self._mdEscaped = false
        CommitEditBox()
        self._mdEscaped = true
        self:ClearFocus()
    end)
    editBox:SetScript("OnEditFocusLost", function(self)
        if not self._mdEscaped then
            CommitEditBox()
        end
        self._mdEscaped = false
        local p = Theme.GetPalette()
        self:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.95)
    end)

    if opts.tooltip then
        local function ShowTip(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(opts.tooltip, nil, nil, nil, nil, true)
                GameTooltip:Show()
            end
        end
        local function HideTip()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end
        row:EnableMouse(true)
        row:SetScript("OnEnter", ShowTip)
        row:SetScript("OnLeave", HideTip)
        slider:SetScript("OnEnter", ShowTip)
        slider:SetScript("OnLeave", HideTip)
        editBox:SetScript("OnEnter", ShowTip)
        editBox:SetScript("OnLeave", HideTip)
    end

    Theme.PaintThemedSlider(row)
    row:SetValue(opts.value ~= nil and opts.value or fromSlider(minVal))
    return row
end

function Theme.PaintThemedSlider(row)
    if not row or not row.slider then
        return
    end
    local p = Theme.GetPalette()
    if row.label then
        row.label:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        Theme.ApplyFont(row.label, 11)
    end
    if row.trackBg then
        if p.isBlizzard then
            row.trackBg:SetColorTexture(0.28, 0.22, 0.14, 0.90)
        else
            row.trackBg:SetColorTexture(0.24, 0.27, 0.33, 0.88)
        end
    end
    if row.trackFill then
        row.trackFill:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 0.95)
    end
    if row.thumb then
        row.thumb:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1.0)
    end
    if row.editBox then
        row.editBox:SetBackdrop(BACKDROP_FLAT)
        row.editBox:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
        if row.editBox:HasFocus() then
            row.editBox:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
        else
            row.editBox:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.95)
        end
        row.editBox:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
        Theme.ApplyFont(row.editBox, 11)
    end
end

-- Modern flat toggle switch (right-aligned pill switch with left label; falls back to classic Blizzard CheckButton in Blizzard theme).
function Theme.CreateThemedToggle(parent, labelText, width, onToggle)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(24)
    if width then
        row:SetWidth(width)
    end

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetColorTexture(1, 1, 1, 0.05)

    local track = CreateFrame("Frame", nil, row, "BackdropTemplate")
    track:SetSize(34, 16)
    track:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    track:SetBackdrop(BACKDROP_FLAT)
    row.track = track

    local knob = track:CreateTexture(nil, "OVERLAY")
    knob:SetSize(12, 12)
    knob:SetPoint("LEFT", track, "LEFT", 2, 0)
    knob:SetColorTexture(0.95, 0.97, 1.0, 1.0)
    row.knob = knob

    local okBlizz, blizzChk = pcall(CreateFrame, "CheckButton", nil, row, "UICheckButtonTemplate")
    if okBlizz and blizzChk then
        blizzChk:SetSize(24, 24)
        blizzChk:SetPoint("RIGHT", row, "RIGHT", 2, 0)
        blizzChk:EnableMouse(false)
        blizzChk:Hide()
        row._mdBlizzChk = blizzChk
    end

    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", row, "LEFT", 0, 0)
    fs:SetPoint("RIGHT", track, "LEFT", -10, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetText(labelText or "")
    row.label = fs

    row._checked = false
    row._enabled = true

    function row:SetChecked(val)
        self._checked = val and true or false
        Theme.PaintThemedToggle(self)
    end

    function row:GetChecked()
        return self._checked
    end

    function row:SetEnabledState(enabled)
        self._enabled = enabled and true or false
        Theme.PaintThemedToggle(self)
    end

    row:SetScript("OnClick", function(self)
        if not self._enabled then
            return
        end
        self:SetChecked(not self._checked)
        if type(onToggle) == "function" then
            onToggle(self, self._checked)
        end
    end)

    Theme.PaintThemedToggle(row)
    return row
end

function Theme.PaintThemedToggle(toggle)
    if not toggle or not toggle.track then
        return
    end
    local p = Theme.GetPalette()
    local checked = toggle._checked and true or false
    local disabled = not toggle._enabled

    if p.isBlizzard and toggle._mdBlizzChk then
        toggle.track:Hide()
        toggle._mdBlizzChk:Show()
        toggle._mdBlizzChk:SetChecked(checked)
        if disabled then
            toggle._mdBlizzChk:Disable()
            toggle.label:SetTextColor(0.55, 0.52, 0.45)
        else
            toggle._mdBlizzChk:Enable()
            toggle.label:SetTextColor(1.0, 0.96, 0.85)
        end
        Theme.ApplyFont(toggle.label, 11)
        return
    end

    if toggle._mdBlizzChk then
        toggle._mdBlizzChk:Hide()
    end
    toggle.track:Show()
    toggle.knob:ClearAllPoints()
    if checked then
        toggle.knob:SetPoint("RIGHT", toggle.track, "RIGHT", -2, 0)
        if disabled then
            toggle.track:SetBackdropColor(0.20, 0.24, 0.30, 0.65)
            toggle.track:SetBackdropBorderColor(0.30, 0.34, 0.40, 0.65)
            toggle.knob:SetColorTexture(0.60, 0.64, 0.70, 0.85)
        else
            toggle.track:SetBackdropColor(p.accent[1] * 0.78, p.accent[2] * 0.78, p.accent[3] * 0.78, 0.95)
            toggle.track:SetBackdropBorderColor(p.accent[1], p.accent[2], p.accent[3], 1.0)
            toggle.knob:SetColorTexture(1.0, 1.0, 1.0, 1.0)
        end
    else
        toggle.knob:SetPoint("LEFT", toggle.track, "LEFT", 2, 0)
        toggle.track:SetBackdropColor(p.bg[1], p.bg[2], p.bg[3], 0.95)
        toggle.track:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.85)
        toggle.knob:SetColorTexture(0.58, 0.62, 0.70, disabled and 0.50 or 0.95)
    end

    if disabled then
        toggle.label:SetTextColor(0.48, 0.51, 0.57)
    else
        toggle.label:SetTextColor(p.titleColor[1], p.titleColor[2], p.titleColor[3])
    end
    Theme.ApplyFont(toggle.label, 11)
end

-- Grouped section card container for settings pages.
function Theme.CreateSectionCard(parent, title, width)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetBackdrop(BACKDROP_FLAT)
    if width then
        card:SetWidth(width)
    end
    card:SetHeight(60)

    local headerBg = card:CreateTexture(nil, "BACKGROUND")
    headerBg:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    headerBg:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -1)
    headerBg:SetHeight(24)
    card.headerBg = headerBg

    local sep = card:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -25)
    sep:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -25)
    sep:SetHeight(1)
    card.sep = sep

    local titleFS = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleFS:SetPoint("LEFT", headerBg, "LEFT", 10, 0)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetText(title or "")
    card.titleFS = titleFS

    local body = CreateFrame("Frame", nil, card)
    body:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -32)
    body:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -32)
    body:SetPoint("BOTTOM", card, "BOTTOM", 0, 10)
    card.body = body

    function card:SetBodyHeight(h)
        self:SetHeight(32 + (h or 0) + 10)
    end

    Theme.PaintSectionCard(card)
    return card
end

function Theme.PaintSectionCard(card)
    if not card then
        return
    end
    local p = Theme.GetPalette()
    if p.isBlizzard then
        card:SetBackdropColor(0.11, 0.09, 0.07, 0.80)
        card:SetBackdropBorderColor(0.48, 0.39, 0.22, 0.85)
        card.headerBg:SetColorTexture(0.18, 0.13, 0.08, 0.85)
        card.sep:SetColorTexture(0.50, 0.40, 0.22, 0.70)
    else
        card:SetBackdropColor(p.headerBg[1] * 0.78, p.headerBg[2] * 0.78, p.headerBg[3] * 0.78, 0.62)
        card:SetBackdropBorderColor(p.border[1], p.border[2], p.border[3], 0.55)
        card.headerBg:SetColorTexture(p.headerBg[1], p.headerBg[2], p.headerBg[3], 0.82)
        card.sep:SetColorTexture(p.sep[1], p.sep[2], p.sep[3], 0.45)
    end
    card.titleFS:SetTextColor(p.accent[1], p.accent[2], p.accent[3])
    Theme.ApplyFont(card.titleFS, 11)
end

function Theme.RegisterListener(fn)
    if type(fn) == "function" then
        listeners[#listeners + 1] = fn
    end
end

function Theme.ApplyAll()
    local palette = Theme.GetPalette()
    for i = 1, #listeners do
        pcall(listeners[i], palette)
    end
end

function Theme.SetModernScheme(schemeId, announce, switchToModern)
    if not Theme.IsValidModernScheme(schemeId) then
        return false
    end
    if not (ns.db and ns.db.ui) then
        return false
    end

    ns.db.ui.modernScheme = schemeId
    if switchToModern then
        ns.db.ui.theme = "modern"
    end

    if announce then
        ns.Print(string.format(L.THEME_SCHEME_CHANGED, Theme.GetModernSchemeLabel(schemeId)))
    end

    Theme.ApplyAll()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
    return true
end

function Theme.SetTheme(themeId, announce)
    if themeId ~= "blizzard" and themeId ~= "modern" and themeId ~= "ellesmere" then
        return
    end
    if not (ns.db and ns.db.ui) then
        return
    end

    ns.db.ui.theme = themeId

    if themeId == "ellesmere" and not Theme.IsEllesmereAvailable() then
        if announce then
            ns.Print(L.THEME_ELLESMERE_MISSING)
        end
    elseif announce then
        local label = (themeId == "blizzard" and L.THEME_BLIZZARD)
            or (themeId == "ellesmere" and L.THEME_ELLESMERE)
            or string.format("%s (%s)", L.THEME_MODERN, Theme.GetModernSchemeLabel())
        ns.Print(string.format(L.THEME_CHANGED, label))
    end

    Theme.ApplyAll()
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function Theme.Init()
    if euiRegistered then
        return
    end
    if Theme.IsEllesmereAvailable() then
        euiRegistered = true
        pcall(EllesmereUI.RegisterSkin, addonName, function(S)
            Theme.euiSkin = S
            if type(S.OnLooksChanged) == "function" then
                pcall(S.OnLooksChanged, function()
                    if Theme.GetEffectiveTheme() == "ellesmere" then
                        Theme.ApplyAll()
                    end
                end)
            end
            if Theme.GetEffectiveTheme() == "ellesmere" then
                Theme.ApplyAll()
            end
        end)
    end
end
