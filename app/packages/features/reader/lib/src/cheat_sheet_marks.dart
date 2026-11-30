import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:reader_api/reader_api.dart';

final Logger _log = Logger('CheatSheetMarksSource');

/// The margin marks of the last cheat sheet of a book (T-133): where its
/// piece starts and where it ends.
///
/// A snapshot without `from` (none was shown, or it was saved before T-132)
/// has no marks, because the menu of a mark opens the saved list at `from`;
/// one without `to` has the start mark only.
List<ReaderMark> cheatSheetMarks(CheatSheetSnapshot? snapshot) {
  final from = snapshot?.from;
  if (snapshot == null || from == null) return const [];
  final to = snapshot.to;
  return [
    ReaderMark(kind: ReaderMarkKind.cheatSheetStart, at: from),
    if (to != null) ReaderMark(kind: ReaderMarkKind.cheatSheetEnd, at: to),
  ];
}

/// Watches the cheat sheet log of one book and tells the owner the marks of
/// its last snapshot whenever they change; a new snapshot replaces the old
/// marks.
///
/// The log is fetched by [start], not before, so a port that is not wired
/// costs the reader its marks and nothing else.
class CheatSheetMarksSource {
  /// Creates the source; call [start] to begin watching.
  new({
    required this.book,
    required this._cheatSheets,
    required this.onChanged,
  });

  /// The book whose cheat sheet is watched.
  final BookId book;

  /// Called with the new marks after every change; not for a snapshot whose
  /// marks are the ones already given.
  final void Function(List<ReaderMark> marks) onChanged;

  final CheatSheetLog Function() _cheatSheets;

  StreamSubscription<CheatSheetSnapshot?>? _sub;
  bool _closed = false;
  List<ReaderMark> _marks = const [];
  Locator? _openAt;

  /// Where to open the saved list: the start of the piece of the last
  /// snapshot; `null` while there are no marks.
  Locator? get openAt => _openAt;

  /// Starts watching.
  void start() {
    try {
      _sub = _cheatSheets()
          .watch(book)
          .listen(
            _onSnapshot,
            onError: (Object e, StackTrace s) =>
                _log.warning('Watching the cheat sheet log failed', e, s),
          );
    } on Object catch (e, s) {
      // The reader works without the marks.
      _log.warning('Starting the cheat sheet marks failed', e, s);
    }
  }

  /// Stops watching; `onChanged` is not called afterwards.
  Future<void> dispose() async {
    _closed = true;
    await _sub?.cancel();
  }

  void _onSnapshot(CheatSheetSnapshot? snapshot) {
    if (_closed) return;
    final marks = cheatSheetMarks(snapshot);
    _openAt = marks.isEmpty ? null : snapshot?.from;
    if (listEquals(marks, _marks)) return;
    _marks = marks;
    onChanged(marks);
  }
}
