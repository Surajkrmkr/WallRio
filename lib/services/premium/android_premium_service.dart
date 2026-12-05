import 'dart:async';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:rxdart/rxdart.dart';
import 'package:wallrio/model/export.dart';
import 'package:wallrio/services/firebase/export.dart';
import 'package:wallrio/services/packages/export.dart';
import 'package:wallrio/services/plan_offers.dart';
import 'package:wallrio/services/revenuecat_service.dart';
import 'package:wallrio/services/premium/premium_service.dart';
import 'package:wallrio/services/premium/android_subscription_access.dart';
import 'package:wallrio/services/premium/entitlement_decision.dart';
import 'package:wallrio/services/premium/pass_access.dart';
import 'package:wallrio/services/premium/pass_lifecycle.dart';
import 'package:wallrio/ui/widgets/export.dart';
import 'package:wallrio/services/purchase_analytics.dart';

class AndroidPremiumService implements PremiumService {
  final String subscriptionFirebasePath = "purchases";
  static const String keyPlusMember = 'user_is_plus_member';
  static const String keyExpiryDate = 'user_subscription_expiry';
  static const String keyEntitlementSource = 'user_entitlement_source';
  static const String keyPlayBasePlanId = 'user_play_base_plan_id';
  static const String keyPlayBillingPeriod = 'user_play_billing_period';
  static const String keyPlayTrialDays = 'user_play_trial_days';

  @override
  bool isLoading = false;
  bool isSupported = false;
  String _subscriptionDaysLeft = "";
  DateTime? _playExpiryEstimate;
  String? _selectedBasePlanId;
  String? _selectedBillingPeriod;
  bool _storeEntitlementSeen = false;

  @override
  List<ProductDetails> products = [];
  List<PurchaseDetails> purchases = [];
  @override
  Set<String> purchasedCollections = {};

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  final InAppPurchase inAppPurchase = InAppPurchase.instance;

  final PublishSubject<bool> _successPurchased = PublishSubject<bool>();
  @override
  Stream<bool> get successPurchasedStream => _successPurchased.stream;

  /// Emits the product the user backed out of on the Play purchase sheet.
  final PublishSubject<String> _canceled = PublishSubject<String>();
  Stream<String> get purchaseCanceledStream => _canceled.stream;

  // Play reports a cancelled checkout without a product id, so keep our own.
  String? _launchedId;

  @override
  String get subscriptionDaysLeft => _playExpiryEstimate == null
      ? _subscriptionDaysLeft
      : _remainingDays(_playExpiryEstimate!);

  @override
  Future<void> checkSupportForIAP(Set<String> productIDs) async {
    isSupported = await inAppPurchase.isAvailable();
    logger.i('Android IAP available: $isSupported, queried IDs: $productIDs');
    if (isSupported) {
      _subscription = inAppPurchase.purchaseStream.listen((data) {
        if (data.isEmpty) return;
        for (final purchase in data) {
          switch (purchase.status) {
            case PurchaseStatus.canceled:
              PurchaseAnalytics.result(purchase.productID, 'canceled');
              ToastWidget.showToast('Purchase Cancelled');
              final launched = _launchedId;
              _launchedId = null;
              if (launched != null) _canceled.sink.add(launched);
              isLoading = false;
              break;
            case PurchaseStatus.error:
              final error = purchase.error;
              PurchaseAnalytics.result(
                purchase.productID,
                'error',
                code: error?.code,
                detail: error?.message,
                extra: {'error_origin': error?.source},
              );
              if (error != null && error.message.contains('itemAlreadyOwned')) {
                ToastWidget.showToast(
                    'Fixing a stuck purchase, please try again in a moment');
                _consumeStalePurchases();
              } else {
                ToastWidget.showToast('Something went wrong');
              }
              isLoading = false;
              break;
            case PurchaseStatus.pending:
              PurchaseAnalytics.result(purchase.productID, 'pending');
              ToastWidget.showToast(
                  'Your purchase is currently pending. Please check back in sometime');
              break;
            case PurchaseStatus.purchased:
              PurchaseAnalytics.result(purchase.productID, 'purchased');
              ToastWidget.showToast('Purchased successfully');
              _verifyPurchase(purchase);
              break;
            case PurchaseStatus.restored:
              PurchaseAnalytics.result(purchase.productID, 'restored');
              // An expired pass is not an entitlement: it is consumed below so
              // the user can buy another one.
              if (_isStoreEntitlement(purchase.productID) &&
                  _passStillActive(purchase)) {
                _storeEntitlementSeen = true;
              }
              _consumeRestoredPurchase(purchase);
              break;
          }
        }
      });
      await getUserProducts(productIDs);
    }
  }

