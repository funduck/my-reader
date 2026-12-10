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

/// The left panel of the reader (B-024, T-169): only links, in this order:
/// search, contents, cheat sheet, history, settings, library. A link closes
/// the panel and opens its place; the contents are a screen of their own
/// (`TocScreen`). The "Search" link turns the panel into the [SearchPanel];
/// in the search mode the panel opens on it.
class TocDrawer extends StatefulWidget {
  /// Creates the drawer.
  const new({
    required this.toc,
    required this.onOpenToc,
    this.onOpenCheatSheet,
    this.onOpenHistory,
    this.onOpenSettings,
    this.onOpenLibrary,
    this.search,
    super.key,
  });

  /// The search in the book; `null` hides the "Search" link.
  final BookSearchController? search;

  /// The table of contents, for the chapter titles of the search hits.
  final List<TocEntry> toc;

  /// Called by the "Contents" link after the drawer closes.
  final VoidCallback onOpenToc;

  /// Called by the "Cheat sheet" link after the drawer closes; `null` hides
  /// the link.
  final VoidCallback? onOpenCheatSheet;

  /// Called by the "History" link after the drawer closes; `null` hides it.
  final VoidCallback? onOpenHistory;

  /// Called by the "Settings" link after the drawer closes; `null` hides it.
  final VoidCallback? onOpenSettings;

  /// Called by the "Library" link after the drawer closes; `null` hides it.
  final VoidCallback? onOpenLibrary;

  @override
  State<TocDrawer> createState() => _TocDrawerState();
}

class _TocDrawerState extends State<TocDrawer> {
  late bool _searching = widget.search?.active ?? false;

  @override
  Widget build(BuildContext context) {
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
        child: ListView(
          children: _links(context, AppLocalizations.of(context)),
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
    final library = widget.onOpenLibrary;
    return [
      if (widget.search != null)
        ListTile(
          key: const ValueKey('reader-drawer-search'),
          leading: const Icon(Icons.search),
          title: Text(l10n.readerSearch),
          onTap: () => setState(() => _searching = true),
        ),
      link('toc', Icons.toc, l10n.readerContents, widget.onOpenToc),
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
      if (library != null)
        link(
          'library',
          Icons.local_library_outlined,
          l10n.readerLibrary,
          library,
        ),
    ];
  }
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
