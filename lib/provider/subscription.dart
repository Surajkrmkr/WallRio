import 'dart:async' show Future, Stream, StreamSubscription, Timer, unawaited;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:rxdart/rxdart.dart';
import 'package:wallrio/model/user_profile_model.dart';
import 'package:wallrio/services/export.dart';
import 'package:wallrio/services/packages/export.dart';
import 'package:wallrio/services/premium/apple_introductory_offer.dart';
import 'package:wallrio/services/premium/debug_offer_preview.dart';
import 'package:wallrio/services/premium/limited_offers.dart';
import 'package:wallrio/services/premium/pass_access.dart';
import 'package:wallrio/services/premium/pass_lifecycle.dart';
import 'package:wallrio/services/premium/play_offer_adapter.dart';
import 'package:wallrio/ui/widgets/toast_widget.dart';

class SubscriptionProvider extends ChangeNotifier with WidgetsBindingObserver {
  static const String keyPlusMember = 'user_is_plus_member';
  static const String keyExpiryDate = 'user_subscription_expiry';

  late final PremiumService _service;
  StreamSubscription<bool>? _purchaseSub;
  StreamSubscription<void>? _entitlementSub;

  bool isSubscriptionLoading = false;
  bool isSubcriptionAnimating = false;

  // macOS shares the iOS App Store record (universal purchase), so it uses the same products.
  static bool get _usesApplePurchases => Platform.isIOS || Platform.isMacOS;

  static final String lifetimeProductId = _usesApplePurchases
      ? 'com.wallrio.ios.lifetime_pro'
      : 'com.wallrio.lifetime_pro';
  static const String androidSubscriptionProductId = 'wallrio_pro';
  static final String monthlyProductId = _usesApplePurchases
      ? 'com.wallrio.ios.monthly_28'
      : androidSubscriptionProductId;
  static final String quaterlyProductId = _usesApplePurchases
      ? 'com.wallrio.ios.quaterly_84'
      : androidSubscriptionProductId;
  static final String yearlyProductId = _usesApplePurchases
      ? 'com.wallrio.ios.yearly_365'
      : androidSubscriptionProductId;

  final Set<String> productIDs = _usesApplePurchases
      ? {
          lifetimeProductId,
          monthlyProductId,
          quaterlyProductId,
          yearlyProductId,
          ...AppleOfferIds.all,
        }
      : {
          lifetimeProductId,
          androidSubscriptionProductId,
          // One-time passes (28 days of Pro, no renewal).
          ...PassAccess.offeredIds,
          // The same 1-year pass at the drop-off price (window only).
          PassAccess.yearlyDropoffId,
          // The 4-month pass at the second-chance price (window only).
          PassAccess.quarterlyNudgeId,
        };

  /// True while the limited-time drop-off offer window is open.
  bool _dropoffActive = false;
  bool get dropoffActive =>
      _dropoffActive && (!_sellsOfferTwins || dropoffPassOffer != null);

  /// Which limited offer is open right now (exit, comeback or nudge), or null.
  LimitedOfferKind? _activeKind;
  LimitedOfferKind? get activeOfferKind => dropoffActive ? _activeKind : null;
  Timer? _dropoffTimer;

  final PublishSubject<bool> _successPurchased = PublishSubject<bool>();
  Stream<bool> get successPurchasedStream => _successPurchased.stream;

  SubscriptionProvider() {
    _service = _usesApplePurchases
        ? IOSPremiumService()
        : AndroidPremiumService();
    WidgetsBinding.instance.addObserver(this);
    if (_service case final IOSPremiumService appleService) {
      _entitlementSub = appleService.entitlementUpdates.listen((_) {
        notifyListeners();
      });
    }
    _restoreDropoff();
    _purchaseSub = _service.successPurchasedStream.listen((event) {
      // Someone who just bought needs no nudge about buying.
      if (event) OfferNotifications.cancelNudge();
      _successPurchased.sink.add(event);
      notifyListeners();
    });
  }

