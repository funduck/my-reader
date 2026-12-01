import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'memory_cheat_sheet_log.dart';

Locator _at(double progression, {String book = 'b1'}) => Locator(
  book: BookId(book),
  chapter: const ChapterRef(href: 'c1.xhtml', index: 1),
  progression: progression,
);

CheatSheetSnapshot _snapshot({
  String book = 'b1',
  List<String> lemmas = const ['spice'],
}) => CheatSheetSnapshot(
  book: BookId(book),
  shownAt: DateTime.utc(2024),
  lemmas: lemmas,
  from: _at(0.2, book: book),
  to: _at(0.6, book: book),
);

void main() {
  late MemoryTerms terms;
  late MemoryCheatSheetLog log;
  late LookupSelection selection;

  setUp(() {
    terms = MemoryTerms();
    log = MemoryCheatSheetLog();
    final profiles = MemoryProfiles();
    selection = LookupSelection(
      chain: ProviderChain(
        providers: [ScriptedProvider('a', answer: result('a'))],
        profiles: profiles,
      ),
      analyzer: SimpleAnalyzer(),
      levels: MapLevels(),
      journal: MemoryJournal(),
      terms: terms,
      profiles: profiles,
      clock: FixedClock(DateTime.utc(2024, 5)),
      ids: CountingIds(),
      cheatSheets: log,
    );
  });

  Future<Term> lookup(String text, Locator? at) async {
    final outcome = await selection(text: text, locator: at);
    return await selection.record(outcome);
  }

  Future<void> seed(TermOrigin origin) => terms.save(
    Term(
      id: const TermId('t1'),
      normalized: 'spice',
      language: 'en',
      lookupCount: 0,
      eventIds: const [],
      origin: origin,
    ),
  );

  group('Term.origin after a translation', () {
    test('a new term is a lookup term', () async {
      log.snapshots[const BookId('b1')] = _snapshot();
      expect((await lookup('spice', _at(0.4))).origin, TermOrigin.lookup);
    });

    test('a new term without a place is a lookup term', () async {
      expect((await lookup('spice', null)).origin, TermOrigin.lookup);
    });

    test('a cheat sheet term translated inside the window stays', () async {
      log.snapshots[const BookId('b1')] = _snapshot();
      await seed(TermOrigin.cheatSheet);
      final term = await lookup('spice', _at(0.4));
      expect(term.origin, TermOrigin.cheatSheet);
      expect(term.lookupCount, 1);
    });

    test('translated outside the piece, it becomes a lookup term', () async {
      log.snapshots[const BookId('b1')] = _snapshot();
      await seed(TermOrigin.cheatSheet);
      expect((await lookup('spice', _at(0.7))).origin, TermOrigin.lookup);
    });

    test('translated in another book, it becomes a lookup term', () async {
      log.snapshots[const BookId('b1')] = _snapshot();
      await seed(TermOrigin.cheatSheet);
      final term = await lookup('spice', _at(0.4, book: 'b2'));
      expect(term.origin, TermOrigin.lookup);
    });

    test('the word is not in the last cheat sheet: a lookup term', () async {
      log.snapshots[const BookId('b1')] = _snapshot(lemmas: const ['salt']);
      await seed(TermOrigin.cheatSheet);
      expect((await lookup('spice', _at(0.4))).origin, TermOrigin.lookup);
    });

    test('no cheat sheet of the book: a lookup term', () async {
      await seed(TermOrigin.cheatSheet);
      expect((await lookup('spice', _at(0.4))).origin, TermOrigin.lookup);
    });

    test('a lookup term inside the window stays a lookup term', () async {
      log.snapshots[const BookId('b1')] = _snapshot();
      await seed(TermOrigin.lookup);
      expect((await lookup('spice', _at(0.4))).origin, TermOrigin.lookup);
    });

    test('a failing log counts as outside the window', () async {
      log.snapshots[const BookId('b1')] = _snapshot();
      log.failure = Exception('disk');
      await seed(TermOrigin.cheatSheet);
      final term = await lookup('spice', _at(0.4));
      expect(term.origin, TermOrigin.lookup);
      expect(term.lookupCount, 1);
    });

    test('a translation without a place leaves the window', () async {
      log.snapshots[const BookId('b1')] = _snapshot();
      await seed(TermOrigin.cheatSheet);
      expect((await lookup('spice', null)).origin, TermOrigin.lookup);
    });
  });
}
