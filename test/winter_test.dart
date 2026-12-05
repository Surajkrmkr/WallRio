import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallrio/ui/widgets/diwali_widgets.dart';
import 'package:wallrio/ui/widgets/winter_widgets.dart';

void main() {
  group('Winter and Christmas dates', () {
    test('winter runs 1 Dec to the end of February', () {
      expect(Winter.activeAt(DateTime(2026, 11, 30, 23, 59)), isFalse);
      expect(Winter.activeAt(DateTime(2026, 12, 1)), isTrue);
      expect(Winter.activeAt(DateTime(2027, 2, 28, 23, 59)), isTrue);
      expect(Winter.activeAt(DateTime(2027, 3, 1)), isFalse);
    });

    test('Christmas runs 2 Dec to 2 Jan', () {
      expect(Winter.christmasAt(DateTime(2026, 12, 1, 23, 59)), isFalse);
      expect(Winter.christmasAt(DateTime(2026, 12, 2)), isTrue);
      expect(Winter.christmasAt(DateTime(2026, 12, 25)), isTrue);
      expect(Winter.christmasAt(DateTime(2027, 1, 2, 23, 59)), isTrue);
      expect(Winter.christmasAt(DateTime(2027, 1, 3)), isFalse);
    });

    test('the Christmas season sits inside winter', () {
      for (
        var d = Winter.christmasStart;
        d.isBefore(Winter.christmasEnd);
        d = d.add(const Duration(days: 1))
      ) {
        expect(Winter.activeAt(d), isTrue, reason: '$d');
      }
    });

    test('the Christmas icon has its own key', () {
      expect(Winter.christmasIconKey, 'icon_christmas');
      expect(Winter.christmasIconKey, isNot(Winter.iconKey));
    });
  });

  group('FestiveLights', () {
    testWidgets('shows only the child when switched off', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: FestiveLights(
            enabled: false,
            colors: christmasBulbColors,
            child: Text('WallRio'),
          ),
        ),
      );
      expect(find.text('WallRio'), findsOneWidget);
      // Switched off means no lights painter wrapping the child.
      final lights = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .where((p) => p.foregroundPainter != null);
      expect(lights, isEmpty);
    });

    testWidgets('paints the lights around the child when on', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: FestiveLights(
            enabled: true,
            colors: christmasBulbColors,
            child: Text('WallRio'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('WallRio'), findsOneWidget);
      final lights = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .where((p) => p.foregroundPainter != null);
      expect(lights, isNotEmpty);
    });

    test('Christmas bulbs are red, green and gold', () {
      expect(christmasBulbColors.toSet().length, 3);
    });
  });

  group('WinterSnowfall', () {
    testWidgets('shows only the child when switched off', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: WinterSnowfall(enabled: false, child: Text('WallRio')),
        ),
      );
      expect(find.text('WallRio'), findsOneWidget);
      final snow = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .where((p) => p.painter != null);
      expect(snow, isEmpty);
    });

    testWidgets('paints snow over the child when on', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: WinterSnowfall(enabled: true, child: Text('WallRio')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('WallRio'), findsOneWidget);
      final snow = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .where((p) => p.painter != null);
      expect(snow, isNotEmpty);
      // Tear down while the animation runs: no ticker errors.
      await tester.pumpWidget(const SizedBox());
    });
  });
}
