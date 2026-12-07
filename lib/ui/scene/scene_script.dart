/// What the office scene shows at each moment: the clock-in and clock-out
/// walks, and the guy's mood at the desk.
///
/// Pure Dart, because the sprite generator in tool/ previews it too.
library;

import 'dart:math';

import 'scene_layout.dart';

/// How the guy at the desk is doing.
enum Mood {
  /// Behind on hours: feet up on the desk, sipping coffee.
  chill,

  /// On track: typing away.
  working,

  /// Past the month's quota of hours: typing and sweating.
  sweating,

  /// Well past the quota: the monitor is on fire.
  onFire,
}

/// The mood for the month so far: the hours [worked] against the [quota],
/// the hours the user means to work this month, and the overtime [balance].
///
/// Past the quota he sweats, just as the home screen's quota bar turns red.
/// Short of it, he chills while behind on hours and works while on track.
Mood moodFor({
  required Duration balance,
  required Duration worked,
  required Duration? quota,
}) {
  if (quota != null && worked > quota) {
    return worked >= quota + fireMargin(quota) ? Mood.onFire : Mood.sweating;
  }
  return balance.isNegative ? Mood.chill : Mood.working;
}

/// How far past [quota] the hours go before the monitor catches fire: an
/// eighth of the quota again (21h past 168h), and at least 5h. The home
/// screen's quota bar is all red at the same point.
Duration fireMargin(Duration quota) =>
    Duration(minutes: max(quota.inMinutes ~/ 8, 5 * 60));

/// What the scene is doing.
enum ScenePhase {
  /// Clocked out: an empty desk.
  away,

  /// Walking in, punching the clock, and sitting down at the desk.
  arriving,

  /// At the desk, in a [Mood].
  atDesk,

  /// Getting up, punching the clock, and walking out.
  leaving,
}

class GuyPose {
  const GuyPose(this.frame, this.x, {this.facingLeft = false});

  final GuyFrame frame;

  /// The left edge of the frame, in scene pixels.
  final int x;

  /// Whether to mirror the frame, which faces right.
  final bool facingLeft;

  @override
  bool operator ==(Object other) =>
      other is GuyPose &&
      other.frame == frame &&
      other.x == x &&
      other.facingLeft == facingLeft;

  @override
  int get hashCode => Object.hash(frame, x, facingLeft);

  @override
  String toString() => 'GuyPose($frame, $x${facingLeft ? ', left' : ''})';
}

class FxSprite {
  const FxSprite(this.frame, this.at);

  final FxFrame frame;
  final ScenePoint at;

  @override
  bool operator ==(Object other) =>
      other is FxSprite && other.frame == frame && other.at == at;

  @override
  int get hashCode => Object.hash(frame, at);
}

/// Everything to draw on top of the background at one moment.
class SceneFrame {
  const SceneFrame({this.guy, this.screen, this.fx = const []});

  final GuyPose? guy;

  /// The monitor frame to show, or null when the monitor is off.
  final int? screen;

  final List<FxSprite> fx;

  @override
  bool operator ==(Object other) =>
      other is SceneFrame &&
      other.guy == guy &&
      other.screen == screen &&
      other.fx.length == fx.length &&
      Iterable.generate(fx.length).every((i) => other.fx[i] == fx[i]);

  @override
  int get hashCode => Object.hash(guy, screen, Object.hashAll(fx));
}

/// The scene [t] after [phase] began.
SceneFrame sceneAt(ScenePhase phase, Mood mood, Duration t) {
  switch (phase) {
    case ScenePhase.away:
      return const SceneFrame();
    case ScenePhase.atDesk:
      return _atDesk(mood, t);
    case ScenePhase.arriving:
      if (t >= arriveScript.duration) {
        return _atDesk(mood, t - arriveScript.duration);
      }
      return _walking(arriveScript.poseAt(t));
    case ScenePhase.leaving:
      if (t >= leaveScript.duration) return const SceneFrame();
      return _walking(leaveScript.poseAt(t));
  }
}

SceneFrame _walking(GuyPose pose) => SceneFrame(
  guy: pose,
  fx: [
    if (pose.frame == GuyFrame.punch) const FxSprite(FxFrame.spark, sparkAt),
  ],
);

