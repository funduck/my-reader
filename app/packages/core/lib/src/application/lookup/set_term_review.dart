import '../../domain/lookup/ids.dart';
import '../../domain/lookup/term.dart';
import '../../domain/lookup/term_origin.dart';
import '../../ports/id_generator.dart';
import '../../ports/level_dictionary.dart';
import '../../ports/repositories.dart';

/// The scenario "put a word into the repetition / take it out" (T-139, B-012).
///
/// Works on a term key like `SetTermStatus` (see `termKey`) and, like it,
/// creates a term with no lookups and `origin: cheatSheet` when there is none.
/// For an existing term only `review` changes, and only if it differs. The
/// flag of a phrase is on `PhraseJournal.setReview`, not here.
class SetTermReview {
  /// Creates the scenario.
  new({required this._terms, required this._levels, required this._ids});

  final TermRepository _terms;
  final LevelDictionary _levels;
  final IdGenerator _ids;

  /// Sets `Term.review` of the term [normalized] of [language] to [review] and
  /// returns the term.
  ///
  /// Writes nothing when the term already has that value.
  Future<Term> call(
    String normalized, {
    required bool review,
    String language = 'en',
  }) async {
    final existing = await _terms.find(normalized, language);
    if (existing == null) {
      final term = Term(
        id: TermId(_ids.newId()),
        normalized: normalized,
        language: language,
        lookupCount: 0,
        eventIds: const [],
        origin: TermOrigin.cheatSheet,
        level: _levels.levelOf(normalized).level,
        review: review,
      );
      await _terms.save(term);
      return term;
    }
    if (existing.review == review) return existing;
    final term = existing.copyWith(review: review);
    await _terms.save(term);
    return term;
  }
}