  /// The paywall swaps in discounted twins: Play passes or App Store plans.
  static bool get _sellsOfferTwins =>
      _usesApplePurchases || (Platform.isAndroid && PassAccess.passesOnly);

  /// Platforms that open offer windows themselves (the Mac paywall does not).
  static bool get _startsOffers =>
      Platform.isIOS || (Platform.isAndroid && PassAccess.passesOnly);

  /// When the user's last Pro (pass or App Store plan) ended.
  DateTime? get _proEndedAt => _usesApplePurchases
      ? IOSPremiumService.lapsedAt
      : PassLifecycle.expiresAt;

  bool get _hadPro => _usesApplePurchases
      ? IOSPremiumService.lapsedAt != null
      : PassLifecycle.hadPass;

  /// "3-day free trial" when the App Store will give this user one, else null.
  String? appleTrialText(ProductDetails product) =>
      _service is IOSPremiumService ? _service.trialText(product.id) : null;

  AppleIntroductoryOffer? appleIntroductoryOffer(ProductDetails product) =>
      _service is IOSPremiumService
      ? _service.introductoryOffer(product.id)
      : null;

    bool get _hasAppleIntroductoryOffer =>
      _usesApplePurchases &&
      _rawProducts.any((product) => appleIntroductoryOffer(product) != null);

  bool get isLoading => _service.isLoading;
  bool get isSupported => _service is AndroidPremiumService
      ? _service.isSupported
      : (_service as IOSPremiumService).isSupported;

  /// What the paywall shows. For Android subscriptions Play returns one
  /// product per offer (the plain plan plus any trial or discount the user
  /// qualifies for); this collapses them to one product per base plan, picking
  /// the best offer. Lifetime, collection and iOS products pass through as is.
  List<ProductDetails> get _rawProducts =>
      Platform.isAndroid && DebugOfferPreview.enabled
      ? DebugOfferPreview.apply<ProductDetails>(_service.products)
      : _service.products;

  /// What the paywall lists. While an offer window is open the regular pass it
  /// undercuts is replaced by its discounted twin; otherwise the twins are
  /// hidden.
  List<ProductDetails> get products {
    final all = _collapsedProducts;
    if (!_sellsOfferTwins) return all;
    final window = dropoffActive ? dropoffPassOffer : null;
    return [
      for (final p in all)
        if (LimitedOffers.isOfferProductId(p.id)
            ? (window != null && p.id == window.offer.id)
            : !(window != null && p.id == window.regular.id))
          p,
    ];
  }

  /// The discounted pass for the offer open now (or, when none is open, the
  /// exit offer), with the regular pass it undercuts. Null when Play has not
  /// returned both or the offer is not cheaper.
  DropoffPassOffer? get dropoffPassOffer =>
      passOfferFor(_activeKind ?? LimitedOfferKind.exit);

  /// The discounted pass sold by [kind], or null when Play cannot sell it.
  DropoffPassOffer? passOfferFor(LimitedOfferKind kind) {
    if (!_sellsOfferTwins ||
        UserProfile.plusMember ||
        _hasAppleIntroductoryOffer) {
      return null;
    }
    if (_service case final IOSPremiumService appleService) {
      if (!appleService.hasVerifiedCustomerInfo || _hadPro) return null;
    }
    ProductDetails? offer;
    ProductDetails? regular;
    for (final p in _collapsedProducts) {
      if (p.id == kind.offerProductId) offer = p;
      if (p.id == kind.regularProductId) regular = p;
    }
    if (offer == null || regular == null) return null;
    if (offer.rawPrice <= 0 || offer.rawPrice >= regular.rawPrice) return null;
    return DropoffPassOffer(offer: offer, regular: regular, kind: kind);
  }

  /// Whether an offer exists to sell during the window: a discounted
  /// subscription, or the discounted pass when only passes are sold.
  bool get dropoffAvailable =>
      PassAccess.passesOnly ? dropoffPassOffer != null : dropoffChoice != null;

