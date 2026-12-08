import 'dart:ui';

import 'package:core/domain_books.dart';
import 'package:meta/meta.dart';

import 'reader_engine.dart';
import 'reader_marks.dart';

/// Something that happened in the reader and the app may react to.
///
/// Sealed: handle it with an exhaustive `switch`.
@immutable
sealed class ReaderEvent {
  const new();
}

/// The reading position changed (scroll or [ReaderEngine.goTo]); emitted
/// for saving progress.
final class PositionChanged extends ReaderEvent {
  /// Creates the event for the new position [locator].
  const new(this.locator, {this.middle});

  /// Current position, the start of the visible text.
  final Locator locator;

  /// The text on the line at the middle of the view's height (T-150): how far
  /// the reader has read, as opposed to where the screen starts. `null` when
  /// the engine does not tell.
  final Locator? middle;

  @override
  bool operator ==(Object other) =>
      other is PositionChanged &&
      other.locator == locator &&
      other.middle == middle;

  @override
  int get hashCode => Object.hash(PositionChanged, locator, middle);
}

/// The user selected a word or phrase and the selection is ready (T-1,
/// T-088): the finger or the mouse button was released after a hold, a drag
/// of a handle or a drag, or the "Translate" item of the selection toolbar was
/// chosen.
///
/// A word and a phrase come the same way. It is never sent for an
/// intermediate change of the selection.
final class TextSelected extends ReaderEvent {
  /// Creates the event; [context] defaults to [sentence].
  const new({
    required this.text,
    required this.at,
    required this.sentence,
    String? context,
  }) : context = context ?? sentence;

  /// Selected text as shown.
  final String text;

  /// Where the selection starts in the book.
  final Locator at;

  /// The sentence that contains the selection, as context for history.
  final String sentence;

  /// The passage around [sentence] (T-167): whole sentences before and after
  /// it, possibly from neighbouring paragraphs of the chapter, paragraphs
  /// joined by `\n`. Sent to online translators; not stored. Equal to
  /// [sentence] when the engine adds no neighbours.
  final String context;

  @override
  bool operator ==(Object other) =>
      other is TextSelected &&
      other.text == text &&
      other.at == at &&
      other.sentence == sentence &&
      other.context == context;

  @override
  int get hashCode => Object.hash(TextSelected, text, at, sentence, context);
}

/// The user reached the end of a chapter (basis for the chapter test, L-3).
final class ChapterFinished extends ReaderEvent {
  /// Creates the event for [chapter].
  const new(this.chapter);

  /// The chapter that was finished.
  final ChapterRef chapter;

  @override
  bool operator ==(Object other) =>
      other is ChapterFinished && other.chapter == chapter;

  @override
  int get hashCode => Object.hash(ChapterFinished, chapter);
}

/// The user tapped once anywhere in the view (T-087): on text, on a word, on
/// the margins or on the empty space under the chapter.
///
/// Not sent for a hold (it selects text), a drag or scroll, a double tap, a
/// tap that only clears a selection, or a tap on the view's own buttons. The
/// app uses it to show and hide the menu; later a tap near an edge can turn
/// pages.
final class ViewTapped extends ReaderEvent {
  /// Creates the event for a tap at [position] in a view of [size].
  const new({required this.position, required this.size});

  /// Where the tap landed, in the coordinates of the engine's view
  /// (`Offset.zero` is its top left corner).
  final Offset position;

  /// Size of the engine's view.
  final Size size;

  @override
  bool operator ==(Object other) =>
      other is ViewTapped && other.position == position && other.size == size;

  @override
  int get hashCode => Object.hash(ViewTapped, position, size);
}

/// The user tapped a [ReaderMark] in the margin (T-133).
///
/// Instead of a [ViewTapped]: a tap on a mark does not toggle the menu and
/// selects nothing. The app answers with a small menu at [position].
final class MarkTapped extends ReaderEvent {
  /// Creates the event for [mark], tapped at [position].
  const new({required this.mark, required this.position});

  /// The mark that was tapped, as it was passed in `ReaderHighlights.marks`.
  final ReaderMark mark;

  /// The centre of the mark on the screen, in global coordinates, so that a
  /// menu can open next to it.
  final Offset position;

  @override
  bool operator ==(Object other) =>
      other is MarkTapped && other.mark == mark && other.position == position;

  @override
  int get hashCode => Object.hash(MarkTapped, mark, position);
}
