import 'dart:async';
import 'dart:convert';

import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lookup_service/lookup_service.dart';
import 'package:test/test.dart';

final _now = DateTime.utc(2026, 12, 7, 10);

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response _ok(Map<String, Object?> fields) => _json({
  'translation': 'берег',
  'note': null,
  'sense': null,
  'provider': 'ollama',
  'cached': false,
  ...fields,
});

ServiceContextTranslator _translator(
  MockClient client, {
  String? token = 'secret-token-123',
  String? baseUrl = 'http://mac.local:8080/',
  Duration timeout = const Duration(seconds: 45),
}) => ServiceContextTranslator(
  client: client,
  baseUrl: () async => baseUrl,
  token: () async => token,
  clock: () => _now,
  timeout: timeout,
);

Future<ContextGloss> _ask(
  ServiceContextTranslator t, {
  String word = 'bank',
  String sentence = 'They sat on the bank.',
  LookupMode mode = LookupMode.enRu,
  String? lemma,
  String? context,
  List<String> senses = const [],
  CancelToken? cancel,
}) => t.translate(
  word: word,
  sentence: sentence,
  mode: mode,
  lemma: lemma,
  context: context,
  senses: senses,
  cancel: cancel,
);

Matcher _unavailable(String code) => throwsA(
  isA<ProviderUnavailable>().having(
    (e) => e.message,
    'message',
    startsWith(code),
  ),
);

