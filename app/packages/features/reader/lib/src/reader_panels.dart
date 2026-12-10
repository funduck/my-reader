import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'book_search_controller.dart';
import 'reading_session.dart';
import 'search_panel.dart';

/// The app bar that slides up out of the screen while it is hidden.
///
/// It stays in the tree (the `Scaffold` keeps its height), so the body does
/// not change; hidden, it takes no touches, focus or screen-reader reading.
class SlidingAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates the bar around [child].
  const new({required this.visible, required this.child, super.key});

  /// Whether the bar is on the screen.
  final bool visible;

  /// The app bar itself.
  final PreferredSizeWidget child;

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !visible,
    child: ExcludeFocus(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          offset: visible ? Offset.zero : const Offset(0, -1),
          child: child,
        ),
      ),
    ),
  );
}

/// The bottom panel that slides down out of the screen while it is hidden.
///
/// Like [SlidingAppBar], it stays in the tree; hidden, it takes no touches,
/// focus or screen-reader reading.
class SlidingPanel extends StatelessWidget {
  /// Creates the panel around [child].
  const new({required this.visible, required this.child, super.key});

  /// Whether the panel is on the screen.
  final bool visible;

  /// The content of the panel.
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !visible,
    child: ExcludeFocus(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          offset: visible ? Offset.zero : const Offset(0, 1),
          child: child,
        ),
      ),
    ),
  );
}

/// The progress of the book: a bar and the caption `<chapter> · 37%`.
///
/// The fraction comes from [bookFraction] (by the chapter lengths when they
/// are known); the chapter is the table of contents entry of the position.
/// Without an entry the caption is only the percent. The bar only shows the
/// progress: it cannot be dragged.
class ProgressPanel extends StatelessWidget {
  /// Creates the panel.
  const new({
    required this.toc,
    required this.chapterCount,
    required this.position,
    required this.lengths,
    super.key,
  });

  /// The table of contents, for the chapter title.
  final List<TocEntry> toc;

  /// Number of chapters in the spine.
  final int chapterCount;

  /// The position shown.
  final ValueListenable<Locator?> position;

  /// Text length of every chapter, `null` until measured.
  final ValueListenable<List<int>?> lengths;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    // Above the system navigation bar.
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Material(
      color: theme.colorScheme.surface,
      elevation: 3,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8 + bottom),
        child: ListenableBuilder(
          listenable: Listenable.merge([position, lengths]),
          builder: (context, _) {
            final at = position.value;
            final fraction = at == null
                ? 0.0
                : bookFraction(
                    at,
                    chapterCount: chapterCount,
                    chapterLengths: lengths.value,
                  );
            final percent = l10n.commonPercent((fraction * 100).round());
            final title = at == null
                ? null
                : currentTocEntry(toc, at.chapter.index)?.title;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title == null
                      ? percent
                      : l10n.readerProgressWithTitle(title, percent),
                  style: theme.textTheme.labelMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: fraction,
                  semanticsLabel: l10n.readerProgress,
                  semanticsValue: percent,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The left panel of the reader (B-024): links to the search, the cheat
/// sheet, history and settings, then the table of contents. The entry of the
/// current chapter is selected and scrolled into view when the drawer opens.
/// The "Search" link turns the panel into the [SearchPanel]; in the search
/// mode the panel opens on it.
class TocDrawer extends StatefulWidget {
  /// Creates the drawer.
  const new({
    required this.toc,
    required this.chapter,
    required this.onSelect,
    this.onOpenCheatSheet,
    this.onOpenHistory,
    this.onOpenSettings,
    this.search,
    super.key,
  });

  /// The search in the book; `null` hides the "Search" link.
  final BookSearchController? search;

  /// Called by the "Cheat sheet" link after the drawer closes; `null` hides
  /// the link.
  final VoidCallback? onOpenCheatSheet;

  /// Called by the "History" link after the drawer closes; `null` hides it.
  final VoidCallback? onOpenHistory;

  /// Called by the "Settings" link after the drawer closes; `null` hides it.
  final VoidCallback? onOpenSettings;

  /// The entries shown.
  final List<TocEntry> toc;

  /// Index of the chapter being read, `null` while the position is unknown.
  final ValueListenable<int?> chapter;

  /// Called with the entry the reader tapped.
  final void Function(TocEntry entry) onSelect;

  @override
  State<TocDrawer> createState() => _TocDrawerState();
}

class _TocDrawerState extends State<TocDrawer> {
  final GlobalKey _currentKey = GlobalKey();
  late bool _searching = widget.search?.active ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final current = _currentKey.currentContext;
      if (current != null) {
        Scrollable.ensureVisible(current, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = <(TocEntry, int)>[];
    void collect(List<TocEntry> entries, int depth) {
      for (final entry in entries) {
        rows.add((entry, depth));
        collect(entry.children, depth + 1);
      }
    }

    collect(widget.toc, 0);
    final index = widget.chapter.value;
    final current = index == null ? null : currentTocEntry(widget.toc, index);
    final l10n = AppLocalizations.of(context);
    final search = widget.search;
    if (_searching && search != null) {
      return Drawer(
        child: SafeArea(
          child: SearchPanel(
            search: search,
            toc: widget.toc,
            onBack: () => setState(() => _searching = false),
          ),
        ),
      );
    }
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._links(context, l10n),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                l10n.readerContents,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Expanded(child: _toc(rows, current, l10n)),
          ],
        ),
      ),
    );
  }

