import 'dart:io';

import 'package:in_app_purchase/in_app_purchase.dart' show ProductDetails;
import 'package:wallrio/model/wall_rio_model.dart';
import 'package:wallrio/services/premium/pass_access.dart';

/// Placement and content rules for the Pro cards shown inside wallpaper lists.
class ProCards {
  ProCards._();

  static const String marker = 'PRO_CARD';

  /// Roughly one card for this many wallpapers.
  static const int every = 20;

  static bool get isAndroid => Platform.isAndroid;

  /// Puts a [marker] into [feed] after about every [every] wallpapers. [feed]
  /// holds wallpaper rows (lists) and ad markers (strings). A card never sits
  /// next to an ad and never ends the list.
  static List<dynamic> insert(List<dynamic> feed, {required bool isPro}) {
    if (isPro) return feed;
    final out = <dynamic>[];
    var seen = 0;
    for (var i = 0; i < feed.length; i++) {
      final item = feed[i];
      out.add(item);
      if (item is! List) continue;
      seen += item.length;
      if (seen < every || i + 1 >= feed.length) continue;
      // Wait for a row that is followed by another row, not by an ad.
      if (feed[i + 1] is! List) continue;
      out.add(marker);
      seen = 0;
    }
    return out;
  }

  /// Three Pro wallpapers to show locked on the card (empty if there are not
  /// three with a thumbnail).
  static List<Walls> preview(List<Walls?> walls) {
    final found = <Walls>[];
    for (final w in walls) {
      if (w == null || !w.isPremium || w.thumbnail.isEmpty) continue;
      found.add(w);
      if (found.length == 3) return found;
    }
    return const [];
  }

  /// The store's price for the cheapest regular pass, or null.
  static String? startingPrice(List<ProductDetails> products) {
    ProductDetails? cheapest;
    for (final p in products) {
      if (!PassAccess.offeredIds.contains(p.id) || p.rawPrice <= 0) continue;
      if (cheapest == null || p.rawPrice < cheapest.rawPrice) cheapest = p;
    }
    return cheapest?.price;
  }
}
