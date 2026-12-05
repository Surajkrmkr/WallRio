import 'package:material_ui/material_ui.dart';

class MacBookWallpaperStage extends StatefulWidget {
  const MacBookWallpaperStage({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<MacBookWallpaperStage> createState() => _MacBookWallpaperStageState();
}

class _MacBookWallpaperStageState extends State<MacBookWallpaperStage> {
  Offset _tilt = Offset.zero;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Wallpaper on MacBook Pro',
      child: LayoutBuilder(
        builder: (context, constraints) {
          return MouseRegion(
            onHover: (event) {
              if (reducedMotion) return;
              setState(
                () => _tilt = Offset(
                  (event.localPosition.dx / constraints.maxWidth - 0.5).clamp(
                    -0.5,
                    0.5,
                  ),
                  (event.localPosition.dy / constraints.maxHeight - 0.5).clamp(
                    -0.5,
                    0.5,
                  ),
                ),
              );
            },
            onExit: (_) => setState(() => _tilt = Offset.zero),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: reducedMotion ? 1 : 0, end: 1),
              duration: Duration(milliseconds: reducedMotion ? 0 : 1400),
              curve: Curves.easeOutCubic,
              builder: (context, reveal, child) => Opacity(
                opacity: reveal.clamp(0, 1),
                child: TweenAnimationBuilder<Offset>(
                  tween: Tween(end: reducedMotion ? Offset.zero : _tilt),
                  duration: Duration(milliseconds: reducedMotion ? 0 : 320),
                  curve: Curves.easeOutCubic,
                  builder: (context, tilt, child) => Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.001)
                      ..translateByDouble(0, (1 - reveal) * 28, 0, 1)
                      ..rotateX((1 - reveal) * -0.65 - tilt.dy * 0.1)
                      ..rotateY((1 - reveal) * -0.12 + tilt.dx * 0.16),
                    child: child,
                  ),
                  child: child,
                ),
              ),
              child: AspectRatio(
                aspectRatio: 1.55,
                child: LayoutBuilder(
                  builder: (context, device) {
                    final width = device.maxWidth;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: width * 0.09,
                          right: width * 0.09,
                          bottom: width * 0.035,
                          height: width * 0.025,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(100),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 28,
                                  spreadRadius: 5,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: width * 0.065,
                          right: width * 0.065,
                          bottom: width * 0.067,
                          child: Container(
                            padding: EdgeInsets.all(width * 0.012),
                            decoration: BoxDecoration(
                              color: const Color(0xFF090A0B),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFF85878A),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  widget.child,
                                  Align(
                                    alignment: Alignment.topCenter,
                                    child: Container(
                                      width: width * 0.12,
                                      height: width * 0.018,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF090A0B),
                                        borderRadius: BorderRadius.vertical(
                                          bottom: Radius.circular(4),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const IgnorePointer(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color(0x10FFFFFF),
                                            Colors.transparent,
                                            Color(0x06FFFFFF),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: width * 0.045,
                          height: width * 0.025,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.elliptical(8, 6),
                              ),
                              border: Border.all(
                                color: const Color(0xFF85878A),
                                width: 0.5,
                              ),
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xFFE5E6E8),
                                  Color(0xFFACAFB4),
                                  Color(0xFF55585E),
                                ],
                                stops: [0, 0.35, 1],
                              ),
                            ),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: Container(
                                width: width * 0.15,
                                height: width * 0.008,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF8A8D92),
                                  borderRadius: BorderRadius.vertical(
                                    bottom: Radius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
