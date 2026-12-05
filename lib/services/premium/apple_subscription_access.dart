class AppleSubscriptionAccess {
  static const lifetimeProductId = 'com.wallrio.ios.lifetime_pro';
  static const subscriptionProductIds = {
    'com.wallrio.ios.monthly_28',
    'com.wallrio.ios.quaterly_84',
    'com.wallrio.ios.yearly_365',
    'com.wallrio.ios.yearly_365_dropoff',
    'com.wallrio.ios.quaterly_84_nudge',
  };

  static bool allowsPro({
    required String productId,
    required bool isActive,
    required String? expirationDate,
  }) {
    if (!isActive) return false;
    if (expirationDate == null) return productId == lifetimeProductId;
    return (productId == lifetimeProductId ||
            subscriptionProductIds.contains(productId)) &&
        DateTime.tryParse(expirationDate) != null;
  }

  static bool hasCollectionAccess(String productId) => const {
    lifetimeProductId,
    'com.wallrio.ios.yearly_365',
    'com.wallrio.ios.yearly_365_dropoff',
  }.contains(productId);
}
