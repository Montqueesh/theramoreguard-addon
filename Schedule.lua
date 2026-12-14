-- Schedule time logic. Pure Lua 5.1: nothing in this file reads a clock or calls the game. Every
-- function takes "now" as a UTC epoch (seconds since 1970-01-01 00:00 UTC), so the results are the
-- same on any machine in any time zone. tests/run.lua runs it outside the game.
--
-- Conventions
--   * Weekdays are 1 = Sunday ... 7 = Saturday, as in Data.lua.
--   * An occurrence is a table { event = <Data entry>, day = <its date on the event's own clock,
--     as days from 1970-01-01>, start = <UTC>, finish = <UTC>, formation = <UTC or nil> }.
--   * An event is in progress when start <= now < finish: the start is inclusive, the end is
--     exclusive. At exactly the start the event is in progress and "next" is the one after it; at
--     exactly the end it is over.
--   * "server" events need the server's UTC offset in seconds (server clock minus UTC, so US
--     Eastern standard time is -18000). The caller measures it; with a nil offset those events
--     have no known times and are reported as unknown, never guessed.
--   * A server offset is one number measured now. If the server's clock changes for daylight
--     saving later in the week, server events after the change are off by that hour until the
--     offset is measured again.
local _, ns = ...

local Schedule = {}
ns.Schedule = Schedule

local floor = math.floor

local DAY = 86400
local HOUR = 3600
local EST = -5 * HOUR
local EDT = -4 * HOUR

-- Calendar arithmetic (proleptic Gregorian), after Howard Hinnant's days_from_civil.

-- Days from 1970-01-01 to the given date (negative before it).
local function DaysFromCivil(year, month, day)
    if month <= 2 then
        year = year - 1
    end
    local era = floor(year / 400)
    local yearOfEra = year - era * 400
    local shifted = (month + 9) % 12 -- March = 0 ... February = 11
    local dayOfYear = floor((153 * shifted + 2) / 5) + day - 1
    local dayOfEra = yearOfEra * 365 + floor(yearOfEra / 4) - floor(yearOfEra / 100) + dayOfYear
    return era * 146097 + dayOfEra - 719468
end

-- The reverse: year, month, day for a count of days from 1970-01-01.
local function CivilFromDays(days)
    local z = days + 719468
    local era = floor(z / 146097)
    local dayOfEra = z - era * 146097
    local yearOfEra = floor((dayOfEra - floor(dayOfEra / 1460) + floor(dayOfEra / 36524)
        - floor(dayOfEra / 146096)) / 365)
    local dayOfYear = dayOfEra - (365 * yearOfEra + floor(yearOfEra / 4) - floor(yearOfEra / 100))
    local shifted = floor((5 * dayOfYear + 2) / 153)
    local day = dayOfYear - floor((153 * shifted + 2) / 5) + 1
    local month = shifted < 10 and shifted + 3 or shifted - 9
    local year = yearOfEra + era * 400
    if month <= 2 then
        year = year + 1
    end
    return year, month, day
end

-- 1 = Sunday ... 7 = Saturday. 1970-01-01 was a Thursday (5).
local function WeekdayFromDays(days)
    return (days + 4) % 7 + 1
end

-- Days from 1970-01-01 to the nth Sunday of a month.
local function NthSunday(year, month, n)
    local first = DaysFromCivil(year, month, 1)
    local toSunday = (8 - WeekdayFromDays(first)) % 7
    return first + toSunday + (n - 1) * 7
end

Schedule.DaysFromCivil = DaysFromCivil
Schedule.CivilFromDays = CivilFromDays
Schedule.WeekdayFromDays = WeekdayFromDays

-- US Eastern offset from UTC, in seconds, at a UTC instant. Daylight time starts at 2:00 AM
-- Eastern standard time on the second Sunday of March (07:00 UTC) and ends at 2:00 AM Eastern
-- daylight time on the first Sunday of November (06:00 UTC).
function Schedule.EasternOffset(utc)
    local year = CivilFromDays(floor(utc / DAY))
    local dstStart = NthSunday(year, 3, 2) * DAY + 7 * HOUR
    local dstEnd = NthSunday(year, 11, 1) * DAY + 6 * HOUR
    if utc >= dstStart and utc < dstEnd then
        return EDT
    end
    return EST
end

-- The UTC instant of an Eastern wall-clock time, given as seconds since 1970 read as if the wall
-- clock were UTC. The offset used is the one in force at that instant, not the one in force "now".
-- A time in the repeated hour when the clocks go back resolves to the first (daylight) pass; a
-- time in the skipped hour when they go forward resolves as standard time. No scheduled event
-- sits in either hour.
local function EasternWallToUtc(wall)
    local asDaylight = wall - EDT
    if Schedule.EasternOffset(asDaylight) == EDT then
        return asDaylight
    end
    return wall - EST
end

local function HasWeekday(event, weekday)
    for _, value in ipairs(event.weekdays) do
        if value == weekday then
            return true
        end
    end
    return false
end

-- The basis clock's offset from UTC at an instant, or nil when it is not known.
local function BasisOffset(event, utc, serverOffset)
    if event.basis == "eastern" then
        return Schedule.EasternOffset(utc)
    elseif event.basis == "server" then
        return serverOffset
    end
    return nil
