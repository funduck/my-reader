import '../../../domain_books.dart';
import 'cheat_sheet_snapshot.dart';

/// The saved cheat sheet to show a reader standing at [position], or null
/// when a new one should be built from [position] (T-132).
///
/// The saved [snapshot] is shown when it knows where its piece ends
/// (`to != null`) and [position] is strictly before that place. In every other
/// case the answer is null: no snapshot, a snapshot saved before T-132 (no
/// `to`), a reader who got to the end of the piece or past it, or a [position]
/// that is not known. The snapshot and [position] must be of one book.
CheatSheetSnapshot? savedCheatSheetFor(
  CheatSheetSnapshot? snapshot,
  Locator? position,
) {
  final end = snapshot?.to;
  if (snapshot == null || end == null || position == null) return null;
  return position.isBefore(end) ? snapshot : null;
}