void main() {
  group('ServiceContextTranslator', () {
    test('request: address, headers, body', () async {
      late http.Request seen;
      final t = _translator(
        MockClient((r) async {
          seen = r;
          return _ok({});
        }),
      );
      await _ask(
        t,
        word: ' bank ',
        lemma: 'bank',
        senses: ['банк', 'берег (реки)'],
      );
      expect(seen.method, 'POST');
      expect(seen.url, Uri.parse('http://mac.local:8080/api/v1/word'));
      expect(seen.headers['Authorization'], 'Bearer secret-token-123');
      expect(seen.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(seen.body), {
        'word': 'bank',
        'lemma': 'bank',
        'sentence': 'They sat on the bank.',
        'senses': ['банк', 'берег (реки)'],
        'mode': 'en-ru',
      });
    });

    test('context is sent trimmed (T-167)', () async {
      late Map<String, Object?> body;
      final t = _translator(
        MockClient((r) async {
          body = jsonDecode(r.body) as Map<String, Object?>;
          return _ok({});
        }),
      );
      await _ask(t, context: ' It was warm.\nThey sat on the bank. ');
      expect(body['context'], 'It was warm.\nThey sat on the bank.');
      expect(body['sentence'], 'They sat on the bank.');
    });

    test('blank context or one over 2000 characters is left out, the '
        'request still goes', () async {
      final bodies = <Map<String, Object?>>[];
      final t = _translator(
        MockClient((r) async {
          bodies.add(jsonDecode(r.body) as Map<String, Object?>);
          return _ok({});
        }),
      );
      await _ask(t, context: '  ');
      await _ask(t, context: 'я' * 2001);
      await _ask(t, context: 'я' * 2000);
      expect(bodies.map((b) => b.containsKey('context')), [false, false, true]);
      expect(bodies.last['context'], 'я' * 2000);
    });

    test('enEn mode, no lemma, no senses', () async {
      late Map<String, Object?> body;
      final t = _translator(
        MockClient((r) async {
          body = jsonDecode(r.body) as Map<String, Object?>;
          return _ok({});
        }),
      );
      await _ask(t, mode: LookupMode.enEn, lemma: ' ');
      expect(body['mode'], 'en-en');
      expect(body.containsKey('lemma'), isFalse);
      expect(body['senses'], isEmpty);
    });

    test('null address is localhost', () async {
      late Uri seen;
      final t = _translator(
        MockClient((r) async {
          seen = r.url;
          return _ok({});
        }),
        baseUrl: null,
      );
      await _ask(t);
      expect(seen, Uri.parse('http://localhost:8080/api/v1/word'));
    });

    test('senses are cut to 30 strings of 300 characters', () async {
      late Map<String, Object?> body;
      final t = _translator(
        MockClient((r) async {
          body = jsonDecode(r.body) as Map<String, Object?>;
          return _ok({});
        }),
      );
      await _ask(t, senses: [for (var i = 0; i < 40; i++) 'я' * 400]);
      final sent = (body['senses']! as List<Object?>).cast<String>();
      expect(sent, hasLength(30));
      expect(sent.every((s) => s.length == 300), isTrue);
    });

    test('a word over 100 or a sentence over 1000 is not sent', () async {
      final t = _translator(MockClient((_) async => fail('no request')));
      await expectLater(_ask(t, word: 'a' * 101), _unavailable('other'));
      await expectLater(_ask(t, sentence: 'a' * 1001), _unavailable('other'));
    });

    test('full answer', () async {
      final t = _translator(
        MockClient(
          (_) async =>
              _ok({'translation': ' берег ', 'note': 'берег реки', 'sense': 1}),
        ),
      );
      expect(
        await _ask(t),
        ContextGloss(
          translation: 'берег',
          note: 'берег реки',
          senseIndex: 1,
          provider: const ProviderId('service/ollama'),
          mode: LookupMode.enRu,
          at: _now,
        ),
      );
    });

    test('null note and sense', () async {
      final t = _translator(MockClient((_) async => _ok({})));
      final gloss = await _ask(t, mode: LookupMode.enEn);
      expect(gloss.note, isNull);
      expect(gloss.senseIndex, isNull);
      expect(gloss.mode, LookupMode.enEn);
    });

    test('a blank note becomes null', () async {
      final t = _translator(MockClient((_) async => _ok({'note': ' '})));
      expect((await _ask(t)).note, isNull);
    });

    for (final token in <String?>[null, '', '  ']) {
      test('no token ($token): no_key, no request', () async {
        final t = _translator(
          MockClient((_) async => fail('no request')),
          token: token,
        );
        await expectLater(_ask(t), _unavailable('no_key'));
      });
    }

    final statuses = <(int, String, String)>[
      (401, 'bad_token', 'bad_token'),
      (429, 'rate_limit', 'rate_limit'),
      (503, 'api_disabled', 'service_disabled'),
      (502, 'provider_error', 'server_error'),
      (504, 'provider_timeout', 'timeout'),
      (413, 'too_long', 'http_413'),
      (400, 'bad_request', 'http_400'),
    ];
    for (final (status, error, code) in statuses) {
      test('HTTP $status $error is $code', () async {
        final t = _translator(
          MockClient((_) async => _json({'error': error}, status)),
        );
        await expectLater(_ask(t), _unavailable(code));
      });
    }

    test('a network error is network', () async {
      final t = _translator(
        MockClient((_) async => throw http.ClientException('offline')),
      );
      await expectLater(_ask(t), _unavailable('network'));
    });

    test('a timeout of the app is timeout', () async {
      final never = Completer<http.Response>();
      final t = _translator(
        MockClient((_) => never.future),
        timeout: const Duration(milliseconds: 50),
      );
      await expectLater(_ask(t), _unavailable('timeout'));
    });

    for (final body in ['<html>', '[]', '{"translation":"x"}']) {
      test('bad body $body is bad_response', () async {
        final t = _translator(
          MockClient((_) async => http.Response(body, 200)),
        );
        await expectLater(_ask(t), _unavailable('bad_response'));
      });
    }

    test('an empty translation is LookupNotFound', () async {
      final t = _translator(MockClient((_) async => _ok({'translation': ' '})));
      await expectLater(_ask(t), throwsA(isA<LookupNotFound>()));
    });

    test('cancel while the request is in flight', () async {
      final never = Completer<http.Response>();
      final t = _translator(MockClient((_) => never.future));
      final cancel = CancelToken();
      final expectation = expectLater(
        _ask(t, cancel: cancel),
        throwsA(isA<CancelledException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      cancel.cancel();
      await expectation;
    });

    test('a token cancelled beforehand sends nothing', () async {
      final t = _translator(MockClient((_) async => fail('no request')));
      final cancel = CancelToken()..cancel();
      await expectLater(
        _ask(t, cancel: cancel),
        throwsA(isA<CancelledException>()),
      );
    });
  });
}
