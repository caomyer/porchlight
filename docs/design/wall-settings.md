# The wall's Settings

Approved on December 1, 2026 from the mock in `docs/proposals/wall-settings.html`.

## Shape

Settings is two columns: a list of topics on the left, and the one that is open on the right.
The list is 300 points wide and never scrolls away, so every topic is one tap from any other.
The open topic's page is one column of 640 points, the same for every topic, so edges line up.
Only the page scrolls, and only when its topic is taller than the wall (the chores and rewards of a busy household).

The topics, in order (`SettingsTopic`):

- the household, under its own name, and iCloud sync;
- what the wall keeps: Calendars, Companions, Food diary, Pitch in and Glow, Lists;
- this device: Photo frame, This iPad.

Settings opens on the household, which is also where "Invite phones now" lands at the end of setup.

## Rules

- **A row says its state.**
  Each topic's line in the list says what is true now ("2 people · 0 with the app", "Off · only on this iPad", "After 10 min · dims 10 PM").
  The words are `SettingsSummary`, pure and covered by `SettingsSummaryTests`.
- **Read first, change on a tap.**
  A name, a color or a list's title is plain text on the page and is changed in a sheet.
  No page of Settings has a text field on it until something is opened.
- **One list of people.**
  The household's page lists everyone once, with how they use Porchlight.
  A person's row opens their sheet: name, color, their own devices (which the owner can remove) and leaving the household.
- **Things live with their subject.**
  How long the wall waits before the photo frame is on the photo frame's page, and this iPad's name and role are with its screen and weather switches.
- **Trouble shows from anywhere.**
  When sync needs a look, its line in the list carries a dot, as the gear on the rail does, and its page opens with what to do.

## Who owns what

`SettingsView` owns the list, which topic is open, and each line's words.
Each feature owns its page: `FamilySection` (the household), `SyncSettingsSection`, `CalendarSettingsSection`, `CompanionSettingsSection`, `FoodSettingsSection`, `HomeSettingsSection` (its three parts: chores and rewards, lists, the photo frame) and `ThisDeviceSection`.
A page gives no heading of its own; the shell puts the topic's name over it.

## Tests

- Unit: `SettingsSummaryTests` (every line's wording, the topic list, the photo frame's waits).
- UI: `SettingsTopicsTests` opens every topic from the list and checks its line, its page and that it fits across the wall, and renames a person in their sheet with the keyboard up.
  `HouseholdTests`, `SyncSettingsTests`, `PhotoFrameTests`, `CompanionEditorTests` and `TimeFieldTests` reach their controls through a topic.
- A Debug launch with `-settingsTopic <name>` opens Settings on that topic, for screenshots and for tests that are about one page.

## Not here

The phone's You sheet is unchanged.
The companion editor's own layout is unchanged.