  @override
  Future<void> getUserProducts(Set<String> productIDs) async {
    isLoading = true;
    try {
      final ProductDetailsResponse response =
          await inAppPurchase.queryProductDetails(productIDs);
      if (response.notFoundIDs.isNotEmpty) {
        logger.e('Store returned no product for IDs: ${response.notFoundIDs}');
      }
      if (response.error != null) {
        logger.e('queryProductDetails error: ${response.error}');
      }
      products = response.productDetails;
    } catch (error) {
      logger.e(error);
    } finally {
      isLoading = false;
    }
  }

  @override
  Future<void> buyProduct(ProductDetails prod) async {
    _launchedId = prod.id;
    try {
      if (_isCollectionProduct(prod.id)) {
        final PurchaseParam purchaseParam = PurchaseParam(productDetails: prod);
        PurchaseAnalytics.launched(
          productId: prod.id,
          price: prod.rawPrice,
          currency: prod.currencyCode,
          extra: {'product_kind': 'collection'},
        );
        await inAppPurchase.buyConsumable(
            purchaseParam: purchaseParam, autoConsume: true);
      } else {
        final PurchaseParam purchaseParam;
        var kind = 'lifetime';
        final launchExtra = <String, Object?>{};
        if (prod is GooglePlayProductDetails &&
            prod.subscriptionIndex != null) {
          final offer = prod.productDetails
              .subscriptionOfferDetails![prod.subscriptionIndex!];
          final phases = offer.pricingPhases;
          // The renewal period is the LAST phase. With a free-trial or
          // discount offer the first phase is the intro (e.g. 3 days), which
          // must not be mistaken for the plan's period. A plain base plan has
          // one phase, so first == last and nothing changes for it.
          final recurringPeriod = phases.last.billingPeriod;
          final hasTrial = phases.length > 1 && phases.first.priceAmountMicros == 0;
          final trialDays = hasTrial
              ? PlanOffers.approxDays(phases.first.billingPeriod) *
                  (phases.first.billingCycleCount < 1
                      ? 1
                      : phases.first.billingCycleCount)
              : 0;
          _selectedBasePlanId = offer.basePlanId;
          _selectedBillingPeriod = recurringPeriod;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(keyPlayBasePlanId, offer.basePlanId);
          await prefs.setString(keyPlayBillingPeriod, recurringPeriod);
          if (trialDays > 0) {
            await prefs.setInt(keyPlayTrialDays, trialDays);
          } else {
            await prefs.remove(keyPlayTrialDays);
          }
          purchaseParam = GooglePlayPurchaseParam(
            productDetails: prod,
            offerToken: prod.offerToken,
          );
          kind = 'subscription';
          launchExtra['base_plan'] = offer.basePlanId;
          launchExtra['offer_id'] = offer.offerId;
          launchExtra['trial_days'] = trialDays;
        } else {
          purchaseParam = PurchaseParam(productDetails: prod);
        }
        PurchaseAnalytics.launched(
          productId: prod.id,
          price: prod.rawPrice,
          currency: prod.currencyCode,
          extra: {'product_kind': kind, ...launchExtra},
        );
        // Play subscriptions and the lifetime product must not be consumed.
        // Google Play then owns renewal and makes the entitlement available
        // again through restorePurchases().
        final started =
            await inAppPurchase.buyNonConsumable(purchaseParam: purchaseParam);
        if (!started) {
          PurchaseAnalytics.result(prod.id, 'launch_failed',
              code: 'launch_returned_false', extra: {'product_kind': kind});
        }
      }
    } on Exception catch (e) {
      logger.e(e);
      PurchaseAnalytics.result(prod.id, 'launch_failed',
          code: e.runtimeType.toString(), detail: e.toString());
    }
  }

  @override
  Future<void> restorePurchases() async {
    try {
      await inAppPurchase.restorePurchases();
    } on Exception catch (e) {
      logger.e(e);
    }
  }

