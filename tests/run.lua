-- Unit tests for Schedule.lua, Reminders.lua and Data.lua. Self-contained: plain Lua 5.1, no
-- libraries.
--
--   lua5.1 tests/run.lua        (from the repo root; any other folder works too)
--
-- Exits 0 when every test passes and 1 otherwise.
--
-- Expected values are worked out by hand in the comments, never taken from the code under test.
-- The epoch literals in "anchors" were also checked against an operating system's time zone
-- database. utc() below is the tests' own date-to-epoch conversion: it counts days year by year,
-- a different method from Schedule.lua's, and the anchors test checks it against the literals.

local scriptPath = arg and arg[0] or "tests/run.lua"
local scriptDir = scriptPath:match("^(.*)[/\\][^/\\]+$")
local root = scriptDir and (scriptDir .. "/..") or ".."

local ns = {}
for _, file in ipairs({ "Data.lua", "Schedule.lua", "Reminders.lua" }) do
    local chunk, err = loadfile(root .. "/" .. file)
    if not chunk then
        io.stderr:write("cannot load " .. file .. ": " .. tostring(err) .. "\n")
        os.exit(1)
    end
    chunk("TheramoreGuard", ns)
end

local Schedule = ns.Schedule
local Reminders = ns.Reminders

-- The time-logic tests use these fixed events, not the entries in Data.lua, so a schedule change
-- is an edit to Data.lua alone. The last test loads the real Data.lua and checks every entry's
-- fields (id, name, kind, basis, weekdays, hour, minute, duration), not its days or hours.
local raid = { id = "raid", name = "Raid", kind = "raid", basis = "eastern",
    weekdays = { 1, 3, 5 }, hour = 21, minute = 0, duration = 180, formation = 30 }
local fishing = { id = "fishing", name = "Fishing", kind = "event", basis = "server",
    weekdays = { 1 }, hour = 14, minute = 0, duration = 120 }
local events = { raid, fishing }

-- Test helpers ------------------------------------------------------------------------------

local MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

