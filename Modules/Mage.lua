local _, ns = ...
local L = ns.L

local mageModule = {
    id = "MAGE",
    displayName = L.MODULE_MAGE_NAME,

    -- Default trade quantities per receiving class (water / food).
    defaultTradePresets = {
        WARRIOR = { water = 0, food = 20 },
        ROGUE = { water = 0, food = 20 },
        MAGE = { water = 40, food = 20 },
        PRIEST = { water = 40, food = 20 },
        WARLOCK = { water = 40, food = 20 },
        DRUID = { water = 20, food = 20 },
        PALADIN = { water = 20, food = 20 },
        SHAMAN = { water = 20, food = 20 },
        HUNTER = { water = 20, food = 20 },
    },

    -- Spell IDs / names will be filled after ForeverProbe verification.
    spells = {},
}

function mageModule.OnInitialize(core)
    if type(core.db.moduleConfig.MAGE) ~= "table" then
        core.db.moduleConfig.MAGE = {
            tradePresets = mageModule.defaultTradePresets,
            whisperTriggers = { "!water", "!bread", "!wasser", "!brot" },
            allowGroupTrade = true,
            allowNonGroupTrade = false,
        }
    end
end

ns.RegisterModule("MAGE", mageModule)
