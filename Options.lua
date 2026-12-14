-- The settings page: Options > AddOns > Theramore Guard. Built with the game's Settings API; each
-- checkbox reads and writes its key in TheramoreGuardDB.settings directly.
local _, ns = ...

-- WoW Forever only, like Core.lua.
if WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
    return
end

local Options = {}
ns.Options = Options

local category

-- One row per setting, in display order. The keys are those of Reminders.DEFAULTS.
local ROWS = {
    { "enabled", "Reminders", "Show reminders for guild events. Turn this off to silence all of them." },
    { "raid", "Raid reminders", "30 minutes before the raid forms up, and again when it forms up." },
    { "fishing", "Fishing tournament reminders",
        "30 minutes before the Stranglethorn Fishing Extravaganza, and again when it starts." },
    { "sound", "Play a sound", "Play the raid warning sound with each reminder." },
    { "guildOnly", "Guild characters only", "Only remind characters in <The Theramore Guard>." },
}

-- Called once from Core.lua, after the saved variables are loaded and defaults are merged.
function Options.Init()
    if category or not ns.db then
        return
    end
    category = Settings.RegisterVerticalLayoutCategory("Theramore Guard")
    for _, row in ipairs(ROWS) do
        local key, name, tooltip = row[1], row[2], row[3]
        local setting = Settings.RegisterAddOnSetting(category, "TheramoreGuard_" .. key, key, ns.db.settings,
            Settings.VarType.Boolean, name, ns.Reminders.DEFAULTS[key])
        Settings.CreateCheckbox(category, setting, tooltip)
    end
    Settings.RegisterAddOnCategory(category)
end

-- Opens the settings page. Returns false, without opening it, during combat.
function Options.Open()
    if not category or InCombatLockdown() then
        return false
    end
    Settings.OpenToCategory(category:GetID())
    return true
end
