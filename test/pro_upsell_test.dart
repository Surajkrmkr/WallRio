import 'package:flutter_test/flutter_test.dart';
import 'package:wallrio/services/premium/pro_upsell.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  bool show({
    bool isPro = false,
    String? firstDay = '2026-12-01',
    String? shownDay,
    int ignored = 0,
    DateTime? lastOfferAt,
    int? applies = 2,
  }) => ProUpsell.shouldShow(
    isPro: isPro,
    today: '2026-12-10',
    firstDay: firstDay,
    shownDay: shownDay,
    ignored: ignored,
    lastOfferAt: lastOfferAt,
    now: now,
    applies: applies,
  );

  test('shows from the second apply, and after a rewarded ad', () {
    expect(show(), isTrue);
    expect(show(applies: 1), isFalse);
    expect(show(applies: null), isTrue);
  });

  test('respects Pro, first day, daily cap, ignores and offers', () {
    expect(show(isPro: true), isFalse);
    expect(show(firstDay: '2026-12-10'), isFalse);
    expect(show(firstDay: null), isFalse);
    expect(show(shownDay: '2026-12-10'), isFalse);
    expect(show(ignored: 2), isFalse);
    expect(show(lastOfferAt: now.subtract(const Duration(hours: 3))), isFalse);
    expect(show(lastOfferAt: now.subtract(const Duration(days: 2))), isTrue);
  });
}
