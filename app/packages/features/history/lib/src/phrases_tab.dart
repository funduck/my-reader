import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'providers.dart';
import 'review_filter.dart';

/// The "Phrases" tab: translated phrases, the newest first. A phrase is
/// deleted by swiping it away, with an "Undo" in a snack bar.
class PhrasesTab extends ConsumerStatefulWidget {
  /// Creates the tab; [onOpenLocation], if given, is called when a phrase is
  /// tapped.
  const new({this.onOpenLocation, super.key});

  /// Opens the book at the place of a phrase.
  final void Function(Locator locator)? onOpenLocation;

  @override
  ConsumerState<PhrasesTab> createState() => _PhrasesTabState();
}

class _PhrasesTabState extends ConsumerState<PhrasesTab> {
  static final Logger _log = Logger('PhrasesTab');

  bool _reviewOnly = false;

  /// Phrases swiped away whose deletion the journal has not reported yet: a
  /// dismissed row must leave the tree at once.
  final Set<PhraseLookupId> _hidden = {};

  Future<void> _delete(PhraseLookup phrase) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final journal = ref.read(phraseJournalProvider);
    setState(() => _hidden.add(phrase.id));
    await journal.delete(phrase.id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.historyPhraseDeleted),
          persist: false,
          action: SnackBarAction(
            label: l10n.commonUndo,
            onPressed: () => _undo(journal, phrase),
          ),
        ),
      );
  }

  Future<void> _undo(PhraseJournal journal, PhraseLookup phrase) async {
    // The entry is gone, so recording it again restores it with its id.
    await journal.record(phrase);
    if (mounted) setState(() => _hidden.remove(phrase.id));
  }

  Future<void> _toggleReview(PhraseLookup phrase) async {
    try {
      await ref
          .read(phraseJournalProvider)
          .setReview(phrase.id, review: !phrase.review);
    } on Object catch (error, stack) {
      _log.warning('Marking a phrase for review failed', error, stack);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final phrases = ref.watch(historyPhrasesProvider);
    final books = ref.watch(historyBooksProvider).value ?? const <Book>[];
    final titles = {for (final b in books) b.id: b.metadata.title};
    return phrases.when(
      data: (all) {
        final items = filterHistoryPhrases([
          for (final p in all)
            if (!_hidden.contains(p.id)) p,
        ], reviewOnly: _reviewOnly);
        return Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: ToggleButton(
                  key: const Key('history-phrases-review-filter'),
                  label: l10n.historyReviewFilter,
                  selected: _reviewOnly,
                  onChanged: (on) => setState(() => _reviewOnly = on),
                ),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _reviewOnly
                              ? l10n.historyNoReview
                              : l10n.historyPhrasesHint,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final p = items[i];
                        return Dismissible(
                          key: ValueKey(p.id),
                          onDismissed: (_) => _delete(p),
                          child: _PhraseTile(
                            phrase: p,
                            bookTitle: titles[p.locator.book],
                            onOpenLocation: widget.onOpenLocation,
                            onToggleReview: () => unawaited(_toggleReview(p)),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
      error: (e, _) =>
          Center(child: Text(l10n.historyPhrasesUnavailable('$e'))),
      loading: () => const Center(child: CircularProgressIndicator()),
    );
  }
}

class _PhraseTile extends StatelessWidget {
  const new({
    required this.phrase,
    required this.bookTitle,
    required this.onOpenLocation,
    required this.onToggleReview,
  });

  final VoidCallback onToggleReview;
  final PhraseLookup phrase;
  final String? bookTitle;
  final void Function(Locator locator)? onOpenLocation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final open = onOpenLocation;
    final sentence = phrase.sentence;
    final note = phrase.note;
    final meta = [?bookTitle, formatHistoryDate(phrase.at)].join(' · ');
    return ListTile(
      title: Text(phrase.text),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(phrase.translation),
          if (note != null)
            Text(
              note,
              key: const Key('history-phrase-note'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          Text(meta),
          if (sentence != null)
            Text(
              sentence,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
      isThreeLine: true,
      trailing: ReviewButton(
        review: phrase.review,
        tooltipOn: l10n.historyReviewRemove,
        tooltipOff: l10n.historyReviewAdd,
        onPressed: onToggleReview,
      ),
      onTap: open == null ? null : () => open(phrase.locator),
    );
  }
}
