import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

final Logger _log = Logger('QuizBeforeSheet');

/// The reader's answer to "You haven't taken the quiz for the last cheat
/// sheet".
enum QuizBeforeSheetChoice {
  /// Open the quiz, then the new cheat sheet.
  takeQuiz,

  /// Give the quiz up (`markQuizzed`) and open the new cheat sheet.
  skip,
}

/// Decides what happens when the reader presses the cheat sheet button
/// (T-144, B-012): a new sheet is not started before the quiz of the last one
/// was taken or skipped.
///
/// Without a `BuildContext`: the question and the quiz are passed in, so the
/// order of steps is tested without a widget.
class QuizBeforeSheet {
  /// Creates the controller for [book].
  new({required this.book, required this._cheatSheets, required this._now});

  /// The book whose cheat sheet is opened.
  final BookId book;

  final CheatSheetLog Function() _cheatSheets;
  final DateTime Function() _now;

  bool _busy = false;

  /// Opens the cheat sheet at [at] with [openSheet].
  ///
  /// When `shouldAskQuizBeforeNewSheet` holds for the last snapshot of the
  /// book and [at], and the quiz can be opened ([openQuiz] is not null), asks
  /// with [ask]: [QuizBeforeSheetChoice.takeQuiz] opens the quiz and then the
  /// sheet, whether the quiz was saved or not; [QuizBeforeSheetChoice.skip]
  /// writes `quizAt` and opens the sheet; a closed question (null) opens
  /// nothing. A log that cannot be read, or a write that fails, is logged and
  /// does not stand in the way of the sheet. A second call while one is
  /// running is ignored.
  Future<void> open({
    required Locator at,
    required Future<bool> Function()? openQuiz,
    required Future<QuizBeforeSheetChoice?> Function() ask,
    required VoidCallback openSheet,
  }) async {
    if (_busy) return;
    _busy = true;
    try {
      if (openQuiz == null || !await _shouldAsk(at)) {
        openSheet();
        return;
      }
      switch (await ask()) {
        case null:
          return;
        case QuizBeforeSheetChoice.skip:
          await _skip();
        case QuizBeforeSheetChoice.takeQuiz:
          if (!await _takeQuiz(openQuiz)) return;
      }
      openSheet();
    } finally {
      _busy = false;
    }
  }

  Future<bool> _shouldAsk(Locator at) async {
    try {
      final snapshot = await _cheatSheets().watch(book).first;
      return shouldAskQuizBeforeNewSheet(snapshot, at);
    } on Object catch (e, s) {
      _log.warning('Reading the cheat sheet of $book failed', e, s);
      return false;
    }
  }

  Future<void> _skip() async {
    try {
      await _cheatSheets().markQuizzed(book, _now());
    } on Object catch (e, s) {
      _log.warning('Saving "skip" for $book failed', e, s);
    }
  }

  /// Whether the flow goes on to the sheet: false when the quiz could not be
  /// opened.
  Future<bool> _takeQuiz(Future<bool> Function() openQuiz) async {
    try {
      await openQuiz();
      return true;
    } on Object catch (e, s) {
      _log.severe('Opening the quiz of $book failed', e, s);
      return false;
    }
  }
}
