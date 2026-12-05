import 'dart:io';
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wallrio/model/export.dart';
import 'package:wallrio/provider/export.dart';
import 'package:wallrio/services/export.dart';
import 'package:wallrio/services/packages/export.dart';
import 'package:wallrio/ui/oauth/login_page.dart';
import 'package:wallrio/ui/onboarding/export.dart';
import 'package:wallrio/ui/views/auto_wallpaper_settings_page.dart';
import 'package:wallrio/ui/views/home_widgets_sheet.dart';
import 'package:wallrio/ui/views/personalization_hub_page.dart';
import 'package:wallrio/ui/views/rewards_hub_page.dart';
import 'package:wallrio/ui/views/theme_appearance_page.dart';
import 'package:wallrio/ui/views/macos/macos_wallpaper_access.dart';
import 'package:wallrio/ui/widgets/export.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hasSub = Provider.of<SubscriptionProvider>(context)
        .subscriptionDaysLeft
        .isNotEmpty;

    final sections = [
      _topBanners(context),
      if (!hasSub && !Platform.isMacOS)
        const Padding(
          padding: EdgeInsets.only(bottom: 20),
          child: StreakCalendarWidget(),
        ),
      if (Platform.isMacOS)
        _sectionCard(
          context,
          label: 'Display',
          children: [_darkModeTile(context)],
        )
      else
        _personalizationSection(context, hasSub),
      if (!hasSub && !Platform.isMacOS)
        _sectionCard(
          context,
          label: 'Rewards',
          children: [
            _tile(context,
                icon: Icons.diamond_rounded,
                title: 'Rewards Hub',
                subtitle: 'Earn diamonds & track progress',
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const RewardsHubPage()))),
          ],
        ),
      _sectionCard(
        context,
        label: 'Advanced',
        children: [
          if (Platform.isAndroid)
            _tile(context,
                icon: Icons.auto_mode_rounded,
                title: 'Auto Wallpaper',
                subtitle: 'Automatically change your wallpaper',
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const AutoWallpaperSettingsPage()))),
          _tile(context,
              icon: Icons.cleaning_services_rounded,
              title: 'Clear Cache',
              subtitle: 'Remove locally cached data',
              onTap: () => showDialog(
                  context: context, builder: (_) => const ClearCacheWidget())),
        ],
      ),
      _sectionCard(
        context,
        label: 'Social',
        children: [
          _tile(context,
              icon: Icons.star_rounded,
              title: 'Rate WallRio',
              subtitle: Platform.isIOS
                  ? 'Help us improve WallRio'
                  : 'Rate us on Google Play', onTap: () {
            showDialog(
              context: context,
              builder: (dialogContext) => RateUsDialog(
                onRateNow: () {
                  Navigator.pop(dialogContext);
                  if (!Platform.isIOS && !hasSub) {
                    Provider.of<ProgressionProvider>(context, listen: false)
                        .trackAction(ActionType.rateApp);
                  }
                  launch(Platform.isAndroid
                      ? 'https://play.google.com/store/apps/details?id=com.shadowteam.wallrio'
                      : 'https://apps.apple.com/app/wallrio/id6789848688');
                },
                onDismiss: () => Navigator.pop(dialogContext),
              ),
            );
          }),
          _tile(context,
              icon: Icons.share_rounded,
              title: 'Share WallRio',
              subtitle: 'Share app with friends', onTap: () {
            if (!hasSub) {
              Provider.of<ProgressionProvider>(context, listen: false)
                  .trackAction(ActionType.shareApp);
            }
            // ignore: deprecated_member_use
            Share.share(
                'Check out WallRio for amazing 4K & Live wallpapers! https://play.google.com/store/apps/dev?id=5668598285863173548');
          }),
          _tile(context,
              icon: Icons.apps_rounded,
              title: 'More Apps',
              subtitle: 'Check out our other apps',
              onTap: () => launch(
                  'https://play.google.com/store/apps/dev?id=5668598285863173548')),
          _socialRow(context),
        ],
      ),
      _sectionCard(
        context,
        label: 'Support & Legal',
        children: [
          if (Platform.isIOS)
            _tile(context,
                icon: Icons.restore_rounded,
                title: 'Restore Purchases',
                subtitle: 'Restore previous in-app purchases',
                onTap: () =>
                    Provider.of<SubscriptionProvider>(context, listen: false)
                        .restorePurchases()),
          _tile(context,
              icon: Icons.help_outline_rounded,
              title: 'Support',
              subtitle: 'Get help and support',
              onTap: () =>
                  launch('https://piyushkpv.github.io/wallrio-support/')),
          _tile(context,
              icon: Icons.privacy_tip_rounded,
              title: 'Privacy Policy',
              subtitle: 'Read our privacy policy',
              onTap: () => launch(
                  'https://doc-hosting.flycricket.io/wallrio-privacy-policy/74e93607-af2a-42e8-b23c-ae459cee92b3/privacy')),
          AnimatedBuilder(
            animation: ConsentManager.instance,
            builder: (context, _) {
              if (!ConsentManager.instance.isPrivacyOptionsRequired) {
                return const SizedBox.shrink();
              }
              return _tile(
                context,
                icon: Icons.security_rounded,
                title: 'Privacy & Ad Consent',
                subtitle: 'Manage your advertising consent choices',
                onTap: () =>
                    ConsentManager.instance.showPrivacyOptionsForm(context),
              );
            },
          ),
        ],
      ),
      if (kDebugMode)
        _sectionCard(
          context,
          label: 'Debug Tools (Temporary)',
          children: [
            _tile(context,
                icon: Icons.bug_report_rounded,
                title: 'Clear Purchase Prefs',
                subtitle:
                    'Reset local purchase & collection state in SharedPreferences',
                onTap: () async {
              final subProvider =
                  Provider.of<SubscriptionProvider>(context, listen: false);
              final progProvider =
                  Provider.of<ProgressionProvider>(context, listen: false);
              await subProvider.clearPurchaseSharedPreferences();
              await progProvider.clearUnlockedCollections();
              ToastWidget.showToast(
                  'Debug: Cleared purchase & collection SharedPreferences');
            }),
            _tile(context,
                icon: Icons.restart_alt_rounded,
                title: 'Clear Onboarding Prefs',
                subtitle:
                    'Reset onboarding completion state in SharedPreferences',
                onTap: () async {
              final onboardingProvider =
                  Provider.of<OnboardingProvider>(context, listen: false);
              await onboardingProvider.clearOnboardingState();
              ToastWidget.showToast(
                  'Debug: Cleared onboarding SharedPreferences');
            }),
            _tile(context,
                icon: Icons.refresh_rounded,
                title: 'Reset UMP Consent (EEA Test)',
                subtitle:
                    'Reset UMP consent status and re-gather with EEA geography',
                onTap: () async {
              await ConsentInformation.instance.reset();
              await ConsentManager.instance.gatherConsent(debugEea: true);
              ToastWidget.showToast(
                  'Debug: Reset UMP consent & requested with EEA geography');
            }),
          ],
        ),
      _bottomAccountActions(context),
      _appInfoSection(context),
    ];

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            const SliverAppBarWidget(
                showLogo: false,
                showSearchBtn: false,
                centeredTitle: true,
                showBackBtn: true,
                text: 'Settings'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: ResponsiveHelper.getMaxContentWidth(context),
                    ),
                    child: Column(
                      children: sections,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Top Banners (Guest Sign-In + Plus Banner) ────────────────

  Widget _topBanners(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!authProvider.isLoggedIn)
              _guestSignInBanner(context)
            else
              _userAccountSection(context, authProvider),
            _plusBanner(context),
          ],
        );
      },
    );
  }

  // ─── Guest Sign-In Banner ─────────────────────────────────────

  Widget _guestSignInBanner(BuildContext context) {
    return _sectionCard(
      context,
      label: 'Account',
      children: [
        ListTile(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LoginPage()),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: _tileIcon(context, Icons.person_outline_rounded),
          title: Text('Signed in as Guest',
              style: Theme.of(context).textTheme.titleMedium),
          subtitle: Text('Tap to sign in & sync your data',
              style: Theme.of(context).textTheme.labelSmall),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: context.appColors.accent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'SIGN IN',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 0.3,
              ),
            ),
          ),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ],
    );
  }

  // ─── Signed In User Account Section ────────────────────────────

  Widget _userAccountSection(BuildContext context, AuthProvider authProvider) {
    return _sectionCard(
      context,
      label: 'Account',
      children: [
        ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: PremiumAvatar(
            imageUrl: authProvider.photoUrl,
            radius: 20,
          ),
          title: Text(
            authProvider.displayName,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            authProvider.email.isNotEmpty
                ? authProvider.email
                : 'Signed In User',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ],
    );
  }

  // ─── Bottom Account Actions (Log Out & Delete Account) ────────

  Widget _bottomAccountActions(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        if (!authProvider.isLoggedIn) return const SizedBox.shrink();
        return _sectionCard(
          context,
          label: 'Account',
          children: [
            ListTile(
              onTap: () async {
                final subProvider =
                    Provider.of<SubscriptionProvider>(context, listen: false);
                final favProvider =
                    Provider.of<FavouriteProvider>(context, listen: false);
                subProvider.clearData();
                favProvider.clearData();
                await authProvider.signOut();
                if (context.mounted) {
                  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginPage()),
                    (route) => false,
                  );
                }
              },
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: _tileIcon(context, Icons.logout_rounded),
              title: Text('Log Out',
                  style: Theme.of(context).textTheme.titleMedium),
              subtitle: Text('Sign out of your account',
                  style: Theme.of(context).textTheme.labelSmall),
              trailing: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color:
                    Theme.of(context).primaryColorLight.withValues(alpha: 0.35),
              ),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
            ),
            ListTile(
              onTap: () => _confirmAccountDeletion(context, authProvider),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.delete_forever_rounded,
                    color: Colors.redAccent, size: 20),
              ),
              title: const Text(
                'Delete Account',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'Permanently delete account & saved data',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Colors.redAccent.withValues(alpha: 0.7),
                    ),
              ),
              trailing: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: Colors.redAccent.withValues(alpha: 0.5),
              ),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
            ),
          ],
        );
      },
    );
  }

  void _confirmAccountDeletion(
      BuildContext context, AuthProvider authProvider) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: Colors.redAccent, size: 28),
            SizedBox(width: 10),
            Text('Delete Account?'),
          ],
        ),
        content: const Text(
          'Are you sure you want to permanently delete your account?\n\n'
          'This action CANNOT be undone. All your saved favourites, profile customizations, and account data will be permanently erased.',
          style: TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () async {
              Navigator.pop(dialogContext); // Close confirmation dialog

              BuildContext? loadingContext;
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (lCtx) {
                  loadingContext = lCtx;
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.redAccent),
                  );
                },
              );

              final subProvider =
                  Provider.of<SubscriptionProvider>(context, listen: false);
              final favProvider =
                  Provider.of<FavouriteProvider>(context, listen: false);
              subProvider.clearData();
              favProvider.clearData();

              final success = await authProvider.deleteAccount();

              if (loadingContext != null && loadingContext!.mounted) {
                Navigator.pop(loadingContext!);
              }

              if (success && context.mounted) {
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                  (route) => false,
                );
              }
            },
            child: const Text(
              'Delete Account',
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Plus Banner ──────────────────────────────────────────────

  Widget _plusBanner(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Consumer<SubscriptionProvider>(
        builder: (context, provider, _) {
          final bool hasSub = provider.subscriptionDaysLeft.isNotEmpty;
          if (hasSub) {
            return Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2ABFAA), Color(0xFF178A76)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF2ABFAA).withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: _subscribedContent(context, provider),
            );
          }
          return const _AnimatedSubscriptionBanner();
        },
      ),
    );
  }

  Widget _subscribedContent(
      BuildContext context, SubscriptionProvider provider) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.verified_rounded, color: whiteColor, size: 18),
                  SizedBox(width: 6),
                  Text(
                    'WallRio Pro',
                    style: TextStyle(
                      color: whiteColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                "You're a Pro Member — full access unlocked",
                style: TextStyle(
                  color: whiteColor.withValues(alpha: 0.85),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: whiteColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  provider.subscriptionDaysLeft == 'Lifetime'
                      ? 'Lifetime access'
                      : '~${provider.subscriptionDaysLeft} days remaining',
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        const Icon(Icons.workspace_premium_rounded,
            color: whiteColor, size: 64),
      ],
    );
  }

  // ─── Personalization — visual card grid ─────────────────────────
  //
  // The main feature surface of Settings: App Icon / Profile Frame / Accent
  // / Theme cards each show the current selection at a glance. The deeper
  // Theme Mode / Background Style / Dynamic Accent controls already live
  // inside the Accent/Theme cards' destination (`showThemeAppearanceSheet`)
  // and are intentionally NOT duplicated here. Everything here reads
  // through the existing `AppThemeManager` / `PersonalizationProvider` — no
  // new state or persistence is introduced. App Icon / Profile Frame cards
  // deep-link into the existing `PersonalizationHubPage` (which still owns
  // the full icon/frame catalogs and unlock grids); Accent / Theme cards
  // open the existing `showThemeAppearanceSheet`.
  Widget _personalizationSection(BuildContext context, bool hasSub) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Consumer2<PersonalizationProvider, AppThemeManager>(
        builder: (context, personalization, themeManager, _) {
          final colors = context.appColors;
          final rows = [
            _appIconCard(context, personalization, hasSub),
            _profileFrameCard(context, personalization, hasSub),
            _themeCard(context, themeManager),
            _widgetCard(context),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: _sectionLabel(context, 'Personalization')),
                  // One PRO hint for the whole group instead of a pill per item.
                  if (!hasSub && !UserProfile.plusMember)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: colors.accentContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.workspace_premium_rounded,
                              size: 13, color: colors.accent),
                          const SizedBox(width: 4),
                          Text(
                            'PRO',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: colors.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Material(
                color: colors.card,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (int i = 0; i < rows.length; i++) ...[
                      rows[i],
                      if (i < rows.length - 1)
                        Divider(
                          height: 1,
                          indent: 74,
                          endIndent: 16,
                          color: Theme.of(context)
                              .primaryColorLight
                              .withValues(alpha: 0.08),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _personalizationCard({
    required BuildContext context,
    required Widget preview,
    required String title,
    required String currentLabel,
    required VoidCallback onTap,
    bool disabled = false,
  }) {
    final colors = context.appColors;
    return Opacity(
      opacity: disabled ? 0.45 : 1.0,
      child: InkWell(
        onTap: disabled ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              SizedBox(width: 44, height: 44, child: Center(child: preview)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: appFontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      currentLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: appFontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: colors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _appIconCard(
      BuildContext context, PersonalizationProvider provider, bool hasSub) {
    final activeKey = provider.personalization?.activeAppIcon ?? 'icon_default';
    final active = kAppIconCatalog.firstWhere(
      (i) => i['key'] == activeKey,
      orElse: () => kAppIconCatalog.first,
    );

    return _personalizationCard(
      context: context,
      disabled: !Platform.isAndroid,
      preview: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset(
          active['imageAsset'] as String,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
        ),
      ),
      title: 'App Icon',
      currentLabel: Platform.isAndroid
          ? active['name'] as String
          : '${active['name']} (Android only)',
      onTap: () => showAppIconsSheet(context),
    );
  }

  Widget _profileFrameCard(
      BuildContext context, PersonalizationProvider provider, bool hasSub) {
    final activeKey =
        provider.personalization?.activeProfileFrame ?? 'frame_none';
    final active = kProfileFrameCatalog.firstWhere(
      (f) => f['key'] == activeKey,
      orElse: () => kProfileFrameCatalog.first,
    );
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    return _personalizationCard(
      context: context,
      preview: PremiumAvatar(imageUrl: authProvider.photoUrl, radius: 20),
      title: 'Profile Frame',
      currentLabel: active['name'] as String,
      onTap: () => showFramesSheet(context),
    );
  }

  // Merged "Theme" card — combines what used to be separate Accent Color
  // and Theme cards into one, since both opened the exact same
  // `showThemeAppearanceSheet` destination anyway.
  // Compact grid card — matches the App Icon / Profile Frame / Widget cards
  // so all four sit in one consistent 2x2 grid.

  // Same pattern as App Icon / Profile Frame: tapping always opens the sheet
  // (never blocked at the card level) — the PRO badge here is just an
  // honest indicator, and locked individual options (accent swatches,
  // background styles, premium themes) show their own small lock badge and
  // open the paywall on tap *inside* the sheet, matching how locked
  // icons/frames behave inside the Personalization Hub.
  Widget _themeCard(BuildContext context, AppThemeManager manager) {
    final palette = manager.accent.palette;
    final currentName =
        manager.premiumTheme?.name ?? 'WallRio ${manager.accent.label}';

    return _personalizationCard(
      context: context,
      preview: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [palette.primary, manager.accent.palette.secondary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
      ),
      title: 'Theme',
      currentLabel: currentName,
      onTap: () => showThemeAppearanceSheet(context),
    );
  }

  // ─── Widget card + "Add to Home Screen" bottom sheet ────────────

  Widget _widgetCard(BuildContext context) {
    final colors = context.appColors;
    return _personalizationCard(
      context: context,
      preview: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: colors.accentContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.widgets_rounded, color: colors.accent, size: 22),
      ),
      title: 'Widget',
      currentLabel: 'Home screen',
      onTap: () => showHomeScreenWidgetsSheet(context),
    );
  }

  // ─── Section Card ─────────────────────────────────────────────

  Widget _sectionCard(BuildContext context,
      {required String label, required List<Widget> children}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel(context, label),
          const SizedBox(height: 10),
          Material(
            color: context.appColors.card,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (int i = 0; i < children.length; i++) ...[
                  children[i],
                  if (i < children.length - 1)
                    Divider(
                      height: 1,
                      indent: 56,
                      endIndent: 16,
                      color: Theme.of(context)
                          .primaryColorLight
                          .withValues(alpha: 0.08),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String label) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: context.appColors.accent,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
        ),
      ],
    );
  }

  // ─── Tiles ────────────────────────────────────────────────────

  // `AppThemeManager` is now the single source of truth for the theme mode
  // (it also supports System, unlike the legacy bool). This tile calls
  // `AppThemeManager.setMode()`, which mirrors light/dark back into
  // `DarkThemeProvider` so any older code still reading that bool keeps
  // working. See the reconciliation comment in app_theme_manager.dart.
  // ignore: unused_element
  Widget _darkModeTile(BuildContext context) {
    return Consumer<AppThemeManager>(
      builder: (context, manager, _) {
        final bool isDark = manager.mode == AppThemeMode.dark;
        void onChanged(bool val) {
          final darkThemeProvider =
              Provider.of<DarkThemeProvider>(context, listen: false);
          manager.setMode(val ? AppThemeMode.dark : AppThemeMode.light,
              syncDarkThemeProvider: darkThemeProvider);
        }

        if (Platform.isIOS) {
          return ListTile(
            leading: _tileIcon(context, Icons.dark_mode_rounded),
            title: const Text('Dark Mode'),
            subtitle: Text(
              'Switch to dark theme',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            trailing: CNSwitch(
              value: isDark,
              onChanged: onChanged,
              color: context.appColors.accent,
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          );
        }
        return SwitchListTile(
          value: isDark,
          onChanged: onChanged,
          secondary: _tileIcon(context, Icons.dark_mode_rounded),
          title: const Text('Dark Mode'),
          subtitle: Text(
            'Switch to dark theme',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        );
      },
    );
  }

  // ignore: unused_element
  Widget _previewQualityTile(BuildContext context) {
    final mode = LivePreviewManager.instance.qualityMode;
    final modeLabel = mode == 'high'
        ? 'High (Always play)'
        : (mode == 'datasaver'
            ? 'Data Saver (Thumbnails only)'
            : 'Auto (Balanced)');

    return ListTile(
      leading: _tileIcon(context, Icons.video_settings_rounded),
      title: const Text('Live Preview Quality'),
      subtitle: Text(modeLabel, style: Theme.of(context).textTheme.labelSmall),
      onTap: () {
        showDialog(
          context: context,
          builder: (dialogContext) => SimpleDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Live Preview Quality'),
            children: [
              SimpleDialogOption(
                onPressed: () {
                  LivePreviewManager.instance.setQualityMode('auto');
                  Navigator.pop(dialogContext);
                  (context as Element).markNeedsBuild();
                },
                child: const Text('Auto (Balanced - Max 3 active)'),
              ),
              SimpleDialogOption(
                onPressed: () {
                  LivePreviewManager.instance.setQualityMode('high');
                  Navigator.pop(dialogContext);
                  (context as Element).markNeedsBuild();
                },
                child: const Text('High (High quality previews)'),
              ),
              SimpleDialogOption(
                onPressed: () {
                  LivePreviewManager.instance.setQualityMode('datasaver');
                  Navigator.pop(dialogContext);
                  (context as Element).markNeedsBuild();
                },
                child: const Text('Data Saver (Thumbnails only)'),
              ),
            ],
          ),
        );
      },
      trailing: Icon(
        Icons.arrow_forward_ios_rounded,
        size: 13,
        color: Theme.of(context).primaryColorLight.withValues(alpha: 0.35),
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Function() onTap,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: _tileIcon(context, icon),
      title: Text(title, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(subtitle, style: Theme.of(context).textTheme.labelSmall),
      trailing: Icon(
        Icons.arrow_forward_ios_rounded,
        size: 13,
        color: Theme.of(context).primaryColorLight.withValues(alpha: 0.35),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    );
  }

  Widget _tileIcon(BuildContext context, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: context.appColors.accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: context.appColors.accent, size: 20),
    );
  }

  Widget _socialRow(BuildContext context) {
    Widget socialItem({
      required IconData icon,
      required String label,
      required String url,
    }) {
      return Expanded(
        child: InkWell(
          onTap: () => launch(url),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.appColors.accent.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: context.appColors.accent, size: 24),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          socialItem(
            icon: Icons.photo_camera_rounded,
            label: 'Instagram',
            url: 'https://instagram.com/studio.teamshadow',
          ),
          socialItem(
            icon: Icons.alternate_email_rounded,
            label: 'Twitter/X',
            url: 'https://x.com/4XDesigns',
          ),
          socialItem(
            icon: Icons.send_rounded,
            label: 'Telegram',
            url: 'https://t.me/teamshadowstudio',
          ),
        ],
      ),
    );
  }

  // ─── App Info ─────────────────────────────────────────────────

  Widget _appInfoSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          Consumer<WallRio>(builder: (context, provider, _) {
            return provider.isLoading
                ? const ShimmerWidget(height: 12, width: 60)
                : Text(
                    'Version ${provider.currentVersion}',
                    style: Theme.of(context).textTheme.bodySmall,
                  );
          }),
          const SizedBox(height: 6),
          Text(
            'Made with ❤️ in India',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }

  static void launch(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

class _AnimatedSubscriptionBanner extends StatefulWidget {
  const _AnimatedSubscriptionBanner();

  @override
  State<_AnimatedSubscriptionBanner> createState() =>
      __AnimatedSubscriptionBannerState();
}

class __AnimatedSubscriptionBannerState
    extends State<_AnimatedSubscriptionBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  List<Walls> _bannerWalls = [];
  bool _isLocalLoaded = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 40),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Platform.isMacOS && MediaQuery.disableAnimationsOf(context)) {
      _animController.stop();
    } else if (!_animController.isAnimating) {
      _animController.repeat(reverse: true);
    }
  }

  String get _wallpaperKey => Platform.isMacOS
      ? 'desktop_settings_banner_wallpaper_ids'
      : 'settings_banner_wallpaper_ids';

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _loadOrSaveLocalWalls(List<Walls> allWalls) async {
    if (_isLocalLoaded || allWalls.isEmpty) return;
    _isLocalLoaded = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String>? savedIds =
          prefs.getStringList(_wallpaperKey);

      List<Walls> matched = [];
      if (savedIds != null && savedIds.isNotEmpty) {
        for (final id in savedIds) {
          for (final wall in allWalls) {
            if (wall.id.toString() == id) {
              matched.add(wall);
              break;
            }
          }
        }
      }

      if (matched.length >= 5) {
        if (mounted) setState(() => _bannerWalls = matched);
        return;
      }

      final proWalls = allWalls.where((w) => w.isPremium).toList()
        ..sort((a, b) => b.id.compareTo(a.id));
      final sourceList = proWalls.isNotEmpty ? proWalls : allWalls;
      final selected = sourceList.take(10).toList();

      final idsToSave = selected.map((w) => w.id.toString()).toList();
      await prefs.setStringList(_wallpaperKey, idsToSave);

      if (mounted) setState(() => _bannerWalls = selected);
    } catch (e) {
      logger.e('Error loading settings banner walls: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<WallRio>(
      builder: (context, wallRio, _) {
        final sourceWalls = Platform.isMacOS
            ? wallRio.desktopWallList
            : wallRio.originalWallList;
        if (!_isLocalLoaded && sourceWalls.isNotEmpty) {
          _loadOrSaveLocalWalls(sourceWalls);
        }

        final wallsToUse = _bannerWalls.isNotEmpty
            ? _bannerWalls
            : sourceWalls.take(10).toList();

        return GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OnboardingScreen4(
                source: 'settings',
                onComplete: () =>
                    Navigator.popUntil(context, (route) => route.isFirst),
              ),
            ),
          ),
          child: Container(
            height: 190,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  // 1. Animated background wallpapers (scrolling left-to-right & right-to-left)
                  Positioned.fill(
                    child: wallsToUse.isEmpty
                        ? Container(color: bgDark2Color)
                        : AnimatedBuilder(
                            animation: _animController,
                            builder: (context, child) {
                              final cardWidth = Platform.isMacOS ? 304.0 : 110.0;
                              final totalSingleSetWidth =
                                  wallsToUse.length * cardWidth;

                              final maxScroll = (totalSingleSetWidth * 2) -
                                  MediaQuery.of(context).size.width +
                                  40;
                              final dx = -(_animController.value * maxScroll)
                                  .clamp(0.0, totalSingleSetWidth * 1.5);

                              final doubleWalls = [
                                ...wallsToUse,
                                ...wallsToUse,
                              ];

                              return Transform.translate(
                                offset: Offset(dx, 0),
                                child: OverflowBox(
                                  minWidth: 0,
                                  maxWidth: double.infinity,
                                  minHeight: 190,
                                  maxHeight: 190,
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    children: doubleWalls.map((wall) {
                                      return SizedBox(
                                        width: cardWidth,
                                        height: 190,
                                        child: CachedNetworkImage(
                                          cacheManager: WallCacheManager.instance,
                                            imageUrl: Platform.isMacOS
                                              ? MacOSWallpaperAccess.thumbnailUrl(wall)
                                              : wall.thumbnail.isNotEmpty
                                              ? wall.thumbnail
                                              : wall.url,
                                          fit: BoxFit.cover,
                                          filterQuality: FilterQuality.high,
                                          placeholder: (_, _) =>
                                              Container(color: bgDark2Color),
                                          errorWidget: (_, _, _) =>
                                              Container(color: bgDark2Color),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),

                  // 2. Dark translucent overlay
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.55),
                            Colors.black.withValues(alpha: 0.75),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 3. Foreground overlay content
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 20),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text(
                            'Unlock Pro',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Get unlimited access to all wallpapers',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 28, vertical: 11),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(30),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Text(
                              'See Plans',
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
