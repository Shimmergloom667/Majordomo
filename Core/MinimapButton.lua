local addonName, ns = ...
local L = ns.L

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local ICON_PATH = "Interface\\AddOns\\Majordomo\\Media\\Icon.tga"
local DEFAULT_ANGLE = 220

local initialized = false
local useLibDBIcon = false
local ldbIconRef = nil
local standaloneBtn = nil
local compartmentRegistered = false

local function GetDB()
    if not (ns.db and ns.db.ui) then
        return nil
    end
    if type(ns.db.ui.minimap) ~= "table" then
        ns.db.ui.minimap = { hide = false, minimapPos = DEFAULT_ANGLE }
    end
    if ns.db.ui.minimap.hide == nil then
        ns.db.ui.minimap.hide = false
    end
    if type(ns.db.ui.minimap.minimapPos) ~= "number" then
        ns.db.ui.minimap.minimapPos = DEFAULT_ANGLE
    end
    return ns.db.ui.minimap
end

local function HandleClick(mouseButton)
    if mouseButton == "RightButton" then
        if ns.Settings and ns.Settings.Toggle then
            ns.Settings.Toggle()
        end
        return
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        if ns.UI and ns.UI.ToggleMinimized then
            ns.UI.ToggleMinimized()
        end
    else
        if ns.UI and ns.UI.ToggleShown then
            ns.UI.ToggleShown()
        end
    end
end

local function BuildTooltip(tooltip)
    if not tooltip then
        return
    end
    local modName = ns.activeModule and ns.activeModule.displayName
    local title = modName
        and string.format("%s v%s (%s)", addonName, ns.GetVersion(), modName)
        or string.format("%s v%s", addonName, ns.GetVersion())
    tooltip:AddLine(title, 0.95, 0.82, 0.35)

    if ns.activeModule and type(ns.activeModule.GetSummaryStatus) == "function" then
        local summary = ns.activeModule.GetSummaryStatus(ns)
        if summary and summary.text then
            local c = summary.color or { 0.55, 0.85, 0.65 }
            tooltip:AddLine(summary.text, c[1], c[2], c[3])
        end
    end

    tooltip:AddLine(" ")
    tooltip:AddLine(L.TIP_MINIMAP_LEFT, 0.90, 0.94, 1.00)
    tooltip:AddLine(L.TIP_MINIMAP_SHIFT, 0.90, 0.94, 1.00)
    tooltip:AddLine(L.TIP_MINIMAP_RIGHT, 0.90, 0.94, 1.00)
    tooltip:AddLine(L.TIP_MINIMAP_DRAG, 0.72, 0.76, 0.84)
end

local function RegisterAddonCompartment()
    if compartmentRegistered then
        return
    end
    if not (AddonCompartmentFrame and type(AddonCompartmentFrame.RegisterAddon) == "function") then
        return
    end
    local ok = pcall(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
        text = addonName,
        icon = ICON_PATH,
        notCheckable = true,
        func = function(_, menuInputData)
            local btn = (type(menuInputData) == "table" and menuInputData.buttonName) or "LeftButton"
            HandleClick(btn)
        end,
        funcOnEnter = function(menuButton)
            if GameTooltip then
                GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
                BuildTooltip(GameTooltip)
                GameTooltip:Show()
            end
        end,
        funcOnLeave = function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end,
    })
    if ok then
        compartmentRegistered = true
    end
end

