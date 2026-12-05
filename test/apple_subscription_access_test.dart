import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallrio/model/user_profile_model.dart';
import 'package:wallrio/services/premium/ios_premium_service.dart';
import 'package:wallrio/services/premium/apple_subscription_access.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    UserProfile.setPlusMemberInfo(false);
  });

  for (final lifetime in [false, true]) {
    test(
      'unverified cached access cannot grant Pro (lifetime=$lifetime)',
      () async {
        SharedPreferences.setMockInitialValues({
          IOSPremiumService.keyPlusMember: true,
          IOSPremiumService.keyLifetimeMember: lifetime,
          IOSPremiumService.keyExpiryDate: DateTime.now()
              .add(const Duration(days: 365))
              .toIso8601String(),
          'user_has_collection_access': true,
        });
        UserProfile.setPlusMemberInfo(true, hasCollectionAccess: true);
        final service = IOSPremiumService();
        addTearDown(service.dispose);

        await service.checkPastPurchases();

        expect(UserProfile.plusMember, isFalse);
        expect(UserProfile.hasCollectionAccess, isFalse);
        expect(service.subscriptionDaysLeft, isEmpty);
        expect(service.hasVerifiedCustomerInfo, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(IOSPremiumService.keyPlusMember), isFalse);
        expect(prefs.getBool(IOSPremiumService.keyLifetimeMember), isFalse);
      },
    );
  }

  test('collection-wide access requires Pro even if its flag is true', () {
    UserProfile.setPlusMemberInfo(false, hasCollectionAccess: true);
    expect(UserProfile.hasCollectionAccess, isFalse);
    UserProfile.setPlusMemberInfo(true, hasCollectionAccess: true);
    expect(UserProfile.hasCollectionAccess, isTrue);
  });

  test('only known active Apple products can grant Pro', () {
    for (final productId in AppleSubscriptionAccess.subscriptionProductIds) {
      expect(
        AppleSubscriptionAccess.allowsPro(
          productId: productId,
          isActive: true,
          expirationDate: '2027-01-01T00:00:00Z',
        ),
        isTrue,
      );
      for (final expiration in [null, 'invalid']) {
        expect(
          AppleSubscriptionAccess.allowsPro(
            productId: productId,
            isActive: true,
            expirationDate: expiration,
          ),
          isFalse,
        );
      }
      expect(
        AppleSubscriptionAccess.allowsPro(
          productId: productId,
          isActive: false,
          expirationDate: '2027-01-01T00:00:00Z',
        ),
        isFalse,
      );
    }
    expect(
      AppleSubscriptionAccess.allowsPro(
        productId: 'com.wallrio.collection.yearly',
        isActive: true,
        expirationDate: '2027-01-01T00:00:00Z',
      ),
      isFalse,
    );
  });

  test('only the lifetime SKU can grant permanent access', () {
    expect(
      AppleSubscriptionAccess.allowsPro(
        productId: AppleSubscriptionAccess.lifetimeProductId,
        isActive: true,
        expirationDate: null,
      ),
      isTrue,
    );
    expect(
      AppleSubscriptionAccess.allowsPro(
        productId: AppleSubscriptionAccess.lifetimeProductId,
        isActive: false,
        expirationDate: null,
      ),
      isFalse,
    );
  });

  test('collection-wide access is limited to yearly and lifetime products', () {
    for (final productId in AppleSubscriptionAccess.subscriptionProductIds) {
      expect(
        AppleSubscriptionAccess.hasCollectionAccess(productId),
        productId == 'com.wallrio.ios.yearly_365' ||
            productId == 'com.wallrio.ios.yearly_365_dropoff',
      );
    }
    expect(
      AppleSubscriptionAccess.hasCollectionAccess(
        AppleSubscriptionAccess.lifetimeProductId,
      ),
      isTrue,
    );
    expect(
      AppleSubscriptionAccess.hasCollectionAccess('fake_yearly_lifetime'),
      isFalse,
    );
  });

  test(
    'store-confirmed billing grace is not rejected by local expiry alone',
    () {
      expect(
        AppleSubscriptionAccess.allowsPro(
          productId: 'com.wallrio.ios.yearly_365',
          isActive: true,
          expirationDate: '2020-01-01T00:00:00Z',
        ),
        isTrue,
      );
    },
  );
}
