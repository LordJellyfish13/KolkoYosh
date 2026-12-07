# KolkoYosh: project guide

A map of which file does what, so you know where to look when you want to change something.

## The big idea: three layers

```
ui/      → what you see (widgets, screens, animation)
  ↓ uses
data/    → saving and loading (SQLite database)
  ↓ uses
domain/  → the rules (what counts as overtime), plain Dart with no Flutter
```

Each layer only depends on the ones below it. `domain/` doesn't know about screens or databases, so it's the easiest part to test, and the part least likely to break when the UI changes.

## `lib/`: the app itself

**[main.dart](../lib/main.dart)** is the entry point, where the app starts. It opens the database, wraps it in a repository, sets Croatian as the language and teal as the colour theme, and shows the home screen.

### `lib/domain/`: the rules

| File | What it's for |
|---|---|
| [work_session.dart](../lib/domain/work_session.dart) | One clock-in/clock-out pair: start, end (empty while you're still at work), and its duration. |
| [work_rules.dart](../lib/domain/work_rules.dart) | How much you're expected to work each day: 8h Mon–Fri, 0h on weekends. Also handles days off (holiday, vacation, sick leave), and when a new day starts expecting its hours (`newDayAt`, 06:00). |
| [balance.dart](../lib/domain/balance.dart) | **The core of the app.** Takes all the sessions and calculates your +/− for the month and how much is left today. Days before you started tracking (`expectedFrom`) expect nothing, so hours on them are all overtime. Also sums the hours worked (`workedBetween`, what the quota counts) and the hours a month expects (`expectedBetween`). |
| [dates.dart](../lib/domain/dates.dart) | Date helpers such as "next day", "this month" and "days between", written to stay correct across daylight saving changes. |
| [holidays.dart](../lib/domain/holidays.dart) | Croatian public holidays, including the ones that move with Easter. |

### `lib/data/`: storage

| File | What it's for |
|---|---|
| [database.dart](../lib/data/database.dart) | Defines the 4 database tables: work sessions (with an optional note), day overrides (holiday etc.), monthly quotas and settings (single values like the day you started tracking). Also the **migration**: how an older database is brought up to date (see "Changing the database" below). |
| [database.g.dart](../lib/data/database.g.dart) | **Generated, don't edit.** The `.g.` means a tool wrote it: drift reads `database.dart` and produces this code for you. Rebuild it with `dart run build_runner build` after changing tables. |
| [database.steps.dart](../lib/data/database.steps.dart) | **Generated, don't edit.** Each old schema version, so every migration step sees the tables as they were then. Written by `make-migrations`. |
| [work_repository.dart](../lib/data/work_repository.dart) | The **only** way the UI talks to the database: `clockIn()`, `clockOut()`, `addSession()`, `updateSession()`, `setQuota()`, `trackingStart()`, `setTrackingStart()`, and the `watch...()` streams that update the screen whenever data changes. |

### `lib/ui/`: screens

| File | What it's for |
|---|---|
| [home_screen.dart](../lib/ui/home_screen.dart) | The first screen: the animation, then two cards (the month: the overtime balance, and the hours worked against the quota; today: hours, "Kolko još" and "Dodaj prekovremene" after clocking out), the forgotten-clock-out warning, and the Dolazak/Odlazak button fixed at the bottom. Each part is its own small widget (`_BalanceCard`, `_TodayCard`…) at the end of the file. |
| [calendar_screen.dart](../lib/ui/calendar_screen.dart) | "Kalendar": a month grid with each day's kind and hours. Below it, the selected day: its sessions (tap to fix), "Dodaj zapis", chips to mark it, and "Prati od ovog dana" to move the tracking start (the days before it are greyed out). Holding a day opens its hours; holding and dragging, or "Označi više dana", selects several days to mark at once. |
| [session_dialog.dart](../lib/ui/session_dialog.dart) | The popup for a session: fixing or deleting one, or adding one by hand (start and end on a clock). Adding hours before the day you started tracking asks "Redovno ili jednokratno?". |
| [quota_dialog.dart](../lib/ui/quota_dialog.dart) | The popup for setting the monthly quota: all the hours for the month, with the month's regular hours (like 176h) as a guide. |
| [quota_bar.dart](../lib/ui/quota_bar.dart) | The home screen's quota bar: fills with the hours worked this month, teal up to a flag at the quota (written next to it), red past it, all red where the monitor catches fire (`fireMargin` in `scene_script.dart`). |
| [format.dart](../lib/ui/format.dart) | Turns numbers into text: `7h 05m`, `+4h 00m`, `7h30`, `08:00 – 16:30 (+1)`. It also reads what you type for the quota. |
| [day_text.dart](../lib/ui/day_text.dart) | Words for days: the home screen's line about today ("Kolko još", "Danas je Božić"), day names like "Vikend", and Croatian plurals ("1 radni dan", "5 radnih dana"). |

### `lib/ui/scene/`: the pixel-art animation

| File | What it's for |
|---|---|
| [scene_layout.dart](../lib/ui/scene/scene_layout.dart) | **Where** things are: scene size (96×64 pixels), the guy's positions, the clock, the desk, and the list of sprite frames. |
| [scene_script.dart](../lib/ui/scene/scene_script.dart) | **What** happens **when**: walk in, punch the clock, sit down, type, chill when behind on hours, sweat or catch fire past the quota. Given a time `t`, it returns which frame to show. It's plain Dart, so it can be tested. |
| [office_scene.dart](../lib/ui/scene/office_scene.dart) | The Flutter widget that runs the clock (Ticker), asks the script for the current frame, and paints it sharply at whole-pixel sizes. |

## `assets/sprites/`: the images

`office.png`, `guy.png`, `fx.png` (spark, sweat, fire, coffee) and `screen.png` (the monitor). These are **generated**, so don't edit them by hand. `pubspec.yaml` lists the folder, which is how Flutter knows to include it in the app.

## `tool/`: helper scripts (not part of the app)

| File | What it's for |
|---|---|
| [sprites/art.dart](../tool/sprites/art.dart) | The pixel art, drawn as letters in text. Each letter is a colour (`k` = outline, `s` = skin, `b` = shirt…). **To change how the guy looks, edit this file.** |
| [generate_sprites.dart](../tool/generate_sprites.dart) | Turns those letter grids into the PNGs in `assets/sprites/`. |

## `test/`: automated checks

It mirrors the `lib/` structure: `test/domain/balance_test.dart` tests `lib/domain/balance.dart`, and so on.

- **Unit tests** call code directly. The repository tests use a real SQLite database kept in memory.
- **Widget tests** (e.g. `test/ui/calendar_screen_test.dart`) build a screen and tap through it like a user.
- **Migration tests** (`test/drift/`) upgrade an old database to the new version and check the tables and the data came through. The `generated/` folder in there is written by `make-migrations`.

## Config and platform files

| File | What it's for |
|---|---|
| `pubspec.yaml` | **The project's settings file**: name, version, packages used (drift, image…) and the assets folder. Edit it by hand. |
| `pubspec.lock` | The exact package versions that were installed. Written automatically, but keep it in git. |
| `analysis_options.yaml` | Lint rules for `flutter analyze` (code-style warnings). |
| `build.yaml` | Settings for code generation; tells drift where the database is, for `make-migrations`. |
| `drift_schemas/` | A saved copy of every database version (`drift_schema_v1.json`, `_v2`…). **Keep them in git**: migrations and their tests are built from them. |
| `android/`, `ios/` | Native "shell" projects that Flutter wraps your Dart code in. You rarely touch them. App name, icons and permissions live here: e.g. `android:label` in `android/app/src/main/AndroidManifest.xml` is the name shown on the phone. |
| `build/` | Build output. Safe to delete, and ignored by git. |
| `.metadata`, `kolko_yosh.iml` | Flutter and IDE bookkeeping. Ignore them. |

## Example: what happens when you tap "Dolazak"

1. **home_screen.dart**: the button calls `repository.clockIn()`.
2. **work_repository.dart**: inserts a new row into the database (and the very first time, notes that tracking starts today).
3. **database.dart**: drift sees the table changed and the `watch` stream sends out the new list of sessions.
4. **home_screen.dart** receives the list and asks **balance.dart** (which uses **work_rules.dart**) for the new balance.
5. **scene_script.dart**: `moodFor(balance)` picks the mood, and `clockedIn` turning true starts the "arrive" script.
6. **office_scene.dart** plays it: the guy walks in, punches the clock and sits down.
7. **format.dart** turns the numbers into "Kolko još: 8h 00m".

## Where to go to change something

| I want to change… | Go to |
|---|---|
| The overtime maths | `lib/domain/balance.dart` or `work_rules.dart` |
| What's saved | `lib/data/database.dart`, then follow "Changing the database" below |
| Text or layout on screen | `lib/ui/home_screen.dart` (or whichever screen it's on) |
| Animation timing or behaviour | `lib/ui/scene/scene_script.dart` |
| Public holidays | `lib/domain/holidays.dart` |
| Day colours or the calendar's look | `lib/ui/calendar_screen.dart` (`_kindColor` near the bottom) |
| How the art looks | `tool/sprites/art.dart`, then rerun the generator |

## Changing the database

Phones that already have the app have a database in the **old** shape, full of data. Changing a table means telling the app how to bring that database up to date: a **migration**. The steps:

1. Change the tables in `database.dart` and bump `schemaVersion` (2 → 3).
2. `dart run build_runner build`, then `dart run drift_dev make-migrations`. This saves the new version in `drift_schemas/`, adds a `from2To3` step to `database.steps.dart`, and updates the tests in `test/drift/`.
3. Write the step in `migration` in `database.dart`: e.g. `await m.addColumn(schema.workSessions, schema.workSessions.note);`. If existing rows need filling in, do that there too (see `from1To2`).
4. Add a test to `test/drift/kolko_yosh/migration_test.dart` that puts data into the old version and checks it after the upgrade, then `flutter test`.

Never edit an old step once it's on a phone: the phone has already run it, and won't run it again.

## Common commands

| Command | What it does |
|---|---|
| `flutter devices` | Lists connected phones and simulators. |
| `flutter run` | Builds and starts the app on a device. While it runs: `r` = hot reload (keeps state), `R` = hot restart (from scratch), `q` = quit. |
| `flutter test` | Runs all tests. `flutter test test/domain/` runs one folder. |
| `flutter analyze` | Checks the code for mistakes and style problems. |
| `dart format .` | Formats all the code consistently. |
| `dart run build_runner build` | Regenerates `database.g.dart` after changing tables. |
| `dart run drift_dev make-migrations` | Saves the current database version in `drift_schemas/` and writes migration steps and tests. |
| `dart run tool/generate_sprites.dart` | Regenerates the PNGs from `art.dart`. |
| `flutter pub get` | Downloads the packages listed in `pubspec.yaml`. |
