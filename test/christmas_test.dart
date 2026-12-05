import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallrio/ui/widgets/christmas_widgets.dart';

Widget host(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('ChristmasSleigh', () {
    testWidgets('shows only the child when switched off', (tester) async {
      await tester.pumpWidget(
        host(const ChristmasSleigh(enabled: false, child: Text('WallRio'))),
      );
      expect(find.text('WallRio'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('flies once, then rests with nothing animating', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(const ChristmasSleigh(enabled: true, child: Text('WallRio'))),
      );
      // Quiet before the first flight.
      expect(find.byType(Image), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      // The first flight starts after a short delay.
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.byType(Image), findsOneWidget);
      // After the flight the sprite is gone and no animation keeps ticking.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(Image), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('WallRio'), findsOneWidget);
      // Tear down while a rest timer is pending: nothing is left running.
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('ChristmasMascot', () {
    test('the same title always gets the same character', () {
      for (final t in ['Trending Live', 'Explore Feed', 'Categories']) {
        expect(ChristmasMascot.kindFor(t), ChristmasMascot.kindFor(t));
      }
    });

    test('the cast is mixed across titles', () {
      final kinds = {
        for (final t in [
          'Trending Live',
          'Desktop Wallpapers',
          'Explore Feed',
          'Categories',
          'Collections',
          'Live',
          'Settings',
        ])
          ChristmasMascot.kindFor(t),
      };
      expect(kinds.length, greaterThan(1));
    });

    testWidgets('draws nothing when switched off', (tester) async {
      await tester.pumpWidget(
        host(const ChristmasMascot(kind: MascotKind.snowman, enabled: false)),
      );
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('dances between two frames, then stands still', (tester) async {
      await tester.pumpWidget(
        host(const ChristmasMascot(kind: MascotKind.penguin, enabled: true)),
      );
      // Still before its start delay.
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(seconds: 5)); // start delay passes
      String path() {
        var provider = tester.widget<Image>(find.byType(Image)).image;
        // cacheWidth wraps the asset in a ResizeImage.
        if (provider is ResizeImage) provider = provider.imageProvider;
        return (provider as AssetImage).assetName;
      }

      final seen = <String>{};
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 150));
        seen.add(path());
      }
      expect(seen.length, 2); // both frames shown
      expect(seen.every((p) => p.contains('char_penguin')), isTrue);
      // Tear down mid-dance without errors.
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('ChristmasNavIcon', () {
    testWidgets('shows the icon selected and unselected', (tester) async {
      for (final sel in [true, false]) {
        await tester.pumpWidget(
          host(ChristmasNavIcon(asset: Christmas.navAssets[0], selected: sel)),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(Image), findsOneWidget);
      }
    });

    test('there is one 3D icon per tab', () {
      expect(Christmas.navAssets.length, 5);
      expect(Christmas.navAssets.toSet().length, 5);
    });
  });

  group('SnowDrape', () {
    testWidgets('shows only the child when switched off', (tester) async {
      await tester.pumpWidget(
        host(
          const SnowDrape(
            enabled: false,
            radius: 20,
            child: SizedBox(width: 100, height: 40),
          ),
        ),
      );
      final painters = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .where((p) => p.painter is SnowDrapePainter);
      expect(painters, isEmpty);
    });

    testWidgets('paints caps on the top edge only, never down the sides', (
      tester,
    ) async {
      await tester.runAsync(() => SnowSprites.instance.load());
      expect(SnowSprites.instance.ready, isTrue);
      const w = 300, h = 200, top = 40; // 40 px of room above the edge
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec)..translate(0, top.toDouble());
      SnowDrapePainter(
        radius: 28,
        thickness: 14,
      ).paint(canvas, const Size(300, 200));
      final img = await tester.runAsync(
        () => rec.endRecording().toImage(w, h + top),
      );
      final bytes = (await tester.runAsync(() => img!.toByteData()))!;
      bool painted(int x, int y) => bytes.getUint8((y * w + x) * 4 + 3) > 20;
      var above = 0, deepBelow = 0, sides = 0;
      for (var y = 0; y < h + top; y++) {
        for (var x = 0; x < w; x++) {
          if (!painted(x, y)) continue;
          if (y < top) above++;
          // Drips may hang a little, but nothing reaches far into the card.
          if (y > top + 14 * 2.5) deepBelow++;
          // The corners stay bare below the shoulder.
          if (y > top + 14 * 1.8 && (x < 14 || x > w - 14)) sides++;
        }
      }
      expect(above, greaterThan(300)); // snow rises above the edge
      expect(deepBelow, 0);
      expect(sides, 0);
    });

    testWidgets('the same layout is reused for the same size', (tester) async {
      final p = SnowDrapePainter(radius: 28, thickness: 14);
      expect(
        p.shouldRepaint(SnowDrapePainter(radius: 28, thickness: 14)),
        isFalse,
      );
      expect(
        p.shouldRepaint(SnowDrapePainter(radius: 28, thickness: 20)),
        isTrue,
      );
    });
  });

  group('tablet scaling', () {
    Future<double> scaleFor(WidgetTester tester, Size size) async {
      late double k;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size),
          child: Builder(
            builder: (context) {
              k = Christmas.scaleOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return k;
    }

    testWidgets('phones 1x, tablets bigger, large iPads biggest', (
      tester,
    ) async {
      expect(await scaleFor(tester, const Size(412, 900)), 1.0);
      expect(await scaleFor(tester, const Size(599, 1000)), 1.0);
      expect(await scaleFor(tester, const Size(800, 1280)), 1.3);
      expect(await scaleFor(tester, const Size(834, 1194)), 1.3);
      expect(await scaleFor(tester, const Size(1024, 1366)), 1.5);
    });

    testWidgets('uses the shortest side, so a landscape phone stays 1x', (
      tester,
    ) async {
      expect(await scaleFor(tester, const Size(900, 412)), 1.0);
    });
  });
}
