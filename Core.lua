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

-- Settings and shown reminders are added to whatever was saved before, so data from an earlier
-- version (the window position) is kept and new settings get their defaults.
local function InitDB()
    -- Never key saved data by realm: GetRealmName() returns an empty string on Forever.
    if type(TheramoreGuardDB) ~= "table" then
        TheramoreGuardDB = {}
    end
    local db = TheramoreGuardDB
    if type(db.settings) ~= "table" then
        db.settings = {}
    end
    ns.Reminders.ApplyDefaults(db.settings)
    -- Reminder keys already shown, each mapped to its occurrence's start. Account-wide.
    if type(db.shown) ~= "table" then
        db.shown = {}
    end
    ns.db = db
end

-- Prints to the player's own chat frame only. Nothing is sent to anyone.
local function Print(message)
    print(("%s: %s"):format(CHAT_PREFIX, message))
end

ns.Print = Print

-- The server clock's UTC offset in seconds, from the server's calendar reading compared with
-- GetServerTime() (UTC). Returns nil ("time unknown") when the reading is missing, empty or zeroed.
function ns.MeasureServerOffset()
    if not (C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime) then
        return nil
    end
    local calendar = C_DateAndTime.GetCurrentCalendarTime()
    if type(calendar) ~= "table" then
        return nil
    end
    return ns.Schedule.OffsetFromCalendar(GetServerTime(), calendar.year, calendar.month, calendar.monthDay,
        calendar.hour, calendar.minute)
end

local function PrintVersion()
    local _, _, _, interfaceVersion = GetBuildInfo()
    Print(("version %s, interface %s"):format(GetVersion(), tostring(interfaceVersion)))
end

local function OpenOptions()
    if not ns.Options.Open() then
        Print("the settings can't be opened during combat. Try again afterwards.")
    end
end

-- /tg            open or close the schedule window
-- /tg options    open the settings page
-- /tg test       show a sample reminder
-- /tg version    print the addon version and the client's interface number
-- /tg reset      put the window back at its default position
local function OnSlashCommand(message)
    local command = (message or ""):lower():match("^%s*(.-)%s*$")
    if command == "" then
        ns.Window.Toggle()
    elseif command == "options" then
        OpenOptions()
    elseif command == "test" then
        ns.Notify.Test()
    elseif command == "version" then
        PrintVersion()
    elseif command == "reset" then
        ns.Window.ResetPosition()
        Print("window position reset.")
    else
        Print("commands: /tg (open or close the window), /tg options, /tg test, /tg version, /tg reset")
    end
end

SLASH_THERAMOREGUARD1 = "/tg"
SlashCmdList.THERAMOREGUARD = OnSlashCommand

-- The addon compartment (the menu button by the minimap) calls these by name; the TOC lists them.
function TheramoreGuard_OnAddonCompartmentClick(_, buttonName)
    if buttonName == "RightButton" then
        OpenOptions()
    else
        ns.Window.Toggle()
    end
end

function TheramoreGuard_OnAddonCompartmentEnter(_, menuButton)
    GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
    GameTooltip:AddLine("Theramore Guard")
    GameTooltip:AddLine("Left-click: schedule", 1, 1, 1)
    GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
    GameTooltip:Show()
end

function TheramoreGuard_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == ADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        InitDB()
        ns.Options.Init()
    end
end)
