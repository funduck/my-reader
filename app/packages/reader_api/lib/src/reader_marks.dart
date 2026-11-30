import 'package:core/domain_books.dart';
import 'package:meta/meta.dart';

/// What a [ReaderMark] stands for.
///
/// The two kinds of one piece of text differ in shape, not only in colour:
/// the engine draws a different icon for each.
enum ReaderMarkKind {
  /// The place where the piece of the last cheat sheet starts (T-133).
  cheatSheetStart,

  /// The place where that piece ends.
  cheatSheetEnd,
}

/// A sign the engine draws in the margin next to the paragraph that holds
/// [at]; the text does not move.
///
/// A mark is not a highlight of words: it is passed in
/// `ReaderHighlights.marks`, and a tap on it comes back as a `MarkTapped`
/// event instead of a `ViewTapped`.
@immutable
final class ReaderMark {
  /// Creates a mark of [kind] at [at].
  const new({required this.kind, required this.at});

  /// What the mark stands for; the engine chooses its icon and its label.
  final ReaderMarkKind kind;

  /// The place in the book; a locator without a quote is placed by its
  /// `progression`.
  final Locator at;

  @override
  bool operator ==(Object other) =>
      other is ReaderMark && other.kind == kind && other.at == at;

  @override
  int get hashCode => Object.hash(ReaderMark, kind, at);

  @override
  String toString() => 'ReaderMark($kind, $at)';
}
