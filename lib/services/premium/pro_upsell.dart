import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallrio/model/user_profile_model.dart';
import 'package:wallrio/services/premium/limited_offers.dart';
import 'package:wallrio/services/purchase_analytics.dart';
import 'package:wallrio/ui/onboarding/screens/onboarding_screen4.dart';
import 'package:wallrio/ui/widgets/toast_widget.dart';

/// Small, non-blocking "get Pro" prompts at moments of intent: after a
/// wallpaper is applied and after a rewarded ad. At most one a day, never on
/// the first day, never within a day of an offer, and not again once the user
/// has ignored it twice.
class ProUpsell {
  ProUpsell._();

  static const String sourceApply = 'after_apply';
  static const String sourceRewarded = 'after_rewarded';
  static const int maxIgnored = 2;

  static const String _kFirstDay = 'upsell_first_day';
  static const String _kApplies = 'upsell_applies';
  static const String _kShownDay = 'upsell_shown_day';
  static const String _kIgnored = 'upsell_ignored';

  static const String _kPendingAt = 'upsell_apply_pending_at';

  static const String _kRewardedAt = 'upsell_rewarded_at';

  /// Setting a wallpaper can make Android rebuild the app's screen, so the
  /// prompt waits for that to finish.
  static const Duration settle = Duration(seconds: 4);

  static String _day(DateTime t) => t.toIso8601String().substring(0, 10);

  /// The pure rule. [applies] is only passed for the after-apply prompt.
  static bool shouldShow({
    required bool isPro,
    required String today,
    required String? firstDay,
    required String? shownDay,
    required int ignored,
    required DateTime? lastOfferAt,
    required DateTime now,
    int? applies,
  }) {
    if (isPro || ignored >= maxIgnored) return false;
    if (firstDay == null || firstDay == today || shownDay == today) return false;
    if (applies != null && applies < 2) return false;
    return lastOfferAt == null ||
        now.difference(lastOfferAt) >= LimitedOffers.cooldown;
  }

  /// Records the first day the app ran, so nothing is shown on it.
  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_kFirstDay) == null) {
      await prefs.setString(_kFirstDay, _day(DateTime.now()));
    }
  }

  static Future<void> afterApply() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kApplies, (prefs.getInt(_kApplies) ?? 0) + 1);
    await prefs.setInt(_kPendingAt, DateTime.now().millisecondsSinceEpoch);
    await showPendingApply();
  }

  /// Shows the after-apply prompt still owed from the last two minutes. Also
  /// called when the home screen opens, in case the apply restarted it. If the
  /// wallpaper was unlocked with an ad, the ad message is shown instead.
  static Future<void> showPendingApply() async {
    await Future<void>.delayed(settle);
    final prefs = await SharedPreferences.getInstance();
    final at = prefs.getInt(_kPendingAt);
    if (at == null) return;
    await prefs.remove(_kPendingAt);
    if (DateTime.now().millisecondsSinceEpoch - at > 120000) return;
    if (await _takeRewarded(prefs)) return _showRewarded();
    await _maybeShow(
      sourceApply,
      'Love it? Unlock every Pro wallpaper.',
      applies: prefs.getInt(_kApplies) ?? 0,
    );
  }

  /// Remembers that an ad was watched. Nothing is shown yet: the unlocked
  /// wallpaper's dialog opens next and would cover it.
  static Future<void> afterRewarded() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kRewardedAt, DateTime.now().millisecondsSinceEpoch);
  }

  /// A download finished: show the ad message if one is owed.
  static Future<void> afterDownload() async {
    await Future<void>.delayed(settle);
    final prefs = await SharedPreferences.getInstance();
    if (await _takeRewarded(prefs)) await _showRewarded();
  }

  /// Whether an ad was watched in the last ten minutes; clears the note.
  static Future<bool> _takeRewarded(SharedPreferences prefs) async {
    final at = prefs.getInt(_kRewardedAt);
    if (at == null) return false;
    await prefs.remove(_kRewardedAt);
    return DateTime.now().millisecondsSinceEpoch - at <= 600000;
  }

  static Future<void> _showRewarded() =>
      _maybeShow(sourceRewarded, 'Skip the ads for good with Pro.');

  static Future<void> _maybeShow(
    String source,
    String message, {
    int? applies,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await LimitedOffers.load();
      final now = DateTime.now();
      if (!shouldShow(
        isPro: UserProfile.plusMember,
        today: _day(now),
        firstDay: prefs.getString(_kFirstDay),
        shownDay: prefs.getString(_kShownDay),
        ignored: prefs.getInt(_kIgnored) ?? 0,
        lastOfferAt: LimitedOffers.lastOfferAt,
        now: now,
        applies: applies,
      )) {
        return;
      }
      final context = ToastWidget.navigatorKey.currentState?.overlay?.context;
      if (context == null || !context.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      await prefs.setString(_kShownDay, _day(now));
      PurchaseAnalytics.log('upsell_shown', {'entry_point': source});
      var tapped = false;
      final bar = messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          // Dark card with a gold edge, held above the bottom action bar.
          backgroundColor: const Color(0xF21A1C23),
          closeIconColor: Colors.white70,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0x80FFD54F)),
          ),
          duration: const Duration(seconds: 6),
          showCloseIcon: true,
          content: Row(
            children: [
              const Text('💎  ', style: TextStyle(fontSize: 18)),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD54F),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  tapped = true;
                  messenger.hideCurrentSnackBar();
                  PurchaseAnalytics.log('upsell_tap', {'entry_point': source});
                  ToastWidget.navigatorKey.currentState?.push(
                    MaterialPageRoute(
                      builder: (page) => OnboardingScreen4(
                        source: source,
                        onComplete: () => Navigator.pop(page),
                      ),
                    ),
                  );
                },
                child: const Text('See Pro'),
              ),
            ],
          ),
        ),
      );
      await bar.closed;
      if (!tapped) {
        await prefs.setInt(_kIgnored, (prefs.getInt(_kIgnored) ?? 0) + 1);
      }
    } catch (_) {
      // A prompt must never break the action that led to it.
    }
  }
}
