# KolkoYosh

A small Flutter app for tracking overtime: clock in, clock out, and see at a
glance how many hours you are over or under for the month. All data stays on
the device.

## How the balance works

- Mon–Fri expect 8h each; weekends expect nothing, so weekend work is all overtime.
- Hours are flexible across days: a 12h Monday banks +4h, so Tuesday needs only 4h.
- A session counts on the day it started, even if it runs past midnight.
- Days before your first clock-in don't count as missed.
- Holidays, vacation and sick days can be marked so they expect no hours.
- The monthly quota can be changed at any time; a month without one uses the last one set.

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
