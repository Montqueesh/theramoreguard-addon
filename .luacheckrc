std = "lua51"
max_line_length = 120
exclude_files = { ".release/" }

-- Globals the addon defines or writes.
globals = {
    "TheramoreGuardDB",
    "SlashCmdList",
    "SLASH_THERAMOREGUARD1",
}

-- WoW API the addon reads. Add a name here when the code starts using it.
read_globals = {
    "C_AddOns",
    "CreateFrame",
    "GetBuildInfo",
    "WOW_PROJECT_CAMELOT",
    "WOW_PROJECT_ID",
}
