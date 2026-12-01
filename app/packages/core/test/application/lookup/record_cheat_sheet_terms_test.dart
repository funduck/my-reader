import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

import 'fakes.dart';

/// Fails the save of one key, to check that the others go on.
class _FlakyTerms extends MemoryTerms {
  @override
  Future<void> save(Term term) {
    if (term.normalized == 'broken') throw StateError('disk');
    return super.save(term);
  }
}

Term _term(String key, {required TermOrigin origin, TermStatus? status}) =>
    Term(
      id: TermId('old-$key'),
      normalized: key,
      language: 'en',
      lookupCount: origin == TermOrigin.lookup ? 2 : 0,
      eventIds: origin == TermOrigin.lookup
          ? const [LookupEventId('e1')]
          : const [],
      origin: origin,
      status: status ?? TermStatus.learning,
    );

void main() {
  late MemoryTerms terms;
  late RecordCheatSheetTerms record;

  RecordCheatSheetTerms scenario(MemoryTerms repository) =>
      RecordCheatSheetTerms(
        terms: repository,
        levels: MapLevels({'spice': CefrLevel.c1}),
        ids: CountingIds(),
        analyzer: SimpleAnalyzer(),
      );

  setUp(() {
    terms = MemoryTerms();
    record = scenario(terms);
  });

  test('every row, a word and a phrase, gets a cheat sheet term', () async {
    await record(const [
      CheatSheetItem(
        text: 'spice',
        kind: CheatSheetItemKind.word,
        level: CefrLevel.b2,
      ),
      CheatSheetItem(text: 'Gave Up', kind: CheatSheetItemKind.expression),
    ]);

    final spice = await terms.find('spice', 'en');
    expect(spice?.origin, TermOrigin.cheatSheet);
    expect(spice?.lookupCount, 0);
    expect(spice?.eventIds, isEmpty);
    expect(spice?.status, TermStatus.learning);
    expect(spice?.review, isFalse);
    expect(spice?.level, CefrLevel.b2);

    final phrase = await terms.find('gave up', 'en');
    expect(phrase?.origin, TermOrigin.cheatSheet);
    expect(phrase?.lookupCount, 0);
    expect(phrase?.status, TermStatus.learning);
  });

  test('a row without a level takes the dictionary level', () async {
    await record(const [
      CheatSheetItem(text: 'spice', kind: CheatSheetItemKind.word),
    ]);
    expect((await terms.find('spice', 'en'))?.level, CefrLevel.c1);
  });

  test('existing terms stay as they are', () async {
    final looked = _term('spice', origin: TermOrigin.lookup);
    final known = _term(
      'salt',
      origin: TermOrigin.cheatSheet,
      status: TermStatus.known,
    );
    await terms.save(looked);
    await terms.save(known);

    await record(const [
      CheatSheetItem(text: 'spice', kind: CheatSheetItemKind.word),
      CheatSheetItem(text: 'salt', kind: CheatSheetItemKind.word),
    ]);

    expect(await terms.find('spice', 'en'), looked);
    expect(await terms.find('salt', 'en'), known);
    expect(terms.terms, hasLength(2));
  });

  test('a repeated row makes one term', () async {
    await record(const [
      CheatSheetItem(text: 'spice', kind: CheatSheetItemKind.word),
      CheatSheetItem(text: 'spice', kind: CheatSheetItemKind.word),
    ]);
    expect(terms.terms, hasLength(1));
  });

  test('a failing row is skipped, the others are written', () async {
    final flaky = _FlakyTerms();
    await scenario(flaky)(const [
      CheatSheetItem(text: 'broken', kind: CheatSheetItemKind.word),
      CheatSheetItem(text: 'spice', kind: CheatSheetItemKind.word),
    ]);
    expect(flaky.terms.values.map((t) => t.normalized), ['spice']);
  });
}
