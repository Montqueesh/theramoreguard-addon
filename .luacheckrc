std = "lua51"
max_line_length = 120
exclude_files = { ".release/" }

-- Globals the addon defines or writes.
globals = {
    "TheramoreGuardDB",
    "SlashCmdList",
    "SLASH_THERAMOREGUARD1",
    "UISpecialFrames",
    -- Called by name from the TOC's AddonCompartmentFunc lines.
    "TheramoreGuard_OnAddonCompartmentClick",
    "TheramoreGuard_OnAddonCompartmentEnter",
    "TheramoreGuard_OnAddonCompartmentLeave",
}

-- WoW API the addon reads. Add a name here when the code starts using it.
read_globals = {
    "C_AddOns",
    "C_CVar",
    "C_DateAndTime",
    "C_Timer",
    "CreateFrame",
    "GameTooltip",
    "GetBuildInfo",
    "GetGuildInfo",
    "GetServerTime",
    "InCombatLockdown",
    "IsInGuild",
    "PlaySound",
    "RaidNotice_AddMessage",
    "RaidWarningFrame",
    "SOUNDKIT",
    "Settings",
    "UIParent",
    "WOW_PROJECT_CAMELOT",
    "WOW_PROJECT_ID",
    "date",
}
