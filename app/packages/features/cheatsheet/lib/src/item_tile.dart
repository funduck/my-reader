import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'item_labels.dart';
import 'providers.dart';

/// The "Know" control of a row.
///
/// Tapping it calls the callback; what it does is up to the screen: the new
/// sheet hides the row, the saved one marks it.
sealed class KnownControl {
  const new();
}

/// A button over the row: the row goes away when it is pressed.
final class KnownButton extends KnownControl {
  /// Creates the control; [onPressed] hides the row.
  const new(this.onPressed);

  /// Called when the button is pressed.
  final VoidCallback onPressed;
}

/// A toggle: the row stays and shows whether the word is [marked].
final class KnownToggle extends KnownControl {
  /// Creates the control; [onChanged] gets the state the press asks for.
  const new({required this.marked, required this.onChanged});

  /// Whether the word is marked known on this screen.
  final bool marked;

  /// Called with the new state.
  final ValueChanged<bool> onChanged;
}

/// Hides [item] and offers to bring it back with a "Undo" `SnackBar`.
///
/// What "Undo" needs is captured first: the row is gone from the list by then.
void markKnownWithUndo(
  BuildContext context,
  WidgetRef ref,
  CheatSheetRequest request,
  CheatSheetItem item,
) {
  final messenger = ScaffoldMessenger.of(context);
  final message = AppLocalizations.of(context).cheatsheetMarkedKnown(item.text);
  final undo = AppLocalizations.of(context).commonUndo;
  final known = ref.read(cheatSheetKnownProvider(request).notifier);
  unawaited(known.markKnown(item));
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        persist: false,
        action: SnackBarAction(
          label: undo,
          onPressed: () => unawaited(known.undo(item)),
        ),
      ),
    );
}

/// One row of the list: the word with its labels, the meaning, the quote and
/// the [known] control.
class CheatSheetItemTile extends ConsumerWidget {
  /// Creates the row of [item]; [onTap] null makes it not tappable.
  const new({
    required this.item,
    required this.mode,
    required this.known,
    required this.onTap,
    super.key,
  });

  /// The word or expression.
  final CheatSheetItem item;

  /// Lookup direction, for the meaning of a row that has none of its own.
  final LookupMode mode;

  /// What the "Know" control of the row does.
  final KnownControl known;

  /// Called when the row is tapped.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gloss =
        item.translation ??
        ref.watch(itemGlossProvider((text: item.text, mode: mode))).value;
    final theme = Theme.of(context);
    final example = item.example;
    final bars = zipfBars(item.zipf);
    return ListTile(
      onTap: onTap,
      title: Row(
        children: [
          Flexible(child: Text(item.text, style: theme.textTheme.titleMedium)),
          if (item.level.isKnown) ...[
            const SizedBox(width: 8),
            LevelBadge(level: WordLevel(item.level)),
          ],
          if (bars != null) ...[
            const SizedBox(width: 8),
            FrequencyBars(bars: bars),
          ],
          if (item.lookupCount > 0) ...[
            const SizedBox(width: 8),
            LookedUpMark(
              key: Key('cheatsheet-looked-up-${item.text}'),
              count: item.lookupCount,
            ),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (gloss != null && gloss.isNotEmpty) Text(gloss),
          if (example != null && example.isNotEmpty)
            Text.rich(
              highlightWord(example, item.text, theme.textTheme.bodyMedium),
            ),
        ],
      ),
      trailing: _trailing(AppLocalizations.of(context)),
    );
  }

  Widget _trailing(AppLocalizations l10n) => switch (known) {
    // A button, not a label: it acts on the row, so it has a border and
    // a check mark.
    KnownButton(:final onPressed) => OutlinedButton.icon(
      key: Key('cheatsheet-known-${item.text}'),
      style: compactButtonStyle,
      onPressed: onPressed,
      icon: const Icon(Icons.check, size: 18),
      label: Text(l10n.cheatsheetKnow),
    ),
    KnownToggle(:final marked, :final onChanged) => ToggleButton(
      key: Key('cheatsheet-known-${item.text}'),
      label: l10n.cheatsheetKnow,
      selected: marked,
      onChanged: onChanged,
    ),
  };
}

/// [sentence] with the first occurrence of [word] (and its ending) in bold.
///
/// [word] is a lemma, the text may hold a form of it (`run` → `running`), so
/// the match is the word as a prefix of a text word.
TextSpan highlightWord(String sentence, String word, TextStyle? base) {
  final match = RegExp(
    '(?<![\\p{L}\\p{N}])${RegExp.escape(word)}[\\p{L}\\p{N}]*',
    caseSensitive: false,
    unicode: true,
  ).firstMatch(sentence);
  if (match == null) return TextSpan(text: sentence, style: base);
  return TextSpan(
    style: base,
    children: [
      TextSpan(text: sentence.substring(0, match.start)),
      TextSpan(
        text: match.group(0),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      TextSpan(text: sentence.substring(match.end)),
    ],
  );
}
