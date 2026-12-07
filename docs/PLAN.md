# KolkoYosh: development plan

Tick a box (`- [ ]` → `- [x]`) when a step is done. Steps are in order: each one builds on the one before.

**How we work on each step**
1. Rules and data first (`domain/`, `data/`) with tests, then the screen (`ui/`).
2. `flutter test` and `flutter analyze` pass before moving on.
3. Try it on the phone (`flutter run`).
4. Commit at the end of each step, so it's easy to go back.

---

## ✅ Done

- Clock in/out, saved in a local SQLite database (drift)
- Monthly balance with a flexible 40h week (8h Mon–Fri, extra hours carry to the next days), live through the day
- "Kolko još" for today, and an editable monthly quota of hours worked
- Pixel-art office scene: the guy walks in, punches the clock, works; mood follows the balance and the quota (chill, working, sweating, on fire)
- Warning when clocked in for more than 12h ("Zaboravio si se odjaviti?")
- Croatian dates and times
- **Milestone 1:** public holidays, and days off marked in Kalendar (one day or several)
- **Milestone 2:** hours entered by hand (Kalendar and "Dodaj prekovremene"), no overlaps, past months, the tracking start, notes on sessions

- [x] **Step 0: commit the work so far** (history screen, edit dialog, the docs)

---

## Milestone 1: Days off ✅

**Why:** every weekday currently expects 8h. Christmas (Fri 25 Dec 2026) would show −8h, and a week of vacation −40h.

**Good news:** the rules already understand day kinds (`DayKind`: workday, dayOff, holiday, vacation, sickLeave) and the database can store them (`DayOverrides` table, `setDayKind`). What's missing is the holiday list and a screen to set them.

### 1.1 Croatian public holidays, automatically
- [x] `lib/domain/holidays.dart`: `croatianHolidays(year)` returns each holiday's date and name.
- [x] Easter calculation (needed for the holidays that move every year)
- [x] `WorkRules.kindOf` checks, in this order: **day you marked** → **public holiday** → **weekday default**.
- [x] Tests: known Easter dates, all 14 holidays for 2026 and 2027, and a marked day beating a holiday

**Holidays (14):**

| Date | Holiday |
|---|---|
| 1 Jan | Nova godina |
| 6 Jan | Bogojavljenje ili Sveta tri kralja |
| Easter Sunday | Uskrs |
| Easter + 1 day | Uskrsni ponedjeljak |
| 1 May | Praznik rada |
| 30 May | Dan državnosti |
| Easter + 60 days | Tijelovo |
| 22 Jun | Dan antifašističke borbe |
| 5 Aug | Dan pobjede i domovinske zahvalnosti i Dan hrvatskih branitelja |
| 15 Aug | Velika Gospa |
| 1 Nov | Svi sveti |
| 18 Nov | Dan sjećanja na žrtve Domovinskog rata i Dan sjećanja na žrtve vukovarske i škabrnjske tragedije |
| 25 Dec | Božić |
| 26 Dec | Sveti Stjepan |

Test values: Easter 2026 = 5 Apr (Tijelovo 4 Jun), Easter 2027 = 28 Mar (Tijelovo 27 May). A holiday on a weekend gets no replacement day in Croatia.

The app uses short names ("Dan pobjede", "Dan sjećanja") so they fit on screen. Tijelovo sometimes lands on a fixed holiday (30 May 2024, 22 Jun 2000); that day then shows both names.

*You'll learn:* functions as values (passing the holiday lookup into `WorkRules`), algorithms on dates, writing tests from known answers.

### 1.2 Home screen knows what today is
- [x] On a holiday, vacation or sick day, show its name ("Danas je Božić", "Godišnji odmor") instead of "Kolko još".
- [x] On days that expect no hours (weekends too), don't nag. Today a Saturday with −5h says "Kolko još: 5h".

Done in `lib/ui/day_text.dart` (`todayHeadline`), tested in `test/ui/day_text_test.dart`.

*You'll learn:* switch expressions, and how Dart checks that every `DayKind` is handled; keeping decisions out of widgets so they're easy to test.

