import 'package:purchases_flutter/purchases_flutter.dart' as revenuecat;

class AppleIntroductoryOffer {
  AppleIntroductoryOffer._(this.price);

  final revenuecat.IntroductoryPrice price;

  static AppleIntroductoryOffer? eligible(
    revenuecat.IntroductoryPrice? price,
    revenuecat.IntroEligibilityStatus? eligibility,
  ) {
    if (eligibility !=
            revenuecat.IntroEligibilityStatus.introEligibilityStatusEligible ||
        price == null ||
        !price.price.isFinite ||
        price.price < 0 ||
        price.cycles < 1 ||
        price.periodNumberOfUnits < 1 ||
        price.periodUnit == revenuecat.PeriodUnit.unknown ||
        (price.price > 0 && price.priceString.trim().isEmpty)) {
      return null;
    }
    return AppleIntroductoryOffer._(price);
  }

  bool get isFreeTrial => price.price == 0;

  String get _unit => switch (price.periodUnit) {
    revenuecat.PeriodUnit.day => 'day',
    revenuecat.PeriodUnit.week => 'week',
    revenuecat.PeriodUnit.month => 'month',
    revenuecat.PeriodUnit.year => 'year',
    revenuecat.PeriodUnit.unknown => throw StateError('Unknown offer period'),
  };

  String _duration(int count) => count == 1 ? _unit : '$count ${_unit}s';

  String get description {
    final totalUnits = price.periodNumberOfUnits * price.cycles;
    if (isFreeTrial) return '$totalUnits-$_unit free trial';
    final duration = _duration(totalUnits);
    if (price.cycles == 1) {
      return '${price.priceString} for the first $duration';
    }
    return '${price.priceString} every '
        '${_duration(price.periodNumberOfUnits)} for the first $duration';
  }
}
