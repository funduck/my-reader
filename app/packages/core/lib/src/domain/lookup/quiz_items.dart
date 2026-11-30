import 'package:meta/meta.dart';

import 'cheat_sheet_snapshot.dart';
import 'term.dart';
import 'term_status.dart';

/// One question of the quiz after a cheat sheet (T-139, T-143, B-012): a word
/// or an expression of the cheat sheet.
@immutable
final class QuizItem {
  /// Creates an item.
  const new({
    required this.key,
    required this.text,
    this.translation,
    this.sentence,
    this.review = false,
  });

  /// Key of the term: `Term.normalized` (by `termKey`). One key is one item.
  final String key;

  /// The word or expression as the cheat sheet showed it.
  final String text;

  /// Translation from the row of the cheat sheet; null when the row had none
  /// (the quiz then looks it up through the dictionaries).
  final String? translation;

  /// The quote from the book around the word (`CheatSheetItem.example`): the
  /// context; null when the row had none.
  final String? sentence;

  /// Whether the term (its `Term.review`) is already in the repetition.
  final bool review;

  @override
  bool operator ==(Object other) =>
      other is QuizItem &&
      other.key == key &&
      other.text == text &&
      other.translation == translation &&
      other.sentence == sentence &&
      other.review == review;

  @override
  int get hashCode => Object.hash(key, text, translation, sentence, review);

  @override
  String toString() => 'QuizItem($key)';
}

/// Picks the questions of the quiz after the cheat sheet [snapshot]: its rows
/// (`CheatSheetSnapshot.items`) in the order shown.
///
/// A row whose key (by [keyOf], that is `termKey` with the text analyzer) is
/// the key of a term in [terms] with the status `known` is left out; so are
/// the later rows with a key already taken, because the flag "to review" is
/// per term. The context is `CheatSheetItem.example`. A snapshot saved before
/// T-132 has no rows: its `lemmas` are the words, with no context and no
/// translation. `QuizItem.review` comes from the term in [terms].
///
/// Translations in the lookup journal do not matter: the quiz is about the
/// words of the cheat sheet. The arguments are not changed.
List<QuizItem> selectQuizItems(
  CheatSheetSnapshot snapshot, {
  required Iterable<Term> terms,
  required String Function(String text) keyOf,
}) {
  final known = <String>{};
  final reviewing = <String>{};
  for (final term in terms) {
    if (term.status == TermStatus.known) known.add(term.normalized);
    if (term.review) reviewing.add(term.normalized);
  }
  final rows = snapshot.items.isNotEmpty
      ? [
          for (final item in snapshot.items)
            (
              text: item.text.trim(),
              translation: _nonEmpty(item.translation),
              sentence: _nonEmpty(item.example),
            ),
        ]
      : [
          for (final lemma in snapshot.lemmas)
            (text: lemma.trim(), translation: null, sentence: null),
        ];
  final items = <String, QuizItem>{};
  for (final row in rows) {
    if (row.text.isEmpty) continue;
    final key = keyOf(row.text);
    if (known.contains(key) || items.containsKey(key)) continue;
    items[key] = QuizItem(
      key: key,
      text: row.text,
      translation: row.translation,
      sentence: row.sentence,
      review: reviewing.contains(key),
    );
  }
  return List.unmodifiable(items.values);
}

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
