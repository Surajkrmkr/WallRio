import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:wallrio/provider/navigation.dart';
import 'package:wallrio/services/app_theme_tokens.dart';

/// Tab rail for iPhone Duo, drawn in the status-bar strip under the system
/// icons like the Duo's own apps: a vertical take on the iOS Liquid Glass tab
/// bar, with one glass capsule and a selection lens that follows the finger.
class DuoSideRail extends StatelessWidget {
  const DuoSideRail({super.key, required this.width});

  final double width;

  /// Set by NavigationPage while its route is on top.
  static final visible = ValueNotifier<bool>(false);
  static Object? _owner;

  static void show(Object owner, bool value) {
    _owner = owner;
    visible.value = value;
  }

  /// Hides the rail after the frame, unless a newer page has taken it over.
  static void release(Object owner) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_owner != owner) return;
      _owner = null;
      visible.value = false;
    });
  }

  /// Width of the Duo status-bar strip, or null on every other device.
  ///
  /// Only the iPhone Duo puts a safe-area inset on one side alone; notched
  /// iPhones in landscape inset both sides, and other platforms are excluded.
  static double? stripWidth(MediaQueryData mq) {
    if (!Platform.isIOS) return null;
    final left = mq.padding.left, right = mq.padding.right;
    if (left > 0 && right == 0) return left;
    if (right > 0 && left == 0) return right;
    return null;
  }

  /// Whether the Duo rail replaces the bottom tab bar; read below the root.
  static bool isActive(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_DuoRailScope>()?.active ??
      false;

  /// Marks the subtree so NavigationPage knows to drop its bottom tab bar.
  static Widget scope({required bool active, required Widget child}) =>
      _DuoRailScope(active: active, child: child);

  @override
  Widget build(BuildContext context) => Consumer<Navigation>(
    builder: (context, nav, _) => SizedBox(
      width: 60,
      // 5 items of 48pt, 2pt gaps and 6pt glass padding.
      height: 5 * 48 + 4 * 2 + 12,
      child: _NativeRail(index: nav.index, onSelect: nav.selectTab),
    ),
  );
}

/// Hosts the SwiftUI rail registered in ios/Runner/AppDelegate.swift.
class _NativeRail extends StatefulWidget {
  const _NativeRail({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  @override
  State<_NativeRail> createState() => _NativeRailState();
}

class _NativeRailState extends State<_NativeRail> {
  // Same SF Symbols and order as the iOS bottom tab bar.
  static const _symbols = [
    'safari.fill',
    'livephoto',
    'square.grid.2x2.fill',
    'list.bullet',
    'desktopcomputer',
  ];
  static const _labels = [
    'Explore',
    'Live',
    'Collections',
    'Categories',
    'Desktop',
  ];

  MethodChannel? _channel;

  Map<String, Object> _state(BuildContext context) => {
    'index': widget.index,
    'tint': context.appColors.accent.toARGB32(),
    'isDark': Theme.of(context).brightness == Brightness.dark,
  };

  @override
  void didUpdateWidget(_NativeRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    _channel?.invokeMethod('update', _state(context));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _channel?.invokeMethod('update', _state(context));
  }

  @override
  Widget build(BuildContext context) => UiKitView(
    viewType: 'wallrio/duo_tab_rail',
    creationParams: {
      ..._state(context),
      'symbols': _symbols,
      'labels': _labels,
    },
    creationParamsCodec: const StandardMessageCodec(),
    onPlatformViewCreated: (id) {
      _channel = MethodChannel('wallrio/duo_tab_rail_$id')
        ..setMethodCallHandler((call) async {
          if (call.method == 'select') widget.onSelect(call.arguments as int);
        });
    },
  );
}

class _DuoRailScope extends InheritedWidget {
  const _DuoRailScope({required this.active, required super.child});

  final bool active;

  @override
  bool updateShouldNotify(_DuoRailScope oldWidget) =>
      active != oldWidget.active;
}
