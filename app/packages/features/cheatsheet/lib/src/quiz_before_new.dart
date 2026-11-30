import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final Logger _log = Logger('QuizBeforeNewSheet');

/// The answer to "You haven't taken the quiz for the last cheat sheet".
enum QuizBeforeNewChoice {
  /// Open the quiz, then start the new sheet.
  takeQuiz,

  /// Give the quiz up (`markQuizzed`) and start the new sheet.
  skip,
}

/// Decides what "Finish and start a new one" does in the saved sheet
/// (T-144, B-012): a new sheet is not started before the quiz of the saved
/// one was taken or skipped.
///
/// Without a `BuildContext`: the question and the quiz are passed in.
class QuizBeforeNewSheet {
  /// Creates the controller for [book].
  new({required this.book, required this._cheatSheets, required this._now});

  /// The book whose saved sheet is finished.
  final BookId book;

  final CheatSheetLog Function() _cheatSheets;
  final DateTime Function() _now;

  bool _busy = false;

  /// Starts the new sheet with [startNew].
  ///
  /// When the last snapshot of the book has an untaken quiz (`hasUntakenQuiz`)
  /// and the quiz can be opened ([takeQuiz] is not null), asks with [ask]:
  /// [QuizBeforeNewChoice.takeQuiz] opens the quiz and then starts the sheet,
  /// whether the quiz was saved or not; [QuizBeforeNewChoice.skip] writes
  /// `quizAt` and starts the sheet; a closed question (null) starts nothing.
  /// A log that cannot be read or a failed write is logged and does not stand
  /// in the way. A second call while one is running is ignored.
  Future<void> run({
    required Future<void> Function()? takeQuiz,
    required Future<QuizBeforeNewChoice?> Function() ask,
    required VoidCallback startNew,
  }) async {
    if (_busy) return;
    _busy = true;
    try {
      if (takeQuiz == null || !await _untaken()) {
        startNew();
        return;
      }
      switch (await ask()) {
        case null:
          return;
        case QuizBeforeNewChoice.skip:
          await _skip();
        case QuizBeforeNewChoice.takeQuiz:
          try {
            await takeQuiz();
          } on Object catch (e, s) {
            _log.severe('Opening the quiz of $book failed', e, s);
            return;
          }
      }
      startNew();
    } finally {
      _busy = false;
    }
  }

  Future<bool> _untaken() async {
    try {
      return hasUntakenQuiz(await _cheatSheets().watch(book).first);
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
}

/// The controller of [book], reading the log and the clock of [ref].
QuizBeforeNewSheet buildQuizBeforeNewSheet(WidgetRef ref, BookId book) =>
    QuizBeforeNewSheet(
      book: book,
      cheatSheets: () => ref.read(cheatSheetLogProvider),
      now: () => ref.read(clockProvider).now(),
    );

/// Asks whether to take the quiz of the last cheat sheet before a new one;
/// null when the dialog is closed without a choice.
Future<QuizBeforeNewChoice?> askQuizBeforeNewSheet(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showDialog<QuizBeforeNewChoice>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.quizBeforeSheetTitle),
      actions: [
        TextButton(
          key: const Key('cheatsheet-quiz-before-skip'),
          onPressed: () => Navigator.of(context).pop(QuizBeforeNewChoice.skip),
          child: Text(l10n.quizBeforeSheetSkip),
        ),
        FilledButton(
          key: const Key('cheatsheet-quiz-before-take'),
          onPressed: () =>
              Navigator.of(context).pop(QuizBeforeNewChoice.takeQuiz),
          child: Text(l10n.quizBeforeSheetTake),
        ),
      ],
    ),
  );
}
