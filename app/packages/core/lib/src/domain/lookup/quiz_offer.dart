import '../../../domain_books.dart';
import 'cheat_sheet_snapshot.dart';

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
