import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_sheet/lookup_sheet.dart';

import 'term_support.dart';

const _book = BookId('b1');

Locator _at(double progression) => Locator(
  book: _book,
  chapter: const ChapterRef(href: 'c1.xhtml', index: 1),
  progression: progression,
);

void main() {
  late TermSupport support;
  late FakeCheatSheetLog log;
  late ProviderContainer container;

  setUp(() async {
    support = TermSupport();
    log = FakeCheatSheetLog();
    await log.save(
      CheatSheetSnapshot(
        book: _book,
        shownAt: DateTime.utc(2024),
        lemmas: const ['spice'],
        from: _at(0.2),
        to: _at(0.6),
      ),
    );
    await support.terms.save(
      const Term(
        id: TermId('t1'),
        normalized: 'spice',
        language: 'en',
        lookupCount: 0,
        eventIds: [],
        origin: TermOrigin.cheatSheet,
      ),
    );
    container = ProviderContainer(
      overrides: [
        ...support.overrides(),
        cheatSheetLogProvider.overrideWithValue(log),
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        lookupJournalProvider.overrideWithValue(FakeLookupJournal()),
        clockProvider.overrideWithValue(FakeClock()),
        lookupProvidersProvider.overrideWithValue([
          FakeLookupProvider(
            id: const ProviderId('fake'),
            answers: {
              'spice': const LookupResult(
                provider: ProviderId('fake'),
                senses: [Sense(text: 'a pungent substance')],
              ),
            },
          ),
        ]),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<Term> translate(Locator at) async {
    final selection = container.read(lookupSelectionProvider);
    final outcome = await selection(text: 'spice', locator: at);
    return await selection.record(outcome);
  }

  test('the scenario reads the cheat sheet log: inside the piece', () async {
    expect((await translate(_at(0.4))).origin, TermOrigin.cheatSheet);
  });

  test('the scenario reads the cheat sheet log: outside the piece', () async {
    expect((await translate(_at(0.9))).origin, TermOrigin.lookup);
  });

  test('an unwired log does not stop the recording', () async {
    container.dispose();
    container = ProviderContainer(
      overrides: [
        ...support.overrides(),
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        lookupJournalProvider.overrideWithValue(FakeLookupJournal()),
        clockProvider.overrideWithValue(FakeClock()),
        lookupProvidersProvider.overrideWithValue([
          FakeLookupProvider(
            id: const ProviderId('fake'),
            answers: {
              'spice': const LookupResult(
                provider: ProviderId('fake'),
                senses: [Sense(text: 'a pungent substance')],
              ),
            },
          ),
        ]),
      ],
    );
    addTearDown(container.dispose);

    final term = await translate(_at(0.4));

    expect(term.origin, TermOrigin.lookup);
    expect(term.lookupCount, 1);
  });
}
