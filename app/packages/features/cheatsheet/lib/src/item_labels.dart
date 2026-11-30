import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

/// The mark of a word the user translated before (T-121): a translate icon
/// and the number of lookups as `×N`.
///
/// An [InfoLabel]: the icon and the number carry the meaning without colour;
/// a screen reader reads one phrase instead of the two pieces.
class LookedUpMark extends StatelessWidget {
  /// Creates the mark for a word looked up [count] times (above 0).
  const new({required this.count, super.key});

  /// How many times the word was looked up.
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InfoLabel(
      semanticsLabel: AppLocalizations.of(context).cheatsheetLookedUp(count),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.translate, size: 14, color: theme.colorScheme.primary),
          const SizedBox(width: 2),
          Text('×$count'),
        ],
      ),
    );
  }
}

/// Word frequency as signal bars in an [InfoLabel]: [bars] of 5 are filled,
/// 5 is a very common word. The bars grow in height, so the count reads
/// without the colour.
class FrequencyBars extends StatelessWidget {
  /// Creates the bars; [bars] is from 1 to 5.
  const new({required this.bars, super.key});

  /// How many bars are filled, 1..5.
  final int bars;

  /// The number of bars drawn.
  static const int total = 5;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InfoLabel(
      semanticsLabel: AppLocalizations.of(context)
          .cheatsheetFrequency(bars, total),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 1; i <= total; i++)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 2),
              child: Container(
                width: 3,
                height: 3.0 + 2 * i,
                decoration: BoxDecoration(
                  color: i <= bars ? scheme.primary : scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
