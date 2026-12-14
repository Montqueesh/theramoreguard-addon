-- The schedule window and the game side of the clock: "now", the server's UTC offset and how
-- times are shown. The time arithmetic itself is in Schedule.lua.
-- Nothing here reads combat data: only the clock, one display setting and the addon's own frame.
local _, ns = ...

-- WoW Forever only, like Core.lua.
if WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
    return
end

local Schedule = ns.Schedule

local FRAME_NAME = "TheramoreGuardWindow"
local WIDTH, HEIGHT = 380, 330
local PADDING = 18
local DEFAULT_POINT = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 60 }

-- Accent colours, used on text only.
local BRASS = "|cffc9a24b"
local NAVY = "|cff9fbfe8" -- light navy, readable on the dark panel
local MUTED = "|cff9a9a9a"
local RESET = "|r"

local Window = {}
ns.Window = Window

local frame
local serverOffset -- seconds, or nil when the server clock could not be read
local shownSecond -- the GetServerTime() value the window last drew

-- Clock --------------------------------------------------------------------------------------

-- The server clock's UTC offset in seconds, from the server's calendar reading compared with
-- GetServerTime() (UTC). Returns nil ("time unknown") when the reading is missing, empty or zeroed.
local function MeasureServerOffset()
    if not (C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime) then
        return nil
    end
    local calendar = C_DateAndTime.GetCurrentCalendarTime()
    if type(calendar) ~= "table" then
        return nil
    end
    return Schedule.OffsetFromCalendar(GetServerTime(), calendar.year, calendar.month, calendar.monthDay,
        calendar.hour, calendar.minute)
end

-- The player's game clock setting: 24-hour when "timeMgrUseMilitaryTime" is on.
local function Use24Hour()
    return C_CVar.GetCVar("timeMgrUseMilitaryTime") == "1"
end

-- date() formats a UTC epoch in the player's local (computer) time.
local function FormatClock(utc)
    if Use24Hour() then
        return date("%H:%M", utc)
    end
    return tonumber(date("%I", utc)) .. date(":%M %p", utc)
end

local function FormatDay(utc)
    return date("%a %b ", utc) .. tonumber(date("%d", utc))
end

local function FormatCountdown(seconds)
    if seconds < 0 then
        seconds = 0
    end
    local days = math.floor(seconds / 86400)
    local hours = math.floor(seconds % 86400 / 3600)
    local minutes = math.floor(seconds % 3600 / 60)
    local secs = seconds % 60
    if days > 0 then
        return ("%dd %02d:%02d:%02d"):format(days, hours, minutes, secs)
    end
    return ("%02d:%02d:%02d"):format(hours, minutes, secs)
end

-- Drawing ------------------------------------------------------------------------------------

