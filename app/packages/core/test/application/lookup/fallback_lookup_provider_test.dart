import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const _query = LookupQuery(text: 'gave up', mode: LookupMode.enRu);

void main() {
  late List<String> log;
  late ScriptedProvider service;
  late ScriptedProvider deepl;

  setUp(() {
    log = [];
    service = ScriptedProvider(
      'service',
      modes: {LookupMode.enRu},
      answer: result('service', ['сдался']),
      log: log,
    );
    deepl = ScriptedProvider(
      'deepl',
      modes: {LookupMode.enRu},
      answer: result('deepl', ['бросил']),
      log: log,
    );
  });

  FallbackLookupProvider both() => FallbackLookupProvider([service, deepl]);

  test('the first answers: the second is not asked', () async {
    final answer = await both().lookup(_query);

    expect(answer.provider.value, 'service');
    expect(log, ['service']);
  });

  test('the first is unavailable: the second answers', () async {
    service.failure = const ProviderUnavailable('network');

    final answer = await both().lookup(_query);

    expect(answer.provider.value, 'deepl');
    expect(log, ['service', 'deepl']);
  });

  test('LookupNotFound does not go on', () async {
    service.failure = const LookupNotFound('none');

    await expectLater(both().lookup(_query), throwsA(isA<LookupNotFound>()));
    expect(log, ['service']);
  });

  test('LookupNotFound of the second also comes out', () async {
    service.failure = const ProviderUnavailable('network');
    deepl.failure = const LookupNotFound();

    await expectLater(both().lookup(_query), throwsA(isA<LookupNotFound>()));
  });

  test('a cancelled token stops at once', () async {
    final cancel = CancelToken()..cancel();

    await expectLater(
      both().lookup(_query, cancel: cancel),
      throwsA(isA<CancelledException>()),
    );
    expect(log, isEmpty);
  });

  test('cancelled during the first: the second is not asked', () async {
    final cancel = CancelToken();
    service = ScriptedProvider(
      'service',
      modes: {LookupMode.enRu},
      failure: const ProviderUnavailable('network'),
      log: log,
      onCall: cancel.cancel,
    );

    await expectLater(
      FallbackLookupProvider([service, deepl]).lookup(_query, cancel: cancel),
      throwsA(isA<CancelledException>()),
    );
    expect(log, ['service']);
  });

  test('network + no_key: the error is network', () async {
    service.failure = const ProviderUnavailable('network');
    deepl.failure = const ProviderUnavailable('no_key');

    await expectLater(
      both().lookup(_query),
      throwsA(
        isA<ProviderUnavailable>().having(
          (e) => e.message,
          'message',
          'network',
        ),
      ),
    );
  });

  test('no_key + timeout: the error is timeout, not the first', () async {
    service.failure = const ProviderUnavailable('no_key');
    deepl.failure = const ProviderUnavailable('timeout');

    await expectLater(
      both().lookup(_query),
      throwsA(
        isA<ProviderUnavailable>().having(
          (e) => e.message,
          'message',
          'timeout',
        ),
      ),
    );
  });

  test('two failures with real codes: the first one', () async {
    service.failure = const ProviderUnavailable('bad_token: HTTP 401');
    deepl.failure = const ProviderUnavailable('network');

    await expectLater(
      both().lookup(_query),
      throwsA(
        isA<ProviderUnavailable>().having(
          (e) => e.message,
          'message',
          'bad_token: HTTP 401',
        ),
      ),
    );
  });

  test('no_key + no_key: no_key', () async {
    service.failure = const ProviderUnavailable('no_key');
    deepl.failure = const ProviderUnavailable('no_key: nothing stored');

    await expectLater(
      both().lookup(_query),
      throwsA(
        isA<ProviderUnavailable>().having(
          (e) => e.message,
          'message',
          'no_key',
        ),
      ),
    );
  });

  test('off + no_key: no_key, a turned-off provider says the least', () async {
    service.failure = const ProviderUnavailable('off: service');
    deepl.failure = const ProviderUnavailable('no_key');

    await expectLater(
      both().lookup(_query),
      throwsA(
        isA<ProviderUnavailable>().having(
          (e) => e.message,
          'message',
          'no_key',
        ),
      ),
    );
  });

  test('off + network: network', () async {
    service.failure = const ProviderUnavailable('off: service');
    deepl.failure = const ProviderUnavailable('network');

    await expectLater(
      both().lookup(_query),
      throwsA(
        isA<ProviderUnavailable>().having(
          (e) => e.message,
          'message',
          'network',
        ),
      ),
    );
  });

  test("id and info are the first provider's", () {
    final fallback = both();

    expect(fallback.id, service.id);
    expect(fallback.info, service.info);
  });

  test('supports a mode when any provider does', () {
    final enOnly = ScriptedProvider('dict', modes: {LookupMode.enEn});
    final fallback = FallbackLookupProvider([enOnly, deepl]);

    expect(fallback.supports(LookupMode.enRu), isTrue);
    expect(fallback.supports(LookupMode.enEn), isTrue);
    expect(both().supports(LookupMode.enEn), isFalse);
  });

  test('a provider without the mode is skipped', () async {
    final enOnly = ScriptedProvider(
      'dict',
      modes: {LookupMode.enEn},
      answer: result('dict'),
      log: log,
    );

    final answer = await FallbackLookupProvider([enOnly, deepl]).lookup(_query);

    expect(answer.provider.value, 'deepl');
    expect(log, ['deepl']);
  });

  test('no provider for the mode: unavailable', () async {
    await expectLater(
      both().lookup(const LookupQuery(text: 'x', mode: LookupMode.enEn)),
      throwsA(isA<ProviderUnavailable>()),
    );
    expect(log, isEmpty);
  });
}
