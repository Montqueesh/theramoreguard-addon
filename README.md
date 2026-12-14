# Theramore Guard

A World of Warcraft addon for the guild <The Theramore Guard> on WoW Forever. Guild website: https://www.theramoreguard.com

**Status:** early scaffold. The addon loads and answers `/tg`; the guild features (raid schedule and countdown, reminders, loot rules, ranks, links) come later.

## Using it

Type `/tg` in chat. It prints the addon version and the client's interface number.

There is no packaged release yet. To run it from source, see "Developing" below.

## Technical notes

- WoW Forever only: `## Interface: 16001`, and `Core.lua` does nothing unless `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`.
- Forever uses the modern (Mainline) API, not the Classic one. Check on https://warcraft.wiki.gg that a function is available on Forever before using it.
- Lua 5.1, no external libraries.
- Saved data lives in `TheramoreGuardDB`. Never key it by realm: `GetRealmName()` returns an empty string on Forever.

## Files

| File | Purpose |
| --- | --- |
| `TheramoreGuard.toc` | Addon metadata and load order |
| `Data.lua` | Static guild data (empty for now) |
| `Core.lua` | Event frame, saved variables, `/tg` |
| `.pkgmeta` | Packaging settings for the release workflow |
| `.luacheckrc` | Lint settings |
| `.github/workflows/ci.yml` | Runs luacheck on pull requests |
| `.github/workflows/release.yml` | Packages a release when a `v*` tag is pushed |

## Developing

The addon's folder in the game must be named `TheramoreGuard`, matching the TOC file. Link a clone into the Forever AddOns folder with a directory junction (Windows, Command Prompt):

```
mklink /J "<WoW install>\_forever_\Interface\AddOns\TheramoreGuard" "<path to this repo>"
```

Restart the game once so it finds the new addon; after that, `/reload` picks up Lua changes. A change to the TOC file needs a restart. Run from source, `/tg` reports the version as `dev`, because the packager fills in the real version only when it builds a release.

Lint before opening a pull request:

```
luacheck .
```

## Releasing

Pushing an annotated tag that starts with `v` (for example `v0.1.0`) runs the release workflow, which builds `TheramoreGuard-<tag>.zip` with [BigWigsMods/packager](https://github.com/BigWigsMods/packager) and attaches it to a GitHub release. The release notes come from `CHANGELOG.md`. Uploads to CurseForge and Wago are not set up yet.

## License

MIT. See `LICENSE`.
