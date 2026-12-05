import 'package:material_ui/material_ui.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:provider/provider.dart';
import 'package:wallrio/model/user_profile_model.dart';
import 'package:wallrio/provider/subscription.dart';
import 'package:wallrio/provider/wall_rio.dart';
import 'package:wallrio/ui/onboarding/screens/onboarding_screen4.dart'
    show SubscriptionTopAnimatedBanner;
import 'package:wallrio/ui/widgets/launch_url_widget.dart';

class MacOSProPage extends StatefulWidget {
  const MacOSProPage({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<MacOSProPage> createState() => _MacOSProPageState();
}

class _MacOSProPageState extends State<MacOSProPage> {
  String? _selectedId;
  bool _busy = false;
  bool _blocksDismissal = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadProducts();
    });
  }

  Future<void> _loadProducts() => _run(
    () => context.read<SubscriptionProvider>().checkSupportForIAP(),
    blocksDismissal: false,
  );

  Future<void> _run(
    Future<void> Function() action, {
    bool blocksDismissal = true,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _blocksDismissal = blocksDismissal;
      _message = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'The App Store is unavailable. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _planName(String id) {
    if (id == SubscriptionProvider.lifetimeProductId) return 'Lifetime';
    if (id == SubscriptionProvider.yearlyProductId) return 'Yearly';
    if (id == SubscriptionProvider.quaterlyProductId) return 'Quarterly';
    return 'Monthly';
  }

  String _period(String id) {
    if (id == SubscriptionProvider.yearlyProductId) return 'year';
    if (id == SubscriptionProvider.quaterlyProductId) return '3 months';
    return 'month';
  }

  @override
  Widget build(BuildContext context) {
    final subscription = context.watch<SubscriptionProvider>();
    final products =
        subscription.products
            .where((product) => subscription.productIDs.contains(product.id))
            .toList()
          ..sort((first, second) {
            final order = [
              SubscriptionProvider.monthlyProductId,
              SubscriptionProvider.quaterlyProductId,
              SubscriptionProvider.yearlyProductId,
              SubscriptionProvider.lifetimeProductId,
            ];
            return order.indexOf(first.id).compareTo(order.indexOf(second.id));
          });
    final selected = products.where((product) => product.id == _selectedId);
    final ProductDetails? product = selected.isNotEmpty
        ? selected.first
        : products
                  .where(
                    (product) =>
                        product.id == SubscriptionProvider.yearlyProductId,
                  )
                  .firstOrNull ??
              products.firstOrNull;
    final loading =
        _busy || subscription.isLoading || subscription.isSubscriptionLoading;
    final lifetime = product?.id == SubscriptionProvider.lifetimeProductId;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final walls = context.watch<WallRio?>()?.desktopWallList ?? const [];

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
              children: [
                SizedBox(
                  height: 88,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        Image.asset(
                          'assets/app_icon/icon_default.webp',
                          width: 40,
                          height: 40,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'WallRio Pro',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'iPhone, iPad and Mac',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: loading
                              ? null
                              : () => _run(() async {
                                  await subscription.restorePurchases();
                                  if (mounted) {
                                    setState(
                                      () => _message = UserProfile.plusMember
                                          ? 'Your Pro access has been restored.'
                                          : 'No active purchases were found for this Apple Account.',
                                    );
                                  }
                                }),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(Icons.restore_rounded, size: 18),
                          label: const Text('Restore Purchases'),
                        ),
                        const SizedBox(width: 12),
                        SizedBox.square(
                          dimension: 36,
                          child: IconButton.filledTonal(
                            tooltip: 'Close',
                            onPressed: _busy && _blocksDismissal
                                ? null
                                : widget.onClose,
                            style: IconButton.styleFrom(
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    children: [
                      SubscriptionTopAnimatedBanner(
                        allWalls: walls,
                        desktop: true,
                        height: MediaQuery.sizeOf(context).height < 700
                            ? 108
                            : 180,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        UserProfile.plusMember
                            ? 'Your Pro access is active'
                            : 'Choose your plan',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (loading) const LinearProgressIndicator(),
                      if (!loading && products.isEmpty) ...[
                        const Text(
                          'App Store plans are currently unavailable.',
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: _loadProducts,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                          ),
                        ),
                      ],
                      RadioGroup<String>(
                        groupValue: product?.id,
                        onChanged: (value) {
                          if (!loading) setState(() => _selectedId = value);
                        },
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth >= 560
                                ? (constraints.maxWidth - 12) / 2
                                : constraints.maxWidth;
                            return Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                for (final plan in products)
                                  SizedBox(
                                    width: width,
                                    child: Material(
                                      color: product?.id == plan.id
                                          ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                                .withValues(alpha: 0.08)
                                          : Colors.transparent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        side: BorderSide(
                                          color: product?.id == plan.id
                                              ? Theme.of(
                                                  context,
                                                ).colorScheme.primary
                                              : Theme.of(context).dividerColor
                                                    .withValues(alpha: 0.15),
                                        ),
                                      ),
                                      child: RadioListTile<String>(
                                        value: plan.id,
                                        enabled: !loading,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 10,
                                            ),
                                        title: Text(
                                          _planName(plan.id),
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        subtitle: Text(
                                          plan.id ==
                                                  SubscriptionProvider
                                                      .lifetimeProductId
                                              ? 'One-time purchase'
                                              : 'Billed every ${_period(plan.id)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w400,
                                          ),
                                        ),
                                        secondary: Text(
                                          plan.price,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                      if (product != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          lifetime
                              ? 'One payment of ${product.price}. No automatic renewal.'
                              : '${product.price} per ${_period(product.id)}. Payment is charged '
                                    'to your Apple Account. Renews automatically unless canceled '
                                    'at least 24 hours before the current period ends. '
                                    'Manage or cancel in App Store account settings.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            onPressed: () => LaunchUrlWidget.launch(
                              'https://apps.apple.com/account/subscriptions',
                            ),
                            child: const Text('Manage Subscription'),
                          ),
                          TextButton(
                            onPressed: () => LaunchUrlWidget.launch(
                              'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
                            ),
                            child: const Text('Terms of Use'),
                          ),
                          TextButton(
                            onPressed: () => LaunchUrlWidget.launch(
                              'https://doc-hosting.flycricket.io/wallrio-privacy-policy/74e93607-af2a-42e8-b23c-ae459cee92b3/privacy',
                            ),
                            child: const Text('Privacy Policy'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_message != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(_message!, semanticsLabel: _message),
                        ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: isDark ? Colors.white : Colors.black,
                          foregroundColor: isDark ? Colors.black : Colors.white,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed:
                            loading || product == null || UserProfile.plusMember
                            ? null
                            : () =>
                                  _run(() => subscription.buyProduct(product)),
                        icon: const Icon(Icons.lock_open_rounded),
                        label: Text(
                          UserProfile.plusMember
                              ? 'Pro is active'
                              : product == null
                              ? 'Plans unavailable'
                              : '${lifetime ? 'Buy' : 'Subscribe'} for ${product.price}',
                        ),
                      ),
                      if (product != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Prices are provided by the App Store for your Apple Account region.',
                          style: Theme.of(context).textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
