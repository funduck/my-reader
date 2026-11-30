import '../../../domain_books.dart';
import 'cheat_sheet_snapshot.dart';
import 'saved_cheat_sheet.dart';

/// Whether to offer the quiz after the cheat sheet [snapshot] (T-139, B-012)
/// to a reader at [position].
///
/// Yes when the snapshot exists, covers a piece (`to` is not null; a snapshot
/// saved before T-132 has none), the quiz was not passed or dismissed yet
/// (`quizAt` is null) and the reader has reached the end of the piece:
/// [position] is not before `to` (on it or after it, `Locator.isBefore`). A
/// position in another book never counts.
bool shouldOfferQuiz(CheatSheetSnapshot? snapshot, Locator position) {
  if (snapshot == null || snapshot.quizAt != null) return false;
  final to = snapshot.to;
  if (to == null || position.book != snapshot.book) return false;
  return !position.isBefore(to);
}

/// Whether to ask about the quiz before opening a new cheat sheet at
/// [position] (T-144, B-012).
///
/// Yes when [position] would build a new sheet (`savedCheatSheetFor` finds
/// nothing to show again) and the last [snapshot] still has an untaken quiz
/// ([hasUntakenQuiz]). When the saved sheet opens instead, nothing is asked.
bool shouldAskQuizBeforeNewSheet(
  CheatSheetSnapshot? snapshot,
  Locator position,
) => hasUntakenQuiz(snapshot) && savedCheatSheetFor(snapshot, position) == null;

/// Whether the last cheat sheet [snapshot] has words to check and its quiz was
/// neither passed nor dismissed (`quizAt` is null). Used where a new sheet is
/// always built ("Finish and start a new one" in the saved sheet).
bool hasUntakenQuiz(CheatSheetSnapshot? snapshot) =>
    snapshot != null &&
    snapshot.quizAt == null &&
    (snapshot.items.isNotEmpty || snapshot.lemmas.isNotEmpty);