local function isLeap(year)
    return (year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0
end

-- UTC epoch of a UTC date and time, counted the slow way.
local function utc(year, month, day, hour, minute, second)
    local days = 0
    for y = 1970, year - 1 do
        days = days + (isLeap(y) and 366 or 365)
    end
    for m = 1, month - 1 do
        days = days + MONTH_DAYS[m]
        if m == 2 and isLeap(year) then
            days = days + 1
        end
    end
    days = days + day - 1
    return days * 86400 + (hour or 0) * 3600 + (minute or 0) * 60 + (second or 0)
end

local EST = -5 * 3600 -- Eastern standard time, UTC-5
local EDT = -4 * 3600 -- Eastern daylight time, UTC-4
local PST = -8 * 3600 -- a server clock on Pacific standard time

local tests, failures = 0, 0
local current

local function check(condition, message)
    if not condition then
        failures = failures + 1
        print(("FAIL  %s: %s"):format(current, message))
    end
end

local function eq(actual, expected, label)
    check(actual == expected,
        ("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)))
end

local function test(name, body)
    tests = tests + 1
    current = name
    local before = failures
    local ok, err = pcall(body)
    if not ok then
        failures = failures + 1
        print(("FAIL  %s: error: %s"):format(name, tostring(err)))
    end
    if failures == before then
        print("ok    " .. name)
    end
end

-- Checks one occurrence against expected UTC start, end and formation (nil for none).
local function occurrenceIs(occurrence, label, start, finish, formation)
    check(occurrence ~= nil, label .. ": no occurrence")
    if not occurrence then
        return
    end
    eq(occurrence.start, start, label .. " start")
    eq(occurrence.finish, finish, label .. " end")
    eq(occurrence.formation, formation, label .. " formation")
end

-- Tests -------------------------------------------------------------------------------------

test("anchors: the tests' own utc() agrees with hand-computed epochs", function()
    -- 2026-01-01 is 56 years after 1970-01-01 with 14 leap days (1972 ... 2024):
    -- 56 * 365 + 14 = 20454 days.
    -- 2026-12-16 is 334 (days before December) + 15 more = day 20803.
    -- 20803 * 86400 = 1797379200; plus 02:00 = 7200 gives 1797386400.
    eq(utc(2026, 12, 16, 2, 0), 1797386400, "2026-12-16 02:00 UTC")
    -- 2027-01-01 = 20454 + 365 = 20819. 2027-03-15 = 20819 + 59 + 14 = 20892.
    -- 20892 * 86400 = 1805068800; plus 01:00 = 3600 gives 1805072400.
    eq(utc(2027, 3, 15, 1, 0), 1805072400, "2027-03-15 01:00 UTC")
    -- 2027-11-08 = 20819 + 304 + 7 = 21130. 21130 * 86400 = 1825632000; plus 7200 = 1825639200.
    eq(utc(2027, 11, 8, 2, 0), 1825639200, "2027-11-08 02:00 UTC")
    eq(utc(1970, 1, 1), 0, "epoch")
end)

test("calendar: days from civil, back again, and weekdays", function()
    eq(Schedule.DaysFromCivil(1970, 1, 1), 0, "1970-01-01")
    eq(Schedule.DaysFromCivil(2026, 12, 14), 20801, "2026-12-14 (20454 + 334 + 13)")
    -- 2000-02-29 exists (2000 is divisible by 400): 30 years with 7 leap days (1972 ... 1996)
    -- = 10957 days to 2000-01-01, plus 31 + 28 = 11016.
    eq(Schedule.DaysFromCivil(2000, 2, 29), 11016, "2000-02-29")
    -- Weekdays are 1 = Sunday ... 7 = Saturday. 1970-01-01 was a Thursday.
    eq(Schedule.WeekdayFromDays(0), 5, "1970-01-01 is a Thursday")
    -- 20801 days = 2971 weeks and 4 days after a Thursday: a Monday.
    eq(Schedule.WeekdayFromDays(20801), 2, "2026-12-14 is a Monday")
    eq(Schedule.WeekdayFromDays(-1), 4, "1969-12-31 is a Wednesday")
    -- Round trip over every day from 1999 to 2031, against the tests' own day count.
    local days = utc(1999, 1, 1) / 86400
    for year = 1999, 2031 do
        for month = 1, 12 do
            local length = MONTH_DAYS[month]
            if month == 2 and isLeap(year) then
                length = 29
            end
            for day = 1, length do
                local y, m, d = Schedule.CivilFromDays(days)
                if y ~= year or m ~= month or d ~= day or Schedule.DaysFromCivil(year, month, day) ~= days then
                    check(false, ("round trip failed at %d-%02d-%02d"):format(year, month, day))
                    return
                end
                days = days + 1
            end
        end
    end
end)

test("Eastern offset: either side of both clock changes", function()
    -- 2027-03-01 is a Monday, so March's Sundays are the 7th and 14th: daylight time starts on
    -- the second, March 14, at 2:00 AM EST = 07:00 UTC.
    eq(Schedule.EasternOffset(utc(2027, 3, 14, 6, 59, 59)), EST, "one second before the March change")
    eq(Schedule.EasternOffset(utc(2027, 3, 14, 7, 0, 0)), EDT, "at the March change")
    -- 2027-11-01 is a Monday, so the first Sunday is November 7: daylight time ends at
    -- 2:00 AM EDT = 06:00 UTC.
    eq(Schedule.EasternOffset(utc(2027, 11, 7, 5, 59, 59)), EDT, "one second before the November change")
    eq(Schedule.EasternOffset(utc(2027, 11, 7, 6, 0, 0)), EST, "at the November change")
    -- 2026: March 1 is a Sunday, so the second Sunday is March 8; November 1 is itself the
    -- first Sunday.
    eq(Schedule.EasternOffset(utc(2026, 3, 8, 6, 59, 59)), EST, "before March 8, 2026")
    eq(Schedule.EasternOffset(utc(2026, 3, 8, 7, 0, 0)), EDT, "at March 8, 2026")
    eq(Schedule.EasternOffset(utc(2026, 11, 1, 5, 59, 59)), EDT, "before November 1, 2026")
    eq(Schedule.EasternOffset(utc(2026, 11, 1, 6, 0, 0)), EST, "at November 1, 2026")
    eq(Schedule.EasternOffset(utc(2026, 7, 4, 12, 0)), EDT, "midsummer")
    eq(Schedule.EasternOffset(utc(2026, 12, 31, 23, 59, 59)), EST, "New Year's Eve")
    eq(Schedule.EasternOffset(utc(2027, 1, 1, 0, 0)), EST, "New Year's Day")
end)

test("Monday 2026-12-14 09:00 Eastern: next raid is Tuesday 9 PM EST", function()
    -- December is standard time (UTC-5). 09:00 EST Monday = 14:00 UTC Monday.
    local now = utc(2026, 12, 14, 14, 0)
    eq(now, 1797256800, "now")
    -- Next raid day after Monday is Tuesday 2026-12-15. 9:00 PM EST + 5 h = 02:00 UTC on
    -- Wednesday 2026-12-16 = 1797386400 (see anchors). It runs 3 hours, to 05:00 UTC
    -- (1797386400 + 10800 = 1797397200). Formation is 30 minutes earlier: 8:30 PM EST =
    -- 01:30 UTC (1797386400 - 1800 = 1797384600).
    occurrenceIs(Schedule.Next(raid, now), "next raid", 1797386400, 1797397200, 1797384600)
    eq(Schedule.IsInProgress(raid, now), false, "in progress")
    eq(Schedule.Current(raid, now), nil, "current")
end)

test("Sunday 2027-03-14, clocks go forward: raid is 9 PM EDT", function()
    -- After 07:00 UTC that morning Eastern is UTC-4, so 9:00 PM EDT Sunday = 01:00 UTC Monday
    -- 2027-03-15 = 1805072400 (see anchors). End: 12:00 AM EDT = 04:00 UTC. Formation: 00:30 UTC.
    local start, finish, formation = 1805072400, utc(2027, 3, 15, 4, 0), utc(2027, 3, 15, 0, 30)
    -- Noon EDT that Sunday = 16:00 UTC.
    occurrenceIs(Schedule.Next(raid, utc(2027, 3, 14, 16, 0)), "from noon", start, finish, formation)
    -- 1:00 AM EST that Sunday = 06:00 UTC, an hour before the change: "now" is still on standard
    -- time, but the raid must use the offset in force at 9 PM.
    occurrenceIs(Schedule.Next(raid, utc(2027, 3, 14, 6, 0)), "from before the change", start, finish, formation)
end)

test("week of the March change: each raid uses its own offset", function()
    -- Thursday 2027-03-11 09:00 EST = 14:00 UTC.
    local now = utc(2027, 3, 11, 14, 0)
    local week = Schedule.Week({ raid }, now)
    eq(#week, 3, "raids in the coming week")
    -- Thursday March 11, 9 PM EST (UTC-5) = 02:00 UTC March 12 = 1804816800.
    occurrenceIs(week[1], "Thursday", 1804816800, utc(2027, 3, 12, 5, 0), utc(2027, 3, 12, 1, 30))
    -- Sunday March 14, 9 PM EDT (UTC-4) = 01:00 UTC March 15.
    occurrenceIs(week[2], "Sunday", 1805072400, utc(2027, 3, 15, 4, 0), utc(2027, 3, 15, 0, 30))
    -- Tuesday March 16, 9 PM EDT = 01:00 UTC March 17 = 1805245200.
    occurrenceIs(week[3], "Tuesday", 1805245200, utc(2027, 3, 17, 4, 0), utc(2027, 3, 17, 0, 30))
    eq(Schedule.Next(raid, now).start, 1804816800, "next raid")
end)

test("Sunday 2027-11-07, clocks go back: raid is 9 PM EST", function()
    -- After 06:00 UTC that morning Eastern is UTC-5, so 9:00 PM EST Sunday = 02:00 UTC Monday
    -- 2027-11-08 = 1825639200 (see anchors). End 05:00 UTC, formation 01:30 UTC.
    local start, finish, formation = 1825639200, utc(2027, 11, 8, 5, 0), utc(2027, 11, 8, 1, 30)
    -- Noon EST that Sunday = 17:00 UTC.
    occurrenceIs(Schedule.Next(raid, utc(2027, 11, 7, 17, 0)), "from noon", start, finish, formation)
    -- 1:00 AM EDT that Sunday = 05:00 UTC, an hour before the change.
    occurrenceIs(Schedule.Next(raid, utc(2027, 11, 7, 5, 0)), "from before the change", start, finish, formation)
    -- Thursday 2027-11-04 09:00 EDT = 13:00 UTC: that night's raid is still on daylight time,
    -- 9 PM EDT = 01:00 UTC November 5 = 1825376400; Sunday's is on standard time.
    local week = Schedule.Week({ raid }, utc(2027, 11, 4, 13, 0))
    eq(#week, 3, "raids in the coming week")
    eq(week[1].start, 1825376400, "Thursday, EDT")
    eq(week[2].start, 1825639200, "Sunday, EST")
    -- Tuesday November 9, 9 PM EST = 02:00 UTC November 10.
    eq(week[3].start, utc(2027, 11, 10, 2, 0), "Tuesday, EST")
end)

test("during a raid: in progress, and next is the following raid day", function()
    -- Tuesday 2026-12-15 10:00 PM EST = 03:00 UTC Wednesday, an hour into the raid.
    local now = utc(2026, 12, 16, 3, 0)
    eq(Schedule.IsInProgress(raid, now), true, "in progress")
    occurrenceIs(Schedule.Current(raid, now), "current", 1797386400, 1797397200, 1797384600)
    -- The following raid day is Thursday 2026-12-17: 9 PM EST = 02:00 UTC Friday 2026-12-18
    -- = 1797386400 + 2 * 86400 = 1797559200.
    occurrenceIs(Schedule.Next(raid, now), "next", 1797559200, utc(2026, 12, 18, 5, 0), utc(2026, 12, 18, 1, 30))
    eq(#Schedule.InProgress(events, now, EST), 1, "one event in progress")
    -- During formation (8:45 PM EST = 01:45 UTC) the raid has not started.
    eq(Schedule.IsInProgress(raid, utc(2026, 12, 16, 1, 45)), false, "during formation")
end)

test("boundaries: start is inclusive, end is exclusive", function()
    local start, finish, thursday = 1797386400, 1797397200, 1797559200
    -- One second before the start: not in progress, and this raid is still the next one.
    eq(Schedule.IsInProgress(raid, start - 1), false, "one second before the start")
    eq(Schedule.Next(raid, start - 1).start, start, "next, one second before the start")
    -- Exactly at the start: in progress, and next is Thursday's.
    eq(Schedule.IsInProgress(raid, start), true, "exactly at the start")
    eq(Schedule.Current(raid, start).start, start, "current at the start")
    eq(Schedule.Next(raid, start).start, thursday, "next, exactly at the start")
    -- One second before the end: still in progress.
    eq(Schedule.IsInProgress(raid, finish - 1), true, "one second before the end")
    -- Exactly at the end: over.
    eq(Schedule.IsInProgress(raid, finish), false, "exactly at the end")
    eq(Schedule.Current(raid, finish), nil, "current at the end")
    eq(Schedule.Next(raid, finish).start, thursday, "next, exactly at the end")
end)

test("the raid's end crosses midnight Eastern into the next day", function()
    -- Tuesday's raid ends at 12:00 AM EST Wednesday = 05:00 UTC Wednesday 2026-12-16.
    -- 11:59:59 PM EST Tuesday = 04:59:59 UTC Wednesday: in progress.
    eq(Schedule.IsInProgress(raid, utc(2026, 12, 16, 4, 59, 59)), true, "11:59:59 PM Tuesday")
    -- 12:00:00 AM EST Wednesday = 05:00 UTC: over.
    eq(Schedule.IsInProgress(raid, utc(2026, 12, 16, 5, 0, 0)), false, "midnight")
    -- A made-up event that runs past midnight: Tuesdays 11:00 PM Eastern for two hours. At
    -- 12:30 AM EST Wednesday (05:30 UTC) it is Wednesday in Eastern, yet Tuesday's occurrence
    -- (04:00 to 06:00 UTC) is still running.
    local late = { id = "late", name = "Late", kind = "event", basis = "eastern",
        weekdays = { 3 }, hour = 23, minute = 0, duration = 120 }
    local now = utc(2026, 12, 16, 5, 30)
    eq(Schedule.IsInProgress(late, now), true, "half past midnight Wednesday")
    occurrenceIs(Schedule.Current(late, now), "late event", utc(2026, 12, 16, 4, 0), utc(2026, 12, 16, 6, 0), nil)
    -- Its next occurrence is a week later: Tuesday 2026-12-22 11 PM EST = 04:00 UTC December 23.
    eq(Schedule.Next(late, now).start, utc(2026, 12, 23, 4, 0), "next late event")
    eq(Schedule.Week({ late }, now)[1].start, utc(2026, 12, 16, 4, 0), "week list keeps the one in progress")
end)

test("week wrap: Sunday night to Tuesday", function()
    -- Sunday 2026-12-20, 9 PM EST = 02:00 UTC Monday 2026-12-21 = 1797818400.
    -- Sunday 11:00 PM EST = 04:00 UTC Monday: in progress.
    local now = utc(2026, 12, 21, 4, 0)
    eq(Schedule.Current(raid, now).start, 1797818400, "Sunday's raid in progress")
    -- Next: Tuesday 2026-12-22, 9 PM EST = 02:00 UTC Wednesday 2026-12-23 = 1797991200.
    eq(Schedule.Next(raid, now).start, 1797991200, "next from Sunday night")
    -- After the raid, 12:00 AM EST Monday = 05:00 UTC Monday.
    eq(Schedule.IsInProgress(raid, utc(2026, 12, 21, 5, 0)), false, "after midnight")
    eq(Schedule.Next(raid, utc(2026, 12, 21, 5, 0)).start, 1797991200, "next from Monday")
end)

test("year wrap: late December into January", function()
    -- 2026-12-31 is a Thursday (2026-12-14 is a Monday; 17 days later is a Thursday).
    -- Its raid: 9 PM EST = 02:00 UTC Friday 2027-01-01 = 1798768800.
    -- Wednesday 2026-12-30 noon EST = 17:00 UTC.
    occurrenceIs(Schedule.Next(raid, utc(2026, 12, 30, 17, 0)), "New Year's Eve raid",
        1798768800, utc(2027, 1, 1, 5, 0), utc(2027, 1, 1, 1, 30))
    -- 9:30 PM EST on the 31st = 02:30 UTC January 1: in progress.
    local now = utc(2027, 1, 1, 2, 30)
    eq(Schedule.Current(raid, now).start, 1798768800, "in progress on New Year's Eve")
    -- Next raid day: Sunday 2027-01-03 (January 1 is a Friday). 9 PM EST = 02:00 UTC Monday
    -- 2027-01-04 = 1798768800 + 3 * 86400 = 1799028000.
    eq(Schedule.Next(raid, now).start, 1799028000, "first raid of 2027")
end)

test("server-time event with a non-Eastern offset", function()
    -- Monday 2026-12-14 14:00 UTC. The next Sunday is 2026-12-20.
    local now = utc(2026, 12, 14, 14, 0)
    -- Server on UTC-8: Sunday 2:00 PM + 8 h = 22:00 UTC Sunday; two hours, to 00:00 UTC Monday.
    occurrenceIs(Schedule.Next(fishing, now, PST), "UTC-8",
        utc(2026, 12, 20, 22, 0), utc(2026, 12, 21, 0, 0), nil)
    -- Server on UTC+1: Sunday 2:00 PM - 1 h = 13:00 UTC Sunday.
    occurrenceIs(Schedule.Next(fishing, now, 3600), "UTC+1",
        utc(2026, 12, 20, 13, 0), utc(2026, 12, 20, 15, 0), nil)
    -- Server on UTC+10: Sunday 2:00 PM - 10 h = 04:00 UTC Sunday.
    occurrenceIs(Schedule.Next(fishing, now, 10 * 3600), "UTC+10",
        utc(2026, 12, 20, 4, 0), utc(2026, 12, 20, 6, 0), nil)
    -- Server on UTC-8, Sunday 3:30 PM server time = 23:30 UTC Sunday: in progress. The next one
    -- is a week later, 22:00 UTC Sunday 2026-12-27.
    local during = utc(2026, 12, 20, 23, 30)
    eq(Schedule.IsInProgress(fishing, during, PST), true, "in progress on UTC-8")
    eq(Schedule.Next(fishing, during, PST).start, utc(2026, 12, 27, 22, 0), "next on UTC-8")
    -- Server on UTC+10 at Saturday 20:30 UTC: the server's clock already reads Sunday 6:30 AM,
    -- so the tournament is that server Sunday at 2:00 PM = 04:00 UTC Sunday.
    eq(Schedule.Next(fishing, utc(2026, 12, 19, 20, 30), 10 * 3600).start, utc(2026, 12, 20, 4, 0),
        "server day ahead of the UTC day")
end)

test("server-time event with the same offset as Eastern", function()
    local now = utc(2026, 12, 14, 14, 0)
    -- Server on UTC-5: Sunday 2:00 PM + 5 h = 19:00 UTC Sunday, to 21:00 UTC.
    occurrenceIs(Schedule.Next(fishing, now, EST), "UTC-5",
        utc(2026, 12, 20, 19, 0), utc(2026, 12, 20, 21, 0), nil)
    -- That is seven hours before Sunday's raid (9 PM EST = 02:00 UTC Monday), as 2 PM is before
    -- 9 PM on the same clock.
    eq(Schedule.Next(raid, utc(2026, 12, 20, 12, 0)).start - utc(2026, 12, 20, 19, 0), 7 * 3600,
        "gap to the raid")
end)

test("server offset unknown: server events have no times", function()
    local now = utc(2026, 12, 14, 14, 0)
    eq(Schedule.Next(fishing, now, nil), nil, "next")
    eq(Schedule.Current(fishing, now, nil), nil, "current")
    eq(Schedule.IsInProgress(fishing, now, nil), false, "in progress")
    eq(Schedule.Occurrences(fishing, now, now + 86400, nil), nil, "occurrences")
    local week, unknown = Schedule.Week(events, now, nil)
    eq(#week, 3, "the three raids are still listed")
    eq(#unknown, 1, "one unknown event")
    eq(unknown[1], fishing, "the unknown event is the tournament")
    -- Eastern events never need the offset.
    eq(Schedule.Next(raid, now, nil).start, 1797386400, "raid without an offset")
end)

test("the single next event overall", function()
    -- From Monday morning the Tuesday raid comes first.
    local monday = utc(2026, 12, 14, 14, 0)
    local nextUp = Schedule.NextOverall(events, monday, EST)
    eq(nextUp.event, raid, "from Monday: the raid")
    eq(nextUp.start, 1797386400, "from Monday: start")
    -- Saturday 2026-12-19 noon EST = 17:00 UTC, server on UTC-5: the tournament (19:00 UTC
    -- Sunday) is before Sunday's raid (02:00 UTC Monday).
    local saturday = utc(2026, 12, 19, 17, 0)
    nextUp = Schedule.NextOverall(events, saturday, EST)
    eq(nextUp.event, fishing, "from Saturday: the tournament")
    eq(nextUp.start, utc(2026, 12, 20, 19, 0), "from Saturday: start")
    -- Without a server offset the tournament is skipped and the raid is next.
    nextUp = Schedule.NextOverall(events, saturday, nil)
    eq(nextUp.event, raid, "offset unknown: the raid")
    eq(nextUp.start, 1797818400, "offset unknown: start")
    -- During Sunday's tournament (3 PM EST = 20:00 UTC) the next event overall is the raid.
    nextUp = Schedule.NextOverall(events, utc(2026, 12, 20, 20, 0), EST)
    eq(nextUp.event, raid, "during the tournament: the raid")
end)

test("the coming seven days", function()
    -- From Monday 2026-12-14 14:00 UTC to Monday 2026-12-21 14:00 UTC, server on UTC-5.
    local now = utc(2026, 12, 14, 14, 0)
    local week, unknown = Schedule.Week(events, now, EST)
    eq(#unknown, 0, "no unknown events")
    eq(#week, 4, "entries")
    -- Tuesday raid 02:00 UTC Dec 16; Thursday raid 02:00 UTC Dec 18; tournament 19:00 UTC
    -- Dec 20; Sunday raid 02:00 UTC Dec 21.
    eq(week[1].event, raid, "1 is a raid")
    eq(week[1].start, 1797386400, "1 start")
    eq(week[2].event, raid, "2 is a raid")
    eq(week[2].start, 1797559200, "2 start")
    eq(week[3].event, fishing, "3 is the tournament")
    eq(week[3].start, utc(2026, 12, 20, 19, 0), "3 start")
    eq(week[4].event, raid, "4 is a raid")
    eq(week[4].start, 1797818400, "4 start")
    -- An hour into Tuesday's raid (03:00 UTC Dec 16) the list starts with the raid in progress.
    -- The window now ends at 03:00 UTC Dec 23, so next Tuesday's raid (02:00 UTC Dec 23) is
    -- inside it too: five entries.
    week = Schedule.Week(events, utc(2026, 12, 16, 3, 0), EST)
    eq(week[1].start, 1797386400, "raid in progress is listed first")
    eq(#week, 5, "entries during the raid")
    eq(week[5].start, 1797991200, "next Tuesday's raid")
    -- The window's end is exclusive: exactly 7 days before a raid starts, that raid is not listed.
    week = Schedule.Week({ raid }, 1797991200 - 7 * 86400)
    eq(week[#week].start, 1797818400, "raid starting exactly at now + 7 days is left out")
end)

test("server offset from a calendar reading", function()
    -- UTC 14:00:37 on 2026-12-14; the server's calendar says 09:00 the same day: 5 hours behind.
    eq(Schedule.OffsetFromCalendar(utc(2026, 12, 14, 14, 0, 37), 2026, 12, 14, 9, 0), -18000, "UTC-5")
    -- The calendar says 06:00: 8 hours behind.
    eq(Schedule.OffsetFromCalendar(utc(2026, 12, 14, 14, 0, 59), 2026, 12, 14, 6, 0), -28800, "UTC-8")
    -- UTC 03:10:05 on December 15; the calendar says 22:10 on December 14: still 5 hours behind.
    eq(Schedule.OffsetFromCalendar(utc(2026, 12, 15, 3, 10, 5), 2026, 12, 14, 22, 10), -18000,
        "UTC-5 across the date line")
    -- The calendar says 08:40 on December 15: 5 hours 30 minutes ahead.
    eq(Schedule.OffsetFromCalendar(utc(2026, 12, 15, 3, 10, 5), 2026, 12, 15, 8, 40), 19800, "UTC+5:30")
    -- The calendar reads UTC itself.
    eq(Schedule.OffsetFromCalendar(utc(2026, 12, 14, 14, 0, 30), 2026, 12, 14, 14, 0), 0, "UTC")
    -- A calendar that is a minute stale still rounds to the right quarter hour.
    eq(Schedule.OffsetFromCalendar(utc(2026, 12, 14, 14, 1, 20), 2026, 12, 14, 9, 0), -18000, "stale minute")
    -- Empty or zeroed readings mean "unknown".
    local now = utc(2026, 12, 14, 14, 0)
    eq(Schedule.OffsetFromCalendar(now, 0, 0, 0, 0, 0), nil, "all zero")
    eq(Schedule.OffsetFromCalendar(now, nil, nil, nil, nil, nil), nil, "all nil")
    eq(Schedule.OffsetFromCalendar(now, 2026, 12, 0, 9, 0), nil, "day zero")
    eq(Schedule.OffsetFromCalendar(now, 2026, 0, 14, 9, 0), nil, "month zero")
    eq(Schedule.OffsetFromCalendar(nil, 2026, 12, 14, 9, 0), nil, "no now")
    -- A reading a day and a half away from UTC is not a time zone.
    eq(Schedule.OffsetFromCalendar(now, 2026, 12, 16, 2, 0), nil, "36 hours ahead")
end)

-- Reminders ---------------------------------------------------------------------------------
--
-- Tuesday 2026-12-15's raid, used throughout (see "Monday 2026-12-14 09:00 Eastern" above):
--   start      9:00 PM EST = 02:00 UTC December 16 = 1797386400
--   formation  8:30 PM EST = 1797386400 - 1800 = 1797384600
--   early      8:00 PM EST, 30 minutes before formation = 1797384600 - 1800 = 1797382800
-- Sunday 2026-12-20's tournament with the server on UTC-5:
--   start      2:00 PM = 19:00 UTC. December 20 is day 20807 (20803 + 4, see anchors):
--              20807 * 86400 = 1797724800, plus 19 h = 68400 gives 1797793200
--   early      1:30 PM = 1797793200 - 1800 = 1797791400
local RAID_EARLY, RAID_FORMATION, RAID_START = 1797382800, 1797384600, 1797386400
local FISH_EARLY, FISH_START = 1797791400, 1797793200

-- Checks one reminder's key, instant and type.
local function reminderIs(reminder, label, key, at, kind)
    check(reminder ~= nil, label .. ": no reminder")
    if not reminder then
        return
    end
    eq(reminder.key, key, label .. " key")
    eq(reminder.at, at, label .. " instant")
    eq(reminder.type, kind, label .. " type")
end

test("reminders: the coming week from Monday morning", function()
    eq(utc(2026, 12, 20, 19, 0), FISH_START, "tournament start anchor")
    -- Monday 2026-12-14 14:00 UTC, server on UTC-5. Seven days ahead ends Monday December 21
    -- 14:00 UTC, so next Tuesday's raid is outside. In order:
    --   Tuesday's raid     early 1797382800, formation 1797384600
    --   Thursday's raid    start 1797559200: early 1797555600, formation 1797557400
    --   the tournament     early 1797791400, start 1797793200
    --   Sunday's raid      start 1797818400: early 1797814800, formation 1797816600
    local list = Reminders.Upcoming(events, utc(2026, 12, 14, 14, 0), EST, Reminders.DEFAULTS)
    eq(#list, 8, "reminders")
    reminderIs(list[1], "1", "raid:1797386400:early", 1797382800, "early")
    reminderIs(list[2], "2", "raid:1797386400:formation", 1797384600, "formation")
    reminderIs(list[3], "3", "raid:1797559200:early", 1797555600, "early")
    reminderIs(list[4], "4", "raid:1797559200:formation", 1797557400, "formation")
    -- The tournament is on the server's clock, so its keys carry its server-calendar date.
    reminderIs(list[5], "5", "fishing:2026-12-20:early", 1797791400, "early")
    reminderIs(list[6], "6", "fishing:2026-12-20:start", 1797793200, "start")
    reminderIs(list[7], "7", "raid:1797818400:early", 1797814800, "early")
    reminderIs(list[8], "8", "raid:1797818400:formation", 1797816600, "formation")
    eq(list[1].occurrence.start, RAID_START, "a reminder carries its occurrence")
    eq(list[1].event, raid, "a reminder carries its event")
    -- "Upcoming" is strictly after now: one second before an instant it is listed, at the
    -- instant it is not.
    eq(Reminders.Upcoming(events, RAID_EARLY - 1, EST, Reminders.DEFAULTS)[1].at, RAID_EARLY, "one second before")
    eq(Reminders.Upcoming(events, RAID_EARLY, EST, Reminders.DEFAULTS)[1].at, RAID_FORMATION, "at the instant")
    -- No settings table at all means everything is on.
    eq(#Reminders.Upcoming(events, utc(2026, 12, 14, 14, 0), EST, nil), 8, "no settings")
end)

test("reminders: either side of the March clock change", function()
    -- Thursday 2027-03-11 09:00 EST = 14:00 UTC. That night's raid is on standard time: start
    -- 1804816800 (02:00 UTC March 12), formation 8:30 PM EST = 01:30 UTC = 1804815000, early
    -- 8:00 PM EST = 01:00 UTC = 1804813200.
    local list = Reminders.Upcoming({ raid }, utc(2027, 3, 11, 14, 0), nil, Reminders.DEFAULTS)
    eq(#list, 6, "reminders")
    reminderIs(list[1], "Thursday early", "raid:1804816800:early", 1804813200, "early")
    reminderIs(list[2], "Thursday formation", "raid:1804816800:formation", 1804815000, "formation")
    eq(list[1].at, utc(2027, 3, 12, 1, 0), "Thursday early is 8 PM EST")
    -- Sunday March 14's raid is on daylight time: start 1805072400 (01:00 UTC March 15),
    -- formation 8:30 PM EDT = 00:30 UTC = 1805070600, early 8:00 PM EDT = 00:00 UTC March 15 =
    -- 1805068800 (20892 * 86400, see anchors).
    reminderIs(list[3], "Sunday early", "raid:1805072400:early", 1805068800, "early")
    reminderIs(list[4], "Sunday formation", "raid:1805072400:formation", 1805070600, "formation")
    eq(list[3].at, utc(2027, 3, 15, 0, 0), "Sunday early is 8 PM EDT")
    -- Asked an hour before the change (1:00 AM EST Sunday = 06:00 UTC), Sunday's reminders are
    -- already on daylight time.
    list = Reminders.Upcoming({ raid }, utc(2027, 3, 14, 6, 0), nil, Reminders.DEFAULTS)
    eq(list[1].at, 1805068800, "from before the change: early")
    eq(list[2].at, 1805070600, "from before the change: formation")
end)

test("reminders: either side of the November clock change", function()
    -- Thursday 2027-11-04 09:00 EDT = 13:00 UTC. That night's raid is on daylight time: start
    -- 1825376400 (01:00 UTC November 5), formation 00:30 UTC = 1825374600, early 8:00 PM EDT =
    -- 00:00 UTC November 5 = 1825372800.
    local list = Reminders.Upcoming({ raid }, utc(2027, 11, 4, 13, 0), nil, Reminders.DEFAULTS)
    eq(#list, 6, "reminders")
    reminderIs(list[1], "Thursday early", "raid:1825376400:early", 1825372800, "early")
    reminderIs(list[2], "Thursday formation", "raid:1825376400:formation", 1825374600, "formation")
    eq(list[1].at, utc(2027, 11, 5, 0, 0), "Thursday early is 8 PM EDT")
    -- Sunday November 7's raid is on standard time: start 1825639200 (02:00 UTC November 8),
    -- formation 01:30 UTC = 1825637400, early 8:00 PM EST = 01:00 UTC = 1825635600.
    reminderIs(list[3], "Sunday early", "raid:1825639200:early", 1825635600, "early")
    reminderIs(list[4], "Sunday formation", "raid:1825639200:formation", 1825637400, "formation")
    eq(list[3].at, utc(2027, 11, 8, 1, 0), "Sunday early is 8 PM EST")
    -- Asked an hour before the change (1:00 AM EDT Sunday = 05:00 UTC).
    list = Reminders.Upcoming({ raid }, utc(2027, 11, 7, 5, 0), nil, Reminders.DEFAULTS)
    eq(list[1].at, 1825635600, "from before the change: early")
end)

test("reminders: each switch turns its reminders off", function()
    local now = utc(2026, 12, 14, 14, 0)
    local function count(settings)
        local raids, others = 0, 0
        for _, reminder in ipairs(Reminders.Upcoming(events, now, EST, settings)) do
            if reminder.event == raid then
                raids = raids + 1
            else
                others = others + 1
            end
        end
        return raids, others
    end
    local raids, others = count({ enabled = true, raid = true, fishing = true })
    eq(raids, 6, "all on: raid reminders")
    eq(others, 2, "all on: tournament reminders")
    raids, others = count({ enabled = false, raid = true, fishing = true })
    eq(raids + others, 0, "master switch off")
    raids, others = count({ enabled = true, raid = false, fishing = true })
    eq(raids, 0, "raid switch off: raid reminders")
    eq(others, 2, "raid switch off: tournament reminders")
    raids, others = count({ enabled = true, raid = true, fishing = false })
    eq(raids, 6, "fishing switch off: raid reminders")
    eq(others, 0, "fishing switch off: tournament reminders")
    -- The sound and guild switches belong to the game layer and change nothing here.
    raids, others = count({ enabled = true, raid = true, fishing = true, sound = false, guildOnly = false })
    eq(raids + others, 8, "sound and guild switches")
    -- The switches apply to what is due as well.
    eq(#Reminders.Due(events, RAID_EARLY + 10, RAID_EARLY - 20, {}, EST, { enabled = false }), 0, "due: master off")
    eq(#Reminders.Due(events, RAID_EARLY + 10, RAID_EARLY - 20, {}, EST, { raid = false }), 0, "due: raids off")
    eq(#Reminders.Due(events, FISH_EARLY + 10, FISH_EARLY - 20, {}, EST, { fishing = false }), 0, "due: fishing off")
end)

test("reminders: server offset unknown gives no server-time reminders", function()
    local now = utc(2026, 12, 14, 14, 0)
    local list = Reminders.Upcoming(events, now, nil, Reminders.DEFAULTS)
    eq(#list, 6, "only the raids' reminders")
    for _, reminder in ipairs(list) do
        eq(reminder.event, raid, "reminder " .. reminder.key)
    end
    eq(#Reminders.Upcoming({ fishing }, now, nil, Reminders.DEFAULTS), 0, "the tournament alone")
    -- Nothing is due either, live or as a catch-up, at instants that would be right on UTC-5.
    eq(#Reminders.Due({ fishing }, FISH_EARLY + 10, FISH_EARLY - 20, {}, nil, Reminders.DEFAULTS), 0, "live")
    eq(#Reminders.Due({ fishing }, FISH_EARLY + 600, nil, {}, nil, Reminders.DEFAULTS), 0, "catch-up")
    -- A different offset moves the instants with it: on UTC-8 the start is 22:00 UTC.
    list = Reminders.Upcoming({ fishing }, now, PST, Reminders.DEFAULTS)
    eq(list[2].at, utc(2026, 12, 20, 22, 0), "start on UTC-8")
    eq(list[1].at, utc(2026, 12, 20, 21, 30), "early on UTC-8")
end)

test("reminders: keys are stable across calls", function()
    -- The same occurrence gets the same keys whenever it is asked about.
    local monday = Reminders.Upcoming(events, utc(2026, 12, 14, 14, 0), EST, Reminders.DEFAULTS)
    local again = Reminders.Upcoming(events, utc(2026, 12, 14, 14, 0), EST, Reminders.DEFAULTS)
    eq(#again, #monday, "same length")
    for index, reminder in ipairs(monday) do
        eq(again[index].key, reminder.key, "repeat call, reminder " .. index)
    end
    -- Tuesday 7:59:59 PM EST, a day and a half later: the first two are still Tuesday's raid.
    local tuesday = Reminders.Upcoming(events, RAID_EARLY - 1, EST, Reminders.DEFAULTS)
    eq(tuesday[1].key, "raid:1797386400:early", "early key, asked later")
    eq(tuesday[2].key, "raid:1797386400:formation", "formation key, asked later")
    -- What is due carries the same keys as what was upcoming.
    local due = Reminders.Due(events, RAID_EARLY + 10, RAID_EARLY - 20, {}, EST, Reminders.DEFAULTS)
    eq(due[1].keys[1], "raid:1797386400:early", "due key")
    -- Every key in a week is different.
    local seen = {}
    for _, reminder in ipairs(monday) do
        check(not seen[reminder.key], "duplicate key " .. reminder.key)
        seen[reminder.key] = true
    end
end)

test("reminders: a server-time key does not depend on the measured offset", function()
    local monday = utc(2026, 12, 14, 14, 0)
    -- The tournament is on Sunday 2026-12-20 of the server's calendar whatever the offset is.
    -- UTC-5: early 18:30 UTC, start 19:00 UTC. UTC-6: 19:30 and 20:00 UTC. UTC-8: 21:30 and 22:00.
    local offsets = { EST, -6 * 3600, PST }
    local earlyAt = { utc(2026, 12, 20, 18, 30), utc(2026, 12, 20, 19, 30), utc(2026, 12, 20, 21, 30) }
    for index, offset in ipairs(offsets) do
        local list = Reminders.Upcoming({ fishing }, monday, offset, Reminders.DEFAULTS)
        reminderIs(list[1], "early, offset " .. index, "fishing:2026-12-20:early", earlyAt[index], "early")
        reminderIs(list[2], "start, offset " .. index, "fishing:2026-12-20:start", earlyAt[index] + 1800, "start")
    end
    -- Server on UTC+14: Sunday 2:00 PM is 00:00 UTC Sunday, so the early reminder falls at 23:30
    -- UTC on Saturday December 19. The key still carries the server's date, December 20.
    local list = Reminders.Upcoming({ fishing }, monday, 14 * 3600, Reminders.DEFAULTS)
    reminderIs(list[1], "UTC+14 early", "fishing:2026-12-20:early", utc(2026, 12, 19, 23, 30), "early")
    reminderIs(list[2], "UTC+14 start", "fishing:2026-12-20:start", utc(2026, 12, 20, 0, 0), "start")
    -- The early reminder is shown with the offset measured as UTC-5 (1:30 PM = 18:30 UTC). The
    -- offset is then measured as UTC-6, which moves 1:30 PM to 19:30 UTC. The check that passes
    -- that instant (19:30:10 UTC, previous check 19:29:40) must stay silent.
    local later = FISH_EARLY + 3600
    local due = Reminders.Due({ fishing }, FISH_EARLY + 10, FISH_EARLY - 20, {}, EST, Reminders.DEFAULTS)
    eq(#due, 1, "shown on UTC-5")
    local shown = { [due[1].keys[1]] = due[1].occurrence.start }
    eq(#Reminders.Due({ fishing }, later + 10, later - 20, shown, -6 * 3600, Reminders.DEFAULTS), 0,
        "no repeat after the offset changes")
    -- Nor as a catch-up after a relog, still before the start on UTC-6 (20:00 UTC).
    eq(#Reminders.Due({ fishing }, later + 600, nil, shown, -6 * 3600, Reminders.DEFAULTS), 0,
        "no catch-up repeat after the offset changes")
    -- Without the shown key that same check does fire, so the silence above comes from the key.
    eq(#Reminders.Due({ fishing }, later + 10, later - 20, {}, -6 * 3600, Reminders.DEFAULTS), 1,
        "fires when not shown")
    -- Next week's tournament has its own date: Sunday 2026-12-27.
    list = Reminders.Upcoming({ fishing }, utc(2026, 12, 21, 14, 0), EST, Reminders.DEFAULTS)
    eq(list[1].key, "fishing:2026-12-27:early", "the following week")
    -- Eastern-time events keep the UTC start in their key.
    eq(Reminders.Upcoming({ raid }, monday, PST, Reminders.DEFAULTS)[1].key, "raid:1797386400:early", "raid key")
end)

test("reminders: a live tick fires each reminder once", function()
    local settings = Reminders.DEFAULTS
    local shown = {}
    -- Checks every 30 seconds. 7:59:40 PM: nothing yet.
    eq(#Reminders.Due(events, RAID_EARLY - 20, RAID_EARLY - 50, shown, EST, settings), 0, "before the instant")
    -- 8:00:10 PM, previous check 7:59:40 PM: the early reminder, live.
    local due = Reminders.Due(events, RAID_EARLY + 10, RAID_EARLY - 20, shown, EST, settings)
    eq(#due, 1, "items at 8:00:10")
    eq(due[1].reminder.type, "early", "type")
    eq(due[1].catchUp, false, "live, not a catch-up")
    eq(#due[1].keys, 1, "one key")
    eq(due[1].occurrence.start, RAID_START, "occurrence")
    -- 29 minutes 50 seconds to formation reads as 30 minutes.
    eq(Reminders.Text(due[1].occurrence, RAID_EARLY + 10), "Raid forms up in 30 minutes.", "text")
    -- Once recorded as shown, the next check is silent, and so is a /reload (no previous check).
    shown[due[1].keys[1]] = due[1].occurrence.start
    eq(#Reminders.Due(events, RAID_EARLY + 40, RAID_EARLY + 10, shown, EST, settings), 0, "next tick")
    eq(#Reminders.Due(events, RAID_EARLY + 40, nil, shown, EST, settings), 0, "after a reload")
    -- 8:30:05 PM: the formation reminder, live.
    due = Reminders.Due(events, RAID_FORMATION + 5, RAID_FORMATION - 25, shown, EST, settings)
    eq(#due, 1, "items at 8:30:05")
    eq(due[1].reminder.type, "formation", "type at formation")
    eq(due[1].catchUp, false, "live at formation")
    eq(due[1].keys[1], "raid:1797386400:formation", "formation key")
    eq(Reminders.Text(due[1].occurrence, RAID_FORMATION + 5), "Raid is forming up now. It starts in 30 minutes.",
        "text at formation")
    -- Exactly at the instant counts as due.
    eq(#Reminders.Due(events, RAID_EARLY, RAID_EARLY - 30, {}, EST, settings), 1, "exactly at the instant")
end)

test("reminders: catch-up after a late login, nothing after the start", function()
    local settings = Reminders.DEFAULTS
    -- Logging in at 8:10 PM (no previous check): the early reminder was missed. One catch-up.
    local due = Reminders.Due(events, RAID_EARLY + 600, nil, {}, EST, settings)
    eq(#due, 1, "items at 8:10")
    eq(due[1].catchUp, true, "a catch-up")
    eq(due[1].reminder.type, "early", "latest missed reminder at 8:10")
    eq(#due[1].keys, 1, "keys at 8:10")
    eq(Reminders.Text(due[1].occurrence, RAID_EARLY + 600), "Raid forms up in 20 minutes.", "text at 8:10")
    -- Logging in at 8:45 PM: both were missed. Still one message, covering both keys.
    due = Reminders.Due(events, RAID_FORMATION + 900, nil, {}, EST, settings)
    eq(#due, 1, "items at 8:45")
    eq(due[1].catchUp, true, "a catch-up at 8:45")
    eq(due[1].reminder.type, "formation", "latest missed reminder at 8:45")
    eq(#due[1].keys, 2, "keys at 8:45")
    eq(due[1].keys[1], "raid:1797386400:early", "first key")
    eq(due[1].keys[2], "raid:1797386400:formation", "second key")
    eq(Reminders.Text(due[1].occurrence, RAID_FORMATION + 900), "Raid is forming up now. It starts in 15 minutes.",
        "text at 8:45")
    -- With both recorded, logging in again at 8:50 PM shows nothing.
    local shown = { [due[1].keys[1]] = RAID_START, [due[1].keys[2]] = RAID_START }
    eq(#Reminders.Due(events, RAID_FORMATION + 1200, nil, shown, EST, settings), 0, "relog at 8:50")
    -- One second before the start is still a catch-up; at the start and after it, nothing.
    eq(#Reminders.Due(events, RAID_START - 1, nil, {}, EST, settings), 1, "8:59:59")
    eq(Reminders.Text(due[1].occurrence, RAID_START - 1), "Raid is forming up now. It starts in 1 minute.",
        "text at 8:59:59")
    eq(#Reminders.Due(events, RAID_START, nil, {}, EST, settings), 0, "login at the start")
    eq(#Reminders.Due(events, RAID_START + 60, nil, {}, EST, settings), 0, "login a minute in")
    -- A PC that slept from 7:00 PM to 8:10 PM: the gap is over 90 seconds, so it is a catch-up.
    due = Reminders.Due(events, RAID_EARLY + 600, RAID_EARLY - 3600, {}, EST, settings)
    eq(#due, 1, "after sleeping")
    eq(due[1].catchUp, true, "sleep counts as a catch-up")
    -- A PC that slept from 7:58 PM until five seconds after the start: nothing.
    eq(#Reminders.Due(events, RAID_START + 5, RAID_EARLY - 120, {}, EST, settings), 0, "slept past the start")
    -- Checks were running but nothing was shown or recorded (the guild name arrived late): the
    -- passed reminder is caught up on the next check.
    due = Reminders.Due(events, RAID_EARLY + 130, RAID_EARLY + 100, {}, EST, settings)
    eq(#due, 1, "late guild data")
    eq(due[1].catchUp, true, "late guild data is a catch-up")
end)

test("reminders: the tournament's start reminder", function()
    local settings = Reminders.DEFAULTS
    local shown = { ["fishing:2026-12-20:early"] = FISH_START }
    -- The check five seconds after 2:00 PM server time (previous check 25 seconds before it)
    -- still fires the start reminder, although the event has begun.
    local due = Reminders.Due(events, FISH_START + 5, FISH_START - 25, shown, EST, settings)
    eq(#due, 1, "items")
    eq(due[1].reminder.type, "start", "type")
    eq(due[1].catchUp, false, "live")
    eq(due[1].keys[1], "fishing:2026-12-20:start", "key")
    eq(Reminders.Text(due[1].occurrence, FISH_START + 5), "Fishing is starting now.", "text")
    -- Logging in five seconds after the start shows nothing.
    eq(#Reminders.Due(events, FISH_START + 5, nil, {}, EST, settings), 0, "login after the start")
    -- Logging in at 1:40 PM: a catch-up with 20 minutes left.
    due = Reminders.Due(events, FISH_EARLY + 600, nil, {}, EST, settings)
    eq(#due, 1, "items at 1:40")
    eq(due[1].catchUp, true, "catch-up at 1:40")
    eq(Reminders.Text(due[1].occurrence, FISH_EARLY + 600), "Fishing starts in 20 minutes.", "text at 1:40")
    -- The live early reminder, ten seconds late.
    eq(Reminders.Text(due[1].occurrence, FISH_EARLY + 10), "Fishing starts in 30 minutes.", "early text")
end)

test("reminders: old shown keys are pruned", function()
    -- Keys map to their occurrence's start and are kept for two days after it.
    local now = utc(2026, 12, 18, 3, 0)
    local shown = {
        old = now - 3 * 86400,
        edge = now - 2 * 86400, -- exactly two days: kept
        recent = now - 86400,
        future = now + 3600,
        broken = "yes",
    }
    Reminders.Prune(shown, now)
    eq(shown.old, nil, "three days old")
    eq(shown.edge, now - 2 * 86400, "exactly two days old")
    eq(shown.recent, now - 86400, "one day old")
    eq(shown.future, now + 3600, "not started yet")
    eq(shown.broken, nil, "not a number")
end)

test("reminders: settings defaults are merged into saved data", function()
    -- Milestone 2 saved no settings at all: every one gets its default.
    local settings = Reminders.ApplyDefaults({})
    for _, key in ipairs({ "enabled", "raid", "fishing", "sound", "guildOnly" }) do
        eq(settings[key], true, "default " .. key)
    end
    -- Saved choices are kept, a damaged value is replaced, and other keys are left alone.
    settings = Reminders.ApplyDefaults({ sound = false, guildOnly = false, raid = "yes", other = 5 })
    eq(settings.sound, false, "saved sound")
    eq(settings.guildOnly, false, "saved guildOnly")
    eq(settings.raid, true, "damaged raid")
    eq(settings.enabled, true, "missing enabled")
    eq(settings.fishing, true, "missing fishing")
    eq(settings.other, 5, "unrelated key")
end)

test("Data.lua: every entry has two reminders per occurrence", function()
    -- Whatever the times are: from Monday 2026-12-14 14:00 UTC with the server on UTC-5, each
    -- entry's next occurrence has an early reminder and one at formation or at the start.
    for index, event in ipairs(ns.Data.schedule) do
        local label = "entry " .. index
        local nextUp = Schedule.Next(event, 1797256800, EST)
        local list = Reminders.Upcoming({ event }, 1797256800, EST, Reminders.DEFAULTS)
        check(#list >= 2 and #list % 2 == 0, label .. ": reminders come in pairs")
        local anchor = nextUp.formation or nextUp.start
        eq(list[1].at, anchor - 1800, label .. " early")
        eq(list[2].at, anchor, label .. " main")
        eq(list[2].type, nextUp.formation and "formation" or "start", label .. " main type")
        -- Each entry must answer to a switch that exists.
        local switch = event.kind == "raid" and "raid" or event.id
        check(Reminders.DEFAULTS[switch] ~= nil, label .. ": no setting named " .. switch)
    end
end)

test("Data.lua: the schedule entries are well formed", function()
    local schedule = ns.Data and ns.Data.schedule
    check(type(schedule) == "table" and #schedule > 0, "ns.Data.schedule is missing or empty")
    local seen = {}
    for index, event in ipairs(schedule or {}) do
        local label = "entry " .. index
        check(type(event.id) == "string" and event.id ~= "", label .. ": id")
        check(not seen[event.id], label .. ": duplicate id")
        seen[event.id] = true
        check(type(event.name) == "string" and event.name ~= "", label .. ": name")
        check(event.kind == "raid" or event.kind == "event", label .. ": kind")
        check(event.basis == "eastern" or event.basis == "server", label .. ": basis")
        check(type(event.weekdays) == "table" and #event.weekdays > 0, label .. ": weekdays")
        for _, weekday in ipairs(type(event.weekdays) == "table" and event.weekdays or {}) do
            check(type(weekday) == "number" and weekday >= 1 and weekday <= 7 and weekday % 1 == 0,
                label .. ": weekday value")
        end
        check(type(event.hour) == "number" and event.hour >= 0 and event.hour <= 23 and event.hour % 1 == 0,
            label .. ": hour")
        check(type(event.minute) == "number" and event.minute >= 0 and event.minute <= 59
            and event.minute % 1 == 0, label .. ": minute")
        check(type(event.duration) == "number" and event.duration > 0, label .. ": duration")
        check(event.formation == nil or (type(event.formation) == "number" and event.formation > 0),
            label .. ": formation")
        check(event.note == nil or type(event.note) == "string", label .. ": note")
        -- Whatever the times are, the logic must be able to place the entry (server on UTC-5).
        local nextUp = Schedule.Next(event, 1797256800, EST)
        check(nextUp ~= nil and nextUp.start > 1797256800 and nextUp.finish > nextUp.start,
            label .. ": has a next occurrence")
    end
end)

print(("%d tests, %d failed checks"):format(tests, failures))
os.exit(failures == 0 and 0 or 1)
