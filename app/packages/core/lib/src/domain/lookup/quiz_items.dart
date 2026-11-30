import 'package:meta/meta.dart';

import 'cheat_sheet_snapshot.dart';
import 'ids.dart';
import 'lookup_event.dart';
import 'phrase_lookup.dart';
import 'term.dart';
import 'term_status.dart';

/// What a [QuizItem] is: a word or a phrase.
enum QuizItemKind {
  /// A word or an expression looked up through the lookup sheet; its flag
  /// `review` is on the `Term` with the key [QuizItem.key].
  word,

  /// A phrase translated as a selection of several words; its flag `review`
  /// is on the entry of the phrase journal, [QuizItem.phraseId].
  phrase,
}

/// One question of the quiz after a cheat sheet (T-139, B-012): a word or a
/// phrase translated in the book after the cheat sheet was shown.
@immutable
final class QuizItem {
  /// Creates an item.
  const new({
    required this.kind,
    required this.key,
    required this.text,
    required this.translation,
    required this.at,
    this.sentence,
    this.phraseId,
    this.review = false,
  });

  /// Word or phrase.
  final QuizItemKind kind;

  /// Key of the term: `Term.normalized` (the lemma of a word, the lower-cased
  /// text of a phrase). One key is one item of a kind.
  final String key;

  /// The text as selected in the last translation.
  final String text;

  /// Translation from the last translation: the first sense of the event, the
  /// translation of the phrase entry.
  final String translation;

  /// The sentence of the last translation, if it was known: the context.
  final String? sentence;

  /// When the last translation was made (UTC).
  final DateTime at;

  /// Id of the phrase entry of the last translation; null for a word.
  final PhraseLookupId? phraseId;

  /// Whether the word (its `Term.review`) or the phrase entry is already in
  /// the repetition.
  final bool review;

  @override
  bool operator ==(Object other) =>
      other is QuizItem &&
      other.kind == kind &&
      other.key == key &&
      other.text == text &&
      other.translation == translation &&
      other.sentence == sentence &&
      other.at == at &&
      other.phraseId == phraseId &&
      other.review == review;

  @override
  int get hashCode =>
      Object.hash(kind, key, text, translation, sentence, at, phraseId, review);

  @override
  String toString() => 'QuizItem($kind, $key)';
}

/// Picks the questions of the quiz after the cheat sheet [snapshot].
///
/// An item is a word or a phrase translated in `snapshot.book` strictly after
/// `snapshot.shownAt`: from [events] (only those with a locator in the book
/// and a translation, that is, a non-empty list of senses) and from [phrases].
/// Those whose key (by [keyOf], that is `termKey` with the text analyzer) is
/// the key of a term in [terms] with the status `known` are left out.
///
/// One word is one item: translations with the same key and kind merge. The
/// item takes the text, the sentence, the translation and the time of the last
/// translation and stands where the first one stood, so the result goes in the
/// order the items were first translated. `QuizItem.review` of a word comes
/// from its term in [terms].
///
/// [events] and [phrases] come as the journals return them, newest first; of
/// two with the same time the one later in the list was made earlier. The
/// arguments are not changed.
List<QuizItem> selectQuizItems(
  CheatSheetSnapshot snapshot, {
  required Iterable<LookupEvent> events,
  required Iterable<PhraseLookup> phrases,
  required Iterable<Term> terms,
  required String Function(String text) keyOf,
}) {
  final known = <String>{};
  final reviewing = <String>{};
  for (final term in terms) {
    if (term.status == TermStatus.known) known.add(term.normalized);
    if (term.review) reviewing.add(term.normalized);
  }
  final candidates = <QuizItem>[
    for (final event in events)
      if (event.query.locator?.book == snapshot.book &&
          event.at.isAfter(snapshot.shownAt) &&
          event.result.senses.isNotEmpty)
        _fromEvent(event, keyOf, reviewing),
    for (final phrase in phrases)
      if (phrase.locator.book == snapshot.book &&
          phrase.at.isAfter(snapshot.shownAt))
        _fromPhrase(phrase, keyOf),
  ];
  // Oldest first; equal times: the later in the list was made earlier.
  final order = List<int>.generate(candidates.length, (i) => i)
    ..sort((a, b) {
      final byTime = candidates[a].at.compareTo(candidates[b].at);
      return byTime != 0 ? byTime : b.compareTo(a);
    });
  // Assigning an existing key keeps its place: first-translation order.
  final byKey = <(QuizItemKind, String), QuizItem>{};
  for (final i in order) {
    final item = candidates[i];
    if (!known.contains(item.key)) byKey[(item.kind, item.key)] = item;
  }
  return List.unmodifiable(byKey.values);
}

QuizItem _fromEvent(
  LookupEvent event,
  String Function(String) keyOf,
  Set<String> reviewing,
) {
  final text = event.query.text.trim();
  final key = keyOf(text);
  return QuizItem(
    kind: QuizItemKind.word,
    key: key,
    text: text,
    translation: event.result.senses.first.text,
    sentence: event.query.sentence,
    at: event.at,
    review: reviewing.contains(key),
  );
}

QuizItem _fromPhrase(PhraseLookup phrase, String Function(String) keyOf) {
  final text = phrase.text.trim();
  return QuizItem(
    kind: QuizItemKind.phrase,
    key: keyOf(text),
    text: text,
    translation: phrase.translation,
    sentence: phrase.sentence,
    at: phrase.at,
    phraseId: phrase.id,
    review: phrase.review,
  );
}
