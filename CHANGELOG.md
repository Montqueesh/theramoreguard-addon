# Changelog

## Unreleased

- Reminders: 30 minutes before a raid forms up and again at formation; 30 minutes before the fishing tournament and again at its start. Each is a chat-frame line, an on-screen message and a sound, seen only by you, and shows once. Logging in late shows one catch-up message with the time left; after the event starts, nothing.
- Settings page under Options > AddOns > Theramore Guard (`/tg options`): reminders, raid reminders, fishing tournament reminders, sound, and guild characters only. `/tg test` shows a sample reminder.
- The addon is in the addon menu by the minimap: left-click opens or closes the window, right-click opens the settings.
- Schedule window: `/tg` opens and closes a window with the next guild event, its start in your local time, a live countdown, the formation time for raids, an "in progress" state and the coming week. It can be moved, closes with Escape and remembers its position; `/tg reset` puts it back.
- Schedule: raids on Tuesday, Thursday and Sunday, 9 PM to 12 AM Eastern, forming up at 8:30 PM; the Stranglethorn Fishing Extravaganza on Sundays at 2 PM server time.
- `/tg version` now prints the addon version and the client's interface number.
- Project scaffold: the addon loads on WoW Forever, keeps its settings in `TheramoreGuardDB`, and `/tg` prints the addon version and the client's interface number.
