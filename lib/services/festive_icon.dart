import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallrio/provider/export.dart';
import 'package:wallrio/services/responsive.dart';
import 'package:wallrio/ui/widgets/export.dart';

/// A one-time, friendly offer to dress up the iPhone home screen for the
/// season.
///
/// On Android the seasonal launcher icon switches by itself. On iOS every icon
/// change shows Apple's own "You have changed the icon" pop-up, which cannot be
/// restyled, so instead of surprising people with it at launch we ask once and
/// only call iOS after they tap Apply.
class FestiveIcon {
  FestiveIcon._();

  static const _shownKey = 'festive_icon_prompt_christmas_2026';

  static Future<void> maybePromptIos(BuildContext context) async {
    if (!Platform.isIOS || !Winter.christmasActive) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_shownKey) ?? false) return;
    if (!context.mounted) return;
    await prefs.setBool(_shownKey, true);
    if (!context.mounted) return;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: ResponsiveHelper.getMaxSheetWidth(context),
      ),
      builder: (_) => const _IconPromptSheet(),
    );
    if (apply != true || !context.mounted) return;
    await Provider.of<PersonalizationProvider>(context, listen: false)
        .setAppIcon(Winter.christmasIconKey);
  }
}

class _IconPromptSheet extends StatelessWidget {
  const _IconPromptSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Image.asset(
                'assets/app_icon/icon_christmas.webp',
                width: 92,
                height: 92,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Christmas icon is here',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Dress up your home screen for the holidays. '
              'iOS will ask you to confirm the change.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Apply'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}
