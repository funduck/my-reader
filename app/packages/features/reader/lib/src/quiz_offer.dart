import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

final Logger _log = Logger('QuizOfferController');

/// Decides when the reader offers the quiz at the end of the cheat sheet
/// (T-141, B-012) and runs what follows.
///
/// The card is offered while `shouldOfferQuiz` holds for the last snapshot of
/// the book and the position of the reader, and the reader did not say "Not
/// now" to that snapshot. The log is fetched by [start], not before, so a port
/// that is not wired costs the reader the card and nothing else.
class QuizOfferController {
  /// Creates the controller; call [start] to begin watching.
  new({
    required this.book,
    required this._cheatSheets,
    required this._position,
    required this._now,
  });

  /// The book whose cheat sheet is watched.
  final BookId book;

  final CheatSheetLog Function() _cheatSheets;
  final ValueListenable<Locator?> _position;
  final DateTime Function() _now;

  final ValueNotifier<bool> _offered = ValueNotifier(false);
  StreamSubscription<CheatSheetSnapshot?>? _sub;
  CheatSheetSnapshot? _snapshot;
  DateTime? _declinedShownAt;
  bool _closed = false;

  /// Whether the card is shown now.
  ValueListenable<bool> get offered => _offered;

  /// Starts watching the log and the position.
  void start() {
    _position.addListener(_update);
    try {
      _sub = _cheatSheets().watch(book).listen(
        (snapshot) {
          _snapshot = snapshot;
          _update();
        },
        onError: (Object e, StackTrace s) =>
            _log.warning('Watching the cheat sheet log failed', e, s),
      );
    } on Object catch (e, s) {
      _log.warning('Starting the quiz offer failed', e, s);
    }
  }

  /// Stops watching; the card is not offered afterwards.
  Future<void> dispose() async {
    _closed = true;
    _position.removeListener(_update);
    await _sub?.cancel();
    _offered.dispose();
  }

  /// "Not now": hides the card and writes `quizAt` into the snapshot, so the
  /// quiz of this cheat sheet is not offered again. A failed write is logged;
  /// the card stays hidden until the next snapshot.
  Future<void> decline() async {
    final snapshot = _snapshot;
    if (snapshot == null) return;
    _declinedShownAt = snapshot.shownAt;
    _update();
    try {
      await _cheatSheets().markQuizzed(book, _now());
    } on Object catch (e, s) {
      _log.warning('Saving "not now" for $book failed', e, s);
    }
  }

  /// Where a new cheat sheet opens for a reader at [position] (T-151): not
  /// before the end of the last passed sheet (`nextCheatSheetFrom`).
  Locator? sheetStart(Locator? position) =>
      position == null ? null : nextCheatSheetFrom(_snapshot, book, position);

  /// Opens the quiz with [openQuiz]; when it was saved, asks with
  /// [askNext] whether to start the next cheat sheet and, if so, calls
  /// [startNext]. Going back from the quiz ends here.
  Future<void> takeQuiz({
    required Future<bool> Function() openQuiz,
    required Future<bool> Function() askNext,
    required VoidCallback startNext,
  }) async {
    final bool saved;
    try {
      saved = await openQuiz();
    } on Object catch (e, s) {
      _log.severe('Opening the quiz of $book failed', e, s);
      return;
    }
    if (_closed || !saved) return;
    if (await askNext() && !_closed) startNext();
  }

  void _update() {
    if (_closed) return;
    final snapshot = _snapshot;
    final position = _position.value;
    _offered.value =
        position != null &&
        snapshot != null &&
        snapshot.shownAt != _declinedShownAt &&
        shouldOfferQuiz(snapshot, position);
  }
}
