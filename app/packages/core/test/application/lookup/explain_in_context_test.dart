import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:test/test.dart';

import 'fakes.dart';

class _Translator implements ContextTranslator {
  final List<Map<String, Object?>> calls = [];
  ContextGloss? gloss;
  LookupFailure? failure;

  @override
  Future<ContextGloss> translate({
    required String word,
    required String sentence,
    required LookupMode mode,
    String? lemma,
    String? context,
    List<String> senses = const [],
    CancelToken? cancel,
  }) async {
    calls.add({
      'word': word,
      'lemma': lemma,
      'sentence': sentence,
      'context': context,
      'senses': senses,
      'mode': mode,
      'cancel': cancel,
    });
    cancel?.throwIfCancelled();
    final failure = this.failure;
    if (failure != null) throw failure;
    return gloss!;
  }
}

ContextGloss _gloss({String translation = 'берег', DateTime? at}) =>
    ContextGloss(
      translation: translation,
      provider: const ProviderId('service.ollama'),
      mode: LookupMode.enRu,
      at: at ?? DateTime.utc(2000),
      note: 'берег реки',
      senseIndex: 1,
    );

void main() {
  late _Translator translator;
  final now = DateTime.utc(2026, 5, 6);

  setUp(() {
    translator = _Translator()..gloss = _gloss();
  });

  ExplainInContext scenario() =>
      ExplainInContext(translator: translator, clock: FixedClock(now));

  test('the answer comes back with the time of the clock', () async {
    final cancel = CancelToken();
    final outcome = await scenario()(
      word: ' bank ',
      lemma: 'bank',
      sentence: ' They sat on the bank. ',
      senses: const ['банк', 'берег'],
      mode: LookupMode.enRu,
      cancel: cancel,
    );

    expect(outcome, ContextExplained(_gloss(at: now)));
    final call = translator.calls.single;
    expect(call['word'], 'bank');
    expect(call['lemma'], 'bank');
    expect(call['sentence'], 'They sat on the bank.');
    expect(call['senses'], ['банк', 'берег']);
    expect(call['mode'], LookupMode.enRu);
    expect(call['cancel'], same(cancel));
    expect(call['context'], isNull);
  });

  test('the context goes to the translator trimmed (T-167)', () async {
    await scenario()(
      word: 'bank',
      sentence: 'They sat on the bank.',
      context: ' It was warm.\nThey sat on the bank. ',
      mode: LookupMode.enRu,
    );
    await scenario()(
      word: 'bank',
      sentence: 'They sat on the bank.',
      context: '  ',
      mode: LookupMode.enRu,
    );

    expect(translator.calls.map((c) => c['context']), [
      'It was warm.\nThey sat on the bank.',
      null,
    ]);
    expect(translator.calls.first['sentence'], 'They sat on the bank.');
  });

  group('failures are values', () {
    const cases = {
      'no_key': PhraseFailureKind.noKey,
      'network': PhraseFailureKind.network,
      'timeout': PhraseFailureKind.timeout,
      'bad_key: HTTP 403': PhraseFailureKind.badKey,
      'quota': PhraseFailureKind.quota,
      'rate_limit': PhraseFailureKind.rateLimit,
      'server_error: HTTP 502': PhraseFailureKind.serverError,
      'bad_token: HTTP 401': PhraseFailureKind.badToken,
      'service_disabled': PhraseFailureKind.serviceDisabled,
      'provider_error': PhraseFailureKind.other,
      'bad_response': PhraseFailureKind.other,
    };
    for (final MapEntry(key: message, value: kind) in cases.entries) {
      test(message, () async {
        translator.failure = ProviderUnavailable(message);

        expect(
          await scenario()(
            word: 'bank',
            sentence: 'On the bank.',
            mode: LookupMode.enRu,
          ),
          ContextFailed(kind: kind, message: message),
        );
      });
    }

    test('an unavailable provider without a message is other', () async {
      translator.failure = const ProviderUnavailable();

      expect(
        await scenario()(word: 'a', sentence: 'b', mode: LookupMode.enRu),
        const ContextFailed(kind: PhraseFailureKind.other),
      );
    });

    test('LookupNotFound and an empty translation are notFound', () async {
      translator.failure = const LookupNotFound('none');
      expect(
        await scenario()(word: 'a', sentence: 'b', mode: LookupMode.enRu),
        const ContextFailed(kind: PhraseFailureKind.notFound, message: 'none'),
      );

      translator
        ..failure = null
        ..gloss = _gloss(translation: '  ');
      expect(
        await scenario()(word: 'a', sentence: 'b', mode: LookupMode.enRu),
        const ContextFailed(kind: PhraseFailureKind.notFound),
      );
    });
  });

  test(
    'an empty or blank sentence is other, the translator is not asked',
    () async {
      for (final sentence in ['', '   \n']) {
        expect(
          await scenario()(
            word: 'bank',
            sentence: sentence,
            mode: LookupMode.enRu,
          ),
          const ContextFailed(kind: PhraseFailureKind.other),
        );
      }
      expect(translator.calls, isEmpty);
    },
  );

  test('an empty word is other, the translator is not asked', () async {
    expect(
      await scenario()(
        word: ' ',
        sentence: 'On the bank.',
        mode: LookupMode.enRu,
      ),
      const ContextFailed(kind: PhraseFailureKind.other),
    );
    expect(translator.calls, isEmpty);
  });

  test('a cancelled token throws before the translator is asked', () async {
    final cancel = CancelToken()..cancel();

    await expectLater(
      scenario()(
        word: 'bank',
        sentence: 'On the bank.',
        mode: LookupMode.enRu,
        cancel: cancel,
      ),
      throwsA(isA<CancelledException>()),
    );
    expect(translator.calls, isEmpty);
  });

  test('cancelled while the translator works: thrown, not a value', () async {
    final cancel = CancelToken();
    final slow = _Slow(cancel.cancel);

    await expectLater(
      ExplainInContext(translator: slow, clock: FixedClock(now))(
        word: 'bank',
        sentence: 'On the bank.',
        mode: LookupMode.enRu,
        cancel: cancel,
      ),
      throwsA(isA<CancelledException>()),
    );
  });

  group('record', () {
    final event = LookupEvent(
      id: const LookupEventId('e1'),
      query: const LookupQuery(text: 'bank', mode: LookupMode.enRu),
      result: const LookupResult(
        provider: ProviderId('stardict'),
        senses: [Sense(text: 'берег')],
      ),
      at: DateTime.utc(2026, 5, 6),
    );

    ExplainInContext withJournal(MemoryJournal journal) => ExplainInContext(
      translator: translator,
      clock: FixedClock(now),
      journal: journal,
    );

    test('adds the gloss to a recorded event', () async {
      final journal = MemoryJournal();
      await journal.record(event);
      final gloss = _gloss(at: now);

      expect(await withJournal(journal).record(event.id, gloss), isTrue);
      expect(journal.events.single, event.copyWith(contextGloss: gloss));
    });

    test('an event that is not recorded yet gives false', () async {
      final journal = MemoryJournal();

      expect(await withJournal(journal).record(event.id, _gloss()), isFalse);
      expect(journal.events, isEmpty);
    });

    test('without a journal gives false', () async {
      expect(await scenario().record(event.id, _gloss()), isFalse);
    });

    test('call still writes nothing', () async {
      final journal = MemoryJournal();
      await journal.record(event);
      await withJournal(journal)(
        word: 'bank',
        sentence: 'The bank.',
        mode: LookupMode.enRu,
      );
      expect(journal.events.single.contextGloss, isNull);
    });
  });

  test('ContextOutcome equality', () {
    expect(ContextExplained(_gloss()), ContextExplained(_gloss()));
    expect(
      ContextExplained(_gloss()).hashCode,
      ContextExplained(_gloss()).hashCode,
    );
    expect(
      const ContextFailed(kind: PhraseFailureKind.network, message: 'm'),
      isNot(const ContextFailed(kind: PhraseFailureKind.network)),
    );
  });
}

class _Slow implements ContextTranslator {
  new(this._onCall);

  final void Function() _onCall;

  @override
  Future<ContextGloss> translate({
    required String word,
    required String sentence,
    required LookupMode mode,
    String? lemma,
    String? context,
    List<String> senses = const [],
    CancelToken? cancel,
  }) async {
    _onCall();
    return _gloss();
  }
}
