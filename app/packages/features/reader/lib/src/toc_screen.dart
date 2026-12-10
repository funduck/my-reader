import 'package:core/domain_books.dart';
import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the [TocScreen] over the reader (T-169); completes with the entry
/// the reader tapped, `null` when the reader went back.
Future<TocEntry?> openTocScreen(
  BuildContext context, {
  required List<TocEntry> toc,
  required int? chapter,
}) => Navigator.of(context).push<TocEntry>(
  MaterialPageRoute(
    builder: (_) => TocScreen(toc: toc, chapter: chapter),
  ),
);

/// The table of contents as a screen of its own (T-169).
///
/// Entries are indented by their level; the entry of the current chapter is
/// selected and scrolled to the middle when the screen opens. A tap pops the
/// screen with the entry, "back" pops it with `null`.
class TocScreen extends StatefulWidget {
  /// Creates the screen; [chapter] is the index of the chapter being read,
  /// `null` while the position is unknown (nothing is selected).
  const new({required this.toc, required this.chapter, super.key});

  /// The entries shown.
  final List<TocEntry> toc;

  /// Index of the chapter being read.
  final int? chapter;

  @override
  State<TocScreen> createState() => _TocScreenState();
}

class _TocScreenState extends State<TocScreen> {
  final GlobalKey _currentKey = GlobalKey();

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
    final l10n = AppLocalizations.of(context);
    final rows = <(TocEntry, int)>[];
    void collect(List<TocEntry> entries, int depth) {
      for (final entry in entries) {
        rows.add((entry, depth));
        collect(entry.children, depth + 1);
      }
    }

    collect(widget.toc, 0);
    final index = widget.chapter;
    final current = index == null ? null : currentTocEntry(widget.toc, index);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.readerContents)),
      body: rows.isEmpty
          ? Center(child: Text(l10n.readerNoToc))
          : SingleChildScrollView(
              child: SafeArea(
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
                        onTap: () => Navigator.of(context).pop(entry),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
