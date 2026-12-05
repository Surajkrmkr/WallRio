import 'package:flutter_test/flutter_test.dart';
import 'package:wallrio/services/premium/pro_cards.dart';

List<dynamic> row() => [1, 2, 3];

void main() {
  test('Pro members get no cards', () {
    final feed = List<dynamic>.generate(20, (_) => row());
    expect(ProCards.insert(feed, isPro: true), same(feed));
  });

  test('a card follows about every 20 wallpapers', () {
    final out = ProCards.insert(
      List<dynamic>.generate(21, (_) => row()),
      isPro: false,
    );
    expect(out.where((e) => e == ProCards.marker).length, 2);
    expect(out.indexOf(ProCards.marker), 7);
  });

  test('never next to an ad, never last', () {
    final feed = <dynamic>[];
    for (var i = 0; i < 30; i++) {
      feed.add(row());
      if ((i + 1) % 3 == 0 && i < 29) feed.add('AD');
    }
    final out = ProCards.insert(feed, isPro: false);
    expect(out, contains(ProCards.marker));
    for (var i = 0; i < out.length; i++) {
      if (out[i] != ProCards.marker) continue;
      expect(out[i - 1], isA<List>());
      expect(out[i + 1], isA<List>());
    }
    expect(out.last, isNot(ProCards.marker));
  });

  test('a short list has none', () {
    final out = ProCards.insert(
      List<dynamic>.generate(5, (_) => row()),
      isPro: false,
    );
    expect(out, isNot(contains(ProCards.marker)));
  });
}
