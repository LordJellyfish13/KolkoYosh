import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'scene_layout.dart';
import 'scene_script.dart';

/// The pixel-art office. The guy walks in and punches the clock when
/// [clockedIn] turns true, walks out when it turns false, and shows [mood]
/// while at the desk.
class OfficeScene extends StatefulWidget {
  const OfficeScene({super.key, required this.clockedIn, required this.mood});

  final bool clockedIn;
  final Mood mood;

  @override
  State<OfficeScene> createState() => _OfficeSceneState();
}

class _OfficeSceneState extends State<OfficeScene>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  SceneImages? _images;

  late ScenePhase _phase;
  Duration _elapsed = Duration.zero;
  Duration _phaseStart = Duration.zero;
  late SceneFrame _frame;

  @override
  void initState() {
    super.initState();
    SceneImages.load().then((images) {
      if (mounted) setState(() => _images = images);
    });
    _enter(widget.clockedIn ? ScenePhase.atDesk : ScenePhase.away);
  }

  @override
  void didUpdateWidget(OfficeScene old) {
    super.didUpdateWidget(old);
    if (old.clockedIn != widget.clockedIn) {
      _enter(widget.clockedIn ? ScenePhase.arriving : ScenePhase.leaving);
    }
  }

  void _enter(ScenePhase phase) {
    _phase = phase;
    if (phase == ScenePhase.away) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      // A restarted ticker counts from zero again.
      _elapsed = Duration.zero;
      _ticker.start();
    }
    _phaseStart = _elapsed;
    _frame = sceneAt(_phase, widget.mood, Duration.zero);
  }

  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    final t = elapsed - _phaseStart;
    if (_phase == ScenePhase.leaving && t >= leaveScript.duration) {
      // Nothing moves in an empty office, so stop ticking.
      _phase = ScenePhase.away;
      _ticker.stop();
    }
    final frame = sceneAt(_phase, widget.mood, t);
    if (frame != _frame) setState(() => _frame = frame);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Each art pixel covers a whole number of physical pixels, so they
        // all come out the same size.
        final ratio = MediaQuery.devicePixelRatioOf(context);
        final byWidth = (constraints.maxWidth * ratio / sceneWidth).floor();
        final byHeight = constraints.hasBoundedHeight
            ? (constraints.maxHeight * ratio / sceneHeight).floor()
            : byWidth;
        final physical = (byWidth < byHeight ? byWidth : byHeight).clamp(
          1,
          (6 * ratio).floor(),
        );
        final scale = physical / ratio;
        return CustomPaint(
          size: Size(sceneWidth * scale, sceneHeight * scale),
          painter: ScenePainter(_images, _frame),
        );
      },
    );
  }
}

class ScenePainter extends CustomPainter {
  ScenePainter(this._images, this.frame);

  final SceneImages? _images;
  final SceneFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    final images = _images;
    if (images == null) return;

    canvas.scale(size.width / sceneWidth);
    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;

    canvas.drawImage(images.office, Offset.zero, paint);
    if (frame.screen case final index?) {
      _drawFrame(
        canvas,
        paint,
        images.screen,
        index,
        screenWidth,
        screenHeight,
        screenAt.x,
        screenAt.y,
      );
    }
    if (frame.guy case final pose?) {
      _drawFrame(
        canvas,
        paint,
        images.guy,
        pose.frame.index,
        guyWidth,
        guyHeight,
        pose.x,
        guyY,
        mirror: pose.facingLeft,
      );
    }
    for (final fx in frame.fx) {
      _drawFrame(
        canvas,
        paint,
        images.fx,
        fx.frame.index,
        fxSize,
        fxSize,
        fx.at.x,
        fx.at.y,
      );
    }
  }

  /// Draws frame [index] of a sheet of [w] x [h] frames laid out left to
  /// right, with its top-left corner at ([x], [y]).
  void _drawFrame(
    Canvas canvas,
    Paint paint,
    ui.Image sheet,
    int index,
    int w,
    int h,
    int x,
    int y, {
    bool mirror = false,
  }) {
    final src = Rect.fromLTWH(index * w * 1.0, 0, w * 1.0, h * 1.0);
    canvas.save();
    canvas.translate(x * 1.0 + (mirror ? w : 0), y * 1.0);
    if (mirror) canvas.scale(-1, 1);
    canvas.drawImageRect(sheet, src, Offset.zero & src.size, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(ScenePainter old) =>
      old.frame != frame || old._images != _images;
}

/// The decoded sprite sheets, loaded once for the whole app.
class SceneImages {
  const SceneImages(this.office, this.guy, this.fx, this.screen);

  final ui.Image office;
  final ui.Image guy;
  final ui.Image fx;
  final ui.Image screen;

  static Future<SceneImages>? _loading;

  static Future<SceneImages> load() => _loading ??= _load();

  static Future<SceneImages> _load() async {
    final [office, guy, fx, screen] = await Future.wait([
      for (final name in ['office', 'guy', 'fx', 'screen'])
        _decode('assets/sprites/$name.png'),
    ]);
    return SceneImages(office, guy, fx, screen);
  }

  static Future<ui.Image> _decode(String asset) async {
    final buffer = await ui.ImmutableBuffer.fromAsset(asset);
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}
