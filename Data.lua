-- Static guild data. Pure data: no game API calls and no logic, so a schedule change is an edit
-- to this file alone. tests/run.lua loads it outside the game.
local _, ns = ...

ns.Data = {}

-- One entry per recurring event.
--   id         unique key
--   name       shown in the window
--   kind       "raid" or "event"
--   basis      which clock the times below are on:
--              "eastern" = US Eastern wall-clock time (daylight saving handled in Schedule.lua)
--              "server"  = the game server's clock (the game layer measures its UTC offset)
--   weekdays   days it runs on, on the basis clock: 1 = Sunday, 2 = Monday ... 7 = Saturday
--   hour       start hour, 0-23
--   minute     start minute, 0-59
--   duration   length in minutes
--   formation  optional: minutes before the start when the group forms up
--   note       optional: one line of detail
ns.Data.schedule = {
    {
        id = "raid",
        name = "Guild raid",
        kind = "raid",
        basis = "eastern",
        weekdays = { 1, 3, 5 }, -- Sunday, Tuesday, Thursday
        hour = 21,
        minute = 0,
        duration = 180, -- 9:00 PM to 12:00 AM
        formation = 30, -- 8:30 PM
    },
    {
        id = "fishing",
        name = "Stranglethorn Fishing Extravaganza",
        kind = "event",
        basis = "server",
        weekdays = { 1 }, -- Sunday
        hour = 14,
        minute = 0,
        duration = 120,
        note = "STV. Winners are usually crowned in the first half hour",
    },
}
