# Companion care: who is credited, and earlier weeks

Two rules for logging a companion's care and reading it back, from what James saw on his own devices in November 2026.

## Who is credited

A log names the people who did it, and nothing guesses for them where it can't know.

- On a phone, a new log starts with the phone's own person, as it always has: the person holding it is the one most likely to have walked.
- On the wall, a new log starts with nobody when the household has two or more people, and with the one person when there is only one.
  The wall can't know who is standing at it, and a guess credits the wrong person whenever the other one walked and nobody looks.
- While nobody is picked, Save can't be pressed and says what it waits for, in the routine's own words: "Pick who walked", "Pick who fed", "Pick who did it".
  The sheet's title already asks the question ("Who walked Yo-Yo?").
- The same holds wherever the wall opens the log sheet: Today's card, a companion's page, catching up on a missed slot, and Pitch in's care tasks.
- Fixing a log keeps its own people.
- On a phone's Today card, "Also went" belongs to the lead routine it is labelled for: the big button credits the phone's person and whoever is picked there, then clears the picks; a smaller button for another routine credits the phone's person alone and leaves the picks for the lead.
- Fixing who did it changes only the people who changed: a person still on the log keeps their row untouched, so fixing a log's time sends the log alone.

## Earlier weeks

A companion's page, on the phone and on the wall, pages back through earlier weeks with the same pager as Food's diary (`WeekPager`, `WeekPaging`): seven-day steps, this week ending today.

- It goes back to the week of the companion's arrival or its first log, whichever is earlier, and comes back to this week when the day turns.
- On an earlier week, the paw trail, the numbers (walks, average, slots on time, the business log or stars), the diary and the podium are that week's.
  The count's and stars' labels say "that week" instead of "this week".
- The streak is today's on any week, and on an earlier week its label says so: "streak today".
- A logged slot still opens its log to fix.
- A slot that wasn't logged offers to catch up only within the catch-up days (`CareCatchUp.daysBack`, the last six days), as it does this week; older ones are only shown.
- Today's slots, the mood, the "Log a walk" button and the milestones are about now, on any week.

## Options

Approved on December 2, 2026 from the mock in `docs/proposals/log-details.html`.

A routine has a short list of options, each an emoji and a name, and a log ticks the ones that happened.
Pee and Poo are the two a dog's walk starts with; a household adds its own, to any routine of any companion.
Duration, vibe and the note are untouched.

- **An option is an emoji and a name.**
  It is ticked or it is not: no kinds, no amounts, no choices inside choices.
  The app suggests none; a household types its own.
- **Options belong to a routine.**
  Yo-Yo's walk has its list and Fern's watering has another; there is no household-wide list.
- **Six at most,** Pee and Poo included, so the row stays a glance and not a form (`CareOptionRules.limit`).
- **In the routine's editor** each option is a pill with a ✕, and "Add your own" opens two fields in its place, an emoji and a name.
  Duration and vibe stay as the two pills under "Log details".
- **On the log sheet,** the wall's and the phone's, one row under "What happened" shows the routine's options and "Nothing", which unticks them all.
- **What a new log starts with:** each option that most of the routine's last ten logs with details ticked.
  A log from one tap, a widget or Siri says nothing either way and doesn't count.
  Before any log says, Pee and Poo start ticked, as they always have, and an option the household added starts unticked.
- **Afterwards** a log shows the emoji of what it ticked wherever "💧💩" showed: Today's card, the diary rows, the timeline.
  The week's tile counts the first three the routine asks ("💧3 💩2 🩹1"); a walk that asks only Pee and Poo keeps its tile's name, "business log".
- **History is never rewritten.**
  The ✕ stops an option being asked; the logs that ticked it keep showing it, and fixing one of them still offers it, to untick.
  Added back by name, it is the same option again.
- **Untouched:** one-tap logs, widgets, Siri and reminders tick nothing; moods, characters, captions, milestones and Glow never read options.

### How it is stored

Pee and Poo stay where they have always been: which routines ask for them in `careRoutine.trackedFields`, and whether they happened in the log's own `pee` and `poo` columns.
So no row written before options changes, no migration writes a synced row (sync-icloud.md, "Data changes after sync is on"), and a device on an older build shows and edits every walk as it did.
The mock's build notes had planned to copy them into the new tables and write both for a release; keeping them in place gets the same screens with none of that risk.
The cost is that Pee and Poo can't be renamed, and always come first.

The options a household adds are rows of two new tables (`CareOptions.swift`):

- `careOption`, hanging off its routine: emoji, name, order, and when it was stopped.
  It is never deleted while its routine lives.
- `careLogOption`, hanging off its log, naming the option with a plain id: no new table may hang off another new one (sync-icloud.md, "A new column, and older builds").
  Its id is derived from the log and the option, as a walker's is, so one tick made on two devices is one row.

Above the database everything sees one shape, `CareTick`: Pee, Poo or an added option, with its emoji and name.
A build from before options keeps the two new record types waiting and fills its tables when it updates (`OlderBuildSyncTests.olderBuildAndOptions`).

### Tests

- Unit: `CareOptionsTests` (the rules for adding one, the routine's one list, saving, ticking, stopping and adding back, what a new log starts with, the form, the week's counts), `OlderBuildSyncTests.olderBuildAndOptions`, and the schema checks (`SchemaFileTests`, `SyncMirrorTests`, `SchemaSeedTests`).
- UI: `WallCareOptionsTests` (adding and removing in the routine's editor with the keyboard up, ticking on a walk and seeing it on Today) and `PhoneCareOptionsTests` (the care sheet's row).
- `-sampleCareOption YES` gives the sample walk "🩹 Limping" and the sample meals "😋 Ate it all".
