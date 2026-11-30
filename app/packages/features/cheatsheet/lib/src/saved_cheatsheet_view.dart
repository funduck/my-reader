import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'item_tile.dart';
import 'list_parts.dart';
import 'providers.dart';
import 'saved_known.dart';

/// The saved cheat sheet, view only (T-132): the rows as they were when the
/// user tapped "Read", with no level, limit or piece controls.
///
/// "Know" marks the word known and leaves the row in the list, shown as
/// marked (the mark is the status `known` of the term, so it is there on a
/// later visit too); pressing it again takes the mark off (the term goes back
/// to `learning`). [onStartNew] ends the saved sheet and builds a new one from
/// the position of the reader. "Read" only leaves: the snapshot stays as it
/// was.
class SavedCheatSheetView extends ConsumerWidget {
  /// Creates the view of [snapshot].
  const new({
    required this.request,
    required this.snapshot,
    required this.controller,
    required this.onRead,
    required this.onStartNew,
    this.onWordTap,
    super.key,
  });

  /// The sheet the screen was opened for.
  final CheatSheetRequest request;

  /// The saved sheet to show.
  final CheatSheetSnapshot snapshot;

  /// The scroll controller of the list, for the jump button.
  final ScrollController controller;

  /// Called by the "Read" button.
  final VoidCallback onRead;

  /// Called by "Finish and start a new one".
  final VoidCallback onStartNew;

  /// Called when a word is tapped; without it the rows are not tappable.
  final WordTapCallback? onWordTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = snapshot.items;
    final itemCount = (items.isEmpty ? 1 : items.length) + 2;
    final known = ref.watch(knownTermKeysProvider).value ?? const <String>{};
    final mode =
        ref.watch(cheatSheetProfileProvider).value?.mode ??
        const UserProfile().mode;
    final onWordTap = this.onWordTap;
    // The header first, the rows, the "Read" button last.
    return ListView.builder(
      controller: controller,
      itemCount: itemCount,
      itemBuilder: (context, i) {
        if (i == 0) return _Header(onStartNew: onStartNew);
        if (i == itemCount - 1) return ReadButton(onRead: onRead);
        if (items.isEmpty) {
          return ListMessage(AppLocalizations.of(context).cheatsheetEmpty);
        }
        final item = items[i - 1];
        return CheatSheetItemTile(
          key: ValueKey(item.text),
          item: item,
          mode: mode,
          known: KnownToggle(
            marked: isKnownMark(ref, known, item),
            onChanged: (on) => unawaited(setKnownMark(ref, item, marked: on)),
          ),
          onTap: onWordTap == null
              ? null
              : () => onWordTap(
                  context,
                  LookupQuery(
                    text: item.text,
                    mode: mode,
                    sentence: item.example,
                    locator: snapshot.from,
                  ),
                ),
        );
      },
    );
  }
}

/// The caption that says the list is the saved one, and the button that
/// ends it.
class _Header extends StatelessWidget {
  const new({required this.onStartNew});

  final VoidCallback onStartNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.cheatsheetSavedTitle,
            key: const Key('cheatsheet-saved-caption'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(l10n.cheatsheetSavedHint, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('cheatsheet-start-new'),
            onPressed: onStartNew,
            child: Text(l10n.cheatsheetStartNew),
          ),
        ],
      ),
    );
  }
}
