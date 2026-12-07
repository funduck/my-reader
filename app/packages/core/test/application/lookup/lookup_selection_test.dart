import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  late MemoryProfiles profiles;
  late MemoryJournal journal;
  late MemoryTerms terms;
  late FixedClock clock;
  late MapLevels levels;

  setUp(() {
    profiles = MemoryProfiles();
    journal = MemoryJournal();
    terms = MemoryTerms();
    clock = FixedClock(DateTime.utc(2024, 5, 1, 12));
    levels = MapLevels({'run': CefrLevel.a2});
  });

  LookupSelection selection(
    List<LookupProvider> providers, {
    Duration timeout = const Duration(milliseconds: 20),
  }) => LookupSelection(
    chain: ProviderChain(
      providers: providers,
      profiles: profiles,
      timeout: timeout,
    ),
    analyzer: SimpleAnalyzer(),
    levels: levels,
    journal: journal,
    terms: terms,
    profiles: profiles,
    clock: clock,
    ids: CountingIds(),
  );

  /// Looks up and records, as the sheet does after 2 s.
  Future<LookupOutcome> recorded(
    LookupSelection s, {
    required String text,
    String? sentence,
    Locator? locator,
    LookupMode? mode,
    ProviderId? provider,
  }) async {
    final out = await s(
      text: text,
      sentence: sentence,
      locator: locator,
      mode: mode,
      provider: provider,
    );
    await s.record(out);
    return out;
  }

  const locator = Locator(
    book: BookId('b1'),
    chapter: ChapterRef(href: 'c1.xhtml', index: 0),
    progression: 0.5,
  );

  group('record', () {
    test('a lookup alone writes nothing', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final out = await selection([a])(text: 'run');
      expect(out.event.query.text, 'run');
      expect(journal.events, isEmpty);
      expect(terms.terms, isEmpty);
    });

    test('record writes the event and counts the term once', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      final out = await s(text: 'run');
      final term = await s.record(out);
      expect(journal.events, [out.event]);
      expect(term.lookupCount, 1);
      expect(term.eventIds, [out.event.id]);
      expect(terms.terms.values.single, term);
    });

    test('record with a contextGloss writes it into the event', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      final out = await s(text: 'run');
      final gloss = ContextGloss(
        translation: 'бежать',
        provider: const ProviderId('service.ollama'),
        mode: LookupMode.enRu,
        at: DateTime.utc(2024, 5, 1, 12, 0, 1),
      );
      await s.record(out, contextGloss: gloss);
      expect(journal.events, [out.event.copyWith(contextGloss: gloss)]);
      expect(journal.events.single.contextGloss, gloss);
      // The outcome itself is not changed.
      expect(out.event.contextGloss, isNull);
    });

    test('record without a contextGloss writes none', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      await s.record(await s(text: 'run'));
      expect(journal.events.single.contextGloss, isNull);
    });

    test('a second record of the same event does nothing', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      final out = await s(text: 'run');
      final first = await s.record(out);
      final again = await s.record(out);
      expect(again, first);
      expect(journal.events, hasLength(1));
      expect(terms.terms.values.single.lookupCount, 1);
    });

    test('a new lookup keeps the status of a known term', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      await recorded(s, text: 'run');
      final known = terms.terms.values.single.copyWith(
        status: TermStatus.known,
      );
      await terms.save(known);

      final out = await recorded(s, text: 'runs');
      final term = terms.terms.values.single;
      expect(term.status, TermStatus.known);
      expect(term.lookupCount, 2);
      expect(term.eventIds, [known.eventIds.single, out.event.id]);
    });

    test('the first lookup of a term marked known counts it', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      await SetTermStatus(terms: terms, levels: levels, ids: CountingIds())(
        'run',
        TermStatus.known,
      );

      final out = await recorded(s, text: 'run');
      final term = terms.terms.values.single;
      expect(term.status, TermStatus.known);
      expect(term.lookupCount, 1);
      expect(term.eventIds, [out.event.id]);
    });

    test('termKey is the key record writes', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      await recorded(selection([a]), text: 'Runs');
      expect(termKey(SimpleAnalyzer(), 'Runs'), 'run');
      expect(termKey(SimpleAnalyzer(), 'Give   UP'), 'give up');
      expect(terms.terms.values.single.normalized, 'run');
    });

    test('an unrecorded lookup does not count, a recorded one does', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      await s(text: 'run');
      final kept = await s(text: 'run');
      await s.record(kept);
      expect(journal.events, [kept.event]);
      expect(terms.terms.values.single.lookupCount, 1);
    });
  });

  group('answered', () {
    test('records an event with query, result and time', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final out = await recorded(
        selection([a]),
        text: '  Running ',
        sentence: 'He is Running.',
        locator: locator,
      );
      final answered = out as LookupAnswered;
      expect(answered.result, result('a'));
      expect(journal.events, [answered.event]);
      final query = answered.event.query;
      expect(query.text, 'Running');
      expect(query.mode, LookupMode.enEn);
      expect(query.sentence, 'He is Running.');
      expect(query.locator, locator);
      expect(answered.event.at, DateTime.utc(2024, 5, 1, 12));
      expect(a.calls.single, query);
    });

    test('mode defaults to the profile, explicit mode wins', () async {
      profiles.profile = const UserProfile(mode: LookupMode.enRu);
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      await s(text: 'run');
      await s(text: 'run', mode: LookupMode.enEn);
      expect(a.calls.map((q) => q.mode), [LookupMode.enRu, LookupMode.enEn]);
    });

    test('creates a term keyed by lemma with the level', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final out = await recorded(selection([a]), text: 'Runs');
      final term = terms.terms.values.single;
      expect(term.normalized, 'run');
      expect(term.language, 'en');
      expect(term.lookupCount, 1);
      expect(term.eventIds, [out.event.id]);
      expect(term.level, CefrLevel.a2);
      expect(term.status, TermStatus.learning);
      expect(out.level, CefrLevel.a2);
      expect(out.wordLevel, const WordLevel(CefrLevel.a2));
    });

    test('the level is asked by the lemma, not the surface form', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      await recorded(selection([a]), text: '  Runs ');
      expect(levels.asked, ['run']);
    });

    test('an estimated level is flagged in the outcome', () async {
      levels = MapLevels({'run': CefrLevel.b2}, {'run'});
      final a = ScriptedProvider('a', answer: result('a'));
      final out = await selection([a])(text: 'run');
      expect(out.wordLevel, const WordLevel(CefrLevel.b2, estimated: true));
      expect(out.level, CefrLevel.b2);
    });

    test('an unknown word gives an unknown level', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final out = await selection([a])(text: 'Give up');
      expect(out.level, CefrLevel.unknown);
      expect(levels.asked, ['give up']);
    });

    test('the level is returned also when no provider answered', () async {
      final a = ScriptedProvider('a', failure: const LookupNotFound());
      final out = await selection([a])(text: 'run') as LookupUnanswered;
      expect(out.wordLevel, const WordLevel(CefrLevel.a2));
    });

    test('repeat lookup updates the same term, keeps status', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final s = selection([a]);
      final first = await recorded(s, text: 'run');
      final id = terms.terms.values.single.id;
      terms.terms[id] = terms.terms[id]!.copyWith(status: TermStatus.known);
      clock.time = clock.time.add(const Duration(minutes: 1));
      final second = await recorded(s, text: 'runs');
      final term = terms.terms.values.single;
      expect(terms.terms, hasLength(1));
      expect(term.id, id);
      expect(term.lookupCount, 2);
      expect(term.eventIds, [first.event.id, second.event.id]);
      expect(term.status, TermStatus.known);
      expect(journal.events, hasLength(2));
    });

    test('a phrase is keyed by its lower-cased, collapsed text', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      await recorded(selection([a]), text: 'Give   UP');
      expect(terms.terms.values.single.normalized, 'give up');
      expect(terms.terms.values.single.level, CefrLevel.unknown);
    });

    test('skipped providers are reported', () async {
      final a = ScriptedProvider('a', failure: const ProviderUnavailable());
      final b = ScriptedProvider('b', answer: result('b'));
      final out = await selection([a, b])(text: 'run') as LookupAnswered;
      expect(out.result.provider, const ProviderId('b'));
      expect(out.skipped.single.provider, const ProviderId('a'));
    });
  });

  group('explicit provider', () {
    test('asks only that provider and makes its own event', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final b = ScriptedProvider('b', answer: result('b'));
      final s = selection([a, b]);
      await recorded(s, text: 'run');
      final out = await recorded(
        s,
        text: 'run',
        provider: const ProviderId('b'),
      );
      expect((out as LookupAnswered).result.provider, const ProviderId('b'));
      expect(a.calls, hasLength(1));
      expect(b.calls, hasLength(1));
      expect(journal.events, hasLength(2));
      expect(terms.terms.values.single.lookupCount, 2);
    });
  });

  group('all providers fail', () {
    test('event is recorded with an empty result', () async {
      final a = ScriptedProvider('a', failure: const ProviderUnavailable());
      final b = ScriptedProvider('b', hang: true);
      final out = await recorded(
        selection([a, b]),
        text: 'run',
        locator: locator,
      );
      final failed = out as LookupUnanswered;
      expect(failed.isNotFound, isFalse);
      expect(journal.events, [failed.event]);
      expect(failed.event.result.senses, isEmpty);
      // Result names the last provider tried.
      expect(failed.event.result.provider, const ProviderId('b'));
      expect(failed.event.query.locator, locator);
      expect(failed.failure.attempts.map((x) => x.failure), [
        AttemptFailure.unavailable,
        AttemptFailure.timedOut,
      ]);
    });

    test('term is upserted too, so it matches the journal', () async {
      final a = ScriptedProvider('a', failure: const LookupNotFound());
      final s = selection([a]);
      final first = await recorded(s, text: 'run');
      final second = await recorded(s, text: 'run');
      final term = terms.terms.values.single;
      expect(term.lookupCount, 2);
      expect(term.eventIds, [first.event.id, second.event.id]);
      expect(term.level, CefrLevel.a2);
      expect((first as LookupUnanswered).isNotFound, isTrue);
    });

    test('no provider supports the mode: event names "none"', () async {
      final a = ScriptedProvider('a', modes: {LookupMode.enRu});
      final out =
          await recorded(selection([a]), text: 'run') as LookupUnanswered;
      expect(out.event.result.provider, noProvider);
      expect(out.failure.attempts, isEmpty);
      expect(journal.events, hasLength(1));
    });

    test('explicit provider fails: event is recorded', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final b = ScriptedProvider('b', failure: const ProviderUnavailable());
      final out = await recorded(
        selection([a, b]),
        text: 'run',
        provider: const ProviderId('b'),
      ) as LookupUnanswered;
      expect(out.event.result.provider, const ProviderId('b'));
      expect(a.calls, isEmpty);
      expect(journal.events, hasLength(1));
    });
  });

  group('cancellation', () {
    test('cancelled before start: nothing is written', () async {
      final a = ScriptedProvider('a', answer: result('a'));
      final token = CancelToken()..cancel();
      await expectLater(
        selection([a])(text: 'run', cancel: token),
        throwsA(isA<CancelledException>()),
      );
      expect(a.calls, isEmpty);
      expect(journal.events, isEmpty);
      expect(terms.terms, isEmpty);
    });

    test('cancelled during the lookup: nothing is written', () async {
      final token = CancelToken();
      final a = ScriptedProvider('a', onCall: token.cancel);
      final b = ScriptedProvider('b', answer: result('b'));
      await expectLater(
        selection([a, b])(text: 'run', cancel: token),
        throwsA(isA<CancelledException>()),
      );
      expect(b.calls, isEmpty);
      expect(journal.events, isEmpty);
      expect(terms.terms, isEmpty);
    });
  });
}
