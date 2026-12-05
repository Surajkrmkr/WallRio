import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:wallrio/services/firebase/export.dart';
import 'package:wallrio/services/packages/export.dart';

/// Colours pulled from a wallpaper, ready to hand to KeyLoom.
class KeyloomPalette {
  final List<Color> colors; // 1..4, most dominant first
  final bool isDark;
  const KeyloomPalette(this.colors, this.isDark);

  static String hex(Color c) {
    final v = c.toARGB32() & 0xFFFFFF;
    return v.toRadixString(16).padLeft(6, '0');
  }

  String get colorParam => colors.map(hex).join(',');
}

/// Ecosystem Phase 1 (W1-W3): offers a matching KeyLoom keyboard after a
/// wallpaper is applied. Android only, at most once a day, never blocking.
/// Only colours, mode and the wallpaper id leave the app - no images or text.
class KeyloomHandoff {
  static const keyloomPackage = 'com.keyloom.keyboard';
  static const _kLastShown = 'keyloom_prompt_last_shown';
  static const _kDismissals = 'keyloom_prompt_dismissals';
  static const _kPausedUntil = 'keyloom_prompt_paused_until';
  static const maxDismissals = 3;
  static const pauseDays = 30;

  static bool get supported => Platform.isAndroid;

  /// Pure: whether the prompt may show given stored state.
  static bool canShow(
      {required DateTime now,
      DateTime? lastShown,
      DateTime? pausedUntil}) {
    if (pausedUntil != null && now.isBefore(pausedUntil)) return false;
    if (lastShown != null &&
        now.difference(lastShown) < const Duration(hours: 24)) {
      return false;
    }
    return true;
  }

  /// W3: dominant colours + light/dark. Small decode keeps it off the ANR path.
  static Future<KeyloomPalette?> extractPalette(String url) async {
    try {
      final gen = await PaletteGenerator.fromImageProvider(
        ResizeImage(
          CachedNetworkImageProvider(url,
              cacheManager: WallCacheManager.instance),
          width: 120,
        ),
        maximumColorCount: 12,
      );
      return paletteFrom(gen.paletteColors
          .map((p) => (p.color, p.population))
          .toList(growable: false));
    } catch (e) {
      logger.w('KeyLoom palette extraction failed: $e');
      return null;
    }
  }

  /// Pure: picks up to 4 distinct colours by population and decides dark/light
  /// from the population-weighted luminance.
  static KeyloomPalette? paletteFrom(List<(Color, int)> swatches) {
    if (swatches.isEmpty) return null;
    final sorted = [...swatches]..sort((a, b) => b.$2.compareTo(a.$2));
    final picked = <Color>[];
    for (final s in sorted) {
      final distinct = picked.every((p) => _distance(p, s.$1) > 0.12);
      if (distinct) picked.add(s.$1);
      if (picked.length == 4) break;
    }
    var total = 0, weighted = 0.0;
    for (final s in sorted) {
      total += s.$2;
      weighted += s.$1.computeLuminance() * s.$2;
    }
    final lum = total == 0 ? picked.first.computeLuminance() : weighted / total;
    return KeyloomPalette(picked, lum < 0.4);
  }

  static double _distance(Color a, Color b) {
    final dr = a.r - b.r, dg = a.g - b.g, db = a.b - b.b;
    return (dr * dr + dg * dg + db * db) / 3;
  }

  static Uri matchLink(KeyloomPalette p, {int? wallId}) =>
      Uri.parse('keyloom://match?c=${p.colorParam}'
          '&m=${p.isDark ? 'dark' : 'light'}'
          '${wallId != null ? '&w=$wallId' : ''}&src=wallrio');

  static Uri playLink({required String surface, int? wallId}) => Uri.parse(
      'market://details?id=$keyloomPackage&referrer=${Uri.encodeComponent('utm_source=wallrio&utm_medium=$surface'
              '&utm_campaign=${wallId ?? 'none'}')}');

  /// Decides whether to prompt and, if so, shows [show]. Never throws.
  /// Returns true if the prompt was put on screen.
  static Future<bool> maybePrompt({
    required String url,
    required int? wallId,
    required String surface,
    required Future<void> Function(KeyloomPalette palette) show,
  }) async {
    if (!supported) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = DateTime.tryParse(prefs.getString(_kLastShown) ?? '');
      final paused = DateTime.tryParse(prefs.getString(_kPausedUntil) ?? '');
      if (!canShow(now: DateTime.now(), lastShown: last, pausedUntil: paused)) {
        return false;
      }
      final palette = await extractPalette(url);
      if (palette == null) return false;
      await prefs.setString(_kLastShown, DateTime.now().toIso8601String());
      FirebaseAnalytics.instance.logEvent(
          name: 'eco_prompt_shown',
          parameters: {'source': 'wallrio', 'surface': surface});
      await show(palette);
      return true;
    } catch (e) {
      logger.w('KeyLoom prompt skipped: $e');
    }
    return false;
  }

  static Future<void> recordDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    final n = (prefs.getInt(_kDismissals) ?? 0) + 1;
    if (n >= maxDismissals) {
      await prefs.setInt(_kDismissals, 0);
      await prefs.setString(_kPausedUntil,
          DateTime.now().add(const Duration(days: pauseDays)).toIso8601String());
    } else {
      await prefs.setInt(_kDismissals, n);
    }
  }

  /// W2: open KeyLoom with the palette if it handles the link, otherwise Play.
  /// Returns what happened for analytics.
  static Future<String> handOff(KeyloomPalette p,
      {required String surface, int? wallId}) async {
    FirebaseAnalytics.instance.logEvent(
        name: 'eco_prompt_tapped',
        parameters: {'source': 'wallrio', 'surface': surface});
    String target;
    try {
      if (await launchUrl(matchLink(p, wallId: wallId),
          mode: LaunchMode.externalApplication)) {
        target = 'app';
      } else {
        target = await _openPlay(surface, wallId);
      }
    } catch (_) {
      target = await _openPlay(surface, wallId);
    }
    FirebaseAnalytics.instance.logEvent(name: 'eco_handoff_out', parameters: {
      'source': 'wallrio',
      'surface': surface,
      'target': target,
      'wallpaper_id': ?wallId,
    });
    return target;
  }

  static Future<String> _openPlay(String surface, int? wallId) async {
    try {
      if (await launchUrl(playLink(surface: surface, wallId: wallId),
          mode: LaunchMode.externalApplication)) {
        return 'play';
      }
    } catch (_) {}
    await launchUrl(
        Uri.parse('https://play.google.com/store/apps/details?id=$keyloomPackage'
            '&referrer=${Uri.encodeComponent('utm_source=wallrio&utm_medium=$surface')}'),
        mode: LaunchMode.externalApplication);
    return 'web';
  }
}
