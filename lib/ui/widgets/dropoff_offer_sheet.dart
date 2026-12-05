import 'dart:async';
import 'dart:io';

import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart' show ProductDetails;
import 'package:wallrio/model/user_profile_model.dart';
import 'package:wallrio/provider/export.dart';
import 'package:wallrio/services/export.dart';
import 'package:wallrio/services/premium/limited_offers.dart';
import 'package:wallrio/services/premium/pass_access.dart';
import 'package:wallrio/ui/widgets/glass_sheet_background.dart';
import 'package:wallrio/ui/widgets/christmas_widgets.dart';
import 'package:wallrio/ui/widgets/toast_widget.dart';
import 'package:wallrio/ui/widgets/winter_widgets.dart';

/// Shows the one-time, limited-time offer when a free user closes the paywall.
///
/// Returns true if the user tapped the offer (the purchase flow has started),
/// so the caller should leave the paywall open. Returns false when nothing was
/// shown or the user declined, and the caller should close the paywall as
/// usual. The 2 hour window opens the first time this shows and never resets.
Future<bool> maybeShowDropoffOffer(BuildContext context) async {
  final sub = Provider.of<SubscriptionProvider>(context, listen: false);
  if (!sub.shouldShowDropoff) return false;
  await sub.startDropoff();
  final choice = sub.dropoffChoice;
  final pass = sub.dropoffPassOffer;
  if ((PassAccess.passesOnly ? pass == null : choice == null) ||
      !context.mounted) {
    return false;
  }

  PurchaseAnalytics.log('dropoff_offer_shown', {
    'percent_off': pass?.percentOff ?? choice?.percentOff,
    'offer_id': choice?.purchase.offerId,
  });

  final claimed = await CNBottomSheet.show<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    showDragHandle: Platform.isIOS,
    builder: (_) => _DropoffSheet(choice: choice, pass: pass),
  );
  if (claimed != true) {
    // "No thanks", swipe-down, back, or the 2 hour window ending.
    PurchaseAnalytics.log('dropoff_offer_declined');
  }
  return claimed == true;
}

/// Shows the comeback or nudge offer when one is due, without the user asking
/// for it (called when the home screen opens). Each opens its window once and
/// is only shown when Play can sell it. Returns true if the user tapped it.
Future<bool> maybeShowLimitedOffer(BuildContext context) async {
  final sub = Provider.of<SubscriptionProvider>(context, listen: false);
  final kind = sub.nextUnpromptedOffer;
  if (kind == null) return false;
  await sub.startLimitedOffer(kind);
  final pass = sub.passOfferFor(kind);
  if (pass == null || !context.mounted) return false;

  final claimed = await CNBottomSheet.show<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    showDragHandle: Platform.isIOS,
    builder: (_) => _DropoffSheet(choice: null, pass: pass),
  );
  return claimed == true;
}

/// Shows the sheet for an already-open [kind] on whatever screen is up.
Future<void> showOfferSheet(
  LimitedOfferKind kind, {
  CancelReason? afterCancel,
}) async {
  final context = ToastWidget.navigatorKey.currentState?.overlay?.context;
  if (context == null || !context.mounted) return;
  final sub = Provider.of<SubscriptionProvider>(context, listen: false);
  final pass = sub.passOfferFor(kind);
  if (pass == null) return;
  await CNBottomSheet.show<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    showDragHandle: Platform.isIOS,
    builder: (_) =>
        _DropoffSheet(choice: null, pass: pass, afterCancel: afterCancel),
  );
}

/// Why the sheet opened after a cancelled checkout: with a newly opened offer,
/// or repeating one that was already running.
enum CancelReason { fresh, repeat }

/// Compact "offer ends in hh:mm:ss" line, for the paywall while the window
/// is open. Renders nothing otherwise.
class DropoffCountdownBanner extends StatefulWidget {
  const DropoffCountdownBanner({super.key});

  @override
  State<DropoffCountdownBanner> createState() => _DropoffCountdownBannerState();
}

