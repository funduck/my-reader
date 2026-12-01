import 'package:core/domain_books.dart';
import 'package:core_testing/core_testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';
import 'package:reader_simple/reader_simple.dart';

import 'fake_text_analyzer.dart';
import 'plate_marks.dart';

const _bookId = BookId('book-1');

const _paragraphs = [
  'She runs fast. Then she ran home.',
  'Nothing to see here.',
  'Running is fun, said the dog.',
];

final String _text = _paragraphs.join('\n\n');

class _Analyzer extends FakeTextAnalyzer {
  new();

  static const Map<String, String> _forms = {
    'running': 'run',
    'runs': 'run',
    'ran': 'run',
  };

  @override
  String lemma(String word) {
    final lower = word.toLowerCase();
    return _forms[lower] ?? lower;
  }
}

/// Opens the middle chapter (index 1) of a book of three equal chapters.
Future<SimpleReaderEngine> _open(WidgetTester tester) async {
  final engine = SimpleReaderEngine(analyzer: _Analyzer());
  addTearDown(engine.dispose);
  await engine.load(
    FakeOpenedBook(chapters: [_text, _text, _text]),
    bookId: _bookId,
    at: _locator(1, progression: 0),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Builder(builder: engine.buildView)),
    ),
  );
  await tester.pump();
  return engine;
}

/// The place of [exact] in chapter [chapter] (the three chapters are equal);
/// without [exact] the start of the chapter by [progression].
Locator _locator(int chapter, {String? exact, double progression = 0}) {
  TextQuote? quote;
  if (exact != null) {
    final start = _text.indexOf(exact);
    quote = TextQuote.fromText(_text, start, start + exact.length);
  }
  return Locator(
    book: _bookId,
    chapter: ChapterRef(href: 'chapter${chapter + 1}.xhtml', index: chapter),
    progression: progression,
    quote: quote,
  );
}

Color _color(SimpleReaderEngine engine, HighlightKind kind) =>
    engine.style.value.highlightOf(kind).background!;

void main() {
  Future<List<String>> marked(
    WidgetTester tester,
    SimpleReaderEngine engine,
    LocatorRange? scope, {
    HighlightKind kind = HighlightKind.cheatSheet,
  }) async {
    engine.highlight(
      ReaderHighlights(
        words: {
          kind: const {'run'},
        },
        wordScopes: {kind: ?scope},
      ),
    );
    await tester.pump();
    return [for (final (text, _) in allMarks(tester)) text];
  }

  group('a word kind with a range (T-146)', () {
    testWidgets('without a range the words are drawn in the whole chapter', (
      tester,
    ) async {
      final engine = await _open(tester);
      expect(await marked(tester, engine, null), ['runs', 'ran', 'Running']);
      expect(await marked(tester, engine, const LocatorRange()), [
        'runs',
        'ran',
        'Running',
      ]);
    });

    testWidgets('inside the range the words are drawn, outside they are not', (
      tester,
    ) async {
      final engine = await _open(tester);
      final scope = LocatorRange(
        from: _locator(1, exact: 'Then'),
        to: _locator(1, exact: 'fun'),
      );
      // "runs" is before `from`; "ran" and "Running" are inside.
      expect(await marked(tester, engine, scope), ['ran', 'Running']);
    });

    testWidgets('a word after `to` is not drawn', (tester) async {
      final engine = await _open(tester);
      final scope = LocatorRange(
        from: _locator(1),
        to: _locator(1, exact: 'Nothing'),
      );
      expect(await marked(tester, engine, scope), ['runs', 'ran']);
    });

    testWidgets('both ends are inside the range', (tester) async {
      final engine = await _open(tester);
      final scope = LocatorRange(
        from: _locator(1, exact: 'ran'),
        to: _locator(1, exact: 'Running'),
      );
      expect(await marked(tester, engine, scope), ['ran', 'Running']);
    });

    testWidgets('a range with one end is open on the other side', (
      tester,
    ) async {
      final engine = await _open(tester);
      expect(
        await marked(
          tester,
          engine,
          LocatorRange(from: _locator(1, exact: 'ran')),
        ),
        ['ran', 'Running'],
      );
      expect(
        await marked(
          tester,
          engine,
          LocatorRange(to: _locator(1, exact: 'ran')),
        ),
        ['runs', 'ran'],
      );
    });

    testWidgets('a range by progression only places its ends by position', (
      tester,
    ) async {
      final engine = await _open(tester);
      final scope = LocatorRange(
        from: _locator(1, progression: 0.5),
        to: _locator(1, progression: 1),
      );
      // Half of the chapter: after "ran", before "Running" in the last block.
      expect(await marked(tester, engine, scope), ['Running']);
    });

    testWidgets('a range that starts in a later chapter draws nothing', (
      tester,
    ) async {
      final engine = await _open(tester);
      final scope = LocatorRange(from: _locator(2), to: _locator(2));
      expect(await marked(tester, engine, scope), isEmpty);
      expect(
        await marked(tester, engine, LocatorRange(from: _locator(2))),
        isEmpty,
      );
    });

    testWidgets('a range that ends in an earlier chapter draws nothing', (
      tester,
    ) async {
      final engine = await _open(tester);
      final scope = LocatorRange(from: _locator(0), to: _locator(0));
      expect(await marked(tester, engine, scope), isEmpty);
      expect(
        await marked(tester, engine, LocatorRange(to: _locator(0))),
        isEmpty,
      );
    });

    testWidgets('a range from an earlier to a later chapter covers it all', (
      tester,
    ) async {
      final engine = await _open(tester);
      final scope = LocatorRange(from: _locator(0), to: _locator(2));
      expect(await marked(tester, engine, scope), ['runs', 'ran', 'Running']);
    });

    testWidgets(
      'a word outside the range is left to a kind of lower priority',
      (tester) async {
        final engine = await _open(tester);
        engine.highlight(
          ReaderHighlights(
            words: const {
              HighlightKind.cheatSheet: {'run'},
              HighlightKind.difficult: {'run'},
            },
            wordScopes: {
              HighlightKind.cheatSheet: LocatorRange(
                from: _locator(1, exact: 'Running'),
              ),
            },
          ),
        );
        await tester.pump();
        expect(allMarks(tester), [
          ('runs', _color(engine, HighlightKind.difficult)),
          ('ran', _color(engine, HighlightKind.difficult)),
          ('Running', _color(engine, HighlightKind.cheatSheet)),
        ]);
      },
    );

    testWidgets('the range limits only its own kind', (tester) async {
      final engine = await _open(tester);
      engine.highlight(
        ReaderHighlights(
          words: const {
            HighlightKind.lookedUp: {'fast'},
            HighlightKind.cheatSheet: {'run'},
          },
          wordScopes: {
            HighlightKind.cheatSheet: LocatorRange(
              from: _locator(1, exact: 'Running'),
            ),
          },
        ),
      );
      await tester.pump();
      expect(allMarks(tester), [
        ('fast', _color(engine, HighlightKind.lookedUp)),
        ('Running', _color(engine, HighlightKind.cheatSheet)),
      ]);
    });

    testWidgets('a new range replaces the old one', (tester) async {
      final engine = await _open(tester);
      final first = LocatorRange(from: _locator(1, exact: 'Running'));
      final second = LocatorRange(to: _locator(1, exact: 'ran'));
      expect(await marked(tester, engine, first), ['Running']);
      expect(await marked(tester, engine, second), ['runs', 'ran']);
      expect(await marked(tester, engine, null), ['runs', 'ran', 'Running']);
    });
  });
}
