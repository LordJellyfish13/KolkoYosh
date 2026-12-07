import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/ui/scene/scene_layout.dart';
import 'package:kolko_yosh/ui/scene/scene_script.dart';

Duration h(num hours) => Duration(minutes: (hours * 60).round());
Duration ms(int milliseconds) => Duration(milliseconds: milliseconds);

void main() {
  group('moodFor', () {
    // A quota of all the hours for the month; on fire 21h past it.
    final quota = h(168);

    test('chills while behind on hours', () {
      expect(moodFor(balance: h(-1), worked: h(100), quota: quota), Mood.chill);
      expect(moodFor(balance: h(-1), worked: h(100), quota: null), Mood.chill);
    });

    test('works while on track, or without a quota', () {
      expect(
        moodFor(balance: Duration.zero, worked: Duration.zero, quota: quota),
        Mood.working,
      );
      expect(
        moodFor(balance: h(5), worked: h(167.9), quota: quota),
        Mood.working,
      );
      expect(
        moodFor(balance: h(100), worked: h(300), quota: null),
        Mood.working,
      );
    });

    test('reaching the quota exactly is not past it', () {
      expect(moodFor(balance: h(0), worked: quota, quota: quota), Mood.working);
    });

    test('sweats past the quota, and is on fire an eighth past it', () {
      expect(
        moodFor(balance: h(1), worked: h(168.1), quota: quota),
        Mood.sweating,
      );
      expect(
        moodFor(balance: h(1), worked: h(188.9), quota: quota),
        Mood.sweating,
      );
      expect(moodFor(balance: h(1), worked: h(189), quota: quota), Mood.onFire);
    });

    test('past the quota counts more than being behind', () {
      // Possible with a quota below the month's regular hours.
      expect(
        moodFor(balance: h(-2), worked: h(170), quota: quota),
        Mood.sweating,
      );
    });

    test('needs at least 5h past a small quota to catch fire', () {
      expect(
        moodFor(balance: h(1), worked: h(24.9), quota: h(20)),
        Mood.sweating,
      );
      expect(moodFor(balance: h(1), worked: h(25), quota: h(20)), Mood.onFire);
    });

    test('with a zero quota, any hour counts as past it', () {
      expect(
        moodFor(balance: h(0), worked: Duration.zero, quota: Duration.zero),
        Mood.working,
      );
      expect(
        moodFor(balance: h(1), worked: h(1), quota: Duration.zero),
        Mood.sweating,
      );
    });
  });

  test('an empty office when away', () {
    expect(
      sceneAt(ScenePhase.away, Mood.working, ms(1234)),
      const SceneFrame(),
    );
  });

  group('arriving', () {
    SceneFrame at(Duration t) => sceneAt(ScenePhase.arriving, Mood.working, t);

    test('walks in from offstage, facing right', () {
      final first = at(Duration.zero).guy!;
      expect(first.x, offstageX);
      expect(first.facingLeft, isFalse);
      expect(first.frame, GuyFrame.walkA);

      final later = at(ms(600)).guy!;
      expect(later.x, greaterThan(offstageX));
      expect(later.x, lessThan(clockInX));
    });

    test('punches the clock with a spark on the way to the desk', () {
      final frames = [
        for (var t = Duration.zero; t < arriveScript.duration; t += ms(50))
          at(t),
      ];
      final punches = frames.where((f) => f.guy!.frame == GuyFrame.punch);
      expect(punches, isNotEmpty);
      expect(punches.map((f) => f.guy!.x).toSet(), {clockInX});
      expect(
        punches.every((f) => f.fx.any((fx) => fx.frame == FxFrame.spark)),
        isTrue,
      );
      // The monitor stays off until he sits down.
      expect(frames.every((f) => f.screen == null), isTrue);
    });

    test('ends up typing at the desk with the monitor on', () {
      final seated = at(arriveScript.duration);
      expect(seated.guy, const GuyPose(GuyFrame.type1, deskX));
      expect(seated.screen, isNotNull);
    });
  });

  group('leaving', () {
    SceneFrame at(Duration t) => sceneAt(ScenePhase.leaving, Mood.working, t);

    test('gets up, then walks out facing left', () {
      expect(at(Duration.zero).guy, const GuyPose(GuyFrame.stand, deskX));
      final walking = at(ms(400)).guy!;
      expect(walking.facingLeft, isTrue);
      expect(walking.x, lessThan(deskX));
    });

    test('punches the clock facing it', () {
      final punches = [
        for (var t = Duration.zero; t < leaveScript.duration; t += ms(50))
          at(t).guy!,
      ].where((pose) => pose.frame == GuyFrame.punch);
      expect(punches, isNotEmpty);
      expect(
        punches.every((pose) => pose.x == clockOutX && pose.facingLeft),
        isTrue,
      );
    });

    test('leaves an empty office', () {
      expect(at(leaveScript.duration), const SceneFrame());
    });
  });

  group('at the desk', () {
    SceneFrame at(Mood mood, int t) => sceneAt(ScenePhase.atDesk, mood, ms(t));

    test('typing alternates between two frames', () {
      expect(at(Mood.working, 0).guy!.frame, GuyFrame.type1);
      expect(at(Mood.working, 200).guy!.frame, GuyFrame.type2);
      expect(at(Mood.working, 0).fx, isEmpty);
    });

    test('chilling: coffee steams on the desk, then he sips it', () {
      final resting = at(Mood.chill, 0);
      expect(resting.guy!.frame, GuyFrame.relax1);
      expect(resting.fx.single.frame, FxFrame.coffee1);

      final sipping = at(Mood.chill, 3200);
      expect(sipping.guy!.frame, GuyFrame.relax2);
      expect(sipping.fx, isEmpty);
    });

    test('sweating adds sweat; on fire adds sweat and fire', () {
      expect(at(Mood.sweating, 0).fx.map((f) => f.frame), [FxFrame.sweat1]);
      expect(at(Mood.onFire, 0).fx.map((f) => f.frame), [
        FxFrame.sweat1,
        FxFrame.fire1,
      ]);
    });
  });

  test(
    'frames at the same moment are equal, so the scene can skip repaints',
    () {
      expect(
        sceneAt(ScenePhase.atDesk, Mood.onFire, ms(10)),
        sceneAt(ScenePhase.atDesk, Mood.onFire, ms(20)),
      );
      expect(
        sceneAt(ScenePhase.atDesk, Mood.onFire, ms(10)),
        isNot(sceneAt(ScenePhase.atDesk, Mood.onFire, ms(130))),
      );
    },
  );
}
