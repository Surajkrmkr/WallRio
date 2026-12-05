import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wallrio/model/wall_rio_model.dart';
import 'package:wallrio/services/storage_auth.dart';
import 'package:wallrio/provider/subscription.dart';
import 'package:provider/provider.dart';
import 'macos_wallpaper_access.dart';

class MacOSFeaturedWallpaper extends StatefulWidget {
  const MacOSFeaturedWallpaper({
    super.key,
    required this.walls,
    required this.onPreview,
    required this.onSetDesktop,
    this.topInset = 0,
    this.backgroundColor,
  }) : assert(walls.length > 0);

  final List<Walls> walls;
  final ValueChanged<int> onPreview;
  final ValueChanged<int> onSetDesktop;
  final double topInset;
  final Color? backgroundColor;

  static List<Walls> candidates(List<Walls> walls) {
    const categories = {
      'nature',
      'scenery',
      'landscape',
      'landscapes',
      'abstract',
      'minimal',
      'space',
      'gradient',
      'gradients',
      'amoled',
    };
    return walls
        .where(
          (wall) => categories.contains(wall.category.trim().toLowerCase()),
        )
        .take(8)
        .toList();
  }

  @override
  State<MacOSFeaturedWallpaper> createState() => _MacOSFeaturedWallpaperState();
}

class _MacOSFeaturedWallpaperState extends State<MacOSFeaturedWallpaper> {
  int _selectedIndex = 0;
  Timer? _timer;
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted ||
          _hovered ||
          _focused ||
          MediaQuery.disableAnimationsOf(context) ||
          widget.walls.length < 2) {
        return;
      }
      _select(_selectedIndex + 1);
    });
  }

  void _select(int index) {
    setState(() => _selectedIndex = index % widget.walls.length);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MacOSFeaturedWallpaper oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selectedId = oldWidget.walls[_selectedIndex].id;
    final nextIndex = widget.walls.indexWhere((wall) => wall.id == selectedId);
    _selectedIndex = nextIndex < 0 ? 0 : nextIndex;
  }

  Widget _image(Walls wall, {bool thumbnail = false}) {
    final url = thumbnail
        ? MacOSWallpaperAccess.thumbnailUrl(wall)
        : MacOSWallpaperAccess.previewUrl(wall);
    const fallback = ColoredBox(
      color: Color(0xFF202326),
      child: Center(
        child: Icon(Icons.landscape_outlined, color: Colors.white38, size: 32),
      ),
    );
    if (url.isEmpty) return fallback;
    return CachedNetworkImage(
      cacheManager: WallCacheManager.instance,
      imageUrl: url,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      memCacheWidth: thumbnail ? 320 : 1800,
      placeholder: (context, url) => fallback,
      errorWidget: (context, url, error) => fallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<SubscriptionProvider>();
    final wall = widget.walls[_selectedIndex];
    final locked = MacOSWallpaperAccess.isLocked(wall);
    final count = widget.walls.length.clamp(1, 8);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final canvas =
        widget.backgroundColor ?? Theme.of(context).scaffoldBackgroundColor;
    final foreground =
        ThemeData.estimateBrightnessForColor(canvas) == Brightness.dark
        ? Colors.white
        : const Color(0xFF151718);
    return MouseRegion(
      onEnter: (_) => _hovered = true,
      onExit: (_) => _hovered = false,
      child: Focus(
        onFocusChange: (focused) => _focused = focused,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                return SizedBox(
                  height:
                      (constraints.maxWidth / 2.4).clamp(340.0, 460.0) +
                      widget.topInset,
                  child: ClipRect(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ExcludeSemantics(
                          child: AnimatedSwitcher(
                            duration: Duration(
                              milliseconds: reducedMotion ? 0 : 850,
                            ),
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              children: [...previous, ?current],
                            ),
                            child: TweenAnimationBuilder<double>(
                              key: ValueKey(wall.id),
                              tween: Tween(
                                begin: reducedMotion ? 1 : 1.045,
                                end: 1,
                              ),
                              duration: Duration(
                                seconds: reducedMotion ? 0 : 8,
                              ),
                              curve: Curves.easeOutSine,
                              builder: (context, scale, child) =>
                                  Transform.scale(scale: scale, child: child),
                              child: _image(wall),
                            ),
                          ),
                        ),
                        DecoratedBox(
                          key: const ValueKey('macos-featured-blend'),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                const Color(0x80000000),
                                const Color(0x08000000),
                                canvas.withValues(alpha: 0),
                                canvas.withValues(alpha: 0.9),
                                canvas,
                              ],
                              stops: const [0, 0.25, 0.42, 0.86, 1],
                            ),
                          ),
                        ),
                        Positioned(
                          top: widget.topInset + 24,
                          left: 28,
                          child: Text(
                            wall.isPremium ? 'FEATURED / PRO' : 'FEATURED',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        if (widget.walls.length > 1)
                          Positioned(
                            top: widget.topInset + 16,
                            right: 24,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(
                                  sigmaX: 20,
                                  sigmaY: 20,
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Previous wallpaper',
                                        color: Colors.white,
                                        onPressed: () =>
                                            _select(_selectedIndex - 1),
                                        icon: const Icon(
                                          Icons.chevron_left_rounded,
                                        ),
                                      ),
                                      Text(
                                        '${_selectedIndex + 1} / ${widget.walls.length}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Next wallpaper',
                                        color: Colors.white,
                                        onPressed: () =>
                                            _select(_selectedIndex + 1),
                                        icon: const Icon(
                                          Icons.chevron_right_rounded,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          left: 28,
                          right: 28,
                          bottom: 24,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedSwitcher(
                                duration: Duration(
                                  milliseconds: reducedMotion ? 0 : 350,
                                ),
                                child: Text(
                                  wall.name.isEmpty
                                      ? 'Desktop wallpaper'
                                      : wall.name,
                                  key: ValueKey(wall.id),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: foreground,
                                    fontSize: 28,
                                    height: 1.15,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ),
                              if (wall.category.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  wall.category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: foreground.withValues(alpha: 0.7),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: Colors.black,
                                      minimumSize: const Size(0, 40),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    onPressed: () =>
                                        widget.onSetDesktop(_selectedIndex),
                                    icon: Icon(
                                      locked
                                          ? Icons.lock_outline
                                          : Icons.desktop_windows_outlined,
                                      size: 17,
                                    ),
                                    label: Text(
                                      locked
                                          ? 'Unlock with Pro'
                                          : 'Set Wallpaper',
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: foreground,
                                      minimumSize: const Size(0, 40),
                                      side: BorderSide(
                                        color: foreground.withValues(
                                          alpha: 0.54,
                                        ),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    onPressed: () =>
                                        widget.onPreview(_selectedIndex),
                                    icon: const Icon(
                                      Icons.open_in_full_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Preview'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            SizedBox(
              height: 100,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 16,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: count,
                separatorBuilder: (context, index) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final candidate = widget.walls[index];
                  final selected = index == _selectedIndex;
                  return Semantics(
                    selected: selected,
                    button: true,
                    label:
                        'Feature ${candidate.name.isEmpty ? 'wallpaper ${index + 1}' : candidate.name}',
                    child: Tooltip(
                      message: candidate.name,
                      child: SizedBox(
                        width: 116,
                        child: Material(
                          clipBehavior: Clip.antiAlias,
                          borderRadius: BorderRadius.circular(6),
                          child: InkWell(
                            onTap: () => _select(index),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ExcludeSemantics(
                                  child: _image(candidate, thumbnail: true),
                                ),
                                IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: selected
                                            ? Colors.white
                                            : Colors.white24,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
