import 'dart:io';

import 'package:logging/logging.dart';

import '../domain/books/ids.dart';
import '../ports/repositories.dart';

/// Removes a book from the library: the book, its reading position and its
/// cheat sheet go with [BookRepository.remove]; the lookup history stays.
/// The copy of the file in [directory] is deleted too.
class RemoveBook {
  /// Creates the use case. [directory] is where imported files are copied.
  const new({required this.books, required this.directory});

  /// Library storage.
  final BookRepository books;

  /// Absolute path of the directory where book files are copied.
  final String directory;

  static final Logger _log = Logger('RemoveBook');

  /// Removes the book with [id]; does nothing if there is no such book.
  ///
  /// A missing file is not an error. If the file cannot be deleted the book
  /// is removed anyway and the error is logged. Only files inside
  /// [directory] are deleted.
  Future<void> call(BookId id) async {
    final book = await books.get(id);
    if (book == null) {
      _log.fine('Book ${id.value} is not in the library');
      return;
    }
    await books.remove(id);
    _log.info('Removed ${id.value} "${book.metadata.title}"');

    final path = book.filePath;
    if (!path.startsWith('$directory${Platform.pathSeparator}')) {
      _log.warning('Not deleting $path: outside of $directory');
      return;
    }
    try {
      await File(path).delete();
    } on PathNotFoundException {
      _log.fine('$path is already gone');
    } on FileSystemException catch (e, s) {
      _log.warning('Cannot delete $path', e, s);
    }
  }
}
