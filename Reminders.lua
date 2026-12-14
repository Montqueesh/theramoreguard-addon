-- Reminder logic. Pure Lua 5.1, like Schedule.lua: nothing in this file reads a clock, calls the
-- game or touches saved data. Every function takes "now" as a UTC epoch. tests/run.lua runs it
-- outside the game.
--
-- Conventions
--   * Each occurrence of an event has two reminders: "early", 30 minutes before the group forms up
--     (or before the start, for an event with no formation time), and one at that moment itself,
--     "formation" or "start".
--   * A reminder is a table { key = <string>, at = <UTC>, type = <string>, occurrence = <as in
--     Schedule.lua>, event = <Data entry> }.
--   * The key is the same on every call for the same occurrence, so it records that a reminder
--     was shown. For an Eastern-time event it is "<event id>:<occurrence start, UTC>:<type>". A
--     server-time event's start depends on the measured server offset, so its key uses the
--     occurrence's date on the server calendar instead, "<event id>:<YYYY-MM-DD>:<type>": a change
--     in the measured offset moves the instant but cannot make a shown reminder repeat.
--   * Settings are the table in DEFAULTS. A missing key counts as on; only `false` turns
--     something off.
--   * A server-time event with an unknown (nil) server offset has no reminders, never guessed ones.
local _, ns = ...

local Schedule = ns.Schedule

local Reminders = {}
ns.Reminders = Reminders

local ceil = math.ceil

local DAY = 86400
local LEAD = 30 * 60 -- the early reminder comes this long before formation (or the start)
local MAX_GAP = 90 -- checks further apart than this are treated as a fresh start, not a live tick
local KEEP_SHOWN = 2 * DAY -- shown keys are forgotten this long after the occurrence's start

Reminders.DEFAULTS = {
    enabled = true, -- master switch
    raid = true, -- events of kind "raid"
    fishing = true, -- the event with id "fishing"
    sound = true,
    guildOnly = true,
}

-- Fills in every missing or non-boolean setting with its default, in place. Other keys are kept.
function Reminders.ApplyDefaults(settings)
    for key, default in pairs(Reminders.DEFAULTS) do
        if type(settings[key]) ~= "boolean" then
            settings[key] = default
        end
    end
    return settings
end

-- Raids share one switch; any other event is switched by its own id.
local function IsEnabled(event, settings)
    if not settings then
        return true
    end
    local switch = event.kind == "raid" and "raid" or event.id
    return settings[switch] ~= false
end

-- The part of a key that names the occurrence. Never built from the measured server offset.
local function OccurrenceId(occurrence)
    if occurrence.event.basis == "server" then
        return ("%04d-%02d-%02d"):format(Schedule.CivilFromDays(occurrence.day))
    end
    -- "%.0f", not "%d": Lua 5.1 formats "%d" through a C long, which is 32 bits on Windows.
    return ("%.0f"):format(occurrence.start)
end

local function MakeReminder(occurrence, kind, at)
    return {
        key = ("%s:%s:%s"):format(occurrence.event.id, OccurrenceId(occurrence), kind),
        at = at,
        type = kind,
        occurrence = occurrence,
        event = occurrence.event,
    }
end

local function ByTime(a, b)
    if a.at ~= b.at then
        return a.at < b.at
    end
    return a.key < b.key
end

-- Every reminder with from < at <= to, earliest first.
local function Collect(events, from, to, serverOffset, settings)
    local list = {}
    if settings and settings.enabled == false then
        return list
    end
    for _, event in ipairs(events) do
        if IsEnabled(event, settings) then
            -- A reminder comes at most `lead` seconds before its occurrence starts.
            local lead = (event.formation or 0) * 60 + LEAD
            local occurrences = Schedule.Occurrences(event, from, to + lead + 1, serverOffset)
            for _, occurrence in ipairs(occurrences or {}) do
                local anchor = occurrence.formation or occurrence.start
                local early = MakeReminder(occurrence, "early", anchor - LEAD)
                local main = MakeReminder(occurrence, occurrence.formation and "formation" or "start", anchor)
                if early.at > from and early.at <= to then
                    list[#list + 1] = early
                end
                if main.at > from and main.at <= to then
                    list[#list + 1] = main
                end
            end
        end
    end
    table.sort(list, ByTime)
    return list
end

-- The reminders still to come: every one with now < at <= now + 7 days, earliest first.
function Reminders.Upcoming(events, now, serverOffset, settings)
    return Collect(events, now, now + 7 * DAY, serverOffset, settings)
end

-- What to show at `now`. `lastCheck` is the time of the previous check in this session (nil for
-- the first one) and `shown` maps the keys already shown to anything non-nil.
--
-- A reminder that has not been shown and whose instant has passed is
--   * live      when the previous check was at most 90 seconds ago and before the instant: shown
--               as it happens, even if that is a few seconds after the event's start;
--   * catch-up  otherwise, as long as the event has not started (logging in late, a PC that
--               slept, a setting or the guild check turning on late): shown with the time left;
--   * skipped   once the event has started.
-- The result has one item per occurrence, so two missed reminders make one message:
--   { occurrence = ..., event = ..., reminder = <the latest one due>, catchUp = <boolean>,
--     keys = { <every key the message covers> } }
-- The caller shows each item and records its keys as shown.
function Reminders.Due(events, now, lastCheck, shown, serverOffset, settings)
    local ticking = lastCheck ~= nil and now - lastCheck <= MAX_GAP
    local items, byOccurrence = {}, {}
    -- Catch-up ends at the start, and no reminder is more than a few hours before it.
    for _, reminder in ipairs(Collect(events, now - DAY, now, serverOffset, settings)) do
        if not (shown and shown[reminder.key]) then
            local live = ticking and reminder.at > lastCheck
            if live or now < reminder.occurrence.start then
                local id = reminder.event.id .. ":" .. OccurrenceId(reminder.occurrence)
                local item = byOccurrence[id]
                if not item then
                    item = { occurrence = reminder.occurrence, event = reminder.event, keys = {} }
                    byOccurrence[id] = item
                    items[#items + 1] = item
                end
                -- Reminders arrive earliest first, so the last one seen is the latest.
                item.reminder = reminder
                item.catchUp = not live
                item.keys[#item.keys + 1] = reminder.key
            end
        end
    end
    return items
end

-- Removes the keys of occurrences that started more than two days ago, in place. `shown` maps
-- each key to its occurrence's start (UTC); anything that is not a number is removed too.
function Reminders.Prune(shown, now)
    for key, start in pairs(shown) do
        if type(start) ~= "number" or start < now - KEEP_SHOWN then
            shown[key] = nil
        end
    end
    return shown
end

local function Minutes(seconds)
    local minutes = ceil(seconds / 60)
    if minutes <= 1 then
        return "1 minute"
    end
    return ("%d minutes"):format(minutes)
end

-- The message for one occurrence at `now`, the same for a live reminder and a catch-up. Time left
-- is rounded up to the minute, so a reminder that fires a few seconds late still says 30 minutes.
function Reminders.Text(occurrence, now)
    local name = occurrence.event.name
    local anchor = occurrence.formation or occurrence.start
    if now < anchor then
        return ("%s %s in %s."):format(name, occurrence.formation and "forms up" or "starts", Minutes(anchor - now))
    elseif now < occurrence.start then
        return ("%s is forming up now. It starts in %s."):format(name, Minutes(occurrence.start - now))
    end
    return ("%s is starting now."):format(name)
end
