import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:wallrio/model/export.dart';
import 'package:wallrio/provider/export.dart';
import 'package:wallrio/services/export.dart';
import 'package:wallrio/services/packages/export.dart';
import 'package:wallrio/services/premium/limited_offers.dart';
import 'package:wallrio/services/premium/pass_access.dart';
import 'package:wallrio/services/premium/payment_hint.dart';
import 'package:wallrio/ui/widgets/export.dart';
import 'package:wallrio/ui/views/macos/macos_pro_page.dart';
import 'package:wallrio/ui/views/macos/macos_wallpaper_access.dart';

class OnboardingScreen4 extends StatefulWidget {
  final VoidCallback onComplete;

  /// Where the paywall was opened from, for funnel analytics only.
  final String source;
  const OnboardingScreen4({
    super.key,
    required this.onComplete,
    this.source = 'unknown',
  });

  @override
  State<OnboardingScreen4> createState() => _OnboardingScreen4State();
}

class _OnboardingScreen4State extends State<OnboardingScreen4> {
  String? _selectedProductId;
  StreamSubscription<bool>? _purchaseSub;

  @override
  void initState() {
    super.initState();
    // Lifetime (₹999) almost never converts as a default, so Android starts on
    // the 1-year plan. If the user skips, the exit offer is the same plan at
    // about 40% off, which only reads as a discount when this is what they saw
    // first. Other platforms keep Lifetime selected.
    _selectedProductId = (Platform.isAndroid && PassAccess.passesOnly)
        ? PassAccess.yearlyId
        : Platform.isIOS
        ? SubscriptionProvider.yearlyProductId
        : SubscriptionProvider.lifetimeProductId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sub = Provider.of<SubscriptionProvider>(context, listen: false);
      _purchaseSub = sub.successPurchasedStream.listen((success) {
        if (success && mounted) widget.onComplete();
      });
      PurchaseAnalytics.log('paywall_view', {
        'entry_point': widget.source,
        'default_plan': _selectedProductId,
        'dropoff_active': sub.dropoffActive,
        'products_loaded': sub.products.length,
      });
    });
  }

  @override
  void dispose() {
    _purchaseSub?.cancel();
    super.dispose();
  }

  bool _dismissing = false;

  /// Closing the paywall: a free user gets the one-time offer first (if there
  /// is one). Tapping the offer keeps the paywall open for the purchase.
  Future<void> _dismiss() async {
    if (_dismissing) return;
    _dismissing = true;
    PurchaseAnalytics.log('paywall_dismiss', {
      'entry_point': widget.source,
      'plan': _selectedProductId,
    });
    try {
      final claimed = await maybeShowDropoffOffer(context);
      if (claimed || !mounted) return;
    } catch (_) {
      // Never block closing the paywall.
    } finally {
      _dismissing = false;
    }
    widget.onComplete();
  }

  void _purchase() {
    final subProvider = Provider.of<SubscriptionProvider>(
      context,
      listen: false,
    );
    if (_selectedProductId == null) return;
    ProductDetails? product;
    for (final p in subProvider.products) {
      if (SubscriptionProvider.selectionId(p) == _selectedProductId) {
        product = p;
        break;
      }
    }
    if (product != null && LimitedOffers.isOfferProductId(product.id)) {
      // Bought from the offer card on the paywall rather than the sheet.
      PurchaseAnalytics.offerClaimed(
        kind: (subProvider.activeOfferKind ?? LimitedOfferKind.exit)
            .analyticsName,
        surface: 'paywall',
        productId: product.id,
        percentOff: subProvider.dropoffPassOffer?.percentOff,
      );
    }
    PurchaseAnalytics.log('paywall_cta_tap', {
      'entry_point': widget.source,
      'plan': _selectedProductId,
      'product_found': product != null,
    });
    if (product != null) {
      subProvider.buyProduct(product);
    } else {
      // The button did nothing for the user: record it so it can be fixed.
      PurchaseAnalytics.result(
        _selectedProductId ?? 'none',
        'launch_failed',
        code: 'product_not_found',
        extra: {'entry_point': widget.source},
      );
    }
  }

  /// The user tapped a plan card.
  void _selectPlan(String id) {
    if (id != _selectedProductId) {
      PurchaseAnalytics.log('paywall_plan_select', {
        'entry_point': widget.source,
        'plan': id,
        'previous_plan': _selectedProductId,
      });
    }
    setState(() => _selectedProductId = id);
  }

  SubscriptionPlan? _planFor(String id, List<SubscriptionPlan> plans) {
    for (final p in plans) {
      if (p.id == id) return p;
    }
    return null;
  }

  int _discountPercent(double rawPrice, int actualPrice) {
    if (actualPrice <= 0 || rawPrice <= 0) return 0;
    return ((actualPrice - rawPrice) / actualPrice * 100).round().abs();
  }

  String _formatActualPrice(String priceText, int actualPrice) {
    final symbol = priceText.replaceAll(RegExp(r'[\d.,\s]+'), '').trim();
    return '$symbol$actualPrice';
  }

  /// The product id encodes its duration as a trailing `_days` segment
  int? _daysForProduct(String productId) {
    final suffix = productId.split('_').last;
    return int.tryParse(suffix);
  }

  String? _perDayPrice(ProductDetails product) {
    if (Platform.isIOS) return null;
    // The offer card shows the struck-through price instead of a per-day line.
    if (PassAccess.isOfferId(product.id)) return null;
    // Passes know their real length (the mid pass is 120 days, not 84).
    final days = PassAccess.days(product.id) ?? _daysForProduct(product.id);
    if (days == null || days <= 0) return null;
    final symbol = product.price.replaceAll(RegExp(r'[\d.,\s]+'), '').trim();
    final perDay = product.rawPrice / days;
    return '$symbol${perDay.toStringAsFixed(perDay < 10 ? 1 : 0)}/day';
  }

  ProductDetails? _productFor(String id, SubscriptionProvider sub) {
    for (final p in sub.products) {
      if (SubscriptionProvider.selectionId(p) == id) return p;
    }
    return null;
  }

  String _billingPeriodText(String id, SubscriptionProvider sub) {
    final match = _productFor(id, sub);
    if (match != null && !Platform.isIOS) {
      return '${sub.priceOf(match)} ${SubscriptionProvider.billingPeriodDescription(match)}';
    }
    final priceStr = match?.price ?? '';
    if (id == SubscriptionProvider.yearlyProductId ||
        id == AppleOfferIds.yearly) {
      return '$priceStr every year';
    }
    if (id == SubscriptionProvider.quaterlyProductId ||
        id == AppleOfferIds.quarterly) {
      return '$priceStr every 3 months';
    }
    if (id == SubscriptionProvider.monthlyProductId) {
      return '$priceStr every month';
    }
    return '$priceStr per period';
  }

  /// Plain-language terms shown under the button. Mentions the trial or
  /// discount first when the selected plan has one.
  String _termsText(String id, SubscriptionProvider sub) {
    if (PassAccess.isPass(id)) return PassAccess.terms(id);
    final store = Platform.isIOS ? 'App Store settings' : 'Google Play';
    final match = _productFor(id, sub);
    final choice = match == null ? null : sub.choiceFor(match);
    final renewal = _billingPeriodText(id, sub);
    final appleTrial = match == null ? null : sub.appleTrialText(match);
    if (appleTrial != null) {
      return '${appleTrial[0].toUpperCase()}${appleTrial.substring(1)}, '
          'then $renewal until canceled. Cancel anytime in $store at least '
          '24 hours before the trial ends to avoid being charged.';
    }
    final appleIntro = match == null ? null : sub.appleIntroductoryOffer(match);
    if (appleIntro != null) {
      return '${appleIntro.description}, then $renewal until canceled. '
          'Cancel anytime in $store.';
    }
    if (choice?.kind == OfferKind.freeTrial) {
      return '${choice!.trialText![0].toUpperCase()}${choice.trialText!.substring(1)}, '
          'then $renewal until canceled. Cancel anytime in $store.';
    }
    if (choice?.kind == OfferKind.discount) {
      return '${choice!.intro!.formattedPrice} for the ${choice.introPeriodText!}, '
          'then $renewal until canceled. Cancel anytime in $store.';
    }
    return 'Auto-renewable subscription. Billed $renewal until canceled in $store.';
  }

  String _ctaLabel(SubscriptionProvider sub) {
    if (_selectedProductId == null) return 'Continue';
    final match = _productFor(_selectedProductId!, sub);
    if (match == null) return 'Continue';

    if (!Platform.isIOS) {
      if (_selectedProductId == SubscriptionProvider.lifetimeProductId) {
        return 'Get Lifetime Access';
      }
      if (PassAccess.isPass(_selectedProductId!)) {
        return 'Get ${PassAccess.title(_selectedProductId!)} • ${match.price}';
      }
      final choice = sub.choiceFor(match);
      if (choice?.kind == OfferKind.freeTrial) {
        return 'Start ${choice!.trialText}';
      }
      if (choice?.kind == OfferKind.discount) {
        return 'Continue • ${choice!.intro!.formattedPrice}';
      }
      return 'Continue • ${sub.priceOf(match)}';
    }

    if (_selectedProductId == SubscriptionProvider.lifetimeProductId) {
      return 'Get Lifetime Access • ${match.price}';
    }
    final appleTrial = sub.appleTrialText(match);
    if (appleTrial != null) return 'Start $appleTrial';
    final appleIntro = sub.appleIntroductoryOffer(match);
    if (appleIntro != null) return 'Continue • ${appleIntro.price.priceString}';
    return 'Subscribe • ${match.price}';
  }

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _textColor => _isDark ? Colors.white : Colors.black;
  Color get _subColor => _isDark ? Colors.grey.shade400 : Colors.grey.shade600;
  Color get _sheetColor => _isDark ? bgDark2Color : const Color(0xFFF2F2F7);

  static const String _yearlyId =
      '${SubscriptionProvider.androidSubscriptionProductId}:yearly';
  static const Color _offerColor = Color(0xFFFF6B35);
  bool _offerAutoSelected = false;

  /// While the limited-time offer is live, the paywall opens on the discounted
  /// Yearly plan instead of Lifetime. Done once, so the user can still pick
  /// another plan afterwards.
  void _maybeSelectOffer(SubscriptionProvider sub) {
    if (_offerAutoSelected || !sub.dropoffActive || !sub.dropoffAvailable) {
      return;
    }
    _offerAutoSelected = true;
    final pass = sub.dropoffPassOffer;
    if (pass != null && sub.activeOfferKind != null) {
      PurchaseAnalytics.offerShown(
        kind: sub.activeOfferKind!.analyticsName,
        surface: 'paywall',
        productId: pass.offer.id,
        percentOff: pass.percentOff,
      );
    }
    final target = PassAccess.passesOnly
        ? (pass?.offer.id ?? LimitedOfferKind.exit.offerProductId)
        : _yearlyId;
    if (_selectedProductId == target) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _selectedProductId = target);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (Platform.isMacOS) {
      return MacOSProPage(onClose: widget.onComplete);
    }
    _maybeSelectOffer(Provider.of<SubscriptionProvider>(context));
    return Consumer<WallRio>(
      builder: (context, wallRio, _) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _dismiss();
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarIconBrightness: _isDark
                  ? Brightness.light
                  : Brightness.dark,
            ),
            child: Material(
              color: _sheetColor,
              child: _buildContent(
                context,
                wallRio.subscriptionPlans,
                wallRio.originalWallList,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<SubscriptionPlan> plans,
    List<Walls> allWalls,
  ) {
    final isTablet = ResponsiveHelper.isTablet(context);

    return SafeArea(
      child: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SubscriptionTopAnimatedBanner(allWalls: allWalls),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: isTablet ? 620 : double.infinity,
                            ),
                            child: Column(
                              children: [
                                _buildFeatureList(),
                                const SizedBox(height: 16),
                                _buildLifetimeCard(plans),
                                const SizedBox(height: 8),
                                _buildOtherPlans(plans),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isTablet ? 620 : double.infinity,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // The offer only applies to the yearly plan.
                        if (_selectedProductId ==
                            '${SubscriptionProvider.androidSubscriptionProductId}:yearly')
                          const DropoffCountdownBanner(),
                        _buildCTA(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            top: 10,
            right: 16,
            child: Material(
              color: Colors.black,
              elevation: 4,
              shadowColor: Colors.black.withValues(alpha: 0.5),
              shape: const StadiumBorder(),
              child: InkWell(
                onTap: _dismiss,
                customBorder: const StadiumBorder(),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "Skip",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.close_rounded, color: Colors.white, size: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// True while the limited-time offer is live, so other promos stay quiet.
  bool get _offerLive {
    final sub = Provider.of<SubscriptionProvider>(context, listen: false);
    return sub.dropoffActive && sub.dropoffAvailable;
  }

  Widget _buildDiscountChip(int percent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: _offerLive ? Colors.grey.shade600 : const Color(0xFFFF6B35),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        '$percent% off',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  static const List<String> _features = [
    "Premium Collections",
    "Custom App Icons",
    "Live Wallpapers",
    "100% Ad-Free",
  ];

  Widget _buildFeatureList() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _buildFeatureRow(_features[0])),
            const SizedBox(width: 10),
            Expanded(child: _buildFeatureRow(_features[1])),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _buildFeatureRow(_features[2])),
            const SizedBox(width: 10),
            Expanded(child: _buildFeatureRow(_features[3])),
          ],
        ),
      ],
    );
  }

  Widget _buildFeatureRow(String text) {
    return Row(
      children: [
        Icon(Icons.check_rounded, color: context.appColors.accent, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: _textColor,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildLifetimeCard(List<SubscriptionPlan> plans) {
    final isSelected =
        _selectedProductId == SubscriptionProvider.lifetimeProductId;
    final plan = _planFor(SubscriptionProvider.lifetimeProductId, plans);
    return Consumer<SubscriptionProvider>(
      builder: (context, subProvider, _) {
        ProductDetails? lifetimeProd;
        for (final p in subProvider.products) {
          if (p.id == SubscriptionProvider.lifetimeProductId) {
            lifetimeProd = p;
            break;
          }
        }
        // No second discount next to a limited offer.
        final discount =
            (!subProvider.dropoffActive && plan != null && lifetimeProd != null)
            ? _discountPercent(lifetimeProd.rawPrice, plan.actualPrice)
            : 0;
        return GestureDetector(
          onTap: () => _selectPlan(SubscriptionProvider.lifetimeProductId),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isSelected
                  ? context.appColors.accent.withValues(alpha: 0.12)
                  : _textColor.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isSelected
                    ? context.appColors.accent.withValues(alpha: 0.6)
                    : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _RadioDot(isSelected: isSelected),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            "Lifetime",
                            style: TextStyle(
                              color: _textColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: context.appColors.accent.withValues(
                                alpha: 0.2,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "LIMITED TIME",
                              style: TextStyle(
                                color: context.appColors.accent,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        "One-time payment. Yours forever.",
                        style: TextStyle(color: _subColor, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (discount > 0) ...[
                      _buildDiscountChip(discount),
                      const SizedBox(height: 3),
                    ],
                    if (!subProvider.dropoffActive &&
                        plan != null &&
                        lifetimeProd != null)
                      Text(
                        _formatActualPrice(
                          lifetimeProd.price,
                          plan.actualPrice,
                        ),
                        style: TextStyle(
                          color: _subColor,
                          fontSize: 11,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: _subColor,
                        ),
                      ),
                    Text(
                      lifetimeProd?.price ?? "—",
                      style: TextStyle(
                        color: _textColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _basePlanId(ProductDetails product) =>
      SubscriptionProvider.androidBasePlanId(product)?.toLowerCase() ?? '';

  bool _isYearlyPlan(ProductDetails product) =>
      (Platform.isIOS &&
          (product.id == SubscriptionProvider.yearlyProductId ||
              product.id == AppleOfferIds.yearly)) ||
      _basePlanId(product).contains('year') ||
      _basePlanId(product).contains('annual');

  bool _isQuarterlyPlan(ProductDetails product) =>
      (Platform.isIOS &&
          (product.id == SubscriptionProvider.quaterlyProductId ||
              product.id == AppleOfferIds.quarterly)) ||
      _basePlanId(product).contains('quarter') ||
      _basePlanId(product).contains('qarter');

  bool _isMonthlyPlan(ProductDetails product) =>
      (Platform.isIOS && product.id == SubscriptionProvider.monthlyProductId) ||
      _basePlanId(product).contains('month');

  int _productOrderIndex(ProductDetails product) {
    // Passes: longest first, matching how the plans read top to bottom.
    if (PassAccess.isPass(product.id)) {
      return 10 - ((PassAccess.days(product.id) ?? 0) ~/ 28).clamp(0, 9);
    }
    if (_isYearlyPlan(product)) return 1;
    if (_isQuarterlyPlan(product)) return 2;
    if (_isMonthlyPlan(product)) return 3;
    return 4;
  }

  Widget _offerBadge(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: const Color(0xFF37C3A3).withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Color(0xFF37C3A3),
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
      ),
    ),
  );

  Widget _buildOtherPlans(List<SubscriptionPlan> plans) {
    return Consumer<SubscriptionProvider>(
      builder: (context, subProvider, _) {
        final others =
            subProvider.products
                .where(
                  (p) =>
                      p.id != SubscriptionProvider.lifetimeProductId &&
                      !p.id.contains('collection') &&
                      !(Platform.isAndroid &&
                          PassAccess.passesOnly &&
                          p.id ==
                              SubscriptionProvider
                                  .androidSubscriptionProductId),
                )
                .toList()
              ..sort(
                (a, b) =>
                    _productOrderIndex(a).compareTo(_productOrderIndex(b)),
              );
        if (others.isEmpty) return const SizedBox.shrink();
        return Column(
          children: others.map((product) {
            final selectionId = SubscriptionProvider.selectionId(product);
            final isSelected = _selectedProductId == selectionId;
            // A pass has no list price to cross out: it is sold at the Play
            // price only, so no struck-through "original" price or discount.
            final plan = PassAccess.isPass(product.id)
                ? null
                : _planFor(product.id, plans);
            final choice = subProvider.choiceFor(product);
            // Renewal price: never the trial's "free" price.
            final priceText = subProvider.priceOf(product);
            final discount = !subProvider.dropoffActive && plan != null
                ? _discountPercent(
                    subProvider.rawPriceOf(product),
                    plan.actualPrice,
                  )
                : 0;
            final labelColor = isSelected
                ? _textColor
                : _textColor.withValues(alpha: 0.65);

            String displayTitle;
            String subtitle;
            Widget? badgeWidget;

            if (PassAccess.isPass(product.id)) {
              displayTitle = PassAccess.title(product.id);
              subtitle = PassAccess.subtitle(product.id);
              badgeWidget = _offerBadge(
                product.id == PassAccess.yearlyId ? 'BEST VALUE' : 'NO RENEWAL',
              );
            } else if (_isYearlyPlan(product)) {
              displayTitle = "Yearly";
              subtitle = "Billed annually. Full access.";
              badgeWidget = Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: context.appColors.accent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  "POPULAR",
                  style: TextStyle(
                    color: context.appColors.accent,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              );
            } else if (_isQuarterlyPlan(product)) {
              displayTitle = "Quarterly";
              subtitle = Platform.isIOS
                  ? "Billed every 3 months. Flexible."
                  : "Billed ${SubscriptionProvider.billingPeriodDescription(product)}. Flexible.";
            } else if (_isMonthlyPlan(product)) {
              displayTitle = "Monthly";
              subtitle = "Billed monthly. Cancel anytime.";
            } else {
              displayTitle = product.title
                  .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
                  .trim();
              subtitle = "Flexible plan. Cancel anytime.";
            }

            // Offer overrides: a trial or discount explains itself on the card.
            if (choice != null && choice.kind == OfferKind.freeTrial) {
              subtitle =
                  '${choice.trialText}, then $priceText ${SubscriptionProvider.billingPeriodDescription(product)}';
              badgeWidget = _offerBadge('FREE TRIAL');
            } else if (choice != null && choice.kind == OfferKind.discount) {
              subtitle =
                  '${choice.intro!.formattedPrice} for the ${choice.introPeriodText!}, then $priceText';
              badgeWidget = _offerBadge('${choice.percentOff}% OFF');
            }
            final appleIntro = subProvider.appleIntroductoryOffer(product);
            if (appleIntro != null) {
              subtitle =
                  '${appleIntro.description}, then '
                  '${_billingPeriodText(selectionId, subProvider)}';
              badgeWidget = _offerBadge(
                appleIntro.isFreeTrial ? 'FREE TRIAL' : 'INTRO OFFER',
              );
            }
            final isOfferPass = LimitedOffers.isOfferProductId(product.id);
            final isLimitedOffer =
                isOfferPass ||
                (choice != null &&
                    choice.kind == OfferKind.discount &&
                    PlanOffers.isDropoff(choice.purchase));
            if (isLimitedOffer) {
              badgeWidget = Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: _offerColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${isOfferPass ? subProvider.dropoffPassOffer?.percentOff : choice?.percentOff}% OFF',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              );
            }

            return GestureDetector(
              onTap: () => _selectPlan(selectionId),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isLimitedOffer
                      ? _offerColor.withValues(alpha: isSelected ? 0.16 : 0.08)
                      : isSelected
                      ? context.appColors.accent.withValues(alpha: 0.12)
                      : _textColor.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isLimitedOffer
                        ? _offerColor.withValues(alpha: isSelected ? 1 : 0.6)
                        : isSelected
                        ? context.appColors.accent.withValues(alpha: 0.6)
                        : Colors.transparent,
                    width: isLimitedOffer ? 2 : 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    _RadioDot(
                      isSelected: isSelected,
                      color: isLimitedOffer ? _offerColor : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                displayTitle,
                                style: TextStyle(
                                  color: labelColor,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              if (badgeWidget != null) ...[
                                const SizedBox(width: 8),
                                badgeWidget,
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            style: TextStyle(color: _subColor, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (isOfferPass && subProvider.dropoffPassOffer != null)
                          Text(
                            subProvider.dropoffPassOffer!.regular.price,
                            style: TextStyle(
                              color: _subColor,
                              fontSize: 11,
                              decoration: TextDecoration.lineThrough,
                              decorationColor: _subColor,
                            ),
                          ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (!subProvider.dropoffActive &&
                                plan != null &&
                                appleIntro == null)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Text(
                                  _formatActualPrice(
                                    priceText,
                                    plan.actualPrice,
                                  ),
                                  style: TextStyle(
                                    color: _subColor,
                                    fontSize: 11,
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: _subColor,
                                  ),
                                ),
                              ),
                            Text(
                              appleIntro != null && !appleIntro.isFreeTrial
                                  ? appleIntro.price.priceString
                                  : choice != null &&
                                        choice.kind == OfferKind.discount
                                  ? choice.intro!.formattedPrice
                                  : priceText,
                              style: TextStyle(
                                color: labelColor,
                                fontWeight: Platform.isIOS
                                    ? FontWeight.w900
                                    : FontWeight.w700,
                                fontSize: Platform.isIOS ? 17 : 14,
                              ),
                            ),
                          ],
                        ),
                        if (discount > 0 && appleIntro == null) ...[
                          const SizedBox(height: 3),
                          _buildDiscountChip(discount),
                        ],
                        if (!Platform.isIOS &&
                            _perDayPrice(product) != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            'just ${_perDayPrice(product)}',
                            style: TextStyle(
                              color: _subColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildCTA() {
    return Consumer<SubscriptionProvider>(
      builder: (context, subProvider, _) {
        final hasProducts = subProvider.products.isNotEmpty;
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: hasProducts ? _purchase : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.appColors.accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: context.appColors.accent.withValues(
                    alpha: 0.5,
                  ),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                child: subProvider.isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : Text(
                        _ctaLabel(subProvider),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
            if (_selectedProductId != null &&
                _selectedProductId != SubscriptionProvider.lifetimeProductId)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _termsText(_selectedProductId!, subProvider),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _subColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            _buildTrustRow(),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (Platform.isIOS) ...[
                  TextButton(
                    onPressed: () => subProvider.restorePurchases(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      "Restore Purchases",
                      style: TextStyle(
                        color: context.appColors.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.underline,
                        decorationColor: context.appColors.accent,
                      ),
                    ),
                  ),
                  Text("•", style: TextStyle(color: _subColor, fontSize: 11)),
                ],
                TextButton(
                  onPressed: () => LaunchUrlWidget.launch(
                    'https://doc-hosting.flycricket.io/wallrio-privacy-policy/74e93607-af2a-42e8-b23c-ae459cee92b3/privacy',
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    "Privacy",
                    style: TextStyle(color: _subColor, fontSize: 12),
                  ),
                ),
                Text("•", style: TextStyle(color: _subColor, fontSize: 11)),
                TextButton(
                  onPressed: () => LaunchUrlWidget.launch(
                    'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    "Terms",
                    style: TextStyle(color: _subColor, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildTrustRow() {
    // The payment line follows the store country (via the price currency), so
    // it only names a method Play really offers there.
    final sub = Provider.of<SubscriptionProvider>(context, listen: false);
    final selected = _selectedProductId == null
        ? null
        : _productFor(_selectedProductId!, sub);
    final payText = Platform.isAndroid
        ? PaymentHint.forCurrency(selected?.currencyCode)
        : PaymentHint.generic;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildTrustItem(Icons.lock_rounded, payText),
          const SizedBox(width: 16),
          _buildTrustItem(
            _selectedProductId == SubscriptionProvider.lifetimeProductId
                ? Icons.done_all_rounded
                : (PassAccess.isPass(_selectedProductId ?? '')
                      ? Icons.block_rounded
                      : Icons.event_repeat_rounded),
            _selectedProductId == SubscriptionProvider.lifetimeProductId
                ? "Pay once, forever"
                : (PassAccess.isPass(_selectedProductId ?? '')
                      ? "No auto-renewal"
                      : "Cancel anytime"),
          ),
        ],
      ),
    );
  }

  Widget _buildTrustItem(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: _subColor),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            color: _subColor,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _RadioDot extends StatelessWidget {
  final bool isSelected;
  final Color? color;
  const _RadioDot({required this.isSelected, this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final active = color ?? context.appColors.accent;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelected ? active : Colors.transparent,
        border: Border.all(
          color: isSelected
              ? active
              : (isDark ? Colors.white : Colors.black).withValues(alpha: 0.35),
          width: 2,
        ),
      ),
      child: isSelected
          ? const Icon(Icons.check, color: Colors.white, size: 12)
          : null,
    );
  }
}

class SubscriptionTopAnimatedBanner extends StatefulWidget {
  final List<Walls> allWalls;
  final bool desktop;
  final double? height;
  const SubscriptionTopAnimatedBanner({
    super.key,
    required this.allWalls,
    this.desktop = false,
    this.height,
  });

  @override
  State<SubscriptionTopAnimatedBanner> createState() =>
      _SubscriptionTopAnimatedBannerState();
}

class _SubscriptionTopAnimatedBannerState
    extends State<SubscriptionTopAnimatedBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  List<Walls> _bannerWalls = [];
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 25),
    );

    if (widget.allWalls.isNotEmpty) {
      _loadOrSaveLocalWalls(widget.allWalls);
    }
  }

  @override
  void didUpdateWidget(covariant SubscriptionTopAnimatedBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
    if (!_isLoaded && widget.allWalls.isNotEmpty) {
      _loadOrSaveLocalWalls(widget.allWalls);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  void _syncMotion() {
    if (widget.desktop &&
        (MediaQuery.disableAnimationsOf(context) || widget.allWalls.isEmpty)) {
      _animController.stop();
    } else if (!_animController.isAnimating) {
      _animController.repeat(reverse: true);
    }
  }

  String get _wallpaperKey => widget.desktop
      ? 'desktop_sub_page_pro_wallpaper_ids_20'
      : 'sub_page_pro_wallpaper_ids_20';

  Future<void> _loadOrSaveLocalWalls(List<Walls> allWalls) async {
    try {
      _isLoaded = true;
      final prefs = await SharedPreferences.getInstance();
      final savedIds = prefs.getStringList(_wallpaperKey);

      if (savedIds != null && savedIds.isNotEmpty) {
        final Map<int, Walls> wallMap = {for (var w in allWalls) w.id: w};
        final loaded = <Walls>[];
        for (final idStr in savedIds) {
          final id = int.tryParse(idStr);
          if (id != null && wallMap.containsKey(id)) {
            loaded.add(wallMap[id]!);
          }
        }
        if (loaded.length >= 10) {
          if (mounted) setState(() => _bannerWalls = loaded);
          return;
        }
      }

      final proWalls = allWalls.where((w) => w.isPremium).toList()
        ..sort((a, b) => b.id.compareTo(a.id));
      final sourceList = proWalls.isNotEmpty ? proWalls : allWalls;
      final selected = sourceList.take(20).toList();

      final idsToSave = selected.map((w) => w.id.toString()).toList();
      await prefs.setStringList(_wallpaperKey, idsToSave);

      if (mounted) setState(() => _bannerWalls = selected);
    } catch (e) {
      logger.e('Error loading subscription page pro walls: $e');
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _textColor => _isDark ? Colors.white : Colors.black;
  Color get _subColor => _isDark ? Colors.grey.shade400 : Colors.grey.shade600;
  Color get _sheetColor => _isDark ? bgDark2Color : const Color(0xFFF2F2F7);

  Widget _buildCard(Walls wall, double width, double height) {
    return Container(
      width: width,
      height: height,
      margin: const EdgeInsets.only(right: 8),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(widget.desktop ? 8 : 12),
            child: CachedNetworkImage(
              cacheManager: WallCacheManager.instance,
              imageUrl: widget.desktop
                  ? MacOSWallpaperAccess.thumbnailUrl(wall)
                  : (wall.thumbnail.isNotEmpty ? wall.thumbnail : wall.url),
              fit: BoxFit.cover,
              width: width,
              height: height,
              filterQuality: FilterQuality.high,
              placeholder: (_, _) =>
                  Container(color: Colors.grey.withValues(alpha: 0.2)),
              errorWidget: (_, _, _) =>
                  Container(color: Colors.grey.withValues(alpha: 0.2)),
            ),
          ),
          Positioned(
            top: 5,
            right: 5,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_rounded,
                color: Colors.white,
                size: 9,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = ResponsiveHelper.isTablet(context);
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    final allToUse = _bannerWalls.isNotEmpty
        ? _bannerWalls
        : widget.allWalls.where((w) => w.isPremium).toList().take(20).toList();

    final row1ToUse = allToUse.take(10).toList();
    final row2ToUse = allToUse.length >= 20
        ? allToUse.skip(10).take(10).toList()
        : row1ToUse.reversed.toList();

    final double baseBannerHeight = isTablet
        ? (isLandscape ? 360.0 : 310.0)
        : 230.0;
    // Short windows (iPhone Duo, SE, landscape) shrink the banner so the plan
    // being purchased stays above the fold.
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double bannerHeight =
        widget.height ??
        (screenHeight < 760
            ? (screenHeight * 0.26).clamp(150.0, baseBannerHeight)
            : baseBannerHeight);
    final double cardScale = bannerHeight / baseBannerHeight;
    final double baseCardHeight = (isTablet ? 140.0 : 104.0) * cardScale;
    final double cardHeight = widget.desktop
        ? baseCardHeight.clamp(0.0, (bannerHeight - 20) / 2)
        : baseCardHeight;
    final double cardWidth = widget.desktop
        ? cardHeight * 16 / 10
        : (isTablet ? 110.0 : 82.0) * cardScale;

    return SizedBox(
      height: bannerHeight,
      child: Stack(
        children: [
          // 1. Dual-Row Marquee Tracks animating in opposite directions
          Positioned.fill(
            child: allToUse.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Top Row: Animates Left-to-Right
                        SizedBox(
                          height: cardHeight,
                          child: AnimatedBuilder(
                            animation: _animController,
                            builder: (context, child) {
                              const cardMargin = 8.0;
                              final totalWidth =
                                  row1ToUse.length * (cardWidth + cardMargin);
                              final maxScroll =
                                  (totalWidth * 2) -
                                  MediaQuery.of(context).size.width +
                                  40;
                              final dx = -(_animController.value * maxScroll)
                                  .clamp(0.0, totalWidth * 1.5);

                              final doubleWalls = [...row1ToUse, ...row1ToUse];

                              return Transform.translate(
                                offset: Offset(dx, 0),
                                child: OverflowBox(
                                  minWidth: 0,
                                  maxWidth: double.infinity,
                                  minHeight: cardHeight,
                                  maxHeight: cardHeight,
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    children: doubleWalls
                                        .map(
                                          (w) => _buildCard(
                                            w,
                                            cardWidth,
                                            cardHeight,
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Bottom Row: Animates in OPPOSITE Direction (Right-to-Left)
                        SizedBox(
                          height: cardHeight,
                          child: AnimatedBuilder(
                            animation: _animController,
                            builder: (context, child) {
                              const cardMargin = 8.0;
                              final totalWidth =
                                  row2ToUse.length * (cardWidth + cardMargin);
                              final maxScroll =
                                  (totalWidth * 2) -
                                  MediaQuery.of(context).size.width +
                                  40;
                              final dx =
                                  -((1.0 - _animController.value) * maxScroll)
                                      .clamp(0.0, totalWidth * 1.5);

                              final doubleWalls = [...row2ToUse, ...row2ToUse];

                              return Transform.translate(
                                offset: Offset(dx, 0),
                                child: OverflowBox(
                                  minWidth: 0,
                                  maxWidth: double.infinity,
                                  minHeight: cardHeight,
                                  maxHeight: cardHeight,
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    children: doubleWalls
                                        .map(
                                          (w) => _buildCard(
                                            w,
                                            cardWidth,
                                            cardHeight,
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
          ),

          // 2. Light / Dark mode legibility gradient overlay (seamlessly blends to page background)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.5, 1.0],
                  colors: [
                    _sheetColor.withValues(alpha: 0.0),
                    _sheetColor.withValues(alpha: 0.7),
                    _sheetColor,
                  ],
                ),
              ),
            ),
          ),

          // 3. Foreground Overlay Title ("Wall" + green "Rio" + gold "Pro") & Rating Chip
          Positioned.fill(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: isTablet ? 34 : 26,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                    children: [
                      TextSpan(
                        text: "Wall",
                        style: TextStyle(color: _textColor),
                      ),
                      TextSpan(
                        text: "Rio",
                        style: TextStyle(
                          color: context.appColors.accent,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const TextSpan(
                        text: " Pro",
                        style: TextStyle(
                          color: Color(0xFFFFB300),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _isDark
                        ? Colors.black.withValues(alpha: 0.4)
                        : Colors.white.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: _isDark
                          ? Colors.white.withValues(alpha: 0.15)
                          : Colors.black.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        color: Color(0xFFFFB300),
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        // The rating and download figures come from Google Play,
                        // so iOS shows a catalogue claim that matches its listing.
                        widget.desktop
                            ? 'Desktop wallpapers  /  Full resolution'
                            : Platform.isIOS
                            ? "5,000+ wallpapers  •  Live  •  4K"
                            : "4.8  •  1500+ ratings  •  100k+ downloads",
                        style: TextStyle(
                          color: _subColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
