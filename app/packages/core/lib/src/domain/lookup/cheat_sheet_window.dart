import '../../../domain_books.dart';
import 'cheat_sheet_snapshot.dart';

/// Whether a lookup of [lemma] at [at] falls into the window of the last cheat
/// sheet (B-029, decision 12).
///
/// The window is the piece `from..to` of [snapshot], ends included. The word
/// is in the window when the snapshot lists it (`lemmas`, compared in lower
/// case) and [at] is a place of the same book between `from` and `to`. A
/// snapshot without `from` and `to` (saved before T-132) covers the whole
/// book; without `to`, everything from `from` on. No snapshot or no [at]
/// means outside.
bool inCheatSheetWindow(
  CheatSheetSnapshot? snapshot,
  String lemma,
  Locator? at,
) {
  if (snapshot == null || at == null || at.book != snapshot.book) return false;
  final key = lemma.toLowerCase();
  if (!snapshot.lemmas.any((l) => l.toLowerCase() == key)) return false;
  final from = snapshot.from;
  final to = snapshot.to;
  if (from != null && at.comparePosition(from) < 0) return false;
  if (to != null && at.comparePosition(to) > 0) return false;
  return true;
}