  Future<void> _consumeStalePurchases() async {
    try {
      await inAppPurchase.restorePurchases();
    } on Exception catch (e) {
      logger.e(e);
    }
  }

  /// Whether a pass is still within its length. Anything that is not a pass
  /// counts as active.
  bool _passStillActive(PurchaseDetails purchase) =>
      PassAccess.isActive(purchase.productID, _purchaseDate(purchase));

  /// A pass stays "owned" in Play until the app consumes it, and Play will not
  /// sell the same product again while it is owned. Once the pass has run out,
  /// consume it so the user can buy a new one.
  Future<void> _consumeExpiredPass(PurchaseDetails purchase) async {
    final addition = inAppPurchase
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    await addition.consumePurchase(purchase);
    if (purchase.pendingCompletePurchase) {
      await inAppPurchase.completePurchase(purchase);
    }
    // The pass has ended: remember that, so the welcome-back offer can follow.
    final end = PassAccess.expiry(purchase.productID, _purchaseDate(purchase));
    if (end != null) await PassLifecycle.record(purchase.productID, end);
    logger.i('Consumed expired pass ${purchase.productID}.');
  }

  Future<void> _consumeRestoredPurchase(PurchaseDetails purchase) async {
    try {
      if (PassAccess.isPass(purchase.productID) &&
          !_passStillActive(purchase)) {
        await _consumeExpiredPass(purchase);
        return;
      }
      if (!_isCollectionProduct(purchase.productID)) {
        if (purchase.pendingCompletePurchase) {
          await inAppPurchase.completePurchase(purchase);
        }
        await _grantStoreEntitlement(purchase);
        _successPurchased.sink.add(true);
        return;
      }
      final addition = inAppPurchase
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      await addition.consumePurchase(purchase);
      if (purchase.pendingCompletePurchase) {
        await inAppPurchase.completePurchase(purchase);
      }
    } on Exception catch (e) {
      logger.e(e);
    }
  }

  Future<void> _verifyPurchase(PurchaseDetails purchase) async {
    isLoading = true;
    try {
      await inAppPurchase.completePurchase(purchase);
      if (_isCollectionProduct(purchase.productID)) {
        final collectionId = purchase.productID.split('.').last;
        purchasedCollections.add(collectionId);
        PurchaseAnalytics.succeeded(purchase.productID,
            extra: {'product_kind': 'collection'});
        _successPurchased.sink.add(true);
        return;
      }

      await _grantStoreEntitlement(purchase);
      PurchaseAnalytics.succeeded(purchase.productID, extra: {
        'product_kind': purchase.productID.contains('lifetime')
            ? 'lifetime'
            : 'subscription',
      });
      _successPurchased.sink.add(true);
    } catch (error) {
      logger.e(error);
    } finally {
      isLoading = false;
    }
  }

