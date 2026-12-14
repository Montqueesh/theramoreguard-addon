# Theramore Guard

A World of Warcraft addon for the guild <The Theramore Guard> on WoW Forever. Guild website: https://www.theramoreguard.com

**Status:** early. The addon shows the guild's schedule with a countdown to the next event; reminders, settings, loot rules, ranks and links come later.

## Using it

| Command | What it does |
| --- | --- |
| `/tg` | Opens or closes the schedule window |
| `/tg version` | Prints the addon version and the client's interface number |
| `/tg reset` | Puts the window back at its default position |

The window shows the next event, its start in your local time, a countdown, the formation time for raids, and the coming week. While an event is running it says so and counts down to the end. Times follow your game clock's 12 or 24 hour setting. Drag the window to move it; Escape closes it.

There is no packaged release yet. To run it from source, see "Developing" below.

## Technical notes

- WoW Forever only: `## Interface: 16001`, and `Core.lua` does nothing unless `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`.
- Forever uses the modern (Mainline) API, not the Classic one. Check on https://warcraft.wiki.gg that a function is available on Forever before using it.
- Lua 5.1, no external libraries.
- Saved data lives in `TheramoreGuardDB`. Never key it by realm: `GetRealmName()` returns an empty string on Forever.
- `Data.lua` and `Schedule.lua` are pure Lua: they call no game function and read no clock, so the unit tests run them outside the game. Keep them that way.
- Each scheduled event has a time basis. `"eastern"` events are in US Eastern wall-clock time, converted with the US daylight-saving rules. `"server"` events are on the game server's clock; the window measures that clock's UTC offset each time it opens (`C_DateAndTime.GetCurrentCalendarTime()` against `GetServerTime()`, rounded to 15 minutes) and shows "server time unknown" if it can't.
- An event is in progress from its start up to, but not including, its end.

## Changing the schedule

Edit `Data.lua`; the comment at the top of the list explains each field. Weekdays are numbered from 1 (Sunday) to 7 (Saturday), on the event's own clock. Then run the tests: `tests/run.lua` also checks the list against the published schedule, so update its "Data.lua" test in the same change.

## Files

| File | Purpose |
| --- | --- |
| `TheramoreGuard.toc` | Addon metadata and load order |
| `Data.lua` | Static guild data: the schedule |
| `Schedule.lua` | Time logic: next occurrence, in progress, the coming week |
| `Core.lua` | Event frame, saved variables, `/tg` |
| `Window.lua` | The schedule window, the server clock offset and time display |
| `tests/run.lua` | Unit tests for `Schedule.lua` and `Data.lua` (not packaged) |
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
