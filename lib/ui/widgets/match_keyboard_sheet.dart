import 'package:material_ui/material_ui.dart';
import 'package:wallrio/services/keyloom_handoff.dart';

/// W1: "Match my keyboard" bottom sheet shown after a wallpaper is applied.
class MatchKeyboardSheet extends StatelessWidget {
  final KeyloomPalette palette;
  final String surface;
  final int? wallId;
  const MatchKeyboardSheet({
    super.key,
    required this.palette,
    required this.surface,
    this.wallId,
  });

  static Future<void> show(
    BuildContext context, {
    required KeyloomPalette palette,
    required String surface,
    int? wallId,
  }) async {
    var tapped = false;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => MatchKeyboardSheet(
        palette: palette,
        surface: surface,
        wallId: wallId,
      ),
    ).then((_) {});
    // Sheet closed: if the button was not used, count it as a dismissal.
    tapped = _lastTapped;
    _lastTapped = false;
    if (!tapped) await KeyloomHandoff.recordDismissed();
  }

  static bool _lastTapped = false;

  @override
  Widget build(BuildContext context) {
    final bg = palette.colors.first;
    final accent = palette.colors.length > 1 ? palette.colors[1] : bg;
    final fg = bg.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Match your keyboard',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Your new wallpaper, on your keys too.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            _KeyboardPreview(bg: bg, key1: accent, fg: fg, palette: palette),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  _lastTapped = true;
                  Navigator.of(context).pop();
                  KeyloomHandoff.handOff(
                    palette,
                    surface: surface,
                    wallId: wallId,
                  );
                },
                child: const Text('Match my keyboard'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeyboardPreview extends StatelessWidget {
  final Color bg, key1, fg;
  final KeyloomPalette palette;
  const _KeyboardPreview({
    required this.bg,
    required this.key1,
    required this.fg,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    const rows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
    final keyColor = Color.alphaBlend(key1.withValues(alpha: 0.35), bg);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final ch in r.split(''))
                    Container(
                      width: 26,
                      height: 30,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: keyColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        ch,
                        style: TextStyle(color: fg, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
          Container(
            height: 30,
            margin: const EdgeInsets.only(top: 3, left: 50, right: 50),
            decoration: BoxDecoration(
              color: palette.colors.last.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ],
      ),
    );
  }
}