end

-- The occurrence that starts on basis-clock day `days` (days from 1970-01-01).
local function OccurrenceOnDay(event, days, serverOffset)
    local wall = days * DAY + event.hour * HOUR + event.minute * 60
    local start
    if event.basis == "eastern" then
        start = EasternWallToUtc(wall)
    else
        start = wall - serverOffset
    end
    local occurrence = {
        event = event,
        day = days,
        start = start,
        finish = start + event.duration * 60,
    }
    if event.formation then
        occurrence.formation = start - event.formation * 60
    end
    return occurrence
end

-- Every occurrence of one event that overlaps [from, to): finish > from and start < to, in order.
-- Returns nil when the event's times are not known (a server event without an offset).
function Schedule.Occurrences(event, from, to, serverOffset)
    local fromOffset = BasisOffset(event, from, serverOffset)
    local toOffset = BasisOffset(event, to, serverOffset)
    if not fromOffset or not toOffset then
        return nil
    end
    -- Start early enough to catch an occurrence that began on an earlier day and is still running.
    local firstDay = floor((from + fromOffset) / DAY) - 1 - floor(event.duration / 1440)
    local lastDay = floor((to + toOffset) / DAY) + 1
    local list = {}
    for days = firstDay, lastDay do
        if HasWeekday(event, WeekdayFromDays(days)) then
            local occurrence = OccurrenceOnDay(event, days, serverOffset)
            if occurrence.finish > from and occurrence.start < to then
                list[#list + 1] = occurrence
            end
        end
    end
    return list
end

-- The occurrence in progress at `now` (start <= now < finish), or nil.
function Schedule.Current(event, now, serverOffset)
    local list = Schedule.Occurrences(event, now, now + 1, serverOffset)
    if not list then
        return nil
    end
    for _, occurrence in ipairs(list) do
        if occurrence.start <= now and now < occurrence.finish then
            return occurrence
        end
    end
    return nil
end

function Schedule.IsInProgress(event, now, serverOffset)
    return Schedule.Current(event, now, serverOffset) ~= nil
end

-- The next occurrence that has not started yet (start > now), or nil when the event's times are
-- not known. While an event is in progress this is the occurrence after the current one.
function Schedule.Next(event, now, serverOffset)
    -- Every event runs at least weekly, so nine days ahead always holds a start.
    local list = Schedule.Occurrences(event, now, now + 9 * DAY, serverOffset)
    if not list then
        return nil
    end
    for _, occurrence in ipairs(list) do
        if occurrence.start > now then
            return occurrence
        end
    end
    return nil
end

local function ByStart(a, b)
    return a.start < b.start
end

-- The single next occurrence across all events (the earliest start after `now`), or nil.
function Schedule.NextOverall(events, now, serverOffset)
    local best
    for _, event in ipairs(events) do
        local occurrence = Schedule.Next(event, now, serverOffset)
        if occurrence and (not best or occurrence.start < best.start) then
            best = occurrence
        end
    end
    return best
end

-- Every occurrence in progress at `now`, earliest start first.
function Schedule.InProgress(events, now, serverOffset)
    local list = {}
    for _, event in ipairs(events) do
        local occurrence = Schedule.Current(event, now, serverOffset)
        if occurrence then
            list[#list + 1] = occurrence
        end
    end
    table.sort(list, ByStart)
    return list
end

-- The coming seven days: every occurrence in progress at `now` or starting before now + 7 days,
-- earliest start first. The second return value lists the events whose times are not known.
function Schedule.Week(events, now, serverOffset)
    local list, unknown = {}, {}
    for _, event in ipairs(events) do
        local occurrences = Schedule.Occurrences(event, now, now + 7 * DAY, serverOffset)
        if occurrences then
            for _, occurrence in ipairs(occurrences) do
                list[#list + 1] = occurrence
            end
        else
            unknown[#unknown + 1] = event
        end
    end
    table.sort(list, ByStart)
    return list, unknown
end

-- The server's UTC offset in seconds, from the server's own calendar reading (year, month, day,
-- hour, minute) taken at the UTC instant `now`. Rounded to the nearest 15 minutes, since real
-- offsets are multiples of that and the calendar reading has no seconds. Returns nil when the
-- reading is missing, empty or zeroed, or gives an offset no time zone has: the caller then
-- treats server time as unknown.
function Schedule.OffsetFromCalendar(now, year, month, day, hour, minute)
    if type(now) ~= "number" or type(year) ~= "number" or type(month) ~= "number"
        or type(day) ~= "number" or type(hour) ~= "number" or type(minute) ~= "number" then
        return nil
    end
    if year < 1970 or month < 1 or month > 12 or day < 1 or day > 31
        or hour < 0 or hour > 23 or minute < 0 or minute > 59 then
        return nil
    end
    local wall = DaysFromCivil(year, month, day) * DAY + hour * HOUR + minute * 60
    local offset = floor((wall - now) / 900 + 0.5) * 900
    if offset < -12 * HOUR or offset > 14 * HOUR then
        return nil
    end
    return offset
end
