import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallrio/services/premium/limited_offers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('offer windows cannot overlap, race, or restart', () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.utc(2026, 12, 2);

    await Future.wait([
      for (final kind in LimitedOfferKind.values)
        LimitedOffers.start(kind, now: now),
    ]);
    expect(LimitedOffers.activeKind(now: now), LimitedOfferKind.exit);
    expect(LimitedOffers.wasShown(LimitedOfferKind.comeback), isFalse);
    expect(LimitedOffers.wasShown(LimitedOfferKind.nudge), isFalse);

    await LimitedOffers.start(LimitedOfferKind.comeback, now: now);
    expect(LimitedOffers.wasShown(LimitedOfferKind.comeback), isFalse);

    final later = now.add(const Duration(hours: 3));
    await LimitedOffers.start(LimitedOfferKind.comeback, now: later);
    await LimitedOffers.start(LimitedOfferKind.nudge, now: later);
    expect(LimitedOffers.activeKind(now: later), LimitedOfferKind.comeback);
    expect(LimitedOffers.wasShown(LimitedOfferKind.nudge), isFalse);

    await LimitedOffers.start(
      LimitedOfferKind.comeback,
      now: later.add(const Duration(hours: 1)),
    );
    expect(
      LimitedOffers.startedAt(
        LimitedOfferKind.comeback,
      )?.millisecondsSinceEpoch,
      later.millisecondsSinceEpoch,
    );

    final afterComeback = later.add(const Duration(hours: 49));
    await LimitedOffers.start(LimitedOfferKind.nudge, now: afterComeback);
    expect(
      LimitedOffers.activeKind(now: afterComeback),
      LimitedOfferKind.nudge,
    );
    expect(
      LimitedOfferKind.values.where(
        (kind) => LimitedOffers.isActive(kind, now: afterComeback),
      ),
      hasLength(1),
    );
  });
}
