/// Draws the office scene's sprite sheets into assets/sprites/.
///
///     dart run tool/generate_sprites.dart [--preview=DIR]
///
/// With --preview, also writes enlarged copies of each sheet and a contact
/// sheet of the scene's animations to DIR, for checking the art.
library;

import 'dart:io';

import 'package:image/image.dart' as img;
import 'package:kolko_yosh/ui/scene/scene_layout.dart';
import 'package:kolko_yosh/ui/scene/scene_script.dart';

import 'sprites/art.dart';

const _palette = <String, int>{
  'k': 0x1a1c2c, // outline
  'h': 0x6b3e26, // hair
  'H': 0x9a5f3a,
  's': 0xf5c6a0, // skin
  'S': 0xd8916b,
  'b': 0x38b764, // shirt
  'B': 0x257179,
  'c': 0xa7f070,
  'd': 0x73eff7, // sweat
  'D': 0x41a6f6,
  'p': 0x333c57, // trousers
  'P': 0x262b44,
  'o': 0x5a3a32, // shoes
  'w': 0xf4f4f4,
  'y': 0xffcd75,
  'r': 0xb13e53,
  'O': 0xef7d57,
  'e': 0x94b0c2,
  'E': 0x566c86,
};

const _outline = 0x1a1c2c;

void main(List<String> args) {
  final previewArg = args.where((a) => a.startsWith('--preview=')).firstOrNull;

  final guy = _sheet(guyArt, GuyFrame.values, guyWidth, guyHeight);
  final fx = _sheet(fxArt, FxFrame.values, fxSize, fxSize);
  final screen = _screenSheet();
  final office = _office();

  const out = 'assets/sprites';
  Directory(out).createSync(recursive: true);
  _write('$out/guy.png', guy);
  _write('$out/fx.png', fx);
  _write('$out/screen.png', screen);
  _write('$out/office.png', office);

  if (previewArg != null) {
    final dir = previewArg.substring('--preview='.length);
    Directory(dir).createSync(recursive: true);
    _write('$dir/guy.png', _enlarge(guy, 8));
    _write('$dir/fx.png', _enlarge(fx, 8));
    _write('$dir/office.png', _enlarge(office, 6));
    _write('$dir/scenes.png', _contactSheet(office, guy, fx, screen));
    _write('$dir/desk.png', _deskCloseUps(office, guy, fx, screen));
  }
}

void _write(String path, img.Image image) {
  File(path).writeAsBytesSync(img.encodePng(image));
  stdout.writeln('wrote $path');
}

img.ColorRgba8 _rgb(int rgb) =>
    img.ColorRgba8((rgb >> 16) & 0xff, (rgb >> 8) & 0xff, rgb & 0xff, 255);

img.Image _blankImage(int w, int h) =>
    img.Image(width: w, height: h, numChannels: 4);

/// Lays out [frames] left to right, drawing each from [art].
img.Image _sheet<F extends Enum>(
  Map<F, List<String>> art,
  List<F> frames,
  int w,
  int h,
) {
  final sheet = _blankImage(w * frames.length, h);
  for (final frame in frames) {
    final rows = art[frame] ?? (throw StateError('No art for $frame'));
    _stamp(sheet, rows, frame.index * w, 0, w: w, h: h, name: '$frame');
  }
  return sheet;
}

/// Draws a pixel grid at ([x], [y]), checking it is [w] x [h].
void _stamp(
  img.Image dst,
  List<String> rows,
  int x,
  int y, {
  required int w,
  required int h,
  required String name,
}) {
  if (rows.length != h) {
    throw StateError('$name: ${rows.length} rows, expected $h');
  }
  for (var r = 0; r < rows.length; r++) {
    final row = rows[r];
    if (row.length != w) {
      throw StateError('$name row $r: ${row.length} wide, expected $w: "$row"');
    }
    for (var c = 0; c < row.length; c++) {
      final ch = row[c];
      if (ch == '.') continue;
      final rgb =
          _palette[ch] ??
          (throw StateError('$name row $r: unknown colour "$ch"'));
      dst.setPixel(x + c, y + r, _rgb(rgb));
    }
  }
}

// The monitor while in use: lines of code scrolling up.

img.Image _screenSheet() {
  // (indent, length, colour) per line of "code".
  const code = [
    (0, 7, 0xffcd75),
    (2, 9, 0x41a6f6),
    (2, 6, 0x94b0c2),
    (4, 8, 0x38b764),
    (4, 5, 0x94b0c2),
    (2, 3, 0x41a6f6),
    (0, 2, 0xffcd75),
    (0, 10, 0x38b764),
    (2, 7, 0x94b0c2),
  ];
  final sheet = _blankImage(screenWidth * screenFrameCount, screenHeight);
  for (var f = 0; f < screenFrameCount; f++) {
    final x0 = f * screenWidth;
    _fill(sheet, x0, 0, screenWidth, screenHeight, 0x1a1c2c);
    for (var line = 0; line < 5; line++) {
      final (indent, length, colour) = code[(line + f) % code.length];
      _fill(sheet, x0 + 1 + indent, 1 + line * 2, length, 1, colour);
    }
    // A blinking cursor on the last line.
    if (f.isEven) _fill(sheet, x0 + 13, 9, 1, 1, 0xf4f4f4);
  }
  return sheet;
}

