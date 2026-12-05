import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:wallrio/ui/widgets/winter_widgets.dart';

/// Christmas-season touches: Santa's sleigh flying over the WallRio wordmark,
/// little dancing characters beside titles and 3D nav icons. Everything is
/// gated by [Winter.christmasActive] (2 Dec to 2 Jan), so it switches itself
/// on and off with no release.
class Christmas {
  Christmas._();

  static const String dir = 'assets/christmas/';

  /// Nav icon files by tab index (0 Explore, 1 Live, 2 Collections,
  /// 3 Categories, 4 Desktop).
  static const List<String> navAssets = [
    '${dir}nav_explore.webp',
    '${dir}nav_live.webp',
    '${dir}nav_collections.webp',
    '${dir}nav_categories.webp',
    '${dir}nav_desktop.webp',
  ];

  /// How much to enlarge the Christmas pieces: 1 on phones, more on tablets
  /// (iPad and Android), where the same pixel sizes would look tiny.
  static double scaleOf(BuildContext context) {
    final shortest = MediaQuery.sizeOf(context).shortestSide;
    if (shortest >= 900) return 1.5;
    if (shortest >= 600) return 1.3;
    return 1.0;
  }

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  /// Same as [reduceMotion]; named for use from other files.
  static bool reduceMotionOf(BuildContext context) => reduceMotion(context);
}

/// Santa and his reindeer cross [child] every so often, trailing sparkles.
class ChristmasSleigh extends StatefulWidget {
  final Widget child;
  final bool enabled;

  /// Width of the sleigh sprite in logical pixels.
  final double sleighWidth;

  const ChristmasSleigh({
    super.key,
    required this.child,
    required this.enabled,
    this.sleighWidth = 116,
  });

  @override
  State<ChristmasSleigh> createState() => _ChristmasSleighState();
}

