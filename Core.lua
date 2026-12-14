local ADDON_NAME, ns = ...

-- WoW Forever only. On any other client the constant is nil or differs, so the addon stays inert.
if WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
    return
end

local CHAT_PREFIX = "|cffc9a24bTheramore Guard|r"

-- The TOC's Version is filled in by the packager. A copy run straight from the repo still has the
-- unreplaced token, which starts with "@". Only the first character is tested, because the packager
-- would also replace the full token if it were written out here.
local function GetVersion()
    local version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")
    if not version or version == "" or version:sub(1, 1) == "@" then
        return "dev"
    end
    return version
end

ns.GetVersion = GetVersion

local function InitDB()
    -- Never key saved data by realm: GetRealmName() returns an empty string on Forever.
    TheramoreGuardDB = TheramoreGuardDB or {}
    ns.db = TheramoreGuardDB
end

local function Print(message)
    print(("%s: %s"):format(CHAT_PREFIX, message))
end

local function PrintVersion()
    local _, _, _, interfaceVersion = GetBuildInfo()
    Print(("version %s, interface %s"):format(GetVersion(), tostring(interfaceVersion)))
end

-- /tg            open or close the schedule window
-- /tg version    print the addon version and the client's interface number
-- /tg reset      put the window back at its default position
local function OnSlashCommand(message)
    local command = (message or ""):lower():match("^%s*(.-)%s*$")
    if command == "" then
        ns.Window.Toggle()
    elseif command == "version" then
        PrintVersion()
    elseif command == "reset" then
        ns.Window.ResetPosition()
        Print("window position reset.")
    else
        Print("commands: /tg (open or close the window), /tg version, /tg reset")
    end
end

SLASH_THERAMOREGUARD1 = "/tg"
SlashCmdList.THERAMOREGUARD = OnSlashCommand

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == ADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        InitDB()
    end
end)