// The office: everything that doesn't move.

img.Image _office() {
  final o = _blankImage(sceneWidth, sceneHeight);

  // Wall with faint stripes, skirting board, wooden floor.
  _fill(o, 0, 0, sceneWidth, 52, 0x3a4466);
  for (var x = 3; x < sceneWidth; x += 8) {
    _fill(o, x, 0, 1, 49, 0x414d72);
  }
  _fill(o, 0, 49, sceneWidth, 3, 0x262b44);
  _fill(o, 0, 49, sceneWidth, 1, 0x566c86);
  _fill(o, 0, 52, sceneWidth, 12, 0x6e4a3b);
  _fill(o, 0, 52, sceneWidth, 1, 0x8a5f4a);
  for (final y in [55, 59, 63]) {
    _fill(o, 0, y, sceneWidth, 1, 0x573a2f);
  }
  for (final (x, y) in [(10, 53), (37, 53), (70, 53), (24, 56), (55, 56)]) {
    _fill(o, x, y, 1, 2, 0x573a2f);
  }
  for (final (x, y) in [(5, 60), (46, 60), (82, 60), (88, 56)]) {
    _fill(o, x, y, 1, 3, 0x573a2f);
  }

  // Door on the left, where the guy comes in.
  _box(o, 2, 21, 12, 31, 0x4a2f25);
  _fill(o, 3, 22, 10, 29, 0x8a5a3c);
  _fill(o, 4, 23, 8, 11, 0x7a4e33);
  _fill(o, 4, 36, 8, 13, 0x7a4e33);
  _fill(o, 11, 36, 1, 2, 0xffcd75);

  // Calendar.
  _box(o, 17, 10, 9, 11, 0xf4f4f4);
  _fill(o, 18, 11, 7, 2, 0xb13e53);
  for (var row = 0; row < 3; row++) {
    for (var col = 0; col < 3; col++) {
      _fill(o, 19 + col * 2, 14 + row * 2, 1, 1, 0x566c86);
    }
  }
  _fill(o, 21, 16, 1, 1, 0xb13e53);

  // Window with sky and a cloud.
  _box(o, 44, 5, 18, 17, 0x94b0c2);
  _fill(o, 46, 7, 14, 13, 0x41a6f6);
  _fill(o, 46, 15, 14, 5, 0x73eff7);
  _fill(o, 48, 9, 5, 2, 0xf4f4f4);
  _fill(o, 47, 10, 7, 1, 0xf4f4f4);
  _fill(o, 52, 7, 1, 13, 0x94b0c2);
  _fill(o, 46, 13, 14, 1, 0x94b0c2);

  // Punch clock on the wall.
  _box(o, 30, 28, 12, 20, 0x94b0c2);
  _fill(o, 39, 29, 2, 18, 0x566c86);
  _box(o, 32, 30, 6, 7, 0xf4f4f4);
  _fill(o, 34, 31, 1, 3, _outline);
  _fill(o, 35, 33, 2, 1, _outline);
  _fill(o, 32, 39, 6, 2, 0xb13e53);
  _fill(o, 31, 43, 9, 1, _outline);
  _fill(o, 33, 44, 5, 1, 0x566c86);

  // Chair, behind where the guy sits.
  _box(o, 51, 34, 3, 14, 0x5d275d);
  _box(o, 51, 46, 11, 3, 0x5d275d);
  _fill(o, 55, 49, 2, 2, 0x566c86);
  _fill(o, 52, 51, 9, 1, _outline);

  // Desk.
  _box(o, 63, 46, 31, 3, 0x9a6a48);
  _fill(o, 64, 46, 29, 1, 0xb98a5e);
  _box(o, 65, 48, 3, 4, 0x6e4a3b);
  _box(o, 81, 48, 11, 4, 0x6e4a3b);
  _fill(o, 85, 49, 3, 1, 0xffcd75);

  // Keyboard.
  _fill(o, 63, 45, 7, 1, 0x94b0c2);

  // Monitor, switched off: the scene draws its screen when in use.
  _box(o, 72, 27, 20, 14, 0x333c57);
  _fill(o, 74, 29, 16, 10, 0x1a1c2c);
  _fill(o, 75, 30, 3, 1, 0x29366f);
  _fill(o, 75, 31, 1, 2, 0x29366f);
  _fill(o, 80, 41, 4, 4, 0x566c86);
  _fill(o, 78, 45, 8, 1, 0x566c86);

  return o;
}

