# Theramore Guard

A World of Warcraft addon for the guild <The Theramore Guard> on WoW Forever. Guild website: https://www.theramoreguard.com

**Status:** early. The addon shows the guild's schedule with a countdown to the next event and reminds you before raids and the fishing tournament; loot rules, ranks and links come later.

## Using it

| Command | What it does |
| --- | --- |
| `/tg` | Opens or closes the schedule window |
| `/tg options` | Opens the settings page |
| `/tg test` | Shows a sample reminder |
| `/tg version` | Prints the addon version and the client's interface number |
| `/tg reset` | Puts the window back at its default position |

The window shows the next event, its start in your local time, a countdown, the formation time for raids, and the coming week. While an event is running it says so and counts down to the end. Times follow your game clock's 12 or 24 hour setting. Drag the window to move it; Escape closes it.

The addon also sits in the addon menu by the minimap: left-click opens or closes the window, right-click opens the settings.

### Reminders

- Raids: 30 minutes before the group forms up, and again when it forms up.
- Fishing tournament: 30 minutes before it starts, and again when it starts.

A reminder is a line in your chat frame, a message in the middle of the screen and a sound. Only you see and hear it: the addon sends no chat messages and no addon messages. Each reminder shows once per account, also after a `/reload` or a relog. If you log in after a reminder but before the event starts, you get one message with the time left; after the start, nothing.

The settings page (Options > AddOns > Theramore Guard, or `/tg options`) has five switches, all on at first: reminders as a whole, raid reminders, fishing tournament reminders, the sound, and "Guild characters only", which keeps reminders to characters in <The Theramore Guard>.

There is no packaged release yet. To run it from source, see "Developing" below.

## Technical notes

- WoW Forever only: `## Interface: 16001`, and `Core.lua` does nothing unless `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`.
- Forever uses the modern (Mainline) API, not the Classic one. Check on https://warcraft.wiki.gg that a function is available on Forever before using it.
- Lua 5.1, no external libraries.
- Saved data lives in `TheramoreGuardDB`: `window` (position), `settings` and `shown` (reminders already shown). Never key it by realm: `GetRealmName()` returns an empty string on Forever. Defaults are merged in on load, so data saved by an older version keeps working.
- `Data.lua`, `Schedule.lua` and `Reminders.lua` are pure Lua: they call no game function and read no clock, so the unit tests run them outside the game. Keep them that way.
- Each scheduled event has a time basis. `"eastern"` events are in US Eastern wall-clock time, converted with the US daylight-saving rules. `"server"` events are on the game server's clock; the addon measures that clock's UTC offset (`C_DateAndTime.GetCurrentCalendarTime()` against `GetServerTime()`, rounded to 15 minutes) each time the window opens and on every reminder check. If it can't, the window shows "server time unknown" and those events give no reminders.
- An event is in progress from its start up to, but not including, its end.
- Reminders are never scheduled as long timers. `Notify.lua` checks every 30 seconds and asks `Reminders.Due` what is due at `GetServerTime()`, so a sleeping PC or a long session can't drift. Each reminder has a key that is saved once shown: `<event id>:<start, UTC>:<type>` for Eastern-time events and `<event id>:<date on the server calendar>:<type>` for server-time events, so a change in the measured server offset can't make a reminder repeat. Keys are dropped two days after the event.
- The guild check compares `GetGuildInfo("player")` with the exact in-game name "The Theramore Guard" (the TOC title has no "The"). Guild data is often not loaded at login: until it is, nothing is shown or recorded, and `PLAYER_GUILD_UPDATE` and `GUILD_ROSTER_UPDATE` trigger another check.
- Raids share the `raid` setting; any other event is switched by a setting named after its `id`, so a new non-raid event in `Data.lua` needs a key in `Reminders.DEFAULTS` and a row in `Options.lua` (the tests check the key).

## Changing the schedule

Edit `Data.lua`; the comment at the top of the list explains each field. Weekdays are numbered from 1 (Sunday) to 7 (Saturday), on the event's own clock. No other file needs to change. Run the tests afterwards: they check that every entry is well formed.

## Files

| File | Purpose |
| --- | --- |
| `TheramoreGuard.toc` | Addon metadata and load order |
| `Data.lua` | Static guild data: the schedule |
| `Schedule.lua` | Time logic: next occurrence, in progress, the coming week |
| `Reminders.lua` | Reminder logic: which reminders are coming, which are due, their text, settings defaults |
| `Core.lua` | Saved variables, the server clock offset, `/tg`, the addon menu entry |
| `Window.lua` | The schedule window and time display |
| `Notify.lua` | Reminder delivery: the 30-second check, the guild check, chat line, on-screen message and sound |
| `Options.lua` | The settings page |
| `tests/run.lua` | Unit tests for `Schedule.lua`, `Reminders.lua` and `Data.lua` (not packaged) |
| `.pkgmeta` | Packaging settings for the release workflow |
| `.luacheckrc` | Lint settings |
| `.github/workflows/ci.yml` | Runs luacheck and the unit tests on pull requests |
| `.github/workflows/release.yml` | Packages a release when a `v*` tag is pushed |

## Developing

The addon's folder in the game must be named `TheramoreGuard`, matching the TOC file. Link a clone into the Forever AddOns folder with a directory junction (Windows, Command Prompt):

```
mklink /J "<WoW install>\_forever_\Interface\AddOns\TheramoreGuard" "<path to this repo>"
```

Restart the game once so it finds the new addon; after that, `/reload` picks up Lua changes. A change to the TOC file needs a restart. Run from source, `/tg version` reports the version as `dev`, because the packager fills in the real version only when it builds a release.

Lint and run the unit tests before opening a pull request. The tests need only Lua 5.1 and exit non-zero on a failure:

```
luacheck .
lua5.1 tests/run.lua
```

`main` changes only through pull requests, and both checks (`luacheck` and `tests`) must pass before one can merge.

## Releasing

Pushing an annotated tag that starts with `v` (for example `v0.1.0`) runs the release workflow, which builds `TheramoreGuard-<tag>.zip` with [BigWigsMods/packager](https://github.com/BigWigsMods/packager) and attaches it to a GitHub release. The release notes come from `CHANGELOG.md`. Uploads to CurseForge and Wago are not set up yet.

## License

MIT. See `LICENSE`.