class _ChristmasSleighState extends State<ChristmasSleigh>
    with SingleTickerProviderStateMixin {
  // One flight, then a long quiet pause in which nothing ticks at all (no
  // animation, no rebuilds), so the wordmark costs nothing most of the time.
  static const _flight = Duration(milliseconds: 5400);
  static const _rest = Duration(milliseconds: 12600);
  static const _firstDelay = Duration(milliseconds: 2500);

  AnimationController? _c;
  Timer? _timer;
  bool _flying = false;

  AnimationController get _controller =>
      _c ??= AnimationController(vsync: this, duration: _flight)
        ..addStatusListener(_onStatus);

  bool get _on => widget.enabled && !Christmas.reduceMotion(context);

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      if (mounted) setState(() => _flying = false);
      _schedule(_rest);
    }
  }

  void _schedule(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, () {
      if (!mounted || !_on) return;
      setState(() => _flying = true);
      _controller.forward(from: 0);
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _schedule(_firstDelay);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c?.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.enabled) {
      precacheImage(
        const AssetImage('${Christmas.dir}santa_sleigh.webp'),
        context,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return widget.child;
    final sw = widget.sleighWidth;
    final sh = sw / 3.0; // the sprite is 3:1
    // Decode the sprite at the size it is shown, not at full resolution.
    final px = (sw * MediaQuery.devicePixelRatioOf(context)).round();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (_flying)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      return AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          final p =
                              _controller.value; // 0..1 across the wordmark
                          final span = box.maxWidth + sw * 1.4;
                          final x = -sw * 1.2 + span * p;
                          final bob = math.sin(p * math.pi * 7) * 2.2;
                          final lift = math.sin(p * math.pi) * 3;
                          // Low enough to stay inside the top bar, which clips.
                          final y = -sh * 0.22 - lift + bob;
                          final fade = math.min(1.0, math.min(p, 1 - p) * 8);
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _TrailPainter(
                                    x + sw * 0.1,
                                    y + sh * 0.5,
                                    p,
                                    fade,
                                  ),
                                ),
                              ),
                              Positioned(
                                left: x,
                                top: y,
                                width: sw,
                                child: Opacity(
                                  opacity: fade,
                                  child: Transform.rotate(
                                    angle:
                                        -0.05 +
                                        math.sin(p * math.pi * 7) * 0.025,
                                    child: Image.asset(
                                      '${Christmas.dir}santa_sleigh.webp',
                                      cacheWidth: px,
                                      gaplessPlayback: true,
                                      filterQuality: FilterQuality.medium,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Sparkles left behind the sleigh, fading with distance.
class _TrailPainter extends CustomPainter {
  final double headX, headY, progress, fade;
  _TrailPainter(this.headX, this.headY, this.progress, this.fade);

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(12);
    for (var i = 0; i < 14; i++) {
      final back = 10.0 + i * 7.5;
      final x = headX - back;
      final y =
          headY +
          math.sin(i * 1.7 + progress * 12) * 4 +
          rnd.nextDouble() * 6 -
          3;
      final a = (1 - i / 14) * 0.9 * fade;
      final r = (1 - i / 14) * 1.8 + 0.5;
      final paint = Paint()
        ..color = (i.isEven ? const Color(0xFFFFE08A) : Colors.white)
            .withValues(alpha: a.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(x, y), r, paint);
      if (i % 3 == 0) {
        final line = Paint()
          ..color = Colors.white.withValues(alpha: (a * 0.8).clamp(0.0, 1.0))
          ..strokeWidth = 0.7;
        canvas.drawLine(Offset(x - r * 2, y), Offset(x + r * 2, y), line);
        canvas.drawLine(Offset(x, y - r * 2), Offset(x, y + r * 2), line);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrailPainter old) =>
      old.headX != headX || old.headY != headY || old.fade != fade;
}

enum MascotKind { snowman, ginger, penguin }

/// A small dancing character for titles: two frames swapped in time with a
/// bounce and a sway.
class ChristmasMascot extends StatefulWidget {
  final MascotKind kind;
  final double size;
  final bool? enabled;

  const ChristmasMascot({
    super.key,
    required this.kind,
    this.size = 34,
    this.enabled,
  });

  /// The same title always gets the same character, so the cast is stable.
  static MascotKind kindFor(String title) {
    var h = 0;
    for (final u in title.codeUnits) {
      h = (h * 31 + u) & 0x7fffffff;
    }
    return MascotKind.values[h % MascotKind.values.length];
  }

  @override
  State<ChristmasMascot> createState() => _ChristmasMascotState();
}

class _ChristmasMascotState extends State<ChristmasMascot>
    with SingleTickerProviderStateMixin {
  // Dance three beats, then stand still: nothing ticks or rebuilds while it
  // rests, and each title starts at a different moment so they never all
  // animate together.
  AnimationController? _c;
  bool _alive = true;

  AnimationController get _controller => _c ??= AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  bool get _on =>
      (widget.enabled ?? Winter.christmasActive) &&
      !Christmas.reduceMotion(context);

  Future<void> _run() async {
    var seed = widget.kind.index * 1400 + widget.size.round() * 37;
    await Future<void>.delayed(Duration(milliseconds: 600 + seed % 3800));
    while (_alive && mounted) {
      if (!_on) return;
      try {
        await _controller.repeat(count: 3).orCancel;
      } on TickerCanceled {
        return;
      }
      if (!_alive || !mounted) return;
      _controller.value = 0;
      await Future<void>.delayed(const Duration(seconds: 8));
    }
  }

  String _asset(bool b) {
    final name = switch (widget.kind) {
      MascotKind.snowman => 'char_snowman',
      MascotKind.ginger => 'char_ginger',
      MascotKind.penguin => 'char_penguin',
    };
    return '${Christmas.dir}${name}_${b ? 'b' : 'a'}.webp';
  }

  @override
  void initState() {
    super.initState();
    if (widget.enabled ?? Winter.christmasActive) _run();
  }

  @override
  void dispose() {
    _alive = false;
    _c?.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.enabled ?? Winter.christmasActive) {
      precacheImage(AssetImage(_asset(false)), context);
      precacheImage(AssetImage(_asset(true)), context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!(widget.enabled ?? Winter.christmasActive)) {
      return const SizedBox.shrink();
    }
    final size = widget.size;
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    if (!_on) {
      return ExcludeSemantics(
        child: Image.asset(
          _asset(false),
          width: size,
          height: size,
          cacheWidth: px,
        ),
      );
    }
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: size,
          height: size,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final v = _controller.value;
              final bounce = -(math.sin(v * math.pi * 2).abs()) * size * 0.08;
              final sway = math.sin(v * math.pi * 2) * 0.09;
              return Transform.translate(
                offset: Offset(0, bounce),
                child: Transform.rotate(
                  angle: sway,
                  alignment: Alignment.bottomCenter,
                  child: Image.asset(
                    _asset(v >= 0.5),
                    width: size,
                    height: size,
                    cacheWidth: px,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A 3D nav icon in full colour: it pops up when its tab is selected.
class ChristmasNavIcon extends StatelessWidget {
  final String asset;
  final bool selected;
  final double size;

  const ChristmasNavIcon({
    super.key,
    required this.asset,
    required this.selected,
    this.size = 26,
  });

  @override
  Widget build(BuildContext context) {
    final img = Image.asset(
      asset,
      width: size,
      height: size,
      // Decode at the shown size (the pop-up scale is 1.22x).
      cacheWidth: (size * 1.3 * MediaQuery.devicePixelRatioOf(context)).round(),
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
    return ExcludeSemantics(
      child: AnimatedScale(
        scale: selected ? 1.22 : 1.0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        child: img,
      ),
    );
  }
}

/// The 3D snow caps painted by [SnowDrapePainter]. They are decoded once
/// at a small size and shared by every drape on screen.
class SnowSprites extends ChangeNotifier {
  SnowSprites._();
  static final SnowSprites instance = SnowSprites._();

  /// Size of each sprite file and the row where its flat bottom sits (as a
  /// fraction of its height; rows below that are melting drips).
  static const List<({String asset, int w, int h, double base})> meta = [
    (asset: 'snow_6.webp', w: 360, h: 94, base: 0.930),
    (asset: 'snow_7.webp', w: 360, h: 121, base: 0.698),
  ];

  final List<ui.Image?> images = List<ui.Image?>.filled(meta.length, null);
  bool _loading = false;

  bool get ready => images.every((i) => i != null);

  Future<void> load() async {
    if (_loading || ready) return;
    _loading = true;
    try {
      for (var i = 0; i < meta.length; i++) {
        final data = await rootBundle.load('${Christmas.dir}${meta[i].asset}');
        // Small: the largest cap is drawn well under 100 logical pixels wide.
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(),
          targetWidth: 200,
        );
        images[i] = (await codec.getNextFrame()).image;
      }
      notifyListeners();
    } catch (_) {
      // No snow is better than a crash: the drape just stays empty.
    } finally {
      _loading = false;
    }
  }
}

/// Snow draped along the top edge of a rounded [child] (a pill, a card, a
/// round button) using the 3D snow caps from [SnowSprites]. It is painted from
/// a cached layout and never animates, so it costs next to nothing, and it
/// ignores touches. Everything scales with [thickness], so it suits phones and
/// tablets alike.
class SnowDrape extends StatefulWidget {
  final Widget child;

  /// Corner radius of the child's border (use half the size for a circle).
  final double radius;

  /// Height of a typical snow cap in logical pixels; the caller scales it for
  /// the screen (see [Christmas.scaleOf]).
  final double thickness;

  /// Pass false to show only the child (defaults to the Christmas season).
  final bool? enabled;

  const SnowDrape({
    super.key,
    required this.child,
    required this.radius,
    this.thickness = 9,
    this.enabled,
  });

  @override
  State<SnowDrape> createState() => _SnowDrapeState();
}

class _SnowDrapeState extends State<SnowDrape> {
  @override
  void initState() {
    super.initState();
    if (widget.enabled ?? Winter.christmasActive) SnowSprites.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    if (!(widget.enabled ?? Winter.christmasActive)) return widget.child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: SnowDrapePainter(
                    radius: widget.radius,
                    thickness: widget.thickness,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Cap {
  final int sprite;
  final Offset at;
  final double angle;
  final double height;
  const _Cap(this.sprite, this.at, this.angle, this.height);
}

class SnowDrapePainter extends CustomPainter {
  final double radius;
  final double thickness;

  SnowDrapePainter({required this.radius, required this.thickness})
    : super(repaint: SnowSprites.instance);

  Size? _for;
  List<_Cap> _caps = const [];

  static final Paint _snow = Paint()..filterQuality = FilterQuality.medium;
  static final Paint _shade = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = const ColorFilter.mode(
      Color(0x66456A9C),
      BlendMode.srcATop,
    );

  List<_Cap> _layout(Size size) {
    final rect = Offset.zero & size;
    final r = math.min(radius, math.min(size.width, size.height) / 2);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final metrics = (Path()..addRRect(rr)).computeMetrics().first;
    final rnd = math.Random((size.width * 7 + size.height * 13).round());
    final reach = r * 0.5; // the top edge and just the start of each corner
    final caps = <_Cap>[];
    var d = 0.0;
    var last = -1;
    while (d < metrics.length) {
      final t = metrics.getTangentForOffset(d);
      if (t == null) break;
      final fromTop = t.position.dy - rect.top;
      // Pick a cap that is not the same as the previous one.
      var idx = rnd.nextInt(SnowSprites.meta.length);
      if (idx == last) idx = (idx + 3) % SnowSprites.meta.length;
      last = idx;
      final m = SnowSprites.meta[idx];
      final h = thickness * (0.95 + 0.55 * rnd.nextDouble());
      final w = h * m.w / m.h;
      final step = w * (0.5 + 0.12 * rnd.nextDouble());
      // The snow ends as each corner begins: no caps round the bend.
      final inside =
          t.position.dx >= rect.left + r * 0.35 &&
          t.position.dx <= rect.right - r * 0.35;
      if (fromTop <= reach && inside) {
        // Taller in the middle of the edge, shorter as it rounds the corners.
        final lean = 1 - 0.45 * (fromTop / (reach + 0.001));
        // Follow the curve only a little: a fully tilted cap on a corner
        // looks like a horn. Normalise to (-pi, pi] first, then clamp.
        var a = t.angle;
        while (a > math.pi) {
          a -= 2 * math.pi;
        }
        while (a < -math.pi) {
          a += 2 * math.pi;
        }
        caps.add(
          _Cap(idx, t.position, a.clamp(-0.45, 0.45).toDouble(), h * lean),
        );
      }
      d += math.max(step, 3);
    }
    return caps;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (!SnowSprites.instance.ready) {
      // Android builds should still show a crisp snowy top edge while the
      // WebP sprites are decoding (or if an asset bundle is slow to arrive).
      final fallback = Path()
        ..moveTo(0, size.height * 0.08)
        ..lineTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width, size.height * 0.08);
      for (var x = 0.0; x < size.width; x += 18) {
        fallback
          ..moveTo(x, size.height * 0.02)
          ..quadraticBezierTo(
            x + 9,
            -thickness * 0.18,
            math.min(x + 18, size.width),
            size.height * 0.02,
          );
      }
      fallback.close();
      canvas.drawPath(fallback, _snow);
      return;
    }
    if (_for != size) {
      _caps = _layout(size);
      _for = size;
    }
    final imgs = SnowSprites.instance.images;
    for (final shadePass in [true, false]) {
      for (final c in _caps) {
        final img = imgs[c.sprite]!;
        final m = SnowSprites.meta[c.sprite];
        final w = c.height * m.w / m.h;
        // The cap's flat bottom sits a little inside the border so the snow
        // lips over it; the mound rises outward.
        final lip = c.height * 0.20;
        final dest = Rect.fromLTWH(
          -w / 2,
          -(m.base * c.height) + lip,
          w,
          c.height,
        );
        canvas.save();
        canvas.translate(c.at.dx, c.at.dy + (shadePass ? 1.2 : 0));
        canvas.rotate(c.angle);
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          dest,
          shadePass ? _shade : _snow,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant SnowDrapePainter old) =>
      old.radius != radius || old.thickness != thickness;
}
