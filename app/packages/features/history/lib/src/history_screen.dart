import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'phrases_tab.dart';
import 'providers.dart';
import 'review_filter.dart';

/// History of lookups. The "Words" tab lists terms, the most recently looked
/// up first, with a counter and the book (no translation: dictionary senses
/// may hold markup); a term expands to all its contexts. A "Known" filter shows
/// the terms marked known, also those never looked up (marked from the cheat
/// sheet); a known term has a check button that takes the mark off, with
/// "Undo". A "To review" filter shows the terms on the review list; a row has
/// a bookmark button that puts it on / takes it off. The "Phrases" tab lists
/// translated phrases, with the same filter and button.
class HistoryScreen extends ConsumerStatefulWidget {
  /// Creates the screen; [onOpenLocation], if given, is called when a context
  /// with a place in a book is tapped.
  const new({this.onOpenLocation, super.key});

  /// Opens the book at the place of a lookup.
  final void Function(Locator locator)? onOpenLocation;

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  BookId? _book;
  bool _knownOnly = false;
  bool _reviewOnly = false;

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(historyProvider(_book));
    final books = ref.watch(historyBooksProvider).value ?? const <Book>[];
    final l10n = AppLocalizations.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.historyTitle),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.historyTabWords),
              Tab(text: l10n.historyTabPhrases),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _words(entries, books),
            PhrasesTab(onOpenLocation: widget.onOpenLocation),
          ],
        ),
      ),
    );
  }

  Widget _words(AsyncValue<List<HistoryEntry>> entries, List<Book> books) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 10,
                ),
                child: ToggleButton(
                  key: const Key('history-known-filter'),
                  label: l10n.commonKnown,
                  selected: _knownOnly,
                  onChanged: (on) => setState(() => _knownOnly = on),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 10,
                ),
                child: ToggleButton(
                  key: const Key('history-review-filter'),
                  label: l10n.historyReviewFilter,
                  selected: _reviewOnly,
                  onChanged: (on) => setState(() => _reviewOnly = on),
                ),
              ),
              if (books.isNotEmpty) ...[
                _chip(l10n.historyAllBooks, _book == null, () => _select(null)),
                for (final b in books)
                  _chip(b.metadata.title, _book == b.id, () => _select(b.id)),
              ],
            ],
          ),
        ),
        Expanded(
          child: entries.when(
            data: (all) {
              final items = filterHistoryEntries(
                all,
                knownOnly: _knownOnly,
                reviewOnly: _reviewOnly,
              );
              if (items.isEmpty) {
                return Center(
                  child: Text(
                    _reviewOnly
                        ? l10n.historyNoReview
                        : _knownOnly
                        ? l10n.historyNoKnownWords
                        : l10n.historyNoLookups,
                  ),
                );
              }
              return ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) => _TermTile(
                  key: ValueKey(items[i].term.id),
                  entry: items[i],
                  onOpenLocation: widget.onOpenLocation,
                ),
              );
            },
            error: (e, _) => Center(child: Text(l10n.historyUnavailable('$e'))),
            loading: () => const Center(child: CircularProgressIndicator()),
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
    child: ToggleButton(
      label: label,
      selected: selected,
      onChanged: (_) => onTap(),
    ),
  );

  void _select(BookId? id) => setState(() => _book = id);
}

class _TermTile extends ConsumerWidget {
  const new({required this.entry, required this.onOpenLocation, super.key});

  static final Logger _log = Logger('HistoryScreen');

  final HistoryEntry entry;
  final void Function(Locator locator)? onOpenLocation;

  /// Takes the "known" mark off and offers to put it back. The row leaves the
  /// list as soon as the term changes, so everything the "Undo" needs is
  /// captured before.
  void _unmark(BuildContext context, WidgetRef ref) {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final setStatus = ref.read(setTermStatusProvider);
    final word = entry.term.normalized;
    final language = entry.term.language;
    Future<void> set(TermStatus status) async {
      try {
        await setStatus(word, status, language: language);
      } on Object catch (error, stack) {
        _log.warning('Marking "$word" failed', error, stack);
      }
    }

    unawaited(set(TermStatus.learning));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.historyKnownRemoved(word)),
          persist: false,
          action: SnackBarAction(
            label: l10n.commonUndo,
            onPressed: () => unawaited(set(TermStatus.known)),
          ),
        ),
      );
  }

  /// Puts the term on / takes it off the review list.
  Future<void> _toggleReview(WidgetRef ref) async {
    final word = entry.term.normalized;
    try {
      await ref.read(setTermReviewProvider)(
        word,
        review: !entry.term.review,
        language: entry.term.language,
      );
    } on Object catch (error, stack) {
      _log.warning('Marking "$word" for review failed', error, stack);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final term = entry.term;
    final book = entry.book;
    final known = term.status == TermStatus.known;
    final trailing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (term.lookupCount > 0)
          Text(l10n.historyLookupCount(term.lookupCount)),
        ReviewButton(
          review: term.review,
          tooltipOn: l10n.historyReviewRemove,
          tooltipOff: l10n.historyReviewAdd,
          onPressed: () => unawaited(_toggleReview(ref)),
        ),
        if (known)
          // On, with a check mark; pressing it takes the mark off.
          Tooltip(
            message: l10n.historyRemoveKnownTooltip,
            excludeFromSemantics: true,
            child: ToggleButton(
              key: const Key('history-unmark-known'),
              label: l10n.commonKnown,
              selected: true,
              onChanged: (_) => _unmark(context, ref),
            ),
          ),
      ],
    );
    final subtitle = book == null ? null : Text(book.metadata.title);
    if (entry.contexts.isEmpty) {
      return ListTile(
        title: Text(term.normalized),
        subtitle: subtitle,
        trailing: trailing,
      );
    }
    return ExpansionTile(
      title: Text(term.normalized),
      subtitle: subtitle,
      trailing: trailing,
      children: [
        for (final c in entry.contexts)
          ListTile(
            dense: true,
            title: Text(c.sentence),
            subtitle: _contextSubtitle(context, c),
            onTap: switch ((onOpenLocation, c.event.query.locator)) {
              (final open?, final locator?) => () => open(locator),
              _ => null,
            },
          ),
      ],
    );
  }
}

/// Under a context sentence: the gloss (translation and note) in the small
/// style, then the date. The gloss is absent when the event has none.
Widget _contextSubtitle(BuildContext context, HistoryContext c) {
  final gloss = c.event.contextGloss;
  final date = Text(formatHistoryDate(c.event.at));
  if (gloss == null) return date;
  final style = Theme.of(context).textTheme.bodySmall;
  final note = gloss.note;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        note == null ? gloss.translation : '${gloss.translation}. $note',
        key: const Key('history-context-gloss'),
        style: style,
      ),
      date,
    ],
  );
}