local function UpdateStandalonePosition()
    if not (standaloneBtn and Minimap) then
        return
    end
    local db = GetDB()
    local angle = math.rad((db and db.minimapPos) or DEFAULT_ANGLE)
    local cosA = math.cos(angle)
    local sinA = math.sin(angle)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 5

    local x = cosA * radius
    local y = sinA * radius

    -- Respect square minimap shapes reported by minimap addons (e.g., SexyMap, ElvUI).
    if type(_G.GetMinimapShape) == "function" then
        local ok, shape = pcall(_G.GetMinimapShape)
        if ok and shape == "SQUARE" then
            local maxComp = math.max(math.abs(cosA), math.abs(sinA))
            if maxComp > 0 then
                x = (cosA / maxComp) * radius
                y = (sinA / maxComp) * radius
            end
        end
    end

    standaloneBtn:ClearAllPoints()
    standaloneBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function CreateStandaloneButton()
    if standaloneBtn or not Minimap then
        return
    end

    -- Standard 31x31 Minimap child button so minimap collectors (HidingBar, MBB, SexyMap) can gather it cleanly.
    local btn = CreateFrame("Button", "MajordomoMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 1)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    icon:SetTexture(ICON_PATH)
    btn.icon = icon

    if btn.CreateMaskTexture and icon.AddMaskTexture then
        local ok, mask = pcall(btn.CreateMaskTexture, btn)
        if ok and mask then
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(icon)
            pcall(icon.AddMaskTexture, icon, mask)
        end
    else
        icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    end

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:SetScript("OnClick", function(_, mouseButton)
        HandleClick(mouseButton)
    end)

    btn:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            BuildTooltip(GameTooltip)
            GameTooltip:Show()
        end
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    btn:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            if mx and my and cx and cy then
                local angle = math.deg(math.atan2((cy / scale) - my, (cx / scale) - mx))
                local db = GetDB()
                if db then
                    db.minimapPos = angle
                end
                UpdateStandalonePosition()
            end
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)

    standaloneBtn = btn
    UpdateStandalonePosition()

    local db = GetDB()
    if db and db.hide then
        standaloneBtn:Hide()
    else
        standaloneBtn:Show()
    end
end

local function SetupButton()
    if initialized then
        return
    end
    initialized = true

    local db = GetDB()
    if not db then
        return
    end

    -- Prefer LibDBIcon-1.0 + LibDataBroker-1.1 when already provided by another addon or collector.
    local libStub = _G.LibStub
    local ldb = libStub and libStub("LibDataBroker-1.1", true) or nil
    local ldbIcon = libStub and libStub("LibDBIcon-1.0", true) or nil

    if ldb and ldbIcon and type(ldb.NewDataObject) == "function" and type(ldbIcon.Register) == "function" then
        local okObj, dataObj = pcall(ldb.NewDataObject, ldb, addonName, {
            type = "launcher",
            label = addonName,
            icon = ICON_PATH,
            OnClick = function(_, mouseButton)
                HandleClick(mouseButton)
            end,
            OnTooltipShow = BuildTooltip,
        })
        if okObj and dataObj then
            local okReg = pcall(ldbIcon.Register, ldbIcon, addonName, dataObj, db)
            if okReg then
                useLibDBIcon = true
                ldbIconRef = ldbIcon
                if type(ldbIcon.AddButtonToCompartment) == "function" then
                    pcall(ldbIcon.AddButtonToCompartment, ldbIcon, addonName)
                    compartmentRegistered = true
                else
                    RegisterAddonCompartment()
                end
                return
            end
        end
    end

    -- Zero-dependency GPLv3-clean fallback: standard Minimap child button + native Addon Compartment.
    CreateStandaloneButton()
    RegisterAddonCompartment()
end

function MinimapButton.IsShown()
    local db = GetDB()
    return not (db and db.hide)
end

function MinimapButton.SetShown(shown, announce)
    local db = GetDB()
    if not db then
        return
    end
    db.hide = not (shown and true or false)

    if useLibDBIcon and ldbIconRef then
        if db.hide then
            pcall(ldbIconRef.Hide, ldbIconRef, addonName)
        else
            pcall(ldbIconRef.Show, ldbIconRef, addonName)
        end
    elseif standaloneBtn then
        if db.hide then
            standaloneBtn:Hide()
        else
            UpdateStandalonePosition()
            standaloneBtn:Show()
        end
    end

    if announce then
        ns.Print(db.hide and L.MINIMAP_HIDDEN or L.MINIMAP_SHOWN)
    end
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
end

function MinimapButton.Toggle(announce)
    MinimapButton.SetShown(not MinimapButton.IsShown(), announce)
end

function MinimapButton.Init()
    -- Delay until PLAYER_LOGIN so any other addon providing LibDBIcon-1.0 has finished loading.
    if IsLoggedIn and IsLoggedIn() then
        SetupButton()
        return
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        SetupButton()
    end)
end