  @override
  Future<void> checkPastPurchases({String? email}) async {
    isLoading = true;
    var hadPlaySource = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasPlayEntitlement =
          prefs.getString(keyEntitlementSource) == 'play';
      // Never take Pro away from someone the store may still be billing just
      // because the store could not be reached. Without a connection we keep
      // the access they already have and try again next launch.
      hadPlaySource = hasPlayEntitlement;
      final wasPlusMember = prefs.getBool(keyPlusMember) ?? false;
      final savedExpiry =
          DateTime.tryParse(prefs.getString(keyExpiryDate) ?? '')?.toLocal();
      final keepIfUnreachable = EntitlementDecision.keepWhenStoreUnreachable(
        wasPlusMember: wasPlusMember,
        grantedByPlay: hasPlayEntitlement,
        savedExpiry: savedExpiry,
      );
      if (hasPlayEntitlement && !await inAppPurchase.isAvailable()) {
        if (keepIfUnreachable) {
          logger.w('Play unavailable: keeping existing Pro access.');
          return;
        }
        logger.w('Play unavailable and saved access has expired.');
      }
      final hadCollectionAccess =
          prefs.getBool('user_has_collection_access') ?? false;
      final previousExpiryEstimate = _playExpiryEstimate;
      final previousDaysLeft = _subscriptionDaysLeft;
      if (hasPlayEntitlement) {
        // Clear only entitlements previously established by Play. Legacy
        // Firebase entitlements are deliberately left untouched.
        UserProfile.setPlusMemberInfo(false, hasCollectionAccess: false);
        await prefs.setBool(keyPlusMember, false);
        await prefs.setBool('user_has_collection_access', false);
        _playExpiryEstimate = null;
        _subscriptionDaysLeft = '';
      }
      // This is the source of truth for new Android purchases. The purchase
      // stream will deliver active subscriptions and lifetime purchases.
      _storeEntitlementSeen = false;
      try {
        await inAppPurchase.restorePurchases();
      } catch (error) {
        // The check itself failed, so it proves nothing about the purchase.
        // Put back exactly what the user had.
        logger.e('restorePurchases failed, keeping access: $error');
        if (hasPlayEntitlement && keepIfUnreachable) {
          UserProfile.setPlusMemberInfo(true,
              hasCollectionAccess: hadCollectionAccess);
          await prefs.setBool(keyPlusMember, true);
          await prefs.setBool('user_has_collection_access', hadCollectionAccess);
          _playExpiryEstimate = previousExpiryEstimate;
          _subscriptionDaysLeft = previousDaysLeft;
        }
        return;
      }
      if (_storeEntitlementSeen ||
          prefs.getString(keyEntitlementSource) == 'play') {
        return;
      }

      // Keep the old Firestore read-only migration path for existing users.
      // No new purchase or expiry data is written to Firebase.
      if (hasPlayEntitlement || email == null || email.isEmpty) return;
      final CollectionReference purchases =
          FirebaseFirestore.instance.collection(subscriptionFirebasePath);
      final QuerySnapshot<Object?> querySnapshot = await purchases.get();
      final now = DateTime.now();
      UserProfile.setPlusMemberInfo(false, hasCollectionAccess: false);
      await prefs.setBool(keyPlusMember, false);
      await prefs.setBool('user_has_collection_access', false);
      await prefs.remove(keyExpiryDate);
      purchasedCollections.clear();

      bool foundActiveSubscription = false;

      for (var element in querySnapshot.docs) {
        if (element["email"] == email) {
          final String prodId = element.data().toString().contains("productID")
              ? element["productID"] ?? ""
              : "";

          if (prodId.startsWith('com.wallrio.collection.')) {
            purchasedCollections.add(prodId.split('.').last);
            continue;
          }

          if (foundActiveSubscription) continue;
          if (!element.data().toString().contains("purchaseStartDate")) {
            continue;
          }

          final purchaseStartDate =
              DateTime.parse(element["purchaseStartDate"].toDate().toString())
                  .toLocal();
          final purchaseEndDate =
              DateTime.parse(element["purchaseEndDate"].toDate().toString())
                  .toLocal();
          final bool isPurchaseActive =
              purchaseStartDate.isBefore(now) && purchaseEndDate.isAfter(now);
          if (isPurchaseActive) {
            foundActiveSubscription = true;
            _subscriptionDaysLeft =
                (purchaseEndDate.difference(now).inDays + 1).toString();
            final int totalDays =
                purchaseEndDate.difference(purchaseStartDate).inDays;
            final bool hasCollectionAccess = totalDays >= 360;
            UserProfile.setPlusMemberInfo(true,
                hasCollectionAccess: hasCollectionAccess);
            await prefs.setBool(keyPlusMember, true);
            await prefs.setBool(
                'user_has_collection_access', hasCollectionAccess);
            await prefs.setString(
                keyExpiryDate, purchaseEndDate.toIso8601String());
            await prefs.setString(
                'user_subscription_start', purchaseStartDate.toIso8601String());
          }
        }
      }
    } catch (error) {
      logger.e(error);
    } finally {
      isLoading = false;
      // Logging only. One event per launch: did a user who had a Play
      // entitlement end up without access? (The restore clears Pro first and
      // grants it again only if Play returns the purchase.)
      PurchaseAnalytics.log('entitlement_check', {
        'had_play_source': hadPlaySource,
        'store_entitlement_seen': _storeEntitlementSeen,
        'is_pro': UserProfile.plusMember,
        'lost_access': hadPlaySource && !UserProfile.plusMember,
      });
      // Logging only: compares RevenueCat's view with the app's own decision.
      RevenueCatService.logShadowComparison(legacyIsPro: UserProfile.plusMember);
    }
  }

  bool _isCollectionProduct(String productId) =>
      productId.startsWith('com.wallrio.collection.');

  bool _isSubscriptionProduct(String productId) =>
      productId == 'wallrio_pro' ||
      productId == 'com.wallrio.pro.monthly' ||
      productId == 'com.wallrio.pro.quarterly' ||
      productId == 'com.wallrio.pro.annual' ||
      productId.contains('monthly') ||
      productId.contains('quaterly') ||
      productId.contains('quarterly') ||
      productId.contains('yearly') ||
      productId.contains('annual');

  bool _isStoreEntitlement(String productId) =>
      productId.contains('lifetime') || _isSubscriptionProduct(productId);

  Future<void> _grantStoreEntitlement(PurchaseDetails purchase) async {
    final prefs = await SharedPreferences.getInstance();
    final isLifetime = purchase.productID.contains('lifetime');
    final isSubscription = _isSubscriptionProduct(purchase.productID);
    if (!isLifetime && !isSubscription) return;

    // The purchase date and product period provide a display estimate only.
    // Play remains authoritative because this client data cannot account for
    // grace periods, account holds, or every renewal-state change.
    if (purchase.productID == 'wallrio_pro') {
      _selectedBasePlanId ??= prefs.getString(keyPlayBasePlanId);
      _selectedBillingPeriod ??= prefs.getString(keyPlayBillingPeriod);
    }
    // Plan details only describe a wallrio_pro subscription. A pass or
    // lifetime purchase must not inherit a base plan left over from an earlier
    // subscription attempt in this session.
    final isPlaySubscription = purchase.productID == 'wallrio_pro';
    final hasCollectionAccess = AndroidSubscriptionAccess.hasCollectionAccess(
      productId: purchase.productID,
      basePlanId: isPlaySubscription ? _selectedBasePlanId : null,
    );
    UserProfile.setPlusMemberInfo(true,
        hasCollectionAccess: hasCollectionAccess);
    await prefs.setBool(keyPlusMember, true);
    await prefs.setBool('user_has_collection_access', hasCollectionAccess);
    await prefs.setString(keyEntitlementSource, 'play');
    // Remember when a pass ends so the app can remind the user before it does
    // and welcome them back after. Lifetime and subscriptions need neither.
    if (PassAccess.isPass(purchase.productID)) {
      final end =
          PassAccess.expiry(purchase.productID, _purchaseDate(purchase));
      if (end != null) await PassLifecycle.record(purchase.productID, end);
    } else {
      await PassLifecycle.clear();
    }
    // Observe-only: let RevenueCat see this purchase (no-op unless shadow
    // mode is running).
    RevenueCatService.syncAndroidPurchases();
    await prefs.remove('user_subscription_start');
    await prefs.remove(keyExpiryDate);

    if (isLifetime) {
      _subscriptionDaysLeft = 'Lifetime';
      _playExpiryEstimate = null;
      return;
    }

    if (isPlaySubscription && _selectedBasePlanId != null) {
      await prefs.setString(keyPlayBasePlanId, _selectedBasePlanId!);
    }
    if (isPlaySubscription && _selectedBillingPeriod != null) {
      await prefs.setString(keyPlayBillingPeriod, _selectedBillingPeriod!);
    }

    final purchaseDate = _purchaseDate(purchase);
    final estimatedExpiry = purchaseDate == null
        ? null
        : _estimateExpiry(
            purchaseDate,
            purchase.productID,
            _selectedBillingPeriod,
            _selectedBasePlanId,
          );
    if (estimatedExpiry == null) {
      logger.w('Cannot estimate subscription expiry for ${purchase.productID}: '
          'purchase date or plan period is unavailable.');
      _subscriptionDaysLeft = '';
      _playExpiryEstimate = null;
      return;
    }

    // A free trial runs before the first paid period, so the next renewal
    // lands that many days later than purchase date + period.
    final trialDays =
        isPlaySubscription ? (prefs.getInt(keyPlayTrialDays) ?? 0) : 0;
    final adjustedExpiry = trialDays > 0
        ? estimatedExpiry.add(Duration(days: trialDays))
        : estimatedExpiry;

    _playExpiryEstimate = adjustedExpiry;
    _subscriptionDaysLeft = _remainingDays(adjustedExpiry);
  }

  DateTime? _purchaseDate(PurchaseDetails purchase) {
    final transactionDate = purchase.transactionDate;
    if (transactionDate == null) return null;

    final timestamp = int.tryParse(transactionDate);
    if (timestamp != null) {
      return DateTime.fromMillisecondsSinceEpoch(timestamp);
    }
    return DateTime.tryParse(transactionDate)?.toLocal();
  }

  DateTime? _estimateExpiry(
    DateTime start,
    String productId,
    String? billingPeriod,
    String? basePlanId,
  ) {
    if (productId != 'wallrio_pro') {
      if (productId == 'com.wallrio.pro.monthly') {
        return _addCalendarMonths(start, 1);
      }
      if (productId == 'com.wallrio.pro.quarterly') {
        return _addCalendarMonths(start, 3);
      }
      if (productId == 'com.wallrio.pro.annual') {
        return _addCalendarMonths(start, 12);
      }

      final days = int.tryParse(productId.split('_').last);
      if (days != null && days > 0) return start.add(Duration(days: days));

      if (productId.contains('monthly')) return _addCalendarMonths(start, 1);
      if (productId.contains('quarterly') || productId.contains('quaterly')) {
        return _addCalendarMonths(start, 3);
      }
      if (productId.contains('annual') || productId.contains('yearly')) {
        return _addCalendarMonths(start, 12);
      }
      return null;
    }

    if (billingPeriod != null) {
      final match = RegExp(
        r'^P(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)W)?(?:(\d+)D)?$',
      ).firstMatch(billingPeriod);
      if (match != null) {
        final years = int.tryParse(match.group(1) ?? '0') ?? 0;
        final months = int.tryParse(match.group(2) ?? '0') ?? 0;
        final weeks = int.tryParse(match.group(3) ?? '0') ?? 0;
        final days = int.tryParse(match.group(4) ?? '0') ?? 0;
        final monthExpiry = _addCalendarMonths(start, years * 12 + months);
        return monthExpiry.add(Duration(days: weeks * 7 + days));
      }
    }

    final normalizedPlan = basePlanId?.toLowerCase() ?? '';
    if (normalizedPlan.contains('month')) return _addCalendarMonths(start, 1);
    if (normalizedPlan.contains('quarter') ||
        normalizedPlan.contains('qarter')) {
      return _addCalendarMonths(start, 3);
    }
    if (normalizedPlan.contains('year') || normalizedPlan.contains('annual')) {
      return _addCalendarMonths(start, 12);
    }
    return null;
  }

  DateTime _addCalendarMonths(DateTime start, int months) {
    final targetMonth = DateTime(start.year, start.month + months, 1);
    final lastDayOfTargetMonth =
        DateTime(targetMonth.year, targetMonth.month + 1, 0).day;
    final targetDay =
        start.day > lastDayOfTargetMonth ? lastDayOfTargetMonth : start.day;
    return DateTime(targetMonth.year, targetMonth.month, targetDay, start.hour,
        start.minute, start.second);
  }

  String _remainingDays(DateTime expiry) {
    final remaining = expiry.difference(DateTime.now());
    if (remaining.isNegative || remaining == Duration.zero) return '0';
    return ((remaining.inSeconds + Duration.secondsPerDay - 1) ~/
            Duration.secondsPerDay)
        .toString();
  }

  @override
  Future<void> clearPurchaseSharedPreferences() async {
    isLoading = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(keyPlusMember);
      await prefs.remove(keyExpiryDate);
      await prefs.remove('user_subscription_start');
      await prefs.remove('user_has_collection_access');
      await prefs.remove(keyEntitlementSource);
      await prefs.remove(keyPlayBasePlanId);
      await prefs.remove(keyPlayBillingPeriod);
      await prefs.remove(keyPlayTrialDays);
      await prefs.remove('user_unlocked_collections');

      purchasedCollections.clear();
      _subscriptionDaysLeft = "";
      _playExpiryEstimate = null;
      _selectedBasePlanId = null;
      _selectedBillingPeriod = null;
      UserProfile.setPlusMemberInfo(false, hasCollectionAccess: false);
      ToastWidget.showToast('Debug: Cleared purchase SharedPreferences');
    } catch (e) {
      logger.e('Error clearing purchase SharedPreferences: $e');
    } finally {
      isLoading = false;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _successPurchased.close();
    _canceled.close();
  }
}