  List<ProductDetails> get _collapsedProducts {
    final raw = _rawProducts;
    if (!Platform.isAndroid) return raw;

    final offers = <OfferView>[];
    for (var i = 0; i < raw.length; i++) {
      final view = _offerView(raw[i], i);
      if (view != null) offers.add(view);
    }
    if (offers.isEmpty) return raw;

    final chosen = {
      for (final c in PlanOffers.select(offers, dropoffActive: _dropoffActive))
        c.purchase.index: c,
    };
    final skip = {for (final o in offers) o.index}..removeAll(chosen.keys);
    return [
      for (var i = 0; i < raw.length; i++)
        if (!skip.contains(i)) raw[i],
    ];
  }

  Future<void> _restoreDropoff() async {
    await LimitedOffers.load();
    await PassLifecycle.load();
    _syncDropoff();
    // Reminders live on the phone; re-arm them from what is stored.
    PassLifecycle.syncNotifications();
  }

  /// Re-reads which window is open and schedules the moment it closes.
  void _syncDropoff() {
    final kind = LimitedOffers.activeKind();
    _dropoffTimer?.cancel();
    if (kind != null) {
      _dropoffTimer = Timer(
        LimitedOffers.remaining(kind) + const Duration(seconds: 1),
        _syncDropoff,
      );
    }
    if (kind != _activeKind || (kind != null) != _dropoffActive) {
      _activeKind = kind;
      _dropoffActive = kind != null;
      notifyListeners();
    }
  }

  /// The discounted yearly plan the drop-off offer would sell right now, or
  /// null when Play has no drop-off offer for this user (not configured, or
  /// the user is not eligible). Safe to call before the window opens.
  PlanChoice? get dropoffChoice {
    // The offer discounts a subscription, which the paywall hides when it
    // sells passes only.
    if (!Platform.isAndroid || PassAccess.passesOnly) return null;
    final raw = _rawProducts;
    final offers = <OfferView>[];
    for (var i = 0; i < raw.length; i++) {
      final v = _offerView(raw[i], i);
      if (v != null) offers.add(v);
    }
    for (final c in PlanOffers.select(offers, dropoffActive: true)) {
      if (c.kind == OfferKind.discount && PlanOffers.isDropoff(c.purchase)) {
        return c;
      }
    }
    return null;
  }

  /// Whether to show the one-time offer now: a free user, an offer exists and
  /// the window has never been opened.
  bool get shouldShowDropoff =>
      _startsOffers &&
      !UserProfile.plusMember &&
      !DropoffOffer.wasShown &&
      // Another offer is already open: don't stack a second one on top.
      !_dropoffActive &&
      dropoffAvailable;

  /// Opens the 2 hour window (once) and switches the paywall to the offer.
  Future<void> startDropoff() async {
    if (!shouldShowDropoff) return;
    await LimitedOffers.start(LimitedOfferKind.exit);
    _syncDropoff();
    // If they still have not bought in 3 days, a nudge notification follows.
    final shown = LimitedOffers.startedAt(LimitedOfferKind.exit);
    if (shown != null) OfferNotifications.scheduleNudge(shown);
  }

  static const String _offerTest = String.fromEnvironment('OFFER_TEST');

  /// The comeback or nudge offer to put in front of the user now, or null.
  /// Only returned when Play can actually sell it, so a window is never spent
  /// on an offer nobody can buy.
  LimitedOfferKind? get nextUnpromptedOffer {
    if (!_startsOffers) return null;
    final now = DateTime.now();
    // Debug builds only (compiled out of release): `--dart-define=OFFER_TEST=
    // nudge` or `comeback` pretends this account never bought, or bought and
    // lapsed, so both offers can be tried on a phone whose tester account owns
    // a real pass.
    const testCase = kDebugMode ? _offerTest : '';
    final kind = LimitedOffers.nextUnpromptedOffer(
      isPro: UserProfile.plusMember,
      now: now,
      passExpiresAt: testCase == 'comeback'
          ? now.subtract(const Duration(days: 1))
          : _proEndedAt,
      hadPass: testCase == 'nudge' ? false : _hadPro,
    );
    if (kind == null) return null;
    return passOfferFor(kind) == null ? null : kind;
  }