void _fill(img.Image dst, int x, int y, int w, int h, int rgb) {
  final colour = _rgb(rgb);
  for (var yy = y; yy < y + h; yy++) {
    for (var xx = x; xx < x + w; xx++) {
      if (xx >= 0 && yy >= 0 && xx < dst.width && yy < dst.height) {
        dst.setPixel(xx, yy, colour);
      }
    }
  }
}

/// A filled rectangle with a dark outline.
void _box(img.Image dst, int x, int y, int w, int h, int rgb) {
  _fill(dst, x, y, w, h, _outline);
  _fill(dst, x + 1, y + 1, w - 2, h - 2, rgb);
}

// Previews.

img.Image _enlarge(img.Image image, int factor) => img.copyResize(
  image,
  width: image.width * factor,
  height: image.height * factor,
  interpolation: img.Interpolation.nearest,
);

/// Copies a [w] x [h] frame from [src], skipping transparent pixels.
void _blit(
  img.Image dst,
  img.Image src, {
  required int srcX,
  required int w,
  required int h,
  required int x,
  required int y,
  bool mirror = false,
}) {
  for (var r = 0; r < h; r++) {
    for (var c = 0; c < w; c++) {
      final p = src.getPixel(srcX + (mirror ? w - 1 - c : c), r);
      if (p.a == 0) continue;
      final dx = x + c, dy = y + r;
      if (dx >= 0 && dy >= 0 && dx < dst.width && dy < dst.height) {
        dst.setPixel(dx, dy, p);
      }
    }
  }
}

/// Renders the scene the way the app's painter does.
img.Image _render(
  SceneFrame frame,
  img.Image office,
  img.Image guy,
  img.Image fx,
  img.Image screen,
) {
  final scene = office.clone();
  if (frame.screen case final s?) {
    _blit(
      scene,
      screen,
      srcX: s * screenWidth,
      w: screenWidth,
      h: screenHeight,
      x: screenAt.x,
      y: screenAt.y,
    );
  }
  if (frame.guy case final pose?) {
    _blit(
      scene,
      guy,
      srcX: pose.frame.index * guyWidth,
      w: guyWidth,
      h: guyHeight,
      x: pose.x,
      y: guyY,
      mirror: pose.facingLeft,
    );
  }
  for (final sprite in frame.fx) {
    _blit(
      scene,
      fx,
      srcX: sprite.frame.index * fxSize,
      w: fxSize,
      h: fxSize,
      x: sprite.at.x,
      y: sprite.at.y,
    );
  }
  return scene;
}

/// The desk corner, enlarged, for two moments of each mood side by side.
img.Image _deskCloseUps(
  img.Image office,
  img.Image guy,
  img.Image fx,
  img.Image screen,
) {
  const x = 40, y = 8, w = 56, h = 48, scale = 5, gap = 4;
  final moments = [
    for (final mood in Mood.values)
      for (final ms in [0, 3200])
        sceneAt(ScenePhase.atDesk, mood, Duration(milliseconds: ms)),
  ];
  final sheet = _blankImage(
    moments.length * (w * scale + gap) + gap,
    h * scale + 2 * gap,
  );
  _fill(sheet, 0, 0, sheet.width, sheet.height, 0xf4f4f4);
  for (var i = 0; i < moments.length; i++) {
    final crop = img.copyCrop(
      _render(moments[i], office, guy, fx, screen),
      x: x,
      y: y,
      width: w,
      height: h,
    );
    img.compositeImage(
      sheet,
      _enlarge(crop, scale),
      dstX: gap + i * (w * scale + gap),
      dstY: gap,
    );
  }
  return sheet;
}

/// A grid of scenes: the walk in, the walk out, then each mood at the desk.
img.Image _contactSheet(
  img.Image office,
  img.Image guy,
  img.Image fx,
  img.Image screen,
) {
  const step = Duration(milliseconds: 250);
  final frames = <SceneFrame>[
    for (var t = Duration.zero; t < arriveScript.duration; t += step)
      sceneAt(ScenePhase.arriving, Mood.working, t),
    for (var t = Duration.zero; t < leaveScript.duration; t += step)
      sceneAt(ScenePhase.leaving, Mood.working, t),
    for (final mood in Mood.values)
      for (final ms in [0, 200, 3200])
        sceneAt(ScenePhase.atDesk, mood, Duration(milliseconds: ms)),
  ];

  const columns = 5, scale = 3, gap = 4;
  final rows = (frames.length / columns).ceil();
  const tileW = sceneWidth * scale, tileH = sceneHeight * scale;
  final sheet = _blankImage(
    columns * (tileW + gap) + gap,
    rows * (tileH + gap) + gap,
  );
  _fill(sheet, 0, 0, sheet.width, sheet.height, 0xf4f4f4);
  for (var i = 0; i < frames.length; i++) {
    final tile = _enlarge(_render(frames[i], office, guy, fx, screen), scale);
    img.compositeImage(
      sheet,
      tile,
      dstX: gap + (i % columns) * (tileW + gap),
      dstY: gap + (i ~/ columns) * (tileH + gap),
    );
  }
  return sheet;
}
