import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show AsyncNotifierProviderFamily;
import 'package:logging/logging.dart';

import 'quiz_gloss.dart';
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

  final CancelToken _cancel = CancelToken();

  @override
  Future<QuizState> build() async {
    ref.onDispose(_cancel.cancel);
    final snapshot = await ref.read(cheatSheetLogProvider).watch(bookId).first;
    // No cheat sheet, nothing to ask.
    if (snapshot == null) return QuizState.start(const []);
    final terms = await ref.read(termRepositoryProvider).watchAll().first;
    final analyzer = ref.read(textAnalyzerProvider);
    return QuizState.start(
      selectQuizItems(
        snapshot,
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

  /// Answers the current card: "Remember" goes on, "Don't remember" shows
  /// the translation (see [QuizState.answer]).
  ///
  /// A row of the cheat sheet without a translation gets it from the
  /// dictionaries: the card shows "loading" until the chain answers.
  void answer({required bool remembered}) {
    final current = state.value;
    if (current == null || current.current == null) return;
    final index = current.index;
    _update((s) => s.answer(remembered: remembered));
    if (!remembered && current.glossOf(index) == null) {
      unawaited(_loadGloss(index));
    }
  }

  /// Goes from a shown translation to the next card.
  void next() => _update((s) => s.next());

  Future<void> _loadGloss(int index) async {
    _setGloss(index, const GlossLoading());
    final gloss = await _lookupGloss(state.requireValue.items[index].text);
    // The screen can be closed while the dictionaries answer.
    if (ref.mounted) _setGloss(index, gloss);
  }

  void _setGloss(int index, QuizGloss gloss) =>
      _update((s) => s.withGloss(index, gloss));

  /// The first sense of [text] through the provider chain, as the cheat sheet
  /// does (`itemGlossProvider`); nothing is written to the history.
  Future<QuizGloss> _lookupGloss(String text) async {
    try {
      final profiles = ref.read(profileRepositoryProvider);
      final chain = ProviderChain(
        providers: ref.read(lookupProvidersProvider),
        profiles: profiles,
      );
      final profile = await profiles.get();
      final result = await chain.lookup(
        LookupQuery(text: text, mode: profile.mode),
        cancel: _cancel,
      );
      return switch (result) {
        ChainSuccess(:final result) when result.senses.isNotEmpty => GlossFound(
          result.senses.first.text,
        ),
        ChainSuccess() || ChainFailure() => const GlossMissing(),
      };
    } on Object catch (error, stack) {
      _log.warning('Cannot look up "$text"', error, stack);
      return const GlossMissing();
    }
  }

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
      await ref.read(setTermReviewProvider).call(item.key, review: review);
    }
  }
}
