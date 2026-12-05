import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'christmas_widgets.dart';

class Winter {
  Winter._();

  static const bool forceOn = bool.fromEnvironment('FORCE_WINTER_THEME');
  static const String iconKey = 'icon_winter';
  static final DateTime start = DateTime(2026, 12, 1);
  static final DateTime end = DateTime(2027, 3, 1);
  static final DateTime christmasStart = DateTime(2026, 12, 2);
  static final DateTime christmasEnd = DateTime(2027, 1, 3);

  static bool activeAt(DateTime date) =>
      !date.isBefore(start) && date.isBefore(end);

  static bool christmasAt(DateTime date) =>
      !date.isBefore(christmasStart) && date.isBefore(christmasEnd);

  /// Preview the Christmas touches outside 2 Dec - 2 Jan:
  /// `flutter run --dart-define=FORCE_CHRISTMAS_THEME=true`
  static const bool forceChristmas = bool.fromEnvironment(
    'FORCE_CHRISTMAS_THEME',
  );

  /// Launcher icon key used during the Christmas season (Android aliases in
  /// MainActivity, iOS alternate icon "Christmas").
  static const String christmasIconKey = 'icon_christmas';

  /// Winter (1 Dec to end of Feb) switches itself on and off by date, like
  /// Diwali did, so no remote config or follow-up release is needed.
  static bool get active =>
      forceOn || forceChristmas || activeAt(DateTime.now());

  /// Christmas season (2 Dec to 2 Jan) sits inside winter.
  static bool get christmasActive =>
      forceChristmas || christmasAt(DateTime.now());
}

class WinterSnowfall extends StatefulWidget {
  final Widget child;

  /// Whether the snow falls. Defaults to the whole winter; the Christmas
  /// season passes its own, shorter check.
  final bool? enabled;

  /// Stops the animation and hides the snow without rebuilding [child]'s
  /// place in the tree (used while another tab is showing).
  final bool paused;

  const WinterSnowfall({
    super.key,
    required this.child,
    this.enabled,
    this.paused = false,
  });

  @override
  State<WinterSnowfall> createState() => _WinterSnowfallState();
}

class _WinterSnowfallState extends State<WinterSnowfall>
    with SingleTickerProviderStateMixin {
  // Created only when the snow is on, so an off-season widget never starts a
  // ticker (or builds one while being disposed).
  AnimationController? _c;

  // The painter listens to this, which is updated at about 30 frames a second
  // however fast the screen refreshes (a few dots do not need 120 Hz).
  final ValueNotifier<double> _tick = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  AnimationController get _controller {
    final existing = _c;
    if (existing != null) return existing;
    final c = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 34),
    );
    c.addListener(() {
      final now = c.lastElapsedDuration ?? Duration.zero;
      if ((now - _last).inMilliseconds >= 33 || now < _last) {
        _last = now;
        _tick.value = c.value;
      }
    });
    return _c = c;
  }

  @override
  void dispose() {
    _c?.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!(widget.enabled ?? Winter.active)) return widget.child;
    final still = widget.paused || Christmas.reduceMotionOf(context);
    if (still) {
      _c?.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (!still)
          IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _SnowPainter(
                    _tick,
                    (14 * Christmas.scaleOf(context)).round(),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class WinterMark extends StatelessWidget {
  const WinterMark({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Icon(
        Winter.christmasActive ? Icons.park_rounded : Icons.ac_unit_rounded,
        size: Winter.christmasActive ? 22 : 19,
        color: Winter.christmasActive
            ? const Color(0xFF438B67)
            : const Color(0xFF43AFC3),
      ),
    );
  }
}

class _Snowflake {
  final double x;
  final double phase;
  final double speed;
  final double radius;
  final double drift;
  final double opacity;

  const _Snowflake(
    this.x,
    this.phase,
    this.speed,
    this.radius,
    this.drift,
    this.opacity,
  );
}

class _SnowPainter extends CustomPainter {
  final Listenable animation;
  final ValueNotifier<double> _value;
  late final List<_Snowflake> _flakes = _makeFlakes();
  final Paint _paint = Paint()
    ..strokeWidth = 0.8
    ..strokeCap = StrokeCap.round;

  final int count;

  _SnowPainter(ValueNotifier<double> tick, this.count)
    : animation = tick,
      _value = tick,
      super(repaint: tick);

  List<_Snowflake> _makeFlakes() {
    final random = math.Random(2601);
    return List.generate(
      count,
      (_) => _Snowflake(
        random.nextDouble(),
        random.nextDouble(),
        0.12 + random.nextDouble() * 0.28,
        0.8 + random.nextDouble() * 1.7,
        random.nextDouble() * 0.025,
        0.12 + random.nextDouble() * 0.2,
      ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final flake in _flakes) {
      final progress = (_value.value * flake.speed + flake.phase) % 1;
      final sway = math.sin(progress * math.pi * 2) * flake.drift;
      final center = Offset(
        ((flake.x + sway) % 1) * size.width,
        progress * size.height,
      );
      final paint = _paint
        ..color = const Color(0xFFBDEAF0).withValues(alpha: flake.opacity);
      canvas.drawCircle(center, flake.radius, paint);
      if (flake.radius > 1.8) {
        canvas.drawLine(
          center.translate(-flake.radius, 0),
          center.translate(flake.radius, 0),
          paint,
        );
        canvas.drawLine(
          center.translate(0, -flake.radius),
          center.translate(0, flake.radius),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) => false;
}
