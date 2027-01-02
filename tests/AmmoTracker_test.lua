-- Tests for Core/AmmoTracker.lua (ranged detection, dual weapons, Hunter quivers/pouches, manual pins).

local WowMock = require("tests.helpers.wow_mock")

local function SetupAmmoEnv(opts)
    opts = opts or {}
    local env = WowMock.New()
    env:LoadFile("Locale.lua")
    env:LoadFile("Core/SpellUtil.lua")
    env:LoadFile("Core/ReagentManager.lua")
    env:LoadFile("Core/AmmoTracker.lua")

    env.ns.db.reagents = {
        ammoEnabled = true,
        ammoTrackBoth = opts.trackBoth or false,
        items = {},
        customItems = {},
    }

    local equipped = opts.equipped or {}
    local itemClasses = opts.itemClasses or {
        [16996] = { 2, 2, 135498, "INVTYPE_RANGED" },      -- Gorewood Bow
        [15995] = { 2, 3, 135610, "INVTYPE_RANGEDRIGHT" }, -- Sample Gun
        [11285] = { 6, 2, 135661, "INVTYPE_AMMO" },        -- Jagged Arrow
        [18042] = { 6, 2, 132382, "INVTYPE_AMMO" },        -- Thorium Headed Arrow
        [11284] = { 6, 3, 132383, "INVTYPE_AMMO" },        -- Accurate Slugs
        [15997] = { 6, 3, 132385, "INVTYPE_AMMO" },        -- Thorium Shells
        [17020] = { 5, 0, 132848, "" },                    -- Arcane Powder
    }
    local bags = opts.bags or {
        [0] = { slots = 16, free = 4, bagType = 0, items = {} },
    }

    _G.UnitClass = function() return opts.class or "Warrior", opts.class or "WARRIOR" end
    _G.UnitLevel = function() return opts.level or 60 end
    _G.GetInventoryItemID = function(_, slot) return equipped[slot] end
    _G.GetInventoryItemCount = function(_, slot)
        local id = equipped[slot]
        return id and (env.itemCounts[id] or 0) or 0
    end
    _G.C_Item.GetItemInfoInstant = function(id)
        local c = itemClasses[id]
        if c then
            return id, nil, nil, c[4], c[3], c[1], c[2]
        end
        return id, nil, nil, "", 134400, 0, 0
    end
    _G.C_Item.GetItemInfo = function(id)
        return "Item#" .. tostring(id), nil, 1, 60, 40, nil, nil, 200, nil, (itemClasses[id] and itemClasses[id][3]) or 134400
    end
    _G.NUM_BAG_SLOTS = 4
    _G.C_Container.GetContainerNumSlots = function(b)
        return bags[b] and bags[b].slots or 0
    end
    _G.C_Container.GetContainerNumFreeSlots = function(b)
        if not bags[b] then return 0, 0 end
        return bags[b].free or 0, bags[b].bagType or 0
    end
    _G.C_Container.GetContainerItemInfo = function(b, s)
        return bags[b] and bags[b].items and bags[b].items[s] or nil
    end

    return env
end

