import 'dart:async';
import 'dart:convert';

import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logging/logging.dart';
import 'package:lookup_service/lookup_service.dart';
import 'package:test/test.dart';

const _token = 'secret-token-123';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response _ok(
  String translation, {
  String? note,
  String provider = 'ollama',
}) => _json({
  'translation': translation,
  'note': note,
  'base': null,
  'provider': provider,
  'cached': false,
});

const _phrase = LookupQuery(text: 'give up', mode: LookupMode.enRu);

ServicePhraseProvider _provider(
  MockClient client, {
  String? token = _token,
  String? baseUrl = 'http://mac.local:8080',
  Duration timeout = const Duration(seconds: 45),
}) => ServicePhraseProvider(
  client: client,
  baseUrl: () async => baseUrl,
  token: () async => token,
  timeout: timeout,
);

Matcher _unavailable(String code) => throwsA(
  isA<ProviderUnavailable>().having(
    (e) => e.message,
    'message',
    startsWith(code),
  ),
);

void main() {
  group('ServicePhraseProvider', () {
    test('info', () {
      final p = _provider(MockClient((_) async => _ok('x')));
      expect(p.info.isOnline, isTrue);
      expect(p.info.modes, {LookupMode.enRu});
      expect(p.supports(LookupMode.enEn), isFalse);
      expect(p.timeout, const Duration(seconds: 45));
    });

    test('request: address, headers, body', () async {
      late http.Request seen;
      final p = _provider(
        MockClient((r) async {
          seen = r;
          return _ok('сдаваться');
        }),
        baseUrl: 'http://mac.local:8080/',
      );
      await p.lookup(
        const LookupQuery(
          text: ' give up ',
          mode: LookupMode.enRu,
          sentence: 'He did not give up.',
        ),
      );
      expect(seen.method, 'POST');
      expect(seen.url, Uri.parse('http://mac.local:8080/api/v1/phrase'));
      expect(seen.headers['Authorization'], 'Bearer $_token');
      expect(seen.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(seen.body), {
        'text': 'give up',
        'sentence': 'He did not give up.',
        'mode': 'en-ru',
      });
    });

    test('context is sent trimmed (T-167)', () async {
      late Map<String, Object?> body;
      final p = _provider(
        MockClient((r) async {
          body = jsonDecode(r.body) as Map<String, Object?>;
          return _ok('сдался');
        }),
      );
      await p.lookup(
        const LookupQuery(
          text: 'give up',
          mode: LookupMode.enRu,
          sentence: 'Then he gave up.',
          context: ' He tried for a week.\nThen he gave up. ',
        ),
      );
      expect(body, {
        'text': 'give up',
        'sentence': 'Then he gave up.',
        'context': 'He tried for a week.\nThen he gave up.',
        'mode': 'en-ru',
      });
    });

    test('blank context or one over 2000 characters is left out, the '
        'request still goes', () async {
      final bodies = <Map<String, Object?>>[];
      final p = _provider(
        MockClient((r) async {
          bodies.add(jsonDecode(r.body) as Map<String, Object?>);
          return _ok('x');
        }),
      );
      for (final context in ['  ', 'я' * 2001, 'я' * 2000]) {
        await p.lookup(
          LookupQuery(
            text: 'give up',
            mode: LookupMode.enRu,
            sentence: 'S.',
            context: context,
          ),
        );
      }
      expect(bodies.map((b) => b.containsKey('context')), [false, false, true]);
    });

    test('no sentence field when blank; null address is localhost', () async {
      late http.Request seen;
      final p = _provider(
        MockClient((r) async {
          seen = r;
          return _ok('x');
        }),
        baseUrl: null,
      );
      await p.lookup(
        const LookupQuery(text: 'a', mode: LookupMode.enRu, sentence: ' '),
      );
      expect(seen.url, Uri.parse('http://localhost:8080/api/v1/phrase'));
      expect(
        (jsonDecode(seen.body) as Map<String, Object?>).containsKey('sentence'),
        isFalse,
      );
    });

    test('address and token are read on every request', () async {
      final bases = ['http://a:1', 'http://b:2/'];
      final tokens = ['t1', 't2'];
      final seen = <String>[];
      final p = ServicePhraseProvider(
        client: MockClient((r) async {
          seen.add('${r.url.authority} ${r.headers['Authorization']}');
          return _ok('x');
        }),
        baseUrl: () async => bases.removeAt(0),
        token: () async => tokens.removeAt(0),
      );
      await p.lookup(_phrase);
      await p.lookup(_phrase);
      expect(seen, ['a:1 Bearer t1', 'b:2 Bearer t2']);
    });

    test('answer with note, from ollama', () async {
      final p = _provider(
        MockClient((_) async => _ok(' бросил ', note: 'give up — бросить')),
      );
      expect(
        await p.lookup(_phrase),
        const LookupResult(
          provider: ProviderId('service/ollama'),
          senses: [Sense(text: 'бросил', note: 'give up — бросить')],
        ),
      );
    });

    test('answer without note, from deepl', () async {
      final p = _provider(
        MockClient((_) async => _ok('бросил', provider: 'deepl')),
      );
      expect(
        await p.lookup(_phrase),
        const LookupResult(
          provider: ProviderId('service/deepl'),
          senses: [Sense(text: 'бросил')],
        ),
      );
    });

    test('a blank note becomes null', () async {
      final p = _provider(MockClient((_) async => _ok('x', note: '  ')));
      expect((await p.lookup(_phrase)).senses.single.note, isNull);
    });

    test('mode enEn is unavailable without a request', () async {
      final p = _provider(MockClient((_) async => fail('no request')));
      await expectLater(
        p.lookup(const LookupQuery(text: 'a', mode: LookupMode.enEn)),
        _unavailable('unsupported_mode'),
      );
    });

    test('text over the limits is not sent', () async {
      final p = _provider(MockClient((_) async => fail('no request')));
      await expectLater(
        p.lookup(LookupQuery(text: 'a' * 501, mode: LookupMode.enRu)),
        _unavailable('other'),
      );
      await expectLater(
        p.lookup(
          LookupQuery(text: 'a', mode: LookupMode.enRu, sentence: 'b' * 1001),
        ),
        _unavailable('other'),
      );
    });

    for (final token in <String?>[null, '', '  ']) {
      test('no token ($token): no_key, no request', () async {
        var requests = 0;
        final p = _provider(
          MockClient((_) async {
            requests++;
            return _ok('x');
          }),
          token: token,
        );
        await expectLater(p.lookup(_phrase), _unavailable('no_key'));
        expect(requests, 0);
      });
    }

    final statuses = <(int, Object?, String)>[
      (401, {'error': 'bad_token'}, 'bad_token'),
      (429, {'error': 'rate_limit'}, 'rate_limit'),
      (503, {'error': 'api_disabled'}, 'service_disabled'),
      (503, {'error': 'other'}, 'http_503'),
      (502, {'error': 'provider_error'}, 'server_error'),
      (504, {'error': 'provider_timeout'}, 'timeout'),
      (413, {'error': 'too_long'}, 'http_413'),
      (400, {'error': 'bad_request'}, 'http_400'),
      (500, {'error': 'x'}, 'http_500'),
    ];
    for (final (status, body, code) in statuses) {
      test('HTTP $status ${(body! as Map)['error']} is $code', () async {
        final p = _provider(MockClient((_) async => _json(body, status)));
        await expectLater(p.lookup(_phrase), _unavailable(code));
      });
    }

    test('503 with a non-JSON body is http_503', () async {
      final p = _provider(
        MockClient((_) async => http.Response('<html>', 503)),
      );
      await expectLater(p.lookup(_phrase), _unavailable('http_503'));
    });

    test('a network error is network', () async {
      final p = _provider(
        MockClient((_) async => throw http.ClientException('offline')),
      );
      await expectLater(p.lookup(_phrase), _unavailable('network'));
    });

    test('a bad address is network', () async {
      final p = _provider(
        MockClient((_) async => fail('no request')),
        baseUrl: 'not a url',
      );
      await expectLater(p.lookup(_phrase), _unavailable('network'));
    });

    test('a timeout of the app is timeout', () async {
      final never = Completer<http.Response>();
      final p = _provider(
        MockClient((_) => never.future),
        timeout: const Duration(milliseconds: 50),
      );
      await expectLater(p.lookup(_phrase), _unavailable('timeout'));
    });

    for (final body in ['<html>', '[]', 'null', '{"translation":"x"}']) {
      test('bad body $body is bad_response', () async {
        final p = _provider(MockClient((_) async => http.Response(body, 200)));
        await expectLater(p.lookup(_phrase), _unavailable('bad_response'));
      });
    }

    test('an empty translation is LookupNotFound', () async {
      final p = _provider(MockClient((_) async => _ok('  ')));
      await expectLater(p.lookup(_phrase), throwsA(isA<LookupNotFound>()));
    });

    test('cancel while the request is in flight', () async {
      final never = Completer<http.Response>();
      final p = _provider(MockClient((_) => never.future));
      final cancel = CancelToken();
      final expectation = expectLater(
        p.lookup(_phrase, cancel: cancel),
        throwsA(isA<CancelledException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      cancel.cancel();
      await expectation;
    });

    test('a token cancelled beforehand sends nothing', () async {
      final p = _provider(MockClient((_) async => fail('no request')));
      final cancel = CancelToken()..cancel();
      await expectLater(
        p.lookup(_phrase, cancel: cancel),
        throwsA(isA<CancelledException>()),
      );
    });

    test('the token never reaches the log or a failure message', () async {
      final records = <LogRecord>[];
      final previous = Logger.root.level;
      Logger.root.level = Level.ALL;
      final sub = Logger.root.onRecord.listen(records.add);
      addTearDown(() async {
        await sub.cancel();
        Logger.root.level = previous;
      });
      final messages = <String>[];
      final clients = <MockClient>[
        MockClient((_) async => _ok('x')),
        MockClient((_) async => _json({'error': 'bad_token'}, 401)),
        MockClient((_) async => _json({'error': 'api_disabled'}, 503)),
        MockClient((_) async => http.Response('x', 200)),
        MockClient((_) async => throw http.ClientException('offline')),
      ];
      for (final client in clients) {
        try {
          await _provider(client).lookup(_phrase);
        } on LookupFailure catch (e) {
          messages.add('${e.message}');
        }
      }
      expect(records, isNotEmpty);
      for (final text in [
        for (final r in records) '${r.message} ${r.error} ${r.stackTrace}',
        ...messages,
      ]) {
        expect(text, isNot(contains('secret-token')));
      }
    });
  });
}
