import 'dart:async';
import 'dart:convert';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_reader_app/bootstrap.dart';
import 'package:reader_api/reader_api.dart';

import 'support/lookup_e2e.dart';

class _FakeEngine implements ReaderEngine {
  final _events = StreamController<ReaderEvent>.broadcast();

  void emit(ReaderEvent event) => _events.add(event);

  @override
  Widget buildView(BuildContext context) => const Text(fixtureParagraph);

  @override
  Future<void> load(
    OpenedBook book, {
    required BookId bookId,
    Locator? at,
  }) async {}

  @override
  Future<void> goTo(Locator locator) async {}

  @override
  void applySettings(ReaderSettings settings) {}

  @override
  void highlight(ReaderHighlights highlights) {}

  @override
  Stream<ReaderEvent> get events => _events.stream;

  @override
  Future<void> dispose() => _events.close();
}

/// Phrases through the service (T-160): the wiring of `phraseProviderProvider`
/// (service first, DeepL as a fallback) and the texts of the sheet. Both
/// hosts are a `MockClient`; nothing leaves the machine.
void main() {
  const phrase = 'come here';
  const at = Locator(
    book: fixtureBookId,
    chapter: ChapterRef(href: 'chapter1.xhtml', index: 0),
    progression: 0.5,
    quote: TextQuote(exact: phrase),
  );

  http.Response serviceAnswer() => http.Response(
    jsonEncode({
      'translation': 'иди сюда',
      'note': 'a call to come closer',
      'provider': 'ollama',
    }),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  http.Response deeplAnswer() => http.Response(
    jsonEncode({
      'translations': [
        {'text': 'подойди'},
      ],
    }),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  /// Opens the reader, selects the phrase and waits for the sheet to settle.
  Future<List<http.Request>> run(
    WidgetTester tester, {
    required Map<String, String> secrets,
    required http.Response Function(http.Request) service,
    UserProfile? profile,
    String? context,
  }) async {
    final fixture = await LookupFixture.create();
    final engine = _FakeEngine();
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.host == 'api-free.deepl.com') return deeplAnswer();
      return service(request);
    });
    await tester.pumpWidget(
      bootstrap(
        overrides: [
          ...fixture.overrides(engine: () => engine, profile: profile),
          secretStoreProvider.overrideWithValue(FakeSecretStore(secrets)),
          phraseJournalProvider.overrideWithValue(FakePhraseJournal()),
          httpClientProvider.overrideWithValue(client),
        ],
      ),
    );
    // Drift and sqlite finish outside the fake-async zone.
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (i == 0) {
        engine.emit(
          TextSelected(
            text: phrase,
            at: at,
            sentence: fixtureParagraph,
            context: context,
          ),
        );
      }
    }
    addTearDown(() => unmountApp(tester));
    return requests;
  }

  testWidgets('with a token: the request goes to the service and the sheet '
      'says "LLM (service)", with the note', (tester) async {
    final requests = await run(
      tester,
      secrets: {serviceToken: 'tok'},
      service: (_) => serviceAnswer(),
    );

    expect(find.text('иди сюда'), findsOneWidget);
    expect(find.text('a call to come closer'), findsOneWidget);
    expect(find.text('LLM (service)'), findsOneWidget);
    final request = requests.single;
    expect(request.url.toString(), 'http://localhost:8080/api/v1/phrase');
    expect(request.headers['Authorization'], 'Bearer tok');
    final body = jsonDecode(request.body) as Map<String, Object?>;
    expect(body['text'], phrase);
    expect(body['sentence'], fixtureParagraph);
    // Without neighbours the passage is the sentence itself.
    expect(body['context'], fixtureParagraph);
  });

  testWidgets('the passage around the sentence goes to the service and, on '
      'fallback, to DeepL (T-167)', (tester) async {
    const passage = 'Before it.\n$fixtureParagraph';
    final requests = await run(
      tester,
      secrets: {serviceToken: 'tok', deeplApiKey: 'k:fx'},
      service: (_) => throw http.ClientException('connection refused'),
      context: passage,
    );

    expect(find.text('подойди'), findsOneWidget);
    final [service, deepl] = requests;
    final serviceBody = jsonDecode(service.body) as Map<String, Object?>;
    expect(serviceBody['sentence'], fixtureParagraph);
    expect(serviceBody['context'], passage);
    final deeplBody = jsonDecode(deepl.body) as Map<String, Object?>;
    expect(deeplBody['context'], passage);
  });

  testWidgets('the address comes from the profile', (tester) async {
    final requests = await run(
      tester,
      secrets: {serviceToken: 'tok'},
      service: (_) => serviceAnswer(),
      profile: const UserProfile(serviceUrl: 'http://svc.test:9000/'),
    );

    expect(find.text('иди сюда'), findsOneWidget);
    expect(
      requests.single.url.toString(),
      'http://svc.test:9000/api/v1/phrase',
    );
  });

  testWidgets('the service is down, a DeepL key is set: DeepL translates', (
    tester,
  ) async {
    final requests = await run(
      tester,
      secrets: {serviceToken: 'tok', deeplApiKey: 'k:fx'},
      service: (_) => throw http.ClientException('connection refused'),
    );

    expect(find.text('подойди'), findsOneWidget);
    expect(find.text('DeepL (your key)'), findsOneWidget);
    expect(requests.map((r) => r.url.host), [
      'localhost',
      'api-free.deepl.com',
    ]);
  });

  testWidgets('the service is down, no DeepL key: "unreachable" and Retry', (
    tester,
  ) async {
    final requests = await run(
      tester,
      secrets: {serviceToken: 'tok'},
      service: (_) => throw http.ClientException('connection refused'),
    );

    expect(find.text('The translation service is unreachable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(requests.map((r) => r.url.host), ['localhost']);
  });

  testWidgets('neither a token nor a key: the settings message, no request', (
    tester,
  ) async {
    final requests = await run(
      tester,
      secrets: {},
      service: (_) => serviceAnswer(),
    );

    expect(
      find.text('Phrase translation needs the service token or a DeepL key'),
      findsOneWidget,
    );
    expect(find.text('Open settings'), findsOneWidget);
    expect(requests, isEmpty);
  });
}
