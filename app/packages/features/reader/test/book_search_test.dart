import 'dart:typed_data';

import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_reader/src/book_search.dart';
import 'package:flutter_test/flutter_test.dart';

const _book = BookId('b1');
const _chapter = ChapterRef(href: 'c1.xhtml', index: 0);

/// A book whose chapters are given as documents; counts the reads and fails
/// on the chapters in [broken].
class _Book implements OpenedBook {
  new(this.documents, {this.broken = const {}});

  final List<ContentDocument> documents;
  final Set<int> broken;
  final List<int> reads = [];

  @override
  List<ChapterRef> get spine => [
    for (var i = 0; i < documents.length; i++)
      ChapterRef(href: 'c$i.xhtml', index: i),
  ];

  @override
  List<TocEntry> get toc => const [];

  @override
  Future<ContentDocument> chapter(ChapterRef ref) async {
    reads.add(ref.index);
    if (broken.contains(ref.index)) throw StateError('bad chapter');
    return documents[ref.index];
  }

  @override
  Future<Uint8List> resource(String href) async => Uint8List(0);

  @override
  Future<void> close() async {}
}

ContentDocument _doc(List<String> paragraphs) => ContentDocument([
  for (final p in paragraphs) ParagraphBlock([TextInline(p)]),
]);

List<SearchHit> _find(String text, String query) => searchChapterText(
  text,
  searchPattern(query)!,
  book: _book,
  chapter: _chapter,
);

