import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_reader/src/word_highlights.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_api/reader_api.dart';

class _WordAnalyzer implements TextAnalyzer {
  @override
  List<SentenceSpan> sentences(String text) => [SentenceSpan(0, text.length)];

  @override
  List<TextToken> tokens(String text) => [
    for (final m in RegExp('[A-Za-z]+').allMatches(text))
      TextToken(m[0]!, m.start, m.end),
  ];

  @override
  String lemma(String word) => word.toLowerCase();
}

/// A log whose stream the test controls.
class _ManualLog implements CheatSheetLog {
  final controller = StreamController<CheatSheetSnapshot?>();

  @override
  Stream<CheatSheetSnapshot?> watch(BookId book) => controller.stream;

  @override
  Future<void> save(CheatSheetSnapshot snapshot) async {}

  @override
  Future<void> markQuizzed(BookId book, DateTime at) async {}
}

void main() {
  const id = BookId('b1');
  var termNo = 0;

  Locator at(double progression, {BookId book = id}) => Locator(
    book: book,
    chapter: const ChapterRef(href: 'c1.xhtml', index: 1),
    progression: progression,
  );

  Term term(
    String lemma, {
    TermOrigin origin = TermOrigin.lookup,
    TermStatus status = TermStatus.learning,
    String language = 'en',
  }) => Term(
    id: TermId('t${termNo++}'),
    normalized: lemma,
    language: language,
    lookupCount: origin == TermOrigin.lookup ? 1 : 0,
    eventIds: const [],
    status: status,
    origin: origin,
  );

  late FakeCheatSheetLog sheets;
  late FakeTermRepository terms;
  late List<WordHighlightSets> reported;
  late WordHighlightSource source;

  setUp(() {
    sheets = FakeCheatSheetLog();
    terms = FakeTermRepository();
    reported = [];
    source = WordHighlightSource(
      book: id,
      cheatSheets: sheets,
      terms: terms,
      analyzer: _WordAnalyzer(),
      onChanged: reported.add,
    );
  });

  tearDown(() => source.dispose());

  Future<WordHighlightSets> run() async {
    source.start();
    await pumpEventQueue();
    return reported.last;
  }

  Future<WordHighlightSets> last() async {
    await pumpEventQueue();
    return reported.last;
  }

  Future<void> saveSheet(
    List<String> lemmas, {
    Locator? from,
    Locator? to,
    int minute = 0,
  }) => sheets.save(
    CheatSheetSnapshot(
      book: id,
      shownAt: DateTime.utc(2024, 5, 1, 12, minute),
      lemmas: lemmas,
      from: from,
      to: to,
    ),
  );

  test('a looked up term is marked without a cheat sheet', () async {
    await terms.save(term('spice'));
    final sets = await run();
    expect(sets.lookedUp, {'spice'});
    expect(sets.cheatSheet, isEmpty);
    expect(sets.cheatSheetWindow, isNull);
  });

  test(
    'a looked up term is marked with a cheat sheet, and after a new one',
    () async {
      await terms.save(term('spice'));
      await saveSheet(['sand']);
      expect((await run()).lookedUp, {'spice'});
      await saveSheet(['water'], minute: 5);
      final sets = await last();
      expect(sets.lookedUp, {'spice'});
      expect(sets.cheatSheet, {'water'});
    },
  );

  test('a term from a lookup of any book is marked', () async {
    // The terms are shared by all books.
    await terms.save(term('spice'));
    await terms.save(term('dune'));
    expect((await run()).lookedUp, {'spice', 'dune'});
  });

  test('a lookup is marked at once', () async {
    await run();
    await terms.save(term('water'));
    expect((await last()).lookedUp, {'water'});
  });

  test('only the last cheat sheet gives cheatSheet words', () async {
    await saveSheet(['Dune', 'sand', 'take off']);
    expect((await run()).cheatSheet, {'dune', 'sand'});
    await saveSheet(['water'], minute: 5);
    expect((await last()).cheatSheet, {'water'});
  });

  test(
    'a cheat sheet word with a term from a cheat sheet is cheatSheet',
    () async {
      await terms.save(term('sand', origin: TermOrigin.cheatSheet));
      await saveSheet(['sand', 'dune']);
      final sets = await run();
      expect(sets.cheatSheet, {'sand', 'dune'});
      expect(sets.lookedUp, isEmpty);
    },
  );

  test('a cheat sheet word that was looked up is lookedUp only', () async {
    await terms.save(term('sand'));
    await saveSheet(['sand', 'dune']);
    final sets = await run();
    expect(sets.cheatSheet, {'dune'});
    expect(sets.lookedUp, {'sand'});
  });

  test('a word moves to lookedUp when its term turns into a lookup', () async {
    final sand = term('sand', origin: TermOrigin.cheatSheet);
    await terms.save(sand);
    await saveSheet(['sand']);
    expect((await run()).cheatSheet, {'sand'});
    await terms.save(
      Term(
        id: sand.id,
        normalized: 'sand',
        language: 'en',
        lookupCount: 1,
        eventIds: const [],
        origin: TermOrigin.lookup,
      ),
    );
    final sets = await last();
    expect(sets.cheatSheet, isEmpty);
    expect(sets.lookedUp, {'sand'});
  });

  test('known words are in neither set', () async {
    await terms.save(term('spice', status: TermStatus.known));
    await terms.save(
      term('sand', origin: TermOrigin.cheatSheet, status: TermStatus.known),
    );
    await saveSheet(['sand', 'dune', 'spice']);
    final sets = await run();
    expect(sets.cheatSheet, {'dune'});
    expect(sets.lookedUp, isEmpty);
  });

  test('a phrase is in neither set', () async {
    await terms.save(term('take off'));
    await terms.save(term('spice'));
    await saveSheet(['give up', 'sand']);
    final sets = await run();
    expect(sets.lookedUp, {'spice'});
    expect(sets.cheatSheet, {'sand'});
  });

  test('a term of another language is ignored', () async {
    await terms.save(term('pelo', language: 'es'));
    await terms.save(term('sand', language: 'es', status: TermStatus.known));
    await saveSheet(['sand']);
    final sets = await run();
    expect(sets.lookedUp, isEmpty);
    expect(sets.cheatSheet, {'sand'});
  });

  group('the window of the cheat sheet', () {
    test('is the from..to of the last snapshot', () async {
      await saveSheet(['sand'], from: at(0.2), to: at(0.6));
      expect(
        (await run()).cheatSheetWindow,
        LocatorRange(from: at(0.2), to: at(0.6)),
      );
      await saveSheet(['sand'], from: at(0.7), to: at(0.9), minute: 5);
      expect(
        (await last()).cheatSheetWindow,
        LocatorRange(from: at(0.7), to: at(0.9)),
      );
    });

    test('without from and to there is none', () async {
      await saveSheet(['sand']);
      expect((await run()).cheatSheetWindow, isNull);
    });

    test('with from only runs to the end of the book', () async {
      await saveSheet(['sand'], from: at(0.2));
      expect((await run()).cheatSheetWindow, LocatorRange(from: at(0.2)));
    });

    test('a window alone is a change of the sets', () async {
      await saveSheet(['sand'], from: at(0.2), to: at(0.6));
      await run();
      final before = reported.length;
      await saveSheet(['sand'], from: at(0.2), to: at(0.8), minute: 5);
      await pumpEventQueue();
      expect(reported.length, before + 1);
    });

    test('an equal snapshot is not reported again', () async {
      await saveSheet(['sand'], from: at(0.2), to: at(0.6));
      await run();
      final before = reported.length;
      await sheets.markQuizzed(id, DateTime.utc(2024, 6));
      await pumpEventQueue();
      expect(reported.length, before);
    });
  });

  test('nothing is reported before both sources have a value', () async {
    final log = _ManualLog();
    final held = WordHighlightSource(
      book: id,
      cheatSheets: log,
      terms: terms,
      analyzer: _WordAnalyzer(),
      onChanged: reported.add,
    )..start();
    addTearDown(held.dispose);
    await terms.save(term('spice'));
    await pumpEventQueue();
    expect(reported, isEmpty);
    log.controller.add(null);
    await pumpEventQueue();
    expect(reported.single.lookedUp, {'spice'});
  });

  test('nothing is reported after dispose', () async {
    await run();
    final before = reported.length;
    await source.dispose();
    await terms.save(term('water'));
    await saveSheet(['sand']);
    await pumpEventQueue();
    expect(reported.length, before);
  });
}
