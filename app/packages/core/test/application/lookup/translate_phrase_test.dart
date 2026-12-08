import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:test/test.dart';

import 'fakes.dart';

class _Journal implements PhraseJournal {
  final List<PhraseLookup> items = [];

  @override
  Future<void> record(PhraseLookup phrase) async {
    if (items.any((p) => p.id == phrase.id)) return;
    items.add(phrase);
  }

  @override
  Stream<List<PhraseLookup>> watchAll() => const Stream.empty();

  @override
  Future<List<PhraseLookup>> byBook(BookId book) async => items;

  @override
  Future<void> setReview(PhraseLookupId id, {required bool review}) async {}

  @override
  Future<void> delete(PhraseLookupId id) async {}
}

const _at = Locator(
  book: BookId('b1'),
  chapter: ChapterRef(href: 'c.xhtml', index: 0),
  progression: 0.1,
  quote: TextQuote(exact: 'gave up'),
);

/// Splits after `.`, `!` and `?` followed by a space.
class _Sentences extends SimpleAnalyzer {
  @override
  List<SentenceSpan> sentences(String text) {
    final spans = <SentenceSpan>[];
    var start = 0;
    for (final m in RegExp(r'[.!?]\s+').allMatches(text)) {
      spans.add(SentenceSpan(start, m.start + 1));
      start = m.end;
    }
    if (start < text.length) spans.add(SentenceSpan(start, text.length));
    return spans;
  }
}

class _Delayed implements LookupProvider {
  new(this._inner, this._delay);

  final LookupProvider _inner;
  final Duration _delay;

  @override
  ProviderId get id => _inner.id;

  @override
  ProviderInfo get info => _inner.info;

  @override
  bool supports(LookupMode mode) => _inner.supports(mode);

  @override
  Future<LookupResult> lookup(LookupQuery query, {CancelToken? cancel}) =>
      Future<void>.delayed(_delay).then((_) => _inner.lookup(query));
}