class _DropoffCountdownBannerState extends State<DropoffCountdownBanner> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sub = Provider.of<SubscriptionProvider>(context);
    final kind = sub.activeOfferKind;
    if (kind == null || !sub.dropoffAvailable) {
      return const SizedBox.shrink();
    }
    final left = LimitedOffers.remaining(kind);
    if (left == Duration.zero) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFFF6B35).withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFF6B35).withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.timer_outlined, size: 16, color: Color(0xFFFF6B35)),
          const SizedBox(width: 6),
          Text(
            'Special offer ends in ${DropoffOffer.format(left)}',
            style: const TextStyle(
              color: Color(0xFFFF6B35),
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-width strip for the home screen while the limited-time offer is
/// open. Tapping it opens the paywall (via [onTap]). Renders nothing for Pro
/// members or once the window has closed.
class DropoffHomeBanner extends StatefulWidget {
  final VoidCallback onTap;
  const DropoffHomeBanner({super.key, required this.onTap});

  @override
  State<DropoffHomeBanner> createState() => _DropoffHomeBannerState();
}

class _DropoffHomeBannerState extends State<DropoffHomeBanner> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sub = Provider.of<SubscriptionProvider>(context);
    final choice = sub.dropoffChoice;
    final kind = sub.activeOfferKind;
    final left = kind == null ? Duration.zero : LimitedOffers.remaining(kind);
    if (kind == null ||
        !sub.dropoffAvailable ||
        left == Duration.zero ||
        UserProfile.plusMember) {
      return const SizedBox.shrink();
    }
    final festive = Winter.christmasActive;
    final accent = festive ? const Color(0xFFC62836) : const Color(0xFFFF6B35);
    final percent = PassAccess.passesOnly
        ? sub.dropoffPassOffer?.percentOff
        : choice?.percentOff;
    PurchaseAnalytics.offerShown(
      kind: kind.analyticsName,
      surface: 'home_banner',
      productId: sub.dropoffPassOffer?.offer.id,
      percentOff: percent,
    );
    final planName = sub.dropoffPassOffer == null
        ? 'WallRio Pro'
        : sub.dropoffPassOffer!.planName;
    final headline = percent == null
        ? 'Limited-time Pro offer'
        : kind == LimitedOfferKind.comeback
        ? 'Welcome back: $percent% off $planName'
        : kind == LimitedOfferKind.nudge
        ? '$percent% off $planName'
        : festive
        ? 'Christmas: $percent% off $planName'
        : '$percent% off WallRio Pro';
    final chip = _Pulse(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(festive ? 20 : 12),
          // Christmas: a gold-rimmed gift tag.
          border: festive
              ? Border.all(color: const Color(0xFFFFD54F), width: 2)
              : null,
          boxShadow: festive
              ? const [BoxShadow(color: Color(0x80FFD54F), blurRadius: 10)]
              : null,
        ),
        child: Text(
          festive ? '🎁 Claim' : 'Claim',
          style: TextStyle(
            color: accent,
            fontSize: 13,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
    final card = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: GestureDetector(
        onTap: () {
          PurchaseAnalytics.log('dropoff_banner_tap', {
            'percent_off': percent,
            'seconds_left': left.inSeconds,
          });
          widget.onTap();
        },
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: festive
                  ? const [Color(0xFFB71C2C), Color(0xFFE0444F)]
                  : const [Color(0xFFFF6B35), Color(0xFFFF9A3C)],
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: _CardEffects(
            festive: festive,
            child: Padding(
              // Christmas keeps the right side clear for the gift artwork.
              padding: festive
                  ? const EdgeInsets.fromLTRB(16, 12, 112, 12)
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  if (!festive) ...[
                    const Icon(
                      Icons.local_offer_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          headline,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'Ends in ${DropoffOffer.format(left)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (festive) ...[const SizedBox(height: 8), chip],
                      ],
                    ),
                  ),
                  if (!festive) chip,
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return card;
  }
}

/// Compact claim bar that floats above the tab bar while an offer is open, so
/// the offer stays in view on the other tabs and after scrolling past the home
/// banner. Closing it hides that offer's bar until the app restarts.
class DropoffFloatingBar extends StatefulWidget {
  final VoidCallback onTap;
  const DropoffFloatingBar({super.key, required this.onTap});

  @override
  State<DropoffFloatingBar> createState() => _DropoffFloatingBarState();
}

class _DropoffFloatingBarState extends State<DropoffFloatingBar> {
  static final Set<LimitedOfferKind> _closed = {};
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sub = Provider.of<SubscriptionProvider>(context);
    final kind = sub.activeOfferKind;
    final left = kind == null ? Duration.zero : LimitedOffers.remaining(kind);
    if (kind == null ||
        _closed.contains(kind) ||
        !sub.dropoffAvailable ||
        left == Duration.zero ||
        UserProfile.plusMember) {
      return const SizedBox.shrink();
    }
    final festive = Winter.christmasActive;
    final accent = festive ? const Color(0xFFC62836) : const Color(0xFFFF6B35);
    final percent = PassAccess.passesOnly
        ? sub.dropoffPassOffer?.percentOff
        : sub.dropoffChoice?.percentOff;
    PurchaseAnalytics.offerShown(
      kind: kind.analyticsName,
      surface: 'floating_bar',
      productId: sub.dropoffPassOffer?.offer.id,
      percentOff: percent,
    );
    final headline = percent == null
        ? 'Limited-time Pro offer'
        : festive
        ? 'Christmas: $percent% off Pro'
        : '$percent% off Pro';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: () {
          PurchaseAnalytics.log('dropoff_bar_tap', {
            'percent_off': percent,
            'seconds_left': left.inSeconds,
          });
          widget.onTap();
        },
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: festive
                  ? const [Color(0xFFB71C2C), Color(0xFFE0444F)]
                  : const [Color(0xFFFF6B35), Color(0xFFFF9A3C)],
            ),
            borderRadius: BorderRadius.circular(30),
            border: festive
                ? Border.all(color: const Color(0xFFFFD54F), width: 1.5)
                : null,
            boxShadow: const [
              BoxShadow(
                color: Color(0x59000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Text(
                festive ? '🎁' : '🏷️',
                style: const TextStyle(fontSize: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    Text(
                      'Ends in ${DropoffOffer.format(left)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
              _Pulse(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Claim',
                    style: TextStyle(
                      color: accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Hide offer',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white70,
                  size: 18,
                ),
                onPressed: () {
                  PurchaseAnalytics.offerDismissed(
                    kind: kind.analyticsName,
                    surface: 'floating_bar',
                  );
                  setState(() => _closed.add(kind));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A gentle breathing scale that draws the eye to the button.
class _Pulse extends StatefulWidget {
  final Widget child;
  const _Pulse({required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Christmas.reduceMotionOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: Tween(
      begin: 1.0,
      end: 1.07,
    ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
    child: widget.child,
  );
}

/// The offer card's motion: a light sweep every few seconds and, at
/// Christmas, artwork behind the text with falling snow. Still when the
/// system asks for reduced motion.
class _CardEffects extends StatefulWidget {
  final bool festive;
  final Widget child;
  const _CardEffects({required this.festive, required this.child});

  @override
  State<_CardEffects> createState() => _CardEffectsState();
}

class _CardEffectsState extends State<_CardEffects>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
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
  Widget build(BuildContext context) {
    final content = widget.festive
        ? WinterSnowfall(enabled: true, child: widget.child)
        : widget.child;
    return Stack(
      children: [
        if (widget.festive)
          Positioned.fill(
            child: Image.asset(
              '${Christmas.dir}offer_banner.webp',
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
              // The red gradient behind shows if the artwork is absent.
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        // The snowfall fills its parent, so size the stack by the text row.
        Visibility.maintain(visible: false, child: widget.child),
        Positioned.fill(child: content),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                // Sweep during the first third, then rest.
                final x = -1.8 + 3.6 * (_c.value * 3).clamp(0.0, 1.0);
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(x - 0.5, -1),
                      end: Alignment(x + 0.5, 1),
                      colors: [
                        Colors.white.withValues(alpha: 0),
                        Colors.white.withValues(alpha: 0.22),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _DropoffSheet extends StatefulWidget {
  final PlanChoice? choice;
  final DropoffPassOffer? pass;
  final CancelReason? afterCancel;
  const _DropoffSheet({
    required this.choice,
    required this.pass,
    this.afterCancel,
  });

  @override
  State<_DropoffSheet> createState() => _DropoffSheetState();
}

class _DropoffSheetState extends State<_DropoffSheet> {
  Timer? _tick;

  /// Which offer this sheet is selling (exit, comeback or nudge).
  LimitedOfferKind get _kind => widget.pass?.kind ?? LimitedOfferKind.exit;

  @override
  void initState() {
    super.initState();
    PurchaseAnalytics.offerShown(
      kind: _kind.analyticsName,
      surface: 'sheet',
      productId: widget.pass?.offer.id,
      percentOff: widget.pass?.percentOff,
    );
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (LimitedOffers.remaining(_kind) == Duration.zero) {
        Navigator.of(context).pop(false);
        return;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _claim() {
    HapticFeedback.mediumImpact();
    PurchaseAnalytics.log('dropoff_offer_claim', {
      'percent_off': widget.pass?.percentOff ?? widget.choice?.percentOff,
      'offer_id': widget.choice?.purchase.offerId,
    });
    final sub = Provider.of<SubscriptionProvider>(context, listen: false);
    final pass = widget.pass;
    if (PassAccess.passesOnly && pass != null) {
      PurchaseAnalytics.offerClaimed(
        kind: _kind.analyticsName,
        surface: 'sheet',
        productId: pass.offer.id,
        percentOff: pass.percentOff,
      );
      Navigator.of(context).pop(true);
      sub.buyProduct(pass.offer);
      return;
    }
    final choice = widget.choice!;
    // The purchase token must come from the offer, so find that exact product.
    ProductDetails? product;
    for (final p in sub.products) {
      if (sub.choiceFor(p)?.purchase.offerId == choice.purchase.offerId &&
          sub.choiceFor(p)?.basePlanId == choice.basePlanId) {
        product = p;
        break;
      }
    }
    Navigator.of(context).pop(true);
    if (product != null) sub.buyProduct(product);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetColor = isDark ? bgDark2Color : Colors.white;
    final choice = widget.choice;
    final pass = widget.pass;
    final isPass = PassAccess.passesOnly && pass != null;
    final percent = isPass ? pass.percentOff : choice?.percentOff;
    final regularPrice = isPass
        ? pass.regular.price
        : choice!.recurring.formattedPrice;
    final offerPrice = isPass
        ? pass.offer.price
        : choice!.intro!.formattedPrice;
    final left = LimitedOffers.remaining(_kind);
    final festive = Winter.christmasActive;
    final accent = festive
        ? const Color(0xFFD3303F)
        : const Color(0xFFFF6B35);
    final planName = isPass ? pass.planName : '';
    final days = isPass ? PassAccess.days(pass.offer.id) : null;
    final renews = isPass && pass.renews;
    final payNote = renews ? 'renews at this price' : 'one payment, no renewal';
    final title = widget.afterCancel != null
        ? 'Still deciding?'
        : _kind == LimitedOfferKind.comeback
        ? 'Welcome back'
        : _kind == LimitedOfferKind.nudge
        ? 'Still thinking about Pro?'
        : festive
        ? 'Merry Christmas 🎄'
        : 'Wait, one-time offer';
    final cancelLine = percent == null || widget.afterCancel == null
        ? null
        : widget.afterCancel == CancelReason.repeat
        ? 'Your offer is still here: $percent% off $planName: $payNote.'
        : "Here's a better price: $percent% off $planName: $payNote.";
    final subtitle = cancelLine ?? (percent == null
        ? 'A special price on WallRio Pro, just for you.'
        : isPass
        ? (_kind == LimitedOfferKind.comeback
              ? 'Your Pro has ended. Get $percent% off $planName: '
                    '$payNote.'
              : _kind == LimitedOfferKind.nudge
              ? 'The Pro wallpapers you looked at are still locked. '
                    '$percent% off $planName for the next 24 hours.'
              : festive
              ? 'Our Christmas gift: $percent% off $planName: $payNote.'
              : '$percent% off $planName: $payNote.')
        : '$percent% off your first ${choice!.introPeriodText == null ? 'year' : choice.introPeriodText!.replaceFirst('first ', '')} of WallRio Pro.');

    final sheet = glassSheetBackground(
      Container(
        padding: EdgeInsets.fromLTRB(22, festive ? 22 : 14, 22, 18),
        decoration: BoxDecoration(
          color: supportsGlassSheet ? Colors.transparent : sheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.timer_outlined, size: 16, color: accent),
                      const SizedBox(width: 6),
                      Text(
                        'Ends in ${DropoffOffer.format(left)}',
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (festive) ...[
                  const _ChristmasCast(),
                  const SizedBox(height: 8),
                ],
                Text(
                  title,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textSecondary, fontSize: 14.5),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      regularPrice,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 18,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      offerPrice,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: _claim,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'Claim ${percent ?? ''}${percent == null ? '' : '% off'}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    PurchaseAnalytics.offerDismissed(
                      kind: _kind.analyticsName,
                      surface: 'sheet',
                    );
                    Navigator.of(context).pop(false);
                  },
                  child: Text(
                    'No thanks',
                    style: TextStyle(color: colors.textSecondary),
                  ),
                ),
                Text(
                  isPass
                      ? (renews
                            ? '$offerPrice every ${pass.periodName} until canceled. '
                                  'Cancel anytime in App Store settings.'
                            : 'One-time payment for ${days ?? 365} days of Pro. It does not renew.')
                      : 'Then $regularPrice per year until canceled. '
                            'Cancel anytime in Google Play.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textSecondary, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ),
      ),
      tint: sheetColor,
    );
    if (!festive) return sheet;
    // Christmas: a light snowfall inside the card.
    return Stack(
      children: [
        sheet,
        const Positioned.fill(
          child: IgnorePointer(
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              child: WinterSnowfall(enabled: true, child: SizedBox.expand()),
            ),
          ),
        ),
      ],
    );
  }
}

/// Santa's sleigh over three dancing characters, atop the Christmas offer.
class _ChristmasCast extends StatelessWidget {
  const _ChristmasCast();

  @override
  Widget build(BuildContext context) {
    final scale = Christmas.scaleOf(context);
    return ExcludeSemantics(
      child: Column(
        children: [
          Image.asset('${Christmas.dir}santa_sleigh.webp', width: 180 * scale),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final kind in MascotKind.values)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: ChristmasMascot(
                    kind: kind,
                    size: 46 * scale,
                    enabled: true,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