local function Refresh()
    local now = GetServerTime()
    shownSecond = now

    local events = ns.Data.schedule
    local running = Schedule.InProgress(events, now, serverOffset)[1]
    local nextUp = Schedule.NextOverall(events, now, serverOffset)
    local week, unknown = Schedule.Week(events, now, serverOffset)

    local detail = {}
    if running then
        frame.status:SetText(BRASS .. "IN PROGRESS" .. RESET)
        frame.name:SetText(running.event.name)
        frame.when:SetText(("Started %s, ends %s %s(your local time)%s"):format(
            FormatClock(running.start), FormatClock(running.finish), NAVY, RESET))
        frame.countdown:SetText(BRASS .. "Ends in " .. FormatCountdown(running.finish - now) .. RESET)
        if running.event.note then
            detail[#detail + 1] = running.event.note
        end
        if nextUp then
            detail[#detail + 1] = ("%sNext:%s %s, %s, %s"):format(NAVY, RESET, nextUp.event.name,
                FormatDay(nextUp.start), FormatClock(nextUp.start))
        end
    elseif nextUp then
        frame.status:SetText(BRASS .. "NEXT UP" .. RESET)
        frame.name:SetText(nextUp.event.name)
        frame.when:SetText(("%s, %s %s(your local time)%s"):format(
            FormatDay(nextUp.start), FormatClock(nextUp.start), NAVY, RESET))
        frame.countdown:SetText(BRASS .. "Starts in " .. FormatCountdown(nextUp.start - now) .. RESET)
        if nextUp.formation then
            if now >= nextUp.formation then
                detail[#detail + 1] = ("%sFormation:%s forming up now (since %s)"):format(
                    NAVY, RESET, FormatClock(nextUp.formation))
            else
                detail[#detail + 1] = ("%sFormation:%s %s"):format(NAVY, RESET, FormatClock(nextUp.formation))
            end
        end
        if nextUp.event.note then
            detail[#detail + 1] = nextUp.event.note
        end
    else
        frame.status:SetText("")
        frame.name:SetText("Nothing scheduled")
        frame.when:SetText("")
        frame.countdown:SetText("")
    end
    frame.detail:SetText(table.concat(detail, "\n"))

    local lines = {}
    for _, occurrence in ipairs(week) do
        local line = ("%s%s, %s%s  %s"):format(NAVY, FormatDay(occurrence.start),
            FormatClock(occurrence.start), RESET, occurrence.event.name)
        if occurrence.start <= now then
            line = line .. BRASS .. " (now)" .. RESET
        end
        lines[#lines + 1] = line
    end
    for _, event in ipairs(unknown) do
        lines[#lines + 1] = ("%s%s: server time unknown%s"):format(MUTED, event.name, RESET)
    end
    frame.week:SetText(table.concat(lines, "\n"))
end

-- Runs only while the window is shown (hidden frames get no OnUpdate) and redraws when the
-- second changes, so the countdown moves once per second.
local sinceCheck = 0
local function OnUpdate(_, elapsed)
    sinceCheck = sinceCheck + elapsed
    if sinceCheck < 0.1 then
        return
    end
    sinceCheck = 0
    if GetServerTime() ~= shownSecond then
        Refresh()
    end
end

-- Position -----------------------------------------------------------------------------------

local function ApplyPosition()
    local saved = ns.db and ns.db.window
    local position = DEFAULT_POINT
    if type(saved) == "table" and type(saved.point) == "string" and type(saved.relativePoint) == "string"
        and type(saved.x) == "number" and type(saved.y) == "number" then
        position = saved
    end
    frame:ClearAllPoints()
    frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
end

local function SavePosition()
    frame:StopMovingOrSizing()
    -- The addon keeps the position itself; stop the client from also storing it in its layout cache.
    frame:SetUserPlaced(false)
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    if point and ns.db then
        ns.db.window = { point = point, relativePoint = relativePoint, x = x, y = y }
    end
end

-- Frame --------------------------------------------------------------------------------------

local function AddText(font, anchor, gap)
    local text = frame:CreateFontString(nil, "OVERLAY", font)
    if anchor then
        text:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -gap)
    else
        text:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -gap)
    end
    text:SetWidth(WIDTH - 2 * PADDING)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    return text
end

local function CreateWindow()
    frame = CreateFrame("Frame", FRAME_NAME, UIParent, "BasicFrameTemplateWithInset")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", SavePosition)

    -- Escape closes frames listed here by name.
    table.insert(UISpecialFrames, FRAME_NAME)

    local title = frame.TitleText or (frame.TitleContainer and frame.TitleContainer.TitleText)
    if title then
        title:SetText("Theramore Guard")
    end

    frame.status = AddText("GameFontNormalSmall", nil, 40)
    frame.name = AddText("GameFontHighlightLarge", frame.status, 6)
    frame.when = AddText("GameFontHighlight", frame.name, 6)
    frame.countdown = AddText("GameFontNormalLarge", frame.when, 10)
    frame.detail = AddText("GameFontHighlightSmall", frame.countdown, 10)
    frame.detail:SetSpacing(3)
    frame.weekHeader = AddText("GameFontNormalSmall", frame.detail, 16)
    frame.weekHeader:SetText(BRASS .. "COMING WEEK" .. RESET .. NAVY .. "  (your local time)" .. RESET)
    frame.week = AddText("GameFontHighlight", frame.weekHeader, 8)
    frame.week:SetSpacing(4)

    frame:SetScript("OnShow", function()
        -- Measured each time the window opens, so a change of the server's clock is picked up.
        serverOffset = MeasureServerOffset()
        sinceCheck = 0
        Refresh()
    end)
    frame:SetScript("OnUpdate", OnUpdate)

    ApplyPosition()
end

-- Public -------------------------------------------------------------------------------------

function Window.Toggle()
    if not frame then
        CreateWindow()
    end
    frame:SetShown(not frame:IsShown())
end

-- Puts the window back at its default position and forgets the saved one.
function Window.ResetPosition()
    if ns.db then
        ns.db.window = nil
    end
    if frame then
        ApplyPosition()
    end
end