  /// Opens the window for [kind] (once) and switches the paywall to it.
  Future<void> startLimitedOffer(LimitedOfferKind kind) async {
    if (nextUnpromptedOffer != kind) return;
    await LimitedOffers.start(
      kind,
      forExpiry: kind == LimitedOfferKind.comeback ? _proEndedAt : null,
    );
    _syncDropoff();
  }

  OfferView? _offerView(ProductDetails product, int index) =>
      PlayOfferAdapter.toOfferView(product, index);

  /// The trial/discount choice behind [product], or null for products that
  /// are not Android subscriptions.
  PlanChoice? choiceFor(ProductDetails product) {
    if (!Platform.isAndroid) return null;
    final raw = _rawProducts;
    final index = raw.indexOf(product);
    final here = index < 0 ? null : _offerView(product, index);
    if (here == null) return null;

    final group = <OfferView>[];
    for (var i = 0; i < raw.length; i++) {
      final v = _offerView(raw[i], i);
      if (v != null && v.basePlanId == here.basePlanId) group.add(v);
    }
    final choices = PlanOffers.select(group, dropoffActive: _dropoffActive);
    return choices.isEmpty ? null : choices.first;
  }

  /// The price the user pays on renewal. For a plan with a free trial,
  /// `product.price` is the trial's price ("free"), which must never be shown
  /// as the plan price.
  String priceOf(ProductDetails product) =>
      choiceFor(product)?.recurring.formattedPrice ?? product.price;

  double rawPriceOf(ProductDetails product) =>
      choiceFor(product)?.recurring.price ?? product.rawPrice;
  Set<String> get purchasedCollections => _service.purchasedCollections;
  String get subscriptionDaysLeft => _service.subscriptionDaysLeft;

  static String? androidBasePlanId(ProductDetails product) {
    if (product is! GooglePlayProductDetails ||
        product.subscriptionIndex == null) {
      return null;
    }
    final offers = product.productDetails.subscriptionOfferDetails;
    final index = product.subscriptionIndex!;
    if (offers == null || index >= offers.length) return null;
    return offers[index].basePlanId;
  }

  static String? androidBillingPeriod(ProductDetails product) {
    if (product is! GooglePlayProductDetails ||
        product.subscriptionIndex == null) {
      return null;
    }
    final offers = product.productDetails.subscriptionOfferDetails;
    final index = product.subscriptionIndex!;
    if (offers == null || index >= offers.length) return null;
    final phases = offers[index].pricingPhases;
    return phases.isEmpty ? null : phases.last.billingPeriod;
  }

  static String selectionId(ProductDetails product) {
    final basePlanId = androidBasePlanId(product);
    return basePlanId == null
        ? product.id
        : '$androidSubscriptionProductId:$basePlanId';
  }

  static String billingPeriodDescription(ProductDetails product) {
    final period = androidBillingPeriod(product);
    if (period == null) return product.id;
    final match = RegExp(
      r'^P(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)W)?(?:(\d+)D)?$',
    ).firstMatch(period);
    if (match == null) return product.id;
    final years = int.tryParse(match.group(1) ?? '0') ?? 0;
    final months = int.tryParse(match.group(2) ?? '0') ?? 0;
    final weeks = int.tryParse(match.group(3) ?? '0') ?? 0;
    final days = int.tryParse(match.group(4) ?? '0') ?? 0;
    final totalMonths = years * 12 + months;
    if (totalMonths > 0) {
      return 'every $totalMonths ${totalMonths == 1 ? 'month' : 'months'}';
    }
    if (weeks > 0) return 'every $weeks ${weeks == 1 ? 'week' : 'weeks'}';
    if (days > 0) return 'every $days ${days == 1 ? 'day' : 'days'}';
    return product.id;
  }

  set setIsSubscriptionIdLoading(bool val) {
    isSubscriptionLoading = val;
    notifyListeners();
  }

  set setIsSubcriptionAnimating(bool val) {
    isSubcriptionAnimating = val;
    notifyListeners();
  }

