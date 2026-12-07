# KolkoYosh

A small Flutter app for tracking overtime: clock in, clock out, and see at a
glance how many hours you are over or under for the month. All data stays on
the device.

## How the balance works

- Mon–Fri expect 8h each; weekends expect nothing, so weekend work is all overtime.
- Hours are flexible across days: a 12h Monday banks +4h, so Tuesday needs only 4h.
- The balance is live: it shows where the month stands if you stop right now.
  A workday morning starts 8h lower and climbs back as the hours come in, so
  the number never jumps at midnight. "Kolko još" is how much more today brings
  the balance back to zero.
- A session counts on the day it started, even if it runs past midnight.
- Counting starts on the day you start tracking (your first session), so the
  days before it don't count as missed.
- Hours added before that day ask "Redovno ili jednokratno?". Regularly:
  tracking moves back to that day, and workdays without hours since then count
  as missed. A one-off: the hours are all overtime, and nothing else changes.
- Past months in Kalendar show how they ended; adding or fixing hours there
  updates them.
- Croatian public holidays expect no hours, including the ones that move with
  Easter (Uskrsni ponedjeljak, Tijelovo). A holiday on a weekend gets no
  replacement day.
- In Kalendar, any day can be marked as a workday, day off, holiday, vacation or
  sick day. A marked day beats a public holiday, so a holiday you worked can be
  marked as a workday.
- Several days can be marked at once ("Označi više dana", or hold a day and
  drag). Only workdays get marked, so a vacation counts only the days it uses.
- A day off taken on overtime stays a workday: its 8h come off the balance.
- On a day that expects no hours, the home screen names the day ("Danas je
  Božić", "Vikend je") instead of asking for hours.
- The monthly quota can be changed at any time; a month without one uses the last one set.
- Hours can be added by hand in Kalendar (hold a day, or "Dodaj zapis"), for a
  forgotten clock-in or work from home. Sessions can't overlap, so no hour
  counts twice; a running session overlaps everything after its start.
- A session can have a note ("od kuće", "vikend dežurstvo"), shown under its
  times in Kalendar.

## Layout

```
lib/
  domain/     pure Dart: balance rules, no Flutter or database code
  data/       drift (SQLite) database and the repository the UI talks to
  ui/         screens and formatting
  ui/scene/   the pixel-art office: layout, animation timeline, painter
assets/sprites/  sprite sheets (generated, see Art)
tool/        the sprite generator
test/        mirrors lib/
```

## Development

```sh
flutter pub get
flutter test
flutter run
```

After changing tables in `lib/data/database.dart`, regenerate the database code:

```sh
dart run build_runner build
```

## Art

The office scene is 96x64 pixels, scaled up so each art pixel covers a whole
number of screen pixels. The guy and the effects are pixel grids in
`tool/sprites/art.dart`, one character per pixel; the background is drawn in
`tool/generate_sprites.dart`. After changing either, regenerate the sheets:

```sh
dart run tool/generate_sprites.dart --preview=/tmp/kolko-preview
```

This rewrites `assets/sprites/*.png`. With `--preview` it also writes
enlarged sheets, desk close-ups and a contact sheet of every animation, so you
can check the art without running the app.

To switch to hand-drawn art, edit the PNGs directly (in Aseprite, for example)
and stop running the generator. Keep each sheet's frame size and frame order,
as listed in `lib/ui/scene/scene_layout.dart`.
