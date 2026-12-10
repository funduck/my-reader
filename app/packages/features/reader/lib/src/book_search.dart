import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

final Logger _log = Logger('BookSearch');

/// The most matches one search collects; the rest of the book is not read.
const int maxSearchHits = 500;

/// Characters of context kept on each side of a match in [SearchHit].
const int searchContextLength = 40;

/// Plain text of [document] as the reader draws it: the texts of the blocks
/// joined by `\n` (a quote or a list joins its parts by `\n` too; an image
/// gives its `alt`). The same text that `reader_simple` measures
/// `progression` and finds a `TextQuote` in.
String chapterSearchText(ContentDocument document) =>
    document.blocks.map(_blockText).join('\n');

String _blockText(Block block) => switch (block) {
  ParagraphBlock(:final inlines) => _inlinesText(inlines),
  HeadingBlock(:final inlines) => _inlinesText(inlines),
  QuoteBlock(:final blocks) => blocks.map(_blockText).join('\n'),
  ListBlock(:final items) => items.map(_inlinesText).join('\n'),
  ImageBlock(:final alt) => alt ?? '',
};

String _inlinesText(List<Inline> inlines) => inlines
    .map(
      (inline) => switch (inline) {
        TextInline(:final text) => text,
        ItalicInline(:final children) => _inlinesText(children),
        BoldInline(:final children) => _inlinesText(children),
        LinkInline(:final children) => _inlinesText(children),
      },
    )
    .join();

/// The pattern of [query]: case is ignored and a run of whitespace in the
/// query matches any run of whitespace (a line break included); `null` for a
/// query of only whitespace.
RegExp? searchPattern(String query) {
  final words = query.trim().split(RegExp(r'\s+'));
  if (words.first.isEmpty) return null;
  return RegExp(
    words.map(RegExp.escape).join(r'\s+'),
    caseSensitive: false,
    unicode: true,
  );
}

/// One match of a search.
@immutable
final class SearchHit {
  /// Creates the hit.
  const new({
    required this.at,
    required this.before,
    required this.match,
    required this.after,
  });

  /// Where the match is: its chapter, the fraction of the chapter text before
  /// it and a `TextQuote` of the matched text, so that the engine can both
  /// go to it and highlight it.
  final Locator at;

  /// Text before the match, whitespace collapsed, `…` first when cut.
  final String before;

  /// The matched text as it stands in the book, whitespace collapsed.
  final String match;

  /// Text after the match, whitespace collapsed, `…` last when cut.
  final String after;

  @override
  bool operator ==(Object other) =>
      other is SearchHit &&
      other.at == at &&
      other.before == before &&
      other.match == match &&
      other.after == after;

  @override
  int get hashCode => Object.hash(at, before, match, after);

  @override
  String toString() => 'SearchHit($at, "$before[$match]$after")';
}

/// The matches of [pattern] in [text] of chapter [chapter] of [book], at
/// most [limit].
List<SearchHit> searchChapterText(
  String text,
  RegExp pattern, {
  required BookId book,
  required ChapterRef chapter,
  int limit = maxSearchHits,
}) {
  final hits = <SearchHit>[];
  for (final m in pattern.allMatches(text)) {
    if (hits.length >= limit) break;
    if (m.end == m.start) continue;
    hits.add(
      SearchHit(
        at: Locator(
          book: book,
          chapter: chapter,
          progression: text.isEmpty
              ? 0
              : (m.start / text.length).clamp(0.0, 1.0),
          quote: TextQuote.fromText(text, m.start, m.end),
        ),
        before: _contextBefore(text, m.start),
        match: _collapse(text.substring(m.start, m.end)),
        after: _contextAfter(text, m.end),
      ),
    );
  }
  return hits;
}

final RegExp _spaces = RegExp(r'\s+');

String _collapse(String text) => text.replaceAll(_spaces, ' ');

String _contextBefore(String text, int start) {
  final from = start - searchContextLength;
  if (from <= 0) return _collapse(text.substring(0, start)).trimLeft();
  var piece = text.substring(from, start);
  // Drop the word cut in half.
  final space = piece.indexOf(_spaces);
  if (space >= 0) piece = piece.substring(space);
  return '…${_collapse(piece).trimLeft()}';
}

String _contextAfter(String text, int end) {
  final to = end + searchContextLength;
  if (to >= text.length) return _collapse(text.substring(end)).trimRight();
  var piece = text.substring(end, to);
  // Drop the word cut in half.
  final cut = _spaces.allMatches(piece).lastOrNull?.start ?? 0;
  if (cut > 0) piece = piece.substring(0, cut);
  return '${_collapse(piece).trimRight()}…';
}

/// Searches one open book; keeps the text of each chapter once read, so the
/// next search does not parse the book again.
final class BookSearchIndex {
  /// Creates the index of [book] with id [bookId].
  new(this.book, {required this.bookId})
    : _texts = List.filled(book.spine.length, null);

  /// The book searched.
  final OpenedBook book;

  /// Its id, for the locators of the hits.
  final BookId bookId;

  final List<String?> _texts;

  /// Searches the whole book for [query] (see [searchPattern]), chapter by
  /// chapter in spine order. Each chapter with matches gives one list; the
  /// control goes back to the event loop after every chapter, so a long
  /// book does not stop the screen. At most [limit] hits in all; the stream
  /// ends early once [shouldStop] returns `true` (a newer search began). A
  /// chapter that cannot be read is skipped.
  Stream<List<SearchHit>> search(
    String query, {
    int limit = maxSearchHits,
    bool Function()? shouldStop,
  }) async* {
    final pattern = searchPattern(query);
    if (pattern == null) return;
    var found = 0;
    for (var i = 0; i < book.spine.length && found < limit; i++) {
      if (shouldStop?.call() ?? false) return;
      final ref = book.spine[i];
      final String text;
      try {
        text = _texts[i] ??= chapterSearchText(await book.chapter(ref));
      } on Object catch (e, s) {
        _log.warning('Reading ${ref.href} for search failed', e, s);
        continue;
      }
      if (shouldStop?.call() ?? false) return;
      final hits = searchChapterText(
        text,
        pattern,
        book: bookId,
        chapter: ref,
        limit: limit - found,
      );
      found += hits.length;
      if (hits.isNotEmpty) yield hits;
      // Let the frame be drawn before the next chapter.
      await Future<void>.delayed(Duration.zero);
    }
  }
}
