import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show AsyncNotifierProviderFamily;
import 'package:logging/logging.dart';

import 'quiz_state.dart';

/// The quiz of one book: [QuizController] over a [QuizState].
///
/// The items are chosen once, when the screen opens; the state lives while the
/// screen does.
final AsyncNotifierProviderFamily<QuizController, QuizState, BookId>
quizProvider = AsyncNotifierProvider.autoDispose
    .family<QuizController, QuizState, BookId>(
      QuizController.new,
      name: 'quizProvider',
    );

/// Steps of the quiz and its "Save".
///
/// The screen only draws the state and calls these methods.
class QuizController extends AsyncNotifier<QuizState> {
  /// Creates the controller of the quiz about [bookId].
  new(this.bookId);

  /// The book the quiz is about.
  final BookId bookId;

  static final Logger _log = Logger('QuizController');

  @override
  Future<QuizState> build() async {
    final snapshot = await ref.read(cheatSheetLogProvider).watch(bookId).first;
    // No cheat sheet, nothing to ask.
    if (snapshot == null) return QuizState.start(const []);
    final events = await ref
        .read(lookupJournalProvider)
        .watch(LookupFilter(book: bookId))
        .first;
    final phrases = await ref.read(phraseJournalProvider).byBook(bookId);
    final terms = await ref.read(termRepositoryProvider).watchAll().first;
    final analyzer = ref.read(textAnalyzerProvider);
    return QuizState.start(
      selectQuizItems(
        snapshot,
        events: events,
        phrases: phrases,
        terms: terms,
        keyOf: (text) => termKey(analyzer, text),
      ),
    );
  }

  void _update(QuizState Function(QuizState state) change) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(change(current));
  }

  /// Shows the translation of the current card.
  void reveal() => _update((s) => s.reveal());

  /// Answers the current card: "Remember" or "Don't remember".
  void answer({required bool remembered}) =>
      _update((s) => s.answer(remembered: remembered));

  /// Sets the "to review" flag of the item [index].
  void setReview(int index, {required bool review}) =>
      _update((s) => s.setReview(index, review: review));

  /// Writes the changed flags, then marks the quiz of the cheat sheet done.
  ///
  /// Returns whether everything was written; on a failure the state says so
  /// (`QuizState.saveFailed`) and nothing is lost: the user can try again.
  /// An empty quiz only marks the cheat sheet.
  Future<bool> save() async {
    final current = state.value;
    if (current == null || current.saving) return false;
    state = AsyncData(current.copyWith(saving: true, saveFailed: false));
    try {
      await _writeFlags(current.changes);
      await ref
          .read(cheatSheetLogProvider)
          .markQuizzed(bookId, ref.read(clockProvider).now());
      if (ref.mounted) state = AsyncData(current.copyWith(saving: false));
      return true;
    } on Object catch (error, stack) {
      _log.warning('Cannot save the quiz', error, stack);
      if (ref.mounted) {
        state = AsyncData(current.copyWith(saving: false, saveFailed: true));
      }
      return false;
    }
  }

  Future<void> _writeFlags(List<QuizChange> changes) async {
    for (final (:item, :review) in changes) {
      switch (item.kind) {
        case QuizItemKind.word:
          await ref.read(setTermReviewProvider).call(item.key, review: review);
        case QuizItemKind.phrase:
          final id = item.phraseId;
          if (id == null) continue;
          await ref.read(phraseJournalProvider).setReview(id, review: review);
      }
    }
  }
}
