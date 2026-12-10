import 'dart:io';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';

final Logger _log = Logger('LibraryScreen');

/// The library: imported books with title, author and reading progress, and
/// a button that imports a new one.
class LibraryScreen extends ConsumerStatefulWidget {
  /// Creates the screen; [onOpenBook] is called when a book is tapped.
  ///
  /// [onOpenHistory] and [onOpenSettings] add the matching buttons to the
  /// app bar; without a callback the button is not shown.
  const new({
    required this.onOpenBook,
    this.onOpenHistory,
    this.onOpenSettings,
    super.key,
  });

  /// Opens the reader for the book.
  final void Function(BookId id) onOpenBook;

  /// Opens the history of lookups; without it the button is not shown.
  final VoidCallback? onOpenHistory;

  /// Opens the settings; without it the button is not shown.
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  bool _importing = false;

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final picker = ref.read(bookPickerProvider);
    final importBook = ref.read(importBookProvider);
    setState(() => _importing = true);
    String message;
    try {
      final path = await picker();
      if (path == null) {
        _log.fine('Import cancelled');
        return;
      }
      message = switch (await importBook(path)) {
        BookImported(:final book) => l10n.libraryAdded(book.metadata.title),
        BookAlreadyImported(:final book) => l10n.libraryAlreadyIn(
          book.metadata.title,
        ),
        BookUnsupported() => l10n.libraryUnsupportedFile,
      };
    } on FileSystemException catch (e, s) {
      _log.warning('Import failed', e, s);
      message = l10n.libraryCannotReadFile(e.message);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmDelete(Book book) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final removeBook = ref.read(removeBookProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.libraryDeleteBookTitle),
        content: Text(l10n.libraryDeleteBookBody(book.metadata.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await removeBook(book.id);
    } on Object catch (e, s) {
      _log.severe('Cannot remove ${book.id.value}', e, s);
      messenger.showSnackBar(SnackBar(content: Text('$e')));
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(l10n.libraryBookDeleted)));
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(libraryBooksProvider);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.libraryTitle),
        actions: [
          if (widget.onOpenHistory != null)
            IconButton(
              icon: const Icon(Icons.history),
              tooltip: l10n.libraryHistoryTooltip,
              onPressed: widget.onOpenHistory,
            ),
          if (widget.onOpenSettings != null)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: l10n.librarySettingsTooltip,
              onPressed: widget.onOpenSettings,
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _importing ? null : _import,
        icon: const Icon(Icons.add),
        label: Text(l10n.libraryImportBook),
      ),
      body: books.when(
        data: (items) => items.isEmpty
            ? Center(child: Text(l10n.libraryEmpty))
            : ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) => _BookTile(
                  book: items[i],
                  onTap: () => widget.onOpenBook(items[i].id),
                  onDelete: () => _confirmDelete(items[i]),
                ),
              ),
        error: (e, _) => Center(child: Text(l10n.libraryUnavailable('$e'))),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

enum _BookAction { delete }

/// A book row: tap opens the book; the "more" button and a long press open
/// the same menu.
class _BookTile extends ConsumerStatefulWidget {
  const new({required this.book, required this.onTap, required this.onDelete});

  final Book book;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  ConsumerState<_BookTile> createState() => _BookTileState();
}

class _BookTileState extends ConsumerState<_BookTile> {
  final GlobalKey<PopupMenuButtonState<_BookAction>> _menuKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final book = widget.book;
    final percent = ref.watch(bookPercentProvider(book.id)).value ?? 0;
    final author = book.metadata.author;
    return ListTile(
      title: Text(book.metadata.title),
      subtitle: author == null ? null : Text(author),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.commonPercent((percent * 100).round())),
          PopupMenuButton<_BookAction>(
            key: _menuKey,
            tooltip: l10n.libraryBookMenuTooltip,
            onSelected: (_) => widget.onDelete(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _BookAction.delete,
                child: Text(l10n.commonDelete),
              ),
            ],
          ),
        ],
      ),
      onTap: widget.onTap,
      onLongPress: () => _menuKey.currentState?.showButtonMenu(),
    );
  }
}