  List<Widget> _links(BuildContext context, AppLocalizations l10n) {
    Widget link(String key, IconData icon, String label, VoidCallback open) =>
        ListTile(
          key: ValueKey('reader-drawer-$key'),
          leading: Icon(icon),
          title: Text(label),
          onTap: () {
            Navigator.of(context).pop();
            open();
          },
        );
    final cheatSheet = widget.onOpenCheatSheet;
    final history = widget.onOpenHistory;
    final settings = widget.onOpenSettings;
    final links = [
      if (widget.search != null)
        ListTile(
          key: const ValueKey('reader-drawer-search'),
          leading: const Icon(Icons.search),
          title: Text(l10n.readerSearch),
          onTap: () => setState(() => _searching = true),
        ),
      if (cheatSheet != null)
        link(
          'cheatSheet',
          Icons.lightbulb_outline,
          l10n.readerCheatSheet,
          cheatSheet,
        ),
      if (history != null)
        link('history', Icons.history, l10n.readerHistory, history),
      if (settings != null)
        link(
          'settings',
          Icons.settings_outlined,
          l10n.readerSettings,
          settings,
        ),
    ];
    return links.isEmpty ? links : [...links, const Divider()];
  }

  Widget _toc(
    List<(TocEntry, int)> rows,
    TocEntry? current,
    AppLocalizations l10n,
  ) => rows.isEmpty
      ? Center(child: Text(l10n.readerNoToc))
      : SingleChildScrollView(
          child: Column(
            children: [
              for (final (entry, depth) in rows)
                ListTile(
                  key: identical(entry, current) ? _currentKey : null,
                  contentPadding: EdgeInsetsDirectional.only(
                    start: 16.0 + 16.0 * depth,
                    end: 16,
                  ),
                  selected: identical(entry, current),
                  title: Text(
                    entry.title,
                    style: identical(entry, current)
                        ? const TextStyle(fontWeight: FontWeight.bold)
                        : null,
                  ),
                  onTap: () => widget.onSelect(entry),
                ),
            ],
          ),
        );
}

/// The progress of the book of [session] (T-104), laid out in a column under
/// the text: on a desktop the panel is always shown and must not cover it.
Widget readerProgressBar(ReadingSession session) => ProgressPanel(
  toc: session.opened?.toc ?? const [],
  chapterCount: session.opened?.spine.length ?? 0,
  position: session.position,
  lengths: session.lengths,
);

/// The sliding bottom panel with the progress of the book of [session]
/// (T-104); on a phone it lies over the text, so the text does not move.
Widget readerProgressPanel(ReadingSession session, {required bool visible}) =>
    Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SlidingPanel(visible: visible, child: readerProgressBar(session)),
    );
