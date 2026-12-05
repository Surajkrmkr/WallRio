import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallrio/services/responsive.dart';

typedef _Layout = ({bool tablet, int columns, double content, double sheet});

Future<_Layout> _layoutAt(WidgetTester tester, Size size) async {
  late _Layout result;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size),
      child: Builder(
        builder: (context) {
          result = (
            tablet: ResponsiveHelper.isTablet(context),
            columns: ResponsiveHelper.getGridCrossAxisCount(context),
            content: ResponsiveHelper.getMaxContentWidth(context),
            sheet: ResponsiveHelper.getMaxSheetWidth(context),
          );
          return const SizedBox();
        },
      ),
    ),
  );
  return result;
}

void main() {
  testWidgets('iPhone Duo folded uses the phone layout', (tester) async {
    final l = await _layoutAt(tester, const Size(466, 678));
    expect(l.tablet, isFalse);
    expect(l.columns, 3);
    expect(l.content, double.infinity);
    expect(l.sheet, double.infinity);
  });

  testWidgets('iPhone Duo unfolded uses the expanded layout', (tester) async {
    final l = await _layoutAt(tester, const Size(669, 951));
    expect(l.tablet, isTrue);
    expect(l.columns, 4);
    expect(l.content, 760);
    expect(l.sheet, 540);
  });

  testWidgets('iPhone Duo unfolded landscape adds columns', (tester) async {
    final l = await _layoutAt(tester, const Size(951, 669));
    expect(l.columns, 5);
  });

  testWidgets('wide but short windows still widen the grid', (tester) async {
    final l = await _layoutAt(tester, const Size(678, 382));
    expect(l.tablet, isFalse);
    expect(l.columns, 4);
    expect(l.sheet, 540);
  });
}
