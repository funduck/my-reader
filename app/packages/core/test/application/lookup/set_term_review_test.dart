import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

import 'fakes.dart';

/// Counts writes, to tell "changed nothing" from "wrote the same value".
class _CountingTerms extends MemoryTerms {
  int saves = 0;

  @override
  Future<void> save(Term term) {
    saves++;
    return super.save(term);
  }
}

void main() {
  late _CountingTerms terms;
  late SetTermReview setReview;

  setUp(() {
    terms = _CountingTerms();
    setReview = SetTermReview(
      terms: terms,
      levels: MapLevels({'run': CefrLevel.a2}),
      ids: CountingIds(),
    );
  });

  test(
    'a new term gets the flag, no lookups and the dictionary level',
    () async {
      final term = await setReview('run', review: true);
      expect(term.review, isTrue);
      expect(term.normalized, 'run');
      expect(term.lookupCount, 0);
      expect(term.eventIds, isEmpty);
      expect(term.origin, TermOrigin.cheatSheet);
      expect(term.status, TermStatus.learning);
      expect(term.level, CefrLevel.a2);
      expect(await terms.find('run', 'en'), term);
    },
  );

  test('an existing term changes only the flag', () async {
    const existing = Term(
      origin: TermOrigin.lookup,
      id: TermId('t1'),
      normalized: 'run',
      language: 'en',
      lookupCount: 3,
      eventIds: [LookupEventId('e1'), LookupEventId('e2')],
      status: TermStatus.known,
      level: CefrLevel.b1,
    );
    await terms.save(existing);
    final term = await setReview('run', review: true);
    expect(term, existing.copyWith(review: true));
    expect(term.origin, TermOrigin.lookup);
    expect(terms.terms.values.single, term);
  });

  test('the same value again writes nothing', () async {
    final first = await setReview('run', review: true);
    final saves = terms.saves;
    expect(await setReview('run', review: true), first);
    expect(terms.saves, saves);
  });

  test('off for a new term creates it; off again is a no-op', () async {
    final term = await setReview('run', review: false);
    expect(term.review, isFalse);
    final saves = terms.saves;
    await setReview('run', review: false);
    expect(terms.saves, saves);
  });

  test('the flag can be taken back', () async {
    await setReview('run', review: true);
    expect((await setReview('run', review: false)).review, isFalse);
    expect(terms.terms, hasLength(1));
  });

  test('another language is another term', () async {
    await setReview('run', review: true);
    await setReview('run', review: true, language: 'de');
    expect(terms.terms, hasLength(2));
  });

  test('SetTermStatus keeps the flag', () async {
    await setReview('run', review: true);
    final setStatus = SetTermStatus(
      terms: terms,
      levels: MapLevels(),
      ids: CountingIds(),
    );
    final term = await setStatus('run', TermStatus.known);
    expect(term.review, isTrue);
    expect(term.status, TermStatus.known);
  });
}
