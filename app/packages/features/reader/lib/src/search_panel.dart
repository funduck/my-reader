import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

import 'book_search.dart';
import 'book_search_controller.dart';

/// The search part of the reader's left panel: a query field, the state of
/// the search and the hits with their context. A tap on a hit closes the
/// panel and moves the reader there; [onBack] goes back to the contents.
class SearchPanel extends StatefulWidget {
  /// Creates the panel.
  const new({
    required this.search,
    required this.toc,
    required this.onBack,
    super.key,
  });

  /// The search shown.
  final BookSearchController search;

  /// The table of contents, for the chapter of every hit.
  final List<TocEntry> toc;

  /// Goes back to the contents.
  final VoidCallback onBack;

  @override
  State<SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<SearchPanel> {
  late final TextEditingController _field = TextEditingController(
    text: widget.search.query,
  );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _submit() => unawaited(widget.search.search(_field.text));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 16, 0),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('reader-search-contents'),
                icon: const BackButtonIcon(),
                tooltip: l10n.readerContents,
                onPressed: widget.onBack,
              ),
              Expanded(
                child: TextField(
                  key: const ValueKey('reader-search-field'),
                  controller: _field,
                  autofocus: widget.search.query.isEmpty,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l10n.readerSearchHint,
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search),
                      tooltip: l10n.readerSearch,
                      onPressed: _submit,
                    ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: widget.search,
            builder: (context, _) => _results(context, l10n),
          ),
        ),
      ],
    );
  }

  Widget _results(BuildContext context, AppLocalizations l10n) {
    final search = widget.search;
    final hits = search.hits;
    final String? status;
    if (search.query.isEmpty) {
      status = null;
    } else if (search.searching) {
      status = l10n.readerSearchSearching;
    } else if (hits.isEmpty) {
      status = l10n.readerSearchNoMatches;
    } else if (search.truncated) {
      status = l10n.readerSearchTooMany(hits.length);
    } else {
      status = l10n.readerSearchMatches(hits.length);
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              status,
              key: const ValueKey('reader-search-status'),
              style: theme.textTheme.labelMedium,
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: hits.length,
            itemBuilder: (context, i) => _hitTile(context, hits[i], i),
          ),
        ),
      ],
    );
  }

  Widget _hitTile(BuildContext context, SearchHit hit, int index) {
    final theme = Theme.of(context);
    final chapter = currentTocEntry(widget.toc, hit.at.chapter.index)?.title;
    return ListTile(
      key: ValueKey('reader-search-hit-$index'),
      selected: widget.search.selected == index,
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: hit.before),
            TextSpan(
              text: hit.match,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                backgroundColor: theme.colorScheme.secondaryContainer,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
            TextSpan(text: hit.after),
          ],
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: chapter == null ? null : Text(chapter, maxLines: 1),
      onTap: () {
        Navigator.of(context).pop();
        unawaited(widget.search.select(index));
      },
    );
  }
}

/// The bar of the search mode, over the bottom of the text: back to where
/// the reader was, the previous and next hits, the list of hits, and leaving
/// the mode. Shown while [BookSearchController.active] and [visible]. Lies
/// in a `Stack` in the body of a `Scaffold`, whose drawer shows the list of
/// hits.
class SearchModeBar extends StatelessWidget {
  /// Creates the bar.
  const new({required this.search, required this.visible, super.key});

  /// The search whose hits the bar moves between.
  final BookSearchController search;

  /// Whether the bar may be shown (on a phone it gives way to the menu).
  final bool visible;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: 0,
    child: ListenableBuilder(
      listenable: search,
      builder: (context, _) {
        if (!search.active || !visible) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context);
        final selected = search.selected;
        final count = search.searching || search.truncated
            ? '${search.hits.length}+'
            : '${search.hits.length}';
        final bottom = MediaQuery.paddingOf(context).bottom;
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 8 + bottom),
            child: Material(
              key: const ValueKey('reader-search-bar'),
              elevation: 3,
              borderRadius: BorderRadius.circular(28),
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: l10n.readerSearchReturnTooltip,
                      child: TextButton.icon(
                        key: const ValueKey('reader-search-return'),
                        icon: const Icon(Icons.undo),
                        label: Text(l10n.readerSearchReturn),
                        onPressed: () => unawaited(search.returnBack()),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('reader-search-previous'),
                      icon: const Icon(Icons.keyboard_arrow_up),
                      tooltip: l10n.readerSearchPrevious,
                      onPressed: search.hasPrevious
                          ? () => unawaited(search.previous())
                          : null,
                    ),
                    TextButton(
                      key: const ValueKey('reader-search-results'),
                      onPressed: Scaffold.of(context).openDrawer,
                      child: Text(
                        selected == null
                            ? count
                            : l10n.readerSearchPosition(selected + 1, count),
                        semanticsLabel: l10n.readerSearchResults,
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('reader-search-next'),
                      icon: const Icon(Icons.keyboard_arrow_down),
                      tooltip: l10n.readerSearchNext,
                      onPressed: search.hasNext
                          ? () => unawaited(search.next())
                          : null,
                    ),
                    IconButton(
                      key: const ValueKey('reader-search-close'),
                      icon: const Icon(Icons.close),
                      tooltip: l10n.readerSearchClose,
                      onPressed: search.exit,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
