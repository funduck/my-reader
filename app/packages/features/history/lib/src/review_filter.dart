import 'package:core/domain_lookup.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';

/// Keeps the entries that pass the filters of the "Words" tab.
///
/// With [knownOnly] only terms marked known remain, with [reviewOnly] only
/// terms on the review list; both together keep the terms that are both. The
/// book filter is applied earlier, by `historyProvider`. Order is kept.
List<HistoryEntry> filterHistoryEntries(
  List<HistoryEntry> entries, {
  bool knownOnly = false,
  bool reviewOnly = false,
}) => [
  for (final e in entries)
    if ((!knownOnly || e.term.status == TermStatus.known) &&
        (!reviewOnly || e.term.review))
      e,
];

/// Keeps the phrases on the review list when [reviewOnly], else all of them.
/// Order is kept.
List<PhraseLookup> filterHistoryPhrases(
  List<PhraseLookup> phrases, {
  bool reviewOnly = false,
}) => [
  for (final p in phrases)
    if (!reviewOnly || p.review) p,
];

/// The icon button of a row that puts it on / takes it off the review list.
///
/// The shape differs (filled or outlined bookmark) and the tooltip is the
/// label for a screen reader, so the state is not told by colour alone.
class ReviewButton extends StatelessWidget {
  /// Creates the button; [onPressed] is called to flip the flag.
  const new({
    required this.review,
    required this.tooltipOn,
    required this.tooltipOff,
    required this.onPressed,
    super.key,
  });

  /// Whether the row is on the review list.
  final bool review;

  /// Tooltip when the row is on the list (pressing takes it off).
  final String tooltipOn;

  /// Tooltip when the row is not on the list (pressing puts it on).
  final String tooltipOff;

  /// Called on a press.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('history-review-toggle'),
    isSelected: review,
    tooltip: review ? tooltipOn : tooltipOff,
    icon: const Icon(Icons.bookmark_border),
    selectedIcon: const Icon(Icons.bookmark),
    onPressed: onPressed,
  );
}
