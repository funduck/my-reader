import 'package:core/domain_books.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'quiz_before_sheet.dart';

/// The controller of [book], reading the log and the clock of [ref].
QuizBeforeSheet buildQuizBeforeSheet(WidgetRef ref, BookId book) =>
    QuizBeforeSheet(
      book: book,
      cheatSheets: () => ref.read(cheatSheetLogProvider),
      now: () => ref.read(clockProvider).now(),
    );

/// Asks whether to take the quiz of the last cheat sheet before a new one
/// (T-144); null when the dialog is closed without a choice.
Future<QuizBeforeSheetChoice?> askQuizBeforeSheet(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return showDialog<QuizBeforeSheetChoice>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.quizBeforeSheetTitle),
      actions: [
        TextButton(
          key: const Key('reader-quiz-before-skip'),
          onPressed: () =>
              Navigator.of(context).pop(QuizBeforeSheetChoice.skip),
          child: Text(l10n.quizBeforeSheetSkip),
        ),
        FilledButton(
          key: const Key('reader-quiz-before-take'),
          onPressed: () =>
              Navigator.of(context).pop(QuizBeforeSheetChoice.takeQuiz),
          child: Text(l10n.quizBeforeSheetTake),
        ),
      ],
    ),
  );
}
