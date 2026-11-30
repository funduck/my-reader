import 'package:core/domain_books.dart';
import 'package:flutter/foundation.dart';

import 'position.dart';

/// What the list view tells the engine about itself; implemented by the view.
@internal
abstract interface class ViewportBridge {
  /// The first block that is at least partly on screen and the offset of the
  /// first visible character in it; `null` while nothing is laid out.
  /// `lineEnd` is the end of that line in the block text, when known.
  ({BlockPosition position, int? lineEnd})? firstVisible();
}

/// A chapter shown by the engine and where its list starts.
@immutable
final class ChapterState {
  /// Creates the state; [startBlock] is the block shown first.
  const new({
    required this.ref,
    required this.document,
    required this.startBlock,
    required this.text,
    required this.generation,
    required this.isLast,
    this.startOffset = 0,
  });

  /// The chapter, or `null` for a book without chapters.
  final ChapterRef? ref;

  /// Its content.
  final ContentDocument document;

  /// Index into [ContentDocument.blocks] of the block at the top on open.
  final int startBlock;

  /// Offset in the text of block [startBlock] of the first visible character.
  final int startOffset;

  /// The text of the chapter, for position conversions.
  final ChapterText text;

  /// Whether there is no chapter after this one.
  final bool isLast;

  /// Grows with every chapter switch or `SimpleReaderEngine.goTo`; the view
  /// uses it as a key so that the list is rebuilt at [startBlock].
  final int generation;
}
