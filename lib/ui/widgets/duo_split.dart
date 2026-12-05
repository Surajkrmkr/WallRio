import 'dart:ui' show DisplayFeatureState, DisplayFeatureType;

import 'package:material_ui/material_ui.dart';
import 'package:wallrio/services/duo_hinge.dart';

/// Half-open foldable layout: the app on one side of the crease and a
/// wallpaper preview pane on the other, so nothing is drawn across the fold.
///
/// Book posture (vertical crease): app left, preview right. Tabletop posture
/// (horizontal crease): preview on top, app on the bottom half.
class DuoSplit extends StatefulWidget {
  const DuoSplit({super.key, required this.child});

  final Widget child;

  static final _pane = GlobalKey<NavigatorState>();
  static final _app = GlobalKey();
  static _DuoSplitState? _state;

  /// Whether wallpapers open in the preview pane right now.
  static bool get active => _state?._hinge != null;

  /// Opens [route] in the preview pane; [fullScreen] rebuilds it for the full
  /// screen if the device is opened flat while it is showing.
  static void openInPane(Route<void> route, Route<void> Function() fullScreen) {
    final pane = _pane.currentState;
    if (pane == null) return;
    pane.popUntil((r) => r.isFirst);
    _state?._fullScreen = fullScreen;
    pane.push(route);
  }

  @override
  State<DuoSplit> createState() => _DuoSplitState();
}

class _DuoSplitState extends State<DuoSplit> {
  static const _gap = 24.0;

  Rect? _hinge;
  Route<void> Function()? _fullScreen;

  @override
  void initState() {
    super.initState();
    DuoSplit._state = this;
  }

  @override
  void dispose() {
    if (DuoSplit._state == this) DuoSplit._state = null;
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hinge = MediaQuery.displayFeaturesOf(context)
        .where(
          (f) =>
              f.type == DisplayFeatureType.hinge &&
              f.state == DisplayFeatureState.postureHalfOpened,
        )
        .map((f) => f.bounds)
        .firstOrNull;
    if (_hinge != null && hinge == null) _handOver();
    _hinge = hinge;
  }

  /// Opened flat or closed: show whatever was in the pane full screen instead.
  void _handOver() {
    final fullScreen = _fullScreen;
    final pane = DuoSplit._pane.currentState;
    if (fullScreen == null || pane == null || !pane.canPop()) return;
    _fullScreen = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      pane.popUntil((r) => r.isFirst);
      Navigator.of(context, rootNavigator: true).push(fullScreen());
    });
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final hinge = _hinge;
    final app = KeyedSubtree(key: DuoSplit._app, child: widget.child);
    // Devices without a hinge never get the pane.
    if (DuoHinge.state.value == null) return app;
    if (hinge == null) {
      // Pane stays mounted (offstage) so its state survives posture changes.
      return Stack(
        fit: StackFit.expand,
        children: [
          app,
          Offstage(child: _paneNavigator()),
        ],
      );
    }

    final book = hinge.height >= hinge.width;
    final size = mq.size;
    // Book: crease is a vertical line at hinge.left. Tabletop: horizontal at hinge.top.
    final first = (book ? hinge.left : hinge.top) - _gap / 2;
    final second = (book ? size.width : size.height) - first - _gap;
    final noHinge = mq.copyWith(displayFeatures: const []);

    Widget pane(Widget child, double extent, {required bool leading}) {
      final paneSize = book
          ? Size(extent, size.height)
          : Size(size.width, extent);
      final padding = book
          ? mq.padding.copyWith(
              left: leading ? mq.padding.left : 0,
              right: leading ? 0 : mq.padding.right,
            )
          : mq.padding.copyWith(
              top: leading ? mq.padding.top : 0,
              bottom: leading ? 0 : mq.padding.bottom,
            );
      return SizedBox(
        width: paneSize.width,
        height: paneSize.height,
        child: MediaQuery(
          data: noHinge.copyWith(size: paneSize, padding: padding),
          child: ClipRect(child: child),
        ),
      );
    }

    final gap = SizedBox(width: book ? _gap : null, height: book ? null : _gap);
    return Flex(
      direction: book ? Axis.horizontal : Axis.vertical,
      children: book
          ? [
              pane(app, first, leading: true),
              gap,
              pane(_paneNavigator(), second, leading: false),
            ]
          : [
              pane(_paneNavigator(), first, leading: true),
              gap,
              pane(app, second, leading: false),
            ],
    );
  }

  Widget _paneNavigator() => HeroControllerScope.none(
    child: Navigator(
      key: DuoSplit._pane,
      onGenerateRoute: (_) => PageRouteBuilder(
        pageBuilder: (context, _, _) => const _PanePlaceholder(),
      ),
    ),
  );
}

class _PanePlaceholder extends StatelessWidget {
  const _PanePlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wallpaper_rounded, size: 44, color: muted),
              const SizedBox(height: 14),
              Text(
                'Pick a wallpaper',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'It opens here, so you can keep browsing on the other side.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
