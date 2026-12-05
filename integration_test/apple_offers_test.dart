import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wallrio/firebase_options.dart';
import 'package:wallrio/model/user_profile_model.dart';
import 'package:wallrio/provider/subscription.dart';
import 'package:wallrio/services/premium/ios_premium_service.dart';
import 'package:wallrio/services/premium/limited_offers.dart';
import 'package:wallrio/services/revenuecat_service.dart';

import '../test/apple_introductory_offer_test.dart' as introductory_tests;
import '../test/apple_subscription_access_test.dart' as access_tests;
import '../test/limited_offers_test.dart' as limited_offer_tests;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  introductory_tests.main();
  access_tests.main();
  limited_offer_tests.main();

  test('Apple limited offers use the intended subscription products', () {
    expect(Platform.isIOS, isTrue);
    expect(LimitedOfferKind.exit.offerProductId, AppleOfferIds.yearly);
    expect(LimitedOfferKind.comeback.offerProductId, AppleOfferIds.yearly);
    expect(LimitedOfferKind.nudge.offerProductId, AppleOfferIds.quarterly);
    expect(LimitedOfferKind.exit.window, const Duration(hours: 2));
    expect(LimitedOfferKind.comeback.window, const Duration(hours: 48));
    expect(LimitedOfferKind.nudge.window, const Duration(hours: 24));
  });

  testWidgets(
    'live Apple catalog returns all configured subscription products',
    (tester) async {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } on FirebaseException catch (error) {
        if (error.code != 'duplicate-app') rethrow;
      }
      await RevenueCatService.initialize();
      expect(RevenueCatService.isConfigured, isTrue);

      const productIds = {
        'com.wallrio.ios.monthly_28',
        AppleOfferIds.regularQuarterly,
        AppleOfferIds.regularYearly,
        ...AppleOfferIds.all,
      };
      final service = IOSPremiumService();
      addTearDown(service.dispose);
      await service
          .getUserProducts(productIds)
          .timeout(const Duration(seconds: 45));

      binding.reportData = {
        'products': [
          for (final product in service.products)
            {
              'id': product.id,
              'price': product.price,
              'currency': product.currencyCode,
              'introductoryOffer': service
                  .introductoryOffer(product.id)
                  ?.description,
            },
        ],
      };
      debugPrint('APPLE_OFFER_REPORT ${jsonEncode(binding.reportData)}');
      expect(
        service.products.map((product) => product.id).toSet(),
        containsAll(productIds),
        reason: 'Missing Apple products prevent end-to-end offer verification.',
      );
      for (final product in service.products) {
        expect(product.rawPrice, greaterThan(0));
      }
      for (final kind in LimitedOfferKind.values) {
        final offer = service.products.singleWhere(
          (product) => product.id == kind.offerProductId,
        );
        final regular = service.products.singleWhere(
          (product) => product.id == kind.regularProductId,
        );
        expect(offer.currencyCode, regular.currencyCode);
        expect(
          offer.rawPrice,
          lessThan(regular.rawPrice),
          reason: '${kind.name} must cost less than the regular plan.',
        );
      }

      final subscription = SubscriptionProvider();
      addTearDown(subscription.dispose);
      await subscription.getUserProducts();
      await subscription.checkPastPurchases();
      final hasIntro = subscription.products.any(
        (product) => subscription.appleIntroductoryOffer(product) != null,
      );
      if (const bool.fromEnvironment('WALLRIO_EXPECT_APPLE_INTRO')) {
        expect(hasIntro, isTrue);
      }
      if (hasIntro) {
        expect(subscription.dropoffActive, isFalse);
        expect(subscription.activeOfferKind, isNull);
        expect(subscription.shouldShowDropoff, isFalse);
        expect(subscription.nextUnpromptedOffer, isNull);
        for (final kind in LimitedOfferKind.values) {
          expect(subscription.passOfferFor(kind), isNull);
        }
        expect(
          subscription.products.any(
            (product) => AppleOfferIds.all.contains(product.id),
          ),
          isFalse,
        );
      }
      UserProfile.setPlusMemberInfo(true);
      addTearDown(() => UserProfile.setPlusMemberInfo(false));
      expect(subscription.shouldShowDropoff, isFalse);
      expect(subscription.nextUnpromptedOffer, isNull);
      for (final kind in LimitedOfferKind.values) {
        expect(subscription.passOfferFor(kind), isNull);
      }
    },
    skip: !const bool.fromEnvironment('WALLRIO_LIVE_APPLE_CATALOG'),
  );
}