-- 1. Bow equipped with Jagged Arrow in ammo slot -> auto-tracks Jagged Arrow
do
    local env = SetupAmmoEnv({
        equipped = { [18] = 16996, [0] = 11285 },
    })
    env.itemCounts[11285] = 192
    local specs = env.ns.AmmoTracker.GetSpecs()
    assert(#specs == 1, "Expected 1 ammo spec for bow, got " .. #specs)
    assert(specs[1].itemID == 11285, "Expected equipped Jagged Arrow 11285")
    assert(specs[1].ammoKind == "arrows")
    assert(specs[1].defaultTarget == 200)
    assert(specs[1].maxLimit == 4000)
end

-- 2. Dual ranged weapon mode (Bow equipped + Gun in bag) -> tracks both arrows & bullets
do
    local env = SetupAmmoEnv({
        trackBoth = true,
        equipped = { [18] = 16996, [0] = 11285 },
        bags = {
            [0] = {
                slots = 16, free = 5, bagType = 0,
                items = {
                    [1] = { itemID = 15995, stackCount = 1 }, -- Gun in bag
                    [2] = { itemID = 11284, stackCount = 120 }, -- Bullets in bag
                },
            },
        },
    })
    env.itemCounts[11285] = 180
    env.itemCounts[11284] = 120
    local specs = env.ns.AmmoTracker.GetSpecs()
    assert(#specs == 2, "Expected 2 ammo specs (arrows + bullets), got " .. #specs)
    assert(specs[1].itemID == 11285 and specs[2].itemID == 11284, "Expected arrows 11285 and bag bullets 11284")
end

-- 3. Hunter with 16-slot Arrow Quiver (bagType=1) -> quiver-aware target & free slots
do
    local env = SetupAmmoEnv({
        class = "HUNTER",
        equipped = { [18] = 16996, [0] = 18042 },
        bags = {
            [0] = { slots = 16, free = 2, bagType = 0, items = {} },
            [1] = { slots = 16, free = 10, bagType = 1, items = {} }, -- 16-slot Arrow Quiver
        },
    })
    env.itemCounts[18042] = 1200
    local specs = env.ns.AmmoTracker.GetSpecs()
    assert(#specs == 1)
    assert(specs[1].defaultTarget == 3200, "Expected 16*200=3200 default target for 16-slot quiver, got " .. tostring(specs[1].defaultTarget))
    assert(env.ns.AmmoTracker.GetFreeSlotsForItem(18042) == 12, "Arrows should use quiver (10) + normal (2) = 12 free slots")
    assert(env.ns.AmmoTracker.GetFreeSlotsForItem(17020) == 2, "Non-ammo reagent must only count normal bags (2), not quiver!")
end

-- 4. Manual pin overrides equipped ammo
do
    local env = SetupAmmoEnv({
        equipped = { [18] = 16996, [0] = 11285 },
    })
    env.ns.AmmoTracker.SetManualPin("arrows", 18042)
    local specs = env.ns.AmmoTracker.GetSpecs()
    assert(#specs == 1 and specs[1].itemID == 18042 and specs[1].isManualPin == true, "Manual pin must override equipped ammo")
end

-- 5. Zero-stock fallback at L60 picks NPC vendor ammo (Accurate Slugs 11284 / Jagged Arrow 11285), not crafted Thorium
do
    local env = SetupAmmoEnv({
        level = 60,
        equipped = { [18] = 15995 }, -- Gun equipped, 0 bullets in bags
    })
    local specs = env.ns.AmmoTracker.GetSpecs()
    assert(#specs == 1 and specs[1].itemID == 11284,
        "L60 gun with 0 bullets must default to NPC vendor Accurate Slugs (11284), got " .. tostring(specs[1] and specs[1].itemID))
end

-- 6. Regression: pinned ammoManualArrows must NEVER bleed into bullets when ammoManualBullets is nil!
do
    local env = SetupAmmoEnv({
        level = 60,
        trackBoth = true,
        equipped = { [18] = 15995, [0] = 11285 }, -- Gun equipped, arrows still in slot 0
        bags = {
            [0] = {
                slots = 16, free = 4, bagType = 0,
                items = {
                    [1] = { itemID = 11284, stackCount = 200 }, -- Accurate Slugs
                    [2] = { itemID = 11285, stackCount = 186 }, -- Jagged Arrow
                },
            },
        },
    })
    env.itemCounts[11284] = 200
    env.itemCounts[11285] = 186
    env.ns.AmmoTracker.SetManualPin("arrows", 11285)
    local st = env.ns.AmmoTracker.GetPrimaryStatus()
    assert(st and st.kind == "bullets" and st.itemID == 11284 and st.isEquipped == false,
        "Gun with pinned arrows and unpinned bullets must resolve Accurate Slugs (11284), got " .. tostring(st and st.itemID))
    assert(st.ammoMismatch == true and st.state == "mismatch" and st.borderState == "alert",
        "Gun with arrows in slot 0 must flag ammoMismatch alert")
    local rcIssues = env.ns.AmmoTracker.GetReadyCheckIssues(env.ns, { ammo = st, checkQuiver = true })
    assert(#rcIssues >= 1 and rcIssues[1].key == "ammo:mismatch", "Expected ReadyCheck ammo:mismatch issue")
end

-- 7. Hunter quiver mismatch (Arrow Quiver equipped while holding a Gun) + shared BuildActionDescriptor
do
    local env = SetupAmmoEnv({
        class = "HUNTER",
        equipped = { [18] = 15995, [0] = 11284 }, -- Gun + Accurate Slugs
        bags = {
            [0] = { slots = 16, free = 4, bagType = 0, items = {} },
            [1] = { slots = 16, free = 10, bagType = 1, items = {} }, -- Arrow Quiver (wrong for Gun!)
        },
    })
    env:LoadFile("Core/ActionUtil.lua")
    env.itemCounts[11284] = 800
    local st = env.ns.AmmoTracker.GetPrimaryStatus()
    assert(st and st.quiverMismatch == true, "Expected quiverMismatch when holding Gun with Arrow Quiver")
    local rcIssues = env.ns.AmmoTracker.GetReadyCheckIssues(env.ns, { ammo = st, checkQuiver = true })
    assert(#rcIssues == 1 and rcIssues[1].key == "ammo:quiver_mismatch", "Expected ReadyCheck ammo:quiver_mismatch issue")
    local desc = env.ns.AmmoTracker.BuildActionDescriptor(env.ns, {
        globalName = "MajordomoBtnTestAmmo",
        ammo = st,
        showQuiverInfo = true,
    })
    assert(desc.visible == true and desc.borderState == "warn" and desc.badge == "800",
        "Shared BuildActionDescriptor should warn on quiverMismatch")
end

print("AmmoTracker tests passed")
