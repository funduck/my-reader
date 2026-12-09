import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const _query = LookupQuery(text: 'gave up', mode: LookupMode.enRu);

final _gloss = ContextGloss(
  translation: 'берег',
  provider: const ProviderId('service'),
  mode: LookupMode.enRu,
  at: DateTime.utc(2024),
);

class _Translator implements ContextTranslator {
  int calls = 0;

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
    calls++;
    return _gloss;
  }
}

void main() {
  group('SwitchableLookupProvider', () {
    late List<String> log;
    late ScriptedProvider inner;
    var enabled = true;

    setUp(() {
      log = [];
      enabled = true;
      inner = ScriptedProvider(
        'service',
        modes: {LookupMode.enRu},
        answer: result('service', ['сдался']),
        log: log,
      );
    });

    SwitchableLookupProvider wrap() =>
        SwitchableLookupProvider(inner, enabled: () async => enabled);

    test('on: asks the wrapped provider', () async {
      final answer = await wrap().lookup(_query);

      expect(answer.provider.value, 'service');
      expect(log, ['service']);
    });

    test('off: throws off and does not ask', () async {
      enabled = false;

      await expectLater(
        wrap().lookup(_query),
        throwsA(
          isA<ProviderUnavailable>().having(
            (e) => phraseFailureKindOf(e.message),
            'kind',
            PhraseFailureKind.turnedOff,
          ),
        ),
      );
      expect(log, isEmpty);
    });

    test('the switch is read on every request', () async {
      final provider = wrap();
      enabled = false;
      await expectLater(
        provider.lookup(_query),
        throwsA(isA<ProviderUnavailable>()),
      );

      enabled = true;
      expect((await provider.lookup(_query)).provider.value, 'service');
    });

    test('id, info and modes are the wrapped ones', () {
      final provider = wrap();

      expect(provider.id, inner.id);
      expect(provider.info, inner.info);
      expect(provider.supports(LookupMode.enRu), isTrue);
      expect(provider.supports(LookupMode.enEn), isFalse);
    });

    test('in a fallback, a turned-off first provider is skipped', () async {
      enabled = false;
      final deepl = ScriptedProvider(
        'deepl',
        modes: {LookupMode.enRu},
        answer: result('deepl', ['бросил']),
        log: log,
      );

      final answer = await FallbackLookupProvider([wrap(), deepl])
          .lookup(_query);

      expect(answer.provider.value, 'deepl');
      expect(log, ['deepl']);
    });
  });

  group('SwitchableContextTranslator', () {
    test('on: asks; off: throws off without asking', () async {
      final inner = _Translator();
      var enabled = true;
      final translator = SwitchableContextTranslator(
        inner,
        enabled: () async => enabled,
      );
      Future<ContextGloss> ask() => translator.translate(
        word: 'bank',
        sentence: 'The bank of the river.',
        mode: LookupMode.enRu,
      );

      expect(await ask(), _gloss);
      enabled = false;
      await expectLater(
        ask(),
        throwsA(
          isA<ProviderUnavailable>().having(
            (e) => providerFailureCode(e.message),
            'code',
            'off',
          ),
        ),
      );
      expect(inner.calls, 1);
    });
  });
}
