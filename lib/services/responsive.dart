import 'package:material_ui/material_ui.dart';

class ResponsiveHelper {
  /// Returns true for an expanded window (shortest side >= 600dp).
  static bool isTablet(BuildContext context) {
    return MediaQuery.of(context).size.shortestSide >= 600;
  }

  /// Calculates the grid cross-axis count.
  /// Compact windows use [defaultPhone]; wider windows use 4, 5, or 6.
  static int getGridCrossAxisCount(BuildContext context, {int defaultPhone = 3}) {
    final width = MediaQuery.of(context).size.width;
    if (width >= 1100) return 6;
    if (width >= 850) return 5;
    if (width < 600) return defaultPhone;
    return 4;
  }

  /// Maximum content width for expanded windows.
  static double getMaxContentWidth(BuildContext context) {
    if (MediaQuery.of(context).size.width < 600) return double.infinity;
    return 760.0;
  }

  /// Maximum sheet width for expanded windows.
  static double getMaxSheetWidth(BuildContext context) {
    if (MediaQuery.of(context).size.width < 600) return double.infinity;
    return 540.0;
  }
}