void main() {
  group('chapterSearchText', () {
    test('joins the blocks by a line break, as the reader draws them', () {
      const document = ContentDocument([
        HeadingBlock(level: 1, inlines: [TextInline('Title')]),
        ParagraphBlock([
          TextInline('A '),
          ItalicInline([TextInline('bold ')]),
          BoldInline([
            LinkInline(href: 'x', children: [TextInline('move')]),
          ]),
        ]),
        QuoteBlock([
          ParagraphBlock([TextInline('q1')]),
          ParagraphBlock([TextInline('q2')]),
        ]),
        ListBlock(
          ordered: false,
          items: [
            [TextInline('i1')],
            [TextInline('i2')],
          ],
        ),
        ImageBlock(src: 'a.png', alt: 'alt'),
        ImageBlock(src: 'b.png'),
      ]);
      expect(
        chapterSearchText(document),
        'Title\nA bold move\nq1\nq2\ni1\ni2\nalt\n',
      );
    });
  });

  group('searchPattern', () {
    test('ignores case and the spaces around the query', () {
      final hits = _find('The cat. THE CAT! the Cat?', '  the cat ');
      expect(hits.map((h) => h.match), ['The cat', 'THE CAT', 'the Cat']);
    });

    test('a space in the query matches any run of whitespace', () {
      final hits = _find('old\n  man', 'old man');
      expect(hits.single.match, 'old man');
    });

    test('takes the query literally', () {
      expect(_find('a.c abc (x)', 'a.c').map((h) => h.match), ['a.c']);
      expect(_find('a.c abc (x)', '(x)').single.match, '(x)');
    });

    test('a blank query gives no pattern', () {
      expect(searchPattern('  \n '), isNull);
      expect(searchPattern(''), isNull);
    });

    test('ignores the case of letters outside ASCII', () {
      expect(_find('Élan and élan', 'ÉLAN'), hasLength(2));
    });
  });

  group('searchChapterText', () {
    test('the locator has the progression and a quote of the match', () {
      const text = 'One two three.\nFour five two six.';
      final hits = _find(text, 'two');
      expect(hits, hasLength(2));
      final second = hits[1].at;
      expect(second.book, _book);
      expect(second.chapter, _chapter);
      expect(second.progression, text.lastIndexOf('two') / text.length);
      expect(second.quote, TextQuote.fromText(text, 25, 28));
      expect(second.quote!.exact, 'two');
      expect(second.quote!.prefix, endsWith('Four five '));
    });

    test('keeps short context whole', () {
      final hit = _find('He said\nhello there.', 'hello').single;
      expect(hit.before, 'He said ');
      expect(hit.match, 'hello');
      expect(hit.after, ' there.');
    });

    test('cuts long context at a word and marks the cut', () {
      final words = List.generate(30, (i) => 'word$i').join(' ');
      final text = '$words TARGET $words';
      final hit = _find(text, 'target').single;
      expect(hit.match, 'TARGET');
      expect(hit.before, startsWith('…word'));
      expect(hit.before, endsWith('word29 '));
      expect(hit.before.length, lessThanOrEqualTo(searchContextLength + 1));
      expect(hit.after, startsWith(' word0 '));
      expect(hit.after, endsWith('…'));
      // No word is cut in half.
      expect(hit.before.substring(1).split(' ').first, matches(r'^word\d+$'));
      final last = hit.after.substring(0, hit.after.length - 1).split(' ').last;
      expect(last, matches(r'^word\d+$'));
    });

    test('stops at the limit', () {
      final hits = searchChapterText(
        'a a a a a',
        searchPattern('a')!,
        book: _book,
        chapter: _chapter,
        limit: 3,
      );
      expect(hits, hasLength(3));
    });
  });

  group('BookSearchIndex', () {
    test('searches every chapter in spine order', () async {
      final book = _Book([
        _doc(['A cat.']),
        _doc(['No match here.']),
        _doc(['Cat and cat.']),
      ]);
      final index = BookSearchIndex(book, bookId: _book);
      final batches = await index.search('cat').toList();
      expect(batches, hasLength(2));
      expect(batches[0].single.at.chapter.index, 0);
      expect(batches[1].map((h) => h.at.chapter.index), [2, 2]);
    });

    test('reads every chapter once for several searches', () async {
      final book = _Book([
        _doc(['A cat.']),
        _doc(['A dog.']),
      ]);
      final index = BookSearchIndex(book, bookId: _book);
      await index.search('cat').toList();
      await index.search('dog').toList();
      expect(book.reads, [0, 1]);
    });

    test('collects at most the limit across chapters', () async {
      final book = _Book([
        _doc(['x x']),
        _doc(['x x']),
        _doc(['x x']),
      ]);
      final index = BookSearchIndex(book, bookId: _book);
      final hits = (await index.search('x', limit: 3).toList()).expand(
        (b) => b,
      );
      expect(hits, hasLength(3));
      expect(book.reads, [0, 1]);
    });

    test('stops when asked to', () async {
      final book = _Book([
        _doc(['x']),
        _doc(['x']),
        _doc(['x']),
      ]);
      final index = BookSearchIndex(book, bookId: _book);
      var batches = 0;
      final result = await index.search('x', shouldStop: () => batches > 0).map(
        (b) {
          batches++;
          return b;
        },
      ).toList();
      expect(result, hasLength(1));
      expect(book.reads, [0]);
    });

    test('skips a chapter that cannot be read', () async {
      final book = _Book(
        [
          _doc(['x']),
          _doc(['x']),
          _doc(['x']),
        ],
        broken: {1},
      );
      final index = BookSearchIndex(book, bookId: _book);
      final batches = await index.search('x').toList();
      expect(batches.map((b) => b.single.at.chapter.index), [0, 2]);
    });

    test('a blank query reads nothing', () async {
      final book = _Book([
        _doc(['x']),
      ]);
      final index = BookSearchIndex(book, bookId: _book);
      expect(await index.search('   ').toList(), isEmpty);
      expect(book.reads, isEmpty);
    });

    test('works with the fake book of core_testing', () async {
      final book = FakeOpenedBook(chapters: ['First.\n\nSecond one.', 'One.']);
      final index = BookSearchIndex(book, bookId: _book);
      final hits = (await index.search('one').toList()).expand((b) => b);
      expect(hits.map((h) => (h.at.chapter.index, h.match)), [
        (0, 'one'),
        (1, 'One'),
      ]);
    });
  });
}
