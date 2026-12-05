import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as revenuecat;
import 'package:wallrio/services/premium/apple_introductory_offer.dart';

void main() {
  const eligible =
      revenuecat.IntroEligibilityStatus.introEligibilityStatusEligible;
  const yearly = revenuecat.IntroductoryPrice(
    299,
    'INR 299.00',
    'P1Y',
    1,
    revenuecat.PeriodUnit.year,
    1,
  );

  test('eligible first-year discount uses localized price and duration', () {
    final offer = AppleIntroductoryOffer.eligible(yearly, eligible)!;
    expect(offer.isFreeTrial, isFalse);
    expect(offer.description, 'INR 299.00 for the first year');
  });

  test('only confirmed eligible subscribers see introductory offers', () {
    for (final eligibility in revenuecat.IntroEligibilityStatus.values) {
      if (eligibility == eligible) continue;
      expect(AppleIntroductoryOffer.eligible(yearly, eligibility), isNull);
    }
    expect(AppleIntroductoryOffer.eligible(yearly, null), isNull);
    expect(AppleIntroductoryOffer.eligible(null, eligible), isNull);
  });

  test('free trial messaging is preserved', () {
    const trial = revenuecat.IntroductoryPrice(
      0,
      'Free',
      'P3D',
      1,
      revenuecat.PeriodUnit.day,
      3,
    );
    final offer = AppleIntroductoryOffer.eligible(trial, eligible)!;
    expect(offer.isFreeTrial, isTrue);
    expect(offer.description, '3-day free trial');
  });

  test('repeated payments are not presented as one total payment', () {
    const monthly = revenuecat.IntroductoryPrice(
      0.99,
      r'$0.99',
      'P1M',
      3,
      revenuecat.PeriodUnit.month,
      1,
    );
    expect(
      AppleIntroductoryOffer.eligible(monthly, eligible)!.description,
      r'$0.99 every month for the first 3 months',
    );
  });

  test('invalid introductory periods are not advertised', () {
    for (final price in [
      const revenuecat.IntroductoryPrice(
        1,
        r'$1',
        'P1Y',
        0,
        revenuecat.PeriodUnit.year,
        1,
      ),
      const revenuecat.IntroductoryPrice(
        1,
        r'$1',
        'P1Y',
        1,
        revenuecat.PeriodUnit.unknown,
        1,
      ),
    ]) {
      expect(AppleIntroductoryOffer.eligible(price, eligible), isNull);
    }
  });
}
