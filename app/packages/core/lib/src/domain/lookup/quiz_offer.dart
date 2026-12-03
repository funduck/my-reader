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

/// The end of the last passed cheat sheet of [book] (T-151): `to` of
/// [snapshot] once its quiz was passed or dismissed (`quizAt` is set). `null`
/// without a snapshot of [book], without `quizAt` or without `to`.
Locator? passedCheatSheetEnd(CheatSheetSnapshot? snapshot, BookId book) {
  if (snapshot == null || snapshot.book != book) return null;
  if (snapshot.quizAt == null) return null;
  return snapshot.to;
}

/// The bound for a new sheet of [book] built from [from] (T-151): the end of
/// the passed sheet ([passedCheatSheetEnd]) when [from] is on it or after it,
/// so the paragraph that ends the old piece is not taken again. A sheet
/// started inside the old piece ("Finish and start a new one", T-132) has no
/// bound.
Locator? nextCheatSheetBound(
  CheatSheetSnapshot? snapshot,
  BookId book,
  Locator from,
) {
  final end = passedCheatSheetEnd(snapshot, book);
  return end != null && !from.isBefore(end) ? end : null;
}

/// Where the reader at [position] opens a new cheat sheet of [book] (T-151):
/// [position], or the end of the last passed sheet ([passedCheatSheetEnd])
/// when [position] is still before it. Opening at that end, the passed sheet
/// is not shown again (`savedCheatSheetFor`) and the new one follows it.
Locator nextCheatSheetFrom(
  CheatSheetSnapshot? snapshot,
  BookId book,
  Locator position,
) {
  final end = passedCheatSheetEnd(snapshot, book);
  return end != null && position.isBefore(end) ? end : position;
}