SceneFrame _atDesk(Mood mood, Duration t) {
  final ms = t.inMilliseconds;
  final screen = (ms ~/ 400) % screenFrameCount;

  if (mood == Mood.chill) {
    // The mug steams on the desk until he picks it up for a sip.
    final sipping = ms % 4000 >= 3000;
    return SceneFrame(
      guy: GuyPose(sipping ? GuyFrame.relax2 : GuyFrame.relax1, deskX),
      screen: screen,
      fx: [
        if (!sipping)
          FxSprite(
            (ms ~/ 500).isEven ? FxFrame.coffee1 : FxFrame.coffee2,
            coffeeAt,
          ),
      ],
    );
  }

  return SceneFrame(
    guy: GuyPose((ms ~/ 200).isEven ? GuyFrame.type1 : GuyFrame.type2, deskX),
    screen: screen,
    fx: [
      if (mood == Mood.sweating || mood == Mood.onFire)
        FxSprite((ms ~/ 300).isEven ? FxFrame.sweat1 : FxFrame.sweat2, sweatAt),
      if (mood == Mood.onFire)
        FxSprite(
          const [FxFrame.fire1, FxFrame.fire2, FxFrame.fire3][(ms ~/ 120) % 3],
          fireAt,
        ),
    ],
  );
}

/// Walk in, punch the clock, walk to the desk.
const arriveScript = SceneScript([
  _Walk(offstageX, clockInX),
  _Hold(GuyFrame.reach, clockInX, Duration(milliseconds: 250)),
  _Hold(GuyFrame.punch, clockInX, Duration(milliseconds: 400)),
  _Hold(GuyFrame.reach, clockInX, Duration(milliseconds: 150)),
  _Walk(clockInX, deskX),
]);

/// Get up, walk to the clock, punch it, walk out.
const leaveScript = SceneScript([
  _Hold(GuyFrame.stand, deskX, Duration(milliseconds: 250)),
  _Walk(deskX, clockOutX),
  _Hold(
    GuyFrame.reach,
    clockOutX,
    Duration(milliseconds: 250),
    facingLeft: true,
  ),
  _Hold(
    GuyFrame.punch,
    clockOutX,
    Duration(milliseconds: 400),
    facingLeft: true,
  ),
  _Hold(
    GuyFrame.reach,
    clockOutX,
    Duration(milliseconds: 150),
    facingLeft: true,
  ),
  _Walk(clockOutX, offstageX),
]);

/// A sequence of steps played one after another.
class SceneScript {
  const SceneScript(this._steps);

  final List<_Step> _steps;

  Duration get duration =>
      _steps.fold(Duration.zero, (sum, step) => sum + step.duration);

  /// The pose [t] into the script; past the end, the last pose.
  GuyPose poseAt(Duration t) {
    for (final step in _steps) {
      if (t < step.duration) return step.poseAt(t);
      t -= step.duration;
    }
    return _steps.last.poseAt(_steps.last.duration);
  }
}

sealed class _Step {
  const _Step();

  Duration get duration;

  GuyPose poseAt(Duration t);
}

/// Walks from one x to another at a steady pace.
class _Walk extends _Step {
  const _Walk(this.fromX, this.toX);

  final int fromX;
  final int toX;

  static const _pixelsPerSecond = 24;
  static const _frameTime = 125; // ms
  static const _cycle = [
    GuyFrame.walkA,
    GuyFrame.stand,
    GuyFrame.walkB,
    GuyFrame.stand,
  ];

  @override
  Duration get duration => Duration(
    milliseconds: ((toX - fromX).abs() * 1000 / _pixelsPerSecond).round(),
  );

  @override
  GuyPose poseAt(Duration t) {
    final progress = duration == Duration.zero
        ? 1.0
        : (t.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0);
    return GuyPose(
      _cycle[(t.inMilliseconds ~/ _frameTime) % _cycle.length],
      (fromX + (toX - fromX) * progress).round(),
      facingLeft: toX < fromX,
    );
  }
}

/// Holds one frame in place.
class _Hold extends _Step {
  const _Hold(this.frame, this.x, this.duration, {this.facingLeft = false});

  final GuyFrame frame;
  final int x;
  final bool facingLeft;

  @override
  final Duration duration;

  @override
  GuyPose poseAt(Duration t) => GuyPose(frame, x, facingLeft: facingLeft);
}