  Future<void> checkSupportForIAP() async {
    setIsSubscriptionIdLoading = true;
    try {
      await _service.checkSupportForIAP(productIDs);
    } finally {
      setIsSubscriptionIdLoading = false;
      notifyListeners();
    }
  }

  Future<void> getUserProducts() async {
    await _service.getUserProducts(productIDs);
    notifyListeners();
  }

  Future<void> fetchProducts(Set<String> extraProductIDs) async {
    for (String id in extraProductIDs) {
      if (!productIDs.contains(id)) {
        productIDs.add(id);
      }
    }
    await _service.getUserProducts(productIDs);
    notifyListeners();
  }

  void addCollectionProductIds(List<String> collectionIds) {
    bool added = false;
    for (String id in collectionIds) {
      final prodId = id.startsWith('com.wallrio.collection.')
          ? id
          : 'com.wallrio.collection.$id';
      if (!productIDs.contains(prodId)) {
        productIDs.add(prodId);
        added = true;
      }
    }
    if (added) getUserProducts();
  }

  Future<void> buyProduct(ProductDetails prod) async {
    if (LimitedOffers.isOfferProductId(prod.id)) {
      final active = LimitedOffers.activeKind();
      if (active == null || passOfferFor(active)?.offer.id != prod.id) {
        ToastWidget.showToast('This offer is no longer available.');
        return;
      }
    }
    if (DebugOfferPreview.isPreviewProduct(prod)) {
      ToastWidget.showToast('Preview only: purchasing is disabled');
      return;
    }
    await _service.buyProduct(prod);
    notifyListeners();
  }

  Future<bool> buyProductById(String rawProductId) async {
    final String shortId = rawProductId.split('.').last;
    final String fullProductId =
        rawProductId.startsWith('com.wallrio.collection.')
        ? rawProductId
        : 'com.wallrio.collection.$rawProductId';

    final idsToTry = {fullProductId, shortId, rawProductId};
    await fetchProducts(idsToTry);

    final product = products.cast<ProductDetails?>().firstWhere(
      (p) => p != null && idsToTry.contains(p.id),
      orElse: () => null,
    );

    if (product != null) {
      await buyProduct(product);
      return true;
    }
    return false;
  }

  Future<void> restorePurchases() async {
    await _service.restorePurchases();
    notifyListeners();
  }

  Future<void> checkPastPurchases({String? email}) async {
    setIsSubscriptionIdLoading = true;
    try {
      if (_usesApplePurchases) {
        await _service.checkPastPurchases();
      } else {
        await _service.checkPastPurchases(email: email);
      }
    } finally {
      setIsSubscriptionIdLoading = false;
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _usesApplePurchases &&
        isSupported &&
        !isSubscriptionLoading) {
      unawaited(checkPastPurchases());
      unawaited(getUserProducts());
    }
  }

  Future<void> clearPurchaseSharedPreferences() async {
    await _service.clearPurchaseSharedPreferences();
    notifyListeners();
  }

  void clearData() {
    _service.purchasedCollections.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dropoffTimer?.cancel();
    _purchaseSub?.cancel();
    _entitlementSub?.cancel();
    _service.dispose();
    _successPurchased.close();
    super.dispose();
  }
}

/// The drop-off offer when it is a discounted one-time pass.
class DropoffPassOffer {
  final ProductDetails offer;
  final ProductDetails regular;

  /// Which limited offer sells this pass.
  final LimitedOfferKind kind;
  const DropoffPassOffer({
    required this.offer,
    required this.regular,
    required this.kind,
  });

  int get percentOff => ((1 - offer.rawPrice / regular.rawPrice) * 100).round();

  /// App Store twins are subscriptions that renew at the offer price.
  bool get renews => !PassAccess.isPass(offer.id);

  String get planName => PassAccess.isPass(offer.id)
      ? PassAccess.title(offer.id)
      : offer.id.contains('yearly')
      ? '1-year Pro'
      : '3-month Pro';

  String get periodName => offer.id.contains('yearly') ? 'year' : '3 months';
}