void main() {
  late _Journal journal;
  late ScriptedProvider provider;

  setUp(() {
    journal = _Journal();
    provider = ScriptedProvider(
      'deepl',
      modes: {LookupMode.enRu},
      answer: result('deepl', ['  сдался ']),
    );
  });

  TranslatePhrase scenario() => TranslatePhrase(
    provider: provider,
    journal: journal,
    clock: FixedClock(DateTime.utc(2026, 1, 2)),
    ids: CountingIds(),
    analyzer: _Sentences(),
  );

  test('success: translation from the provider, nothing written yet', () async {
    final outcome = await scenario()(
      text: ' he gave up ',
      sentence: 'Then he gave up.',
      locator: _at,
    );

    expect(outcome, isA<PhraseTranslated>());
    final translated = outcome as PhraseTranslated;
    expect(translated.text, 'he gave up');
    expect(translated.translation, 'сдался');
    expect(translated.provider.value, 'deepl');
    expect(provider.calls.single.mode, LookupMode.enRu);
    expect(provider.calls.single.sentence, 'Then he gave up.');
    expect(journal.items, isEmpty);
  });

  test('the note is the note of the first sense, trimmed', () async {
    provider.answer = const LookupResult(
      provider: ProviderId('service'),
      senses: [
        Sense(text: 'сдался', note: ' give up: stop trying '),
        Sense(text: 'бросил', note: 'other'),
      ],
    );
    final outcome = await scenario()(text: 'he gave up') as PhraseTranslated;

    expect(outcome.translation, 'сдался');
    expect(outcome.note, 'give up: stop trying');
  });

  test('no note, or a blank one, is null', () async {
    expect((await scenario()(text: 'a b') as PhraseTranslated).note, isNull);
    provider.answer = const LookupResult(
      provider: ProviderId('service'),
      senses: [Sense(text: 'x', note: '  ')],
    );
    expect((await scenario()(text: 'a b') as PhraseTranslated).note, isNull);
  });

  test('the note is part of the outcome equality', () {
    PhraseTranslated make(String? note) => PhraseTranslated(
      id: const PhraseLookupId('1'),
      text: 'a b',
      translation: 'x',
      provider: const ProviderId('p'),
      at: DateTime.utc(2026),
      note: note,
    );

    expect(make('n'), make('n'));
    expect(make('n').hashCode, make('n').hashCode);
    expect(make('n'), isNot(make(null)));
  });

  test('record writes the entry; a second record does not duplicate', () async {
    final s = scenario();
    final outcome = await s(
      text: 'he gave up',
      sentence: 'S',
      locator: _at,
    ) as PhraseTranslated;

    expect(await s.record(outcome), isTrue);
    expect(await s.record(outcome), isTrue);

    final entry = journal.items.single;
    expect(entry.id, outcome.id);
    expect(entry.text, 'he gave up');
    expect(entry.translation, 'сдался');
    expect(entry.sentence, 'S');
    expect(entry.locator, _at);
    expect(entry.at, DateTime.utc(2026, 1, 2));
  });

  test('the context goes to the provider, the journal keeps the sentence '
      '(T-167)', () async {
    final s = scenario();
    final outcome = await s(
      text: 'he gave up',
      sentence: 'Then he gave up.',
      context: 'He tried for a week.\nThen he gave up.',
      locator: _at,
    ) as PhraseTranslated;

    final query = provider.calls.single;
    expect(query.sentence, 'Then he gave up.');
    expect(query.context, 'He tried for a week.\nThen he gave up.');
    expect(outcome.sentence, 'Then he gave up.');
    expect(await s.record(outcome), isTrue);
    expect(journal.items.single.sentence, 'Then he gave up.');
  });

  test('without a context the query has none', () async {
    await scenario()(text: 'he gave up', sentence: 'S', locator: _at);
    expect(provider.calls.single.context, isNull);
  });

  test('record writes the note; no note is null', () async {
    provider.answer = const LookupResult(
      provider: ProviderId('service'),
      senses: [Sense(text: 'сдался', note: 'give up: stop trying')],
    );
    final s = scenario();
    await s.record(
      await s(text: 'he gave up', locator: _at) as PhraseTranslated,
    );
    expect(journal.items.single.note, 'give up: stop trying');

    journal.items.clear();
    provider.answer = const LookupResult(
      provider: ProviderId('service'),
      senses: [Sense(text: 'сдался')],
    );
    await s.record(
      await s(text: 'he gave up', locator: _at) as PhraseTranslated,
    );
    expect(journal.items.single.note, isNull);
  });

  test('without a locator nothing can be recorded', () async {
    final s = scenario();
    final outcome = await s(text: 'he gave up') as PhraseTranslated;

    expect(await s.record(outcome), isFalse);
    expect(journal.items, isEmpty);
  });

  test('another call is another entry', () async {
    final s = scenario();
    final a = await s(text: 'he gave up', locator: _at) as PhraseTranslated;
    final b = await s(text: 'he gave up', locator: _at) as PhraseTranslated;
    await s.record(a);
    await s.record(b);

    expect(journal.items, hasLength(2));
  });

  group('too long: the provider is not asked, nothing is written', () {
    const tooLong = PhraseFailed(kind: PhraseFailureKind.tooLong);

    test('two sentences', () async {
      final outcome = await scenario()(
        text: 'He gave up. Then he left.',
        locator: _at,
      );

      expect(outcome, tooLong);
      expect(provider.calls, isEmpty);
      expect(journal.items, isEmpty);
    });

    test('one sentence over 500 characters', () async {
      final outcome = await scenario()(
        text: List.filled(130, 'word').join(' '),
        locator: _at,
      );

      expect(outcome, tooLong);
      expect(provider.calls, isEmpty);
      expect(journal.items, isEmpty);
    });

    test('one sentence of up to 500 characters is translated', () async {
      final text = 'a' * 500;
      expect(await scenario()(text: text), isA<PhraseTranslated>());
      expect(provider.calls.single.text, text);
    });

    test('one sentence with a trailing stop is translated', () async {
      expect(await scenario()(text: 'He gave up. '), isA<PhraseTranslated>());
    });

    test('two words inside a sentence are translated', () async {
      expect(await scenario()(text: 'gave up'), isA<PhraseTranslated>());
      expect(provider.calls, hasLength(1));
    });
  });

  group('failures are values and write nothing', () {
    const cases = {
      'no_key': PhraseFailureKind.noKey,
      'network': PhraseFailureKind.network,
      'timeout': PhraseFailureKind.timeout,
      'bad_key: HTTP 403': PhraseFailureKind.badKey,
      'quota': PhraseFailureKind.quota,
      'rate_limit': PhraseFailureKind.rateLimit,
      'server_error': PhraseFailureKind.serverError,
      'bad_token: HTTP 401': PhraseFailureKind.badToken,
      'service_disabled': PhraseFailureKind.serviceDisabled,
      'http_418': PhraseFailureKind.other,
      'bad_response': PhraseFailureKind.other,
    };
    for (final MapEntry(key: message, value: kind) in cases.entries) {
      test(message, () async {
        provider.failure = ProviderUnavailable(message);
        final outcome = await scenario()(text: 'a b', locator: _at);

        expect(outcome, PhraseFailed(kind: kind, message: message));
        expect(journal.items, isEmpty);
      });
    }

    test('LookupNotFound and an empty translation', () async {
      provider.failure = const LookupNotFound();
      expect(
        await scenario()(text: 'a b', locator: _at),
        const PhraseFailed(kind: PhraseFailureKind.notFound),
      );
      provider
        ..failure = null
        ..answer = result('deepl', ['  ']);
      expect(
        await scenario()(text: 'a b', locator: _at),
        const PhraseFailed(kind: PhraseFailureKind.notFound),
      );
      expect(journal.items, isEmpty);
    });
  });

  test('a cancelled token throws and the provider is not asked', () async {
    final cancel = CancelToken()..cancel();

    await expectLater(
      scenario()(text: 'a b', cancel: cancel),
      throwsA(isA<CancelledException>()),
    );
    expect(provider.calls, isEmpty);
  });

  test(
    'is not limited by a chain timeout: waits for a slow provider',
    () async {
      final s = TranslatePhrase(
        provider: _Delayed(provider, const Duration(milliseconds: 80)),
        journal: journal,
        clock: FixedClock(DateTime.utc(2026)),
        ids: CountingIds(),
        analyzer: _Sentences(),
      );
      expect(await s(text: 'a b'), isA<PhraseTranslated>());
    },
  );
}
