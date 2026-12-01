// In-memory `CheatSheetLog` for the tests of `core` (it may not depend on
// `core_testing`, see `fakes.dart`).
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';

/// The last cheat sheet of each book; [failure] makes every call fail.
class MemoryCheatSheetLog implements CheatSheetLog {
  final Map<BookId, CheatSheetSnapshot> snapshots = {};

  /// Thrown (or emitted as a stream error) by every call when set.
  Exception? failure;

  @override
  Future<void> save(CheatSheetSnapshot snapshot) async {
    if (failure case final Exception error) throw error;
    snapshots[snapshot.book] = snapshot;
  }

  @override
  Future<void> markQuizzed(BookId book, DateTime at) async {
    final snapshot = snapshots[book];
    if (snapshot != null) snapshots[book] = snapshot.copyWith(quizAt: at);
  }

  @override
  Stream<CheatSheetSnapshot?> watch(BookId book) {
    if (failure case final Exception error) return Stream.error(error);
    return Stream.value(snapshots[book]);
  }
}
