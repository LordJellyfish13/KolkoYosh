import 'package:flutter_test/flutter_test.dart';
import 'package:kolko_yosh/ui/scene/office_scene.dart';
import 'package:kolko_yosh/ui/scene/scene_layout.dart';
import 'package:kolko_yosh/ui/scene/scene_script.dart';
import 'package:material_ui/material_ui.dart';

Widget scene({required bool clockedIn}) => Directionality(
  textDirection: TextDirection.ltr,
  child: OfficeScene(clockedIn: clockedIn, mood: Mood.working),
);

SceneFrame shown(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<ScenePainter>()
    .single
    .frame;

void main() {
  testWidgets('starts at the desk when already clocked in', (tester) async {
    await tester.pumpWidget(scene(clockedIn: true));
    expect(shown(tester).guy?.x, deskX);
  });

  testWidgets('walks in on clock-in and out on clock-out', (tester) async {
    await tester.pumpWidget(scene(clockedIn: false));
    expect(shown(tester).guy, isNull);

    await tester.pumpWidget(scene(clockedIn: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(shown(tester).guy?.x, lessThan(clockInX));

    await tester.pump(arriveScript.duration);
    expect(shown(tester).guy?.x, deskX);

    await tester.pumpWidget(scene(clockedIn: false));
    await tester.pump(const Duration(milliseconds: 600));
    expect(shown(tester).guy?.facingLeft, isTrue);

    await tester.pump(leaveScript.duration);
    expect(shown(tester).guy, isNull);
  });
}
