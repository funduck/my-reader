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
import 'package:lookup_sheet/lookup_sheet.dart';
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

/// "In context" of T-161: the button in the sheet -> `ServiceContextTranslator`
/// over a fake HTTP client -> the lookup journal. The real service is never
/// called.
void main() {
  const translation = 'ребёнок';
  const note = 'A young person.';

  testWidgets('the button asks POST /api/v1/word with the token and the '
      'passage around the sentence; the answer goes into the history event, '
      'which keeps the sentence, not the passage', (tester) async {
    const passage = 'Before it.\n$fixtureParagraph';
    final fixture = await LookupFixture.create();
    final engine = _FakeEngine();
    final requests = <http.Request>[];
    final service = MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode({
          'provider': 'ollama',
          'translation': translation,
          'note': note,
          'sense': 0,
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    const at = Locator(
      book: fixtureBookId,
      chapter: ChapterRef(href: 'chapter1.xhtml', index: 0),
      progression: 0.05,
      quote: TextQuote(exact: 'Child'),
    );
    await tester.pumpWidget(
      bootstrap(
        overrides: [
          ...fixture.overrides(
            engine: () => engine,
            profile: const UserProfile(serviceUrl: 'https://svc.example/'),
          ),
          secretStoreProvider.overrideWithValue(
            FakeSecretStore({serviceToken: 'service-token'}),
          ),
          httpClientProvider.overrideWithValue(service),
        ],
      ),
    );

    // Drift and sqlite finish outside the fake-async zone.
    Future<void> settle([bool Function()? done]) async {
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 100));
        if (done != null && done()) return;
      }
      if (done != null) fail('the condition did not come true');
    }

    final button = find.byKey(const Key('lookup-context-button'));
    await settle(() => find.byType(Text).evaluate().isNotEmpty);
    engine.emit(
      const TextSelected(
        text: 'Child',
        at: at,
        sentence: fixtureParagraph,
        context: passage,
      ),
    );
    await settle(() => button.evaluate().isNotEmpty);
    expect(requests, isEmpty, reason: 'nothing is asked before the button');

    await tester.ensureVisible(button);
    await tester.tap(button);
    await settle(() => find.text(translation).evaluate().isNotEmpty);

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.toString(), 'https://svc.example/api/v1/word');
    expect(request.headers['Authorization'], 'Bearer service-token');
    final body = jsonDecode(request.body) as Map<String, Object?>;
    expect(body['word'], 'Child');
    expect(body['sentence'], fixtureParagraph);
    expect(body['context'], passage);
    expect(body['mode'], 'en-en');
    expect(body['senses'], contains(contains(fixtureDefinition)));
    expect(find.text(note), findsOneWidget);
    expect(find.text('LLM (service)'), findsOneWidget);

    // The event is written 2 s after the result appeared; the answer, which
    // came earlier, goes with it.
    await tester.pump(minLookupViewDuration);
    await settle();
    final events = (await tester.runAsync(() => journalOf(fixture)))!;
    expect(events.single.query.sentence, fixtureParagraph);
    expect(events.single.query.context, isNull);
    final gloss = events.single.contextGloss!;
    expect(gloss.translation, translation);
    expect(gloss.senseIndex, 0);
    expect(gloss.provider.value, 'service/ollama');

    await unmountApp(tester);
  });
}