### 1.3 Repository: months and ranges
- [x] `watchSessionsBetween(from, until)` and `watchDayKindsBetween(from, until)`, so any month can be shown, not just the current one
- [x] `setDayKinds(days, kind)`: mark many days at once in one transaction (a vacation week)
- [x] Tests
- [x] `YearMonth.next` / `previous` (for the Kalendar's ‹ › arrows)

*You'll learn:* range queries in drift, and why several writes belong in one transaction.

### 1.4 Kalendar screen (replaces Evidencija)
- [x] Month grid, Monday first, with ‹ › arrows to change month
- [x] Each day coloured by kind (holiday, vacation, sick, weekend) with the hours worked in small text; today outlined
- [x] Month header: month name and the month's balance
- [x] Tap a day to select it. Below the grid, show that day's sessions (moved over from Evidencija, editing still works).
- [x] The app bar button opens Kalendar instead of Evidencija.
- [x] Widget tests (adapted from `history_screen_test.dart`)

Done in `lib/ui/calendar_screen.dart`; the month's balance is `BalanceCalculator.monthBalance`. Evidencija (`history_screen.dart`) is gone.

*You'll learn:* `GridView`, building a calendar layout, keeping a selection in state, reusing widgets. Also: passing a clock so tests don't depend on today's date, and giving widget tests a phone-sized screen.

### 1.5 Mark a day
- [x] In the selected day's panel, choose: Radni dan · Praznik · Godišnji · Bolovanje · Slobodan dan
- [x] "Vrati na zadano" (back to default) removes the mark.

> **Note: taking a day off "on overtime"** (koristim prekovremene) means you **leave the day as a workday**. Then the 8h comes off your balance, which is exactly what should happen. "Slobodan dan" means a day that expects no hours and costs nothing (e.g. paid leave).

*You'll learn:* `ChoiceChip`, and how the screen updates by itself through the drift stream. Also: widget tests run on fake time (`tester.runAsync` for real waits), and `ensureVisible` needs a `pump` before tapping.

### 1.6 Mark several days at once
- [x] Choose several days right in Kalendar: **"Označi više dana"**, then tap the last day (it can be in another month), or **hold a day and drag**.
- [x] The panel shows the period, e.g. "21. pro – 31. pro · 8 radnih dana", with the kinds to apply and Odustani.
- [x] Only workdays get marked: weekends and holidays are skipped, so the count of vacation days stays right.
- [x] "Vrati na zadano" over a period clears every day of it (weekends included).

Done in `calendar_screen.dart` (`_PeriodPanel`; the grid works out which day is under the finger). `WorkRules.workdaysIn` picks the days, `workdaysText` says "1 radni dan / 3 radna dana / 5 radnih dana". A first version used Flutter's date-range picker from a top-bar icon; it was replaced because the icon was unclear and the picker was a second calendar on top of the first.

*You'll learn:* inclusive vs. exclusive ranges, Croatian plurals, long-press and drag gestures, turning a finger position into a grid cell, and `OverflowBar`/`Expanded` so buttons and text never overflow.

### 1.7 Wrap up
- [ ] Try it on the phone: mark Christmas week, check the balance
- [x] Update README ("How the balance works") and `PROJECT_GUIDE.md`
- [x] Fix: cancelling (or saving) the quota dialog threw "TextEditingController was used after being disposed". The dialog now owns its controller (`quota_dialog.dart`), says so when the input isn't a number, and shows "12,5" instead of "12.5".
- [x] Commit

---

## Milestone 2: Entering hours by hand ✅

**Why:** for days you forgot to clock in at all, and for work done after hours or at home.

### 2.1 Overlap check (first, because manual entry makes overlaps easy)
- [x] The rule: two sessions overlap when each starts before the other ends. A running session hasn't ended, so anything after its start overlaps it.
- [x] Checked in the repository, inside the same transaction as the write; throws `OverlapException` with the session it clashes with.
- [x] `updateSession` refuses an overlap, and the edit dialog says which session it clashes with ("Preklapa se sa zapisom 08:00 – 12:00.").
- [x] Tests: touching sessions (12:00 end, 12:00 start) are fine; inside, around and partly over are not; a refused write changes nothing.

*You'll learn:* interval logic, checking and writing in one transaction, custom exceptions and `try`/`on … catch`, and mutation testing (plant a bug, check a test catches it).

### 2.2 Repository: add a session
- [x] `addSession(start:, end:)`: must have an end after the start, no overlap. (Not in the future is checked by the dialog, like when editing.)
- [x] Tests

### 2.3 One dialog for adding and editing
- [x] Turn `EditSessionDialog` into a `SessionDialog` that edits an existing session or adds a new one for a given day (no delete button when adding).
- [x] Widget test for adding

Done in `session_dialog.dart` (`SessionDialog.edit` / `SessionDialog.add`). Adding starts at 08:00–16:00, or for an hour after the day's last session. Holding a day with one session opens it to fix; holding a day still to come only selects it.

*You'll learn:* refactoring a widget to serve two cases without copy-pasting, named constructors, `git mv`, and switching on a record of two values.

### 2.4 Entering hours for a day
- [x] **Hold a day without dragging** opens its hours: add a session, or edit it if the day has one (holding and dragging still selects several days).
- [x] "Dodaj zapis" in the Kalendar day panel does the same
- [x] "Dodaj prekovremene" on the home screen, after clocking out: today's after-hours work, suggesting the hour that just ended (or since the last clock-out, if that was sooner)

### 2.5 Past months
- [x] Past months in Kalendar show their final balance (how the month ended).
- [x] Editing or adding in a past month works and updates that month's total.
- [x] Adding hours before the tracking start asks: **regularly** since then (tracking moves back, missed days count) or a **one-off** (the hours are all overtime).
- [x] The tracking start is stored in a new `settings` table: the first **schema migration** (version 1 → 2), set up with drift's `make-migrations`. Phones that already have data start tracking on the day of their first session, so their balance doesn't change (checked on a copy of a real database).

Done in `balance.dart` (`expectedFrom`), `database.dart` (`Settings`, `migration`), `work_repository.dart` (`trackingStart`, `addSession(startTracking:)`) and `session_dialog.dart` (`RegularOrOneOffDialog`).

*You'll learn:* schema migrations and why each step sees the old schema, filling in data during a migration, testing a migration, and keeping two writes in one transaction.

### 2.6 Optional: a note on a session
- [x] A note like "od kuće" or "vikend dežurstvo": a "Bilješka" field in the session dialog, shown under the session's times in Kalendar.
- [x] A new database column, so a **schema migration** (version 2 → 3, `m.addColumn`). Checked on a copy of a real version 2 database; a version 1 database goes 1 → 2 → 3 in one go.
- [x] The notes used before as quick chips under the field, so "od kuće" is one tap (the 5 most recently written; tapping the chosen one clears the note)

Done in `database.dart` (`note`, `from2To3`), `work_repository.dart` (notes are trimmed; a blank one is none) and `session_dialog.dart`.

*You'll learn:* adding a column, why `required String? note` beats an optional one, how a new widget can break a test whose finder was too broad, `GROUP BY` queries with drift's `selectOnly`, and rebuilding part of a widget with `ListenableBuilder`.

### 2.7 Wrap up
- [x] Update the docs (README, PROJECT_GUIDE, this plan)
- [x] The phone's database: already at version 3, migrations went through
- [x] Fix: hours added afterwards didn't count toward the quota (39,5h of a 40h quota still said "behind"). The quota now counts every hour worked in the month, and the overtime balance shows apart from it.
- [x] Fix: working past midnight dropped the month by 8h and raised what was left to the quota. A new day now expects its hours from 06:00 (`WorkRules.newDayAt`).
- [x] Try "Dodaj prekovremene" and the new quota on the phone (set it again: 40h now means 40 hours in total), then commit

---

## Milestone 3: Ready for your friend

**Why:** everything between now and your friend using the app every day: fix what's known to be wrong, make the data safe to move, and install a real release build.

### 3.1 Show and change the tracking start
- [x] Repository: `setTrackingStart(day)`, which can move it either way (the automatic start only ever moves back); null forgets it.
- [x] Kalendar: days before the start are greyed out; tapping one says "Prije praćenja: sati su prekovremeni.", and the start itself says "Ovdje počinje praćenje."
- [x] "Prati od ovog dana" in the day panel, for any day up to today, with "Poništi" in case it was a mistake
- [x] Tests
- [ ] Your phone: move it from 2. 11. to the day you really started

Done in `work_repository.dart` (`setTrackingStart`) and `calendar_screen.dart` (`_trackFrom`, `isBeforeTracking`). A snack bar with an action stays until tapped unless `persist: false`; this one goes after 6 seconds.

*You'll learn:* letting the user override an automatic value, undo by remembering the old value (`SnackBarAction`), greying out with opacity, and why a widget test must scroll to a button before tapping it (and back up to read the balance).

### 3.2 Backup and restore
**Why before the release build:** the phone has a debug build, and Android refuses to install an app signed with a different key over it. Moving to the release build (3.4) means uninstalling, which deletes the data; a backup carries it across. Later it moves the data to a new phone.
- [ ] Export everything (sessions with notes, day kinds, quotas, settings) to one JSON file with a format version, shared through the phone's share sheet (Drive, e-mail, a chat to yourself)
- [ ] Import: pick the file, show what's in it ("143 zapisa, 12 označenih dana"), and replace everything after a confirmation
- [ ] CSV export of the sessions for Excel / Google Sheets (date, start, end, hours, note)
- [ ] Tests: export then import gives the same data; a broken file, or one from a newer version, is refused with a message and changes nothing

*You'll learn:* JSON encoding and decoding, versioning a file format, all-or-nothing imports with a transaction, and the `share_plus` and `file_picker` packages.

### 3.3 Pixel-art app icon
- [ ] Draw it with the sprite generator in `tool/` (the guy at the punch clock), as an Android adaptive icon (a foreground and a background layer) and for iOS
- [ ] Check it on the phone's home screen, round and squircle masks included

*You'll learn:* Android's mipmap folders and adaptive icons, and `flutter_launcher_icons`.

### 3.4 Release build on your friend's phone
- [ ] Create a signing key (keystore). `key.properties` and the key stay out of git, with a copy somewhere safe: without that key, no update can ever be installed over the app
- [ ] `flutter build apk --release`, then install it over USB (`adb install`) or send the file
- [ ] Your phone: backup → uninstall the debug build → install the release build → restore
- [ ] Your friend's phone: install it, set the quota, show them around

*You'll learn:* app signing, debug vs. release builds (release is faster and much smaller), and the signing setup in `android/app/build.gradle.kts`.

---

## Later (not ordered yet)

### Settings
- [ ] Daily target (8h or other)
- [ ] Which weekdays are workdays
- [ ] Balance carries over between months: on/off (see open questions)
- [ ] Public holidays: on/off
- [ ] Work profile: regular hours (a 9–5 job, the default) or freelancer (nothing expected, every hour counts)

### Sharing it further
- [ ] Maybe the Play Store

### Fun extras
- [ ] Notification "Gotov si za danas!" when Kolko još reaches zero
- [ ] Reminder when you forget to clock out
- [ ] Home-screen widget with the balance
- [ ] Galaxy Watch tile: balance and clock-in button
- [ ] Scenes: weekend fishing, Christmas tree on holidays, beach on vacation, celebrating on Fridays
- [ ] Vacation days used this year (e.g. 12 / 20)

---

## Open questions

- **Carry-over:** does the balance carry over from month to month? Check with the employer. The maths supports both already.
- **Half days:** some companies give a half day on Badnjak (24 Dec) or Stara godina (31 Dec). Not supported yet; can be added if your friend's company does it.

## Decisions log

| Date | Decision | Why |
|---|---|---|
| 2026-12-07 | Order: days off first, then manual entry | Christmas (Fri 25 Dec) would count as −8h. |
| 2026-12-07 | A day you mark beats a public holiday, which beats the weekday | So you can still mark a holiday you worked as a workday. |
| 2026-12-07 | Kalendar replaces Evidencija | One screen for sessions, day kinds, adding hours and past months. |
| 2026-12-07 | Day off on overtime = leave it as a workday | The 8h then comes off the balance, as it should. |
| 2026-12-07 | Choosing a day's default kind removes its mark | No marks that change nothing; "Vrati na zadano" only shows when it means something. |
| 2026-12-07 | The kind chips replace the colour legend | Each chip has the day's colour dot, so a separate legend only repeated them. |
| 2026-12-07 | Several days are chosen in Kalendar itself: a button then a tap, or hold and drag | The top-bar icon was unclear, and the range picker was a second calendar. |
| 2026-12-07 | Hold a day and let go = its hours; hold and drag = several days | Both gestures start with holding a day; what the finger does next tells them apart. |
| 2026-12-07 | A running session overlaps everything after its start | It hasn't ended; adding hours "inside" it would count them twice. |
| 2026-12-07 | Overlaps are checked in the repository, in the write's transaction | The database knows every session, and nothing can slip in between the check and the write. |
| 2026-12-07 | Live balance: today's shortfall counts right away | Before, it only counted at midnight, so leaving early showed a balance that dropped overnight. Now the number is always "if I stop now". |
| 2026-12-07 | The tracking start is stored, not taken from the earliest session | Adding one old session used to move it back, and every workday since then counted as missed (−40h for one November entry). |
| 2026-12-07 | Hours before the tracking start ask "Redovno ili jednokratno?" | Only the user knows if it was a missed stretch of work or a one-off Saturday job. |
| 2026-12-07 | Days before the tracking start expect nothing but count their hours | So a one-off is all overtime, in its own month. |
| 2026-12-07 | `updateSession` requires the note (`required String? note`) | An optional one can't tell "no note" from "not said", so an edit that forgot it would erase the note. |
| 2026-12-07 | "Dodaj prekovremene" only shows when clocked out | While clocked in, the clock already counts the hours; the button's place shows "Na poslu od" then. |
| 2026-12-07 | Suggested times in the add dialog never end in the future | A suggestion that can't be saved only gets in the way. |
| 2026-12-07 | Home screen as two cards, the clock button fixed at the bottom | Grouped instead of loose centred text; the quota shows as progress; "Dodaj prekovremene" moved up within thumb reach; the rest scrolls on small screens. |
| 2026-12-07 | The quota bar: a flag at the quota, red past it | Going over the quota should look different from reaching it. The flag stays at 80% of the bar; the red part is full where the monitor catches fire, so the bar and the scene agree. |
| 2026-12-07 | Today's line says "Dosta za danas ✓", not "kvota" | "Kvota" means the monthly quota on the same screen. |
| 2026-12-08 | The quota is all hours worked in the month, not overtime | Hours added afterwards never reached it, and the user thinks of the month as "how many hours". Hours worked only go up, so the bar never moves back; the overtime balance stays, above the bar. |
| 2026-12-08 | A new day expects its hours from 06:00, not midnight | Working past midnight dropped the balance by 8h at 00:00. Before 06:00 it's still the night of the day before. |
| 2026-12-08 | The monitor catches fire an eighth past the quota (at least 5h) | Half the quota fit 20h of overtime, not 180h of work: that would be 90h over. |
| 2026-12-08 | Milestone 3 is "ready for your friend": tracking start, backup, icon, release build | The backup comes before the release build, because switching from the debug build means uninstalling, which deletes the data. |
| 2026-12-08 | The tracking start is changed from the day panel, not a date picker | Kalendar already is a date picker: select a day, then act on it, like marking a day. "Poništi" makes a wrong tap harmless. |
| 2026-12-08 | The quota is written by the flag | It keeps the line under the bar short enough for one line on a phone: "Odrađeno 51h 00m · još 129h 00m". |
