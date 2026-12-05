import 'package:material_ui/material_ui.dart';
import 'package:wallrio/model/export.dart';
import 'package:wallrio/provider/export.dart';
import 'package:wallrio/services/export.dart';
import 'package:wallrio/services/premium/pass_access.dart';
import 'package:wallrio/services/premium/pro_cards.dart';
import 'package:wallrio/services/purchase_analytics.dart';
import 'package:wallrio/ui/onboarding/screens/onboarding_screen4.dart';
import 'package:wallrio/ui/widgets/export.dart';

const Color _gold = Color(0xFFFFD54F);

void _openPaywall(BuildContext context, String source) {
  PurchaseAnalytics.log('pro_card_tap', {'entry_point': source});
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => OnboardingScreen4(
        source: source,
        onComplete: () => Navigator.pop(context),
      ),
    ),
  );
}

/// Full-width premium card placed between wallpaper rows: three locked Pro
/// wallpapers and one button. It opens the paywall only when tapped.
class ProFeedCard extends StatelessWidget {
  /// Paywall source, e.g. `grid_card_search`.
  final String source;
  final EdgeInsets margin;
  const ProFeedCard({
    super.key,
    required this.source,
    this.margin = const EdgeInsets.only(bottom: 12, top: 2),
  });

  @override
  Widget build(BuildContext context) {
    if (UserProfile.plusMember) return const SizedBox.shrink();
    final walls = Provider.of<WallRio>(context).originalWallList;
    final sub = Provider.of<SubscriptionProvider>(context);
    final premium = ProCards.preview(walls);
    final festive = Winter.christmasActive;
    final price = ProCards.startingPrice(sub.products);
    final count = walls.where((w) => w.isPremium).length;

    return Padding(
      padding: margin,
      child: Semantics(
        button: true,
        child: GestureDetector(
          onTap: () => _openPaywall(context, source),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: festive
                    ? const [Color(0xFF3A0B14), Color(0xFF8E1626)]
                    : const [Color(0xFF14161D), Color(0xFF2B2440)],
              ),
              border: Border.all(color: _gold.withValues(alpha: 0.55)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (premium.length == 3) ...[
                  SizedBox(
                    height: 132,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _LockedThumb(wall: premium[0], angle: -0.07, h: 112),
                        const SizedBox(width: 8),
                        _LockedThumb(wall: premium[1], angle: 0, h: 132),
                        const SizedBox(width: 8),
                        _LockedThumb(wall: premium[2], angle: 0.07, h: 112),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                Text(
                  festive
                      ? '🎄 Unwrap every Pro wallpaper'
                      : 'Unlock every Pro wallpaper',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  count >= 20
                      ? '$count Pro walls · Live wallpapers · No ads'
                      : 'Pro walls · Live wallpapers · No ads',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                ProGoldButton(
                  label: price == null ? 'Get Pro' : 'Get Pro from $price',
                ),
                if (PassAccess.passesOnly && ProCards.isAndroid) ...[
                  const SizedBox(height: 7),
                  Text(
                    'One-time payment · No auto-renew',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LockedThumb extends StatelessWidget {
  final Walls wall;
  final double angle;
  final double h;
  const _LockedThumb({
    required this.wall,
    required this.angle,
    required this.h,
  });

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: Container(
      width: h * 0.62,
      height: h,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CNImage(imageUrl: wall.thumbnail),
          Positioned(
            right: 5,
            top: 5,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Color(0xCC000000),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_rounded, color: _gold, size: 13),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The gold call to action shared by the Pro cards. Visual only: the card
/// around it handles the tap. A light sweeps across it now and then, unless
/// the system asks for reduced motion.
class ProGoldButton extends StatefulWidget {
  final String label;
  const ProGoldButton({super.key, required this.label});

  @override
  State<ProGoldButton> createState() => _ProGoldButtonState();
}

class _ProGoldButtonState extends State<ProGoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Christmas.reduceMotionOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final x = -1.8 + 3.6 * (_c.value * 3).clamp(0.0, 1.0);
        return Container(
          height: 46,
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(23),
            gradient: LinearGradient(
              begin: Alignment(x - 0.6, -1),
              end: Alignment(x + 0.6, 1),
              colors: const [
                Color(0xFFFFC93C),
                Color(0xFFFFF0B8),
                Color(0xFFFFC93C),
              ],
            ),
          ),
          child: child,
        );
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.workspace_premium_rounded,
            color: Color(0xFF2A1D00),
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            widget.label,
            style: const TextStyle(
              color: Color(0xFF2A1D00),
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    ),
  );
}

/// "Or get this with Pro" row under the single-collection purchase button.
/// Only the 1-year and Lifetime plans include premium collections.
class ProCollectionOption extends StatelessWidget {
  const ProCollectionOption({super.key});

  static const String source = 'collection_sheet';

  @override
  Widget build(BuildContext context) {
    if (UserProfile.plusMember) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(
        button: true,
        child: GestureDetector(
          onTap: () => _openPaywall(context, source),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                colors: [Color(0xFF14161D), Color(0xFF2B2440)],
              ),
              border: Border.all(color: _gold.withValues(alpha: 0.7)),
            ),
            child: const Row(
              children: [
                Icon(Icons.workspace_premium_rounded, color: _gold, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Or get all collections with Pro',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'In 1-year and Lifetime plans · plus no ads',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: _gold),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
