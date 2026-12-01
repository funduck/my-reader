import 'package:core/domain_books.dart';
import 'package:flutter/foundation.dart';

import 'locator_range.dart';
import 'reader_marks.dart';

/// How long the engine pulses a `recent` highlight (T-124).
///
/// The engine animates [HighlightKind.recent] itself for this long from the
/// moment the set of `recent` marks changes, and takes the mark off at the
/// end. The caller drops `recent` from its highlights after the same time,
/// so the two agree without the engine reporting the end.
const Duration recentPulseDuration = Duration(milliseconds: 2500);

/// What a highlighted piece of text means (B-019).
///
/// The declaration order is the priority: where several kinds meet on one
/// word, the engine draws the kind that comes first.
enum HighlightKind {
  /// The word of the open translation and the place of a history link.
  focus,

  /// The word that was just translated: the engine pulses it for
  /// [recentPulseDuration] and then draws nothing (T-124).
  recent,

  /// A word the reader has looked up before, anywhere in the book.
  lookedUp,

  /// A word of the last cheat sheet, inside the piece of text it was made
  /// for (`ReaderHighlights.wordScopes`, T-146).
  cheatSheet,

  /// A word that is hard for the reader's level.
  difficult,
}

/// Everything the engine marks in the text: places and words by
/// [HighlightKind], and the [marks] in the margin.
///
/// [ranges] are places given as [Locator]s (they need a `quote`); [words] are
/// lemmas (lower case, as `TextAnalyzer.lemma` returns them) that the engine
/// looks for in the chapter on its own; [wordScopes] limit a kind of [words]
/// to a piece of the book (T-146); [marks] are signs on the margin, apart
/// from the words (T-133). The collections are not changed after
/// construction.
@immutable
final class ReaderHighlights {
  /// Creates highlights; both maps may omit kinds.
  const new({
    this.ranges = const {},
    this.words = const {},
    this.wordScopes = const {},
    this.marks = const [],
  });

  /// No highlights: passed to `ReaderEngine.highlight` it clears all.
  static const ReaderHighlights none = ReaderHighlights();

  /// Places by kind.
  final Map<HighlightKind, List<Locator>> ranges;

  /// Lemmas by kind: every form of such a word is marked.
  final Map<HighlightKind, Set<String>> words;

  /// Where the words of a kind are drawn (T-146): only between the ends of
  /// the range, both included. A kind without an entry is drawn in the whole
  /// book; an entry for a kind without words does nothing. A word outside the
  /// range is left to the kinds of lower priority.
  final Map<HighlightKind, LocatorRange> wordScopes;

  /// Signs on the margin, in no particular order; they do not take part in
  /// the priority of the kinds.
  final List<ReaderMark> marks;

  /// Whether nothing is marked: no kind has a place or a word, no mark.
  bool get isEmpty =>
      ranges.values.every((r) => r.isEmpty) &&
      words.values.every((w) => w.isEmpty) &&
      marks.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is ReaderHighlights &&
      _sameMap(ranges, other.ranges, listEquals<Locator>) &&
      _sameMap(words, other.words, setEquals<String>) &&
      _sameMap(wordScopes, other.wordScopes, (a, b) => a == b) &&
      listEquals(marks, other.marks);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered([
      for (final e in ranges.entries)
        Object.hash(e.key, Object.hashAll(e.value)),
    ]),
    Object.hashAllUnordered([
      for (final e in words.entries)
        Object.hash(e.key, Object.hashAllUnordered(e.value)),
    ]),
    Object.hashAllUnordered([
      for (final e in wordScopes.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAll(marks),
  );

  @override
  String toString() =>
      'ReaderHighlights(ranges: $ranges, words: $words, '
      'wordScopes: $wordScopes, marks: $marks)';
}

bool _sameMap<V>(
  Map<HighlightKind, V> a,
  Map<HighlightKind, V> b,
  bool Function(V, V) same,
) {
  if (a.length != b.length) return false;
  for (final MapEntry(:key, :value) in a.entries) {
    final other = b[key];
    if (other == null || !same(value, other)) return false;
  }
  return true;
}
