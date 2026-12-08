import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_sheet/lookup_sheet.dart';
import 'package:lookup_sheet/src/context_request.dart';
import 'package:material_ui/material_ui.dart';

import 'term_support.dart';

const _en = ProviderId('dict.en');
const _ru = ProviderId('dict.ru');
const _sentence = 'He went to the bank.';
const _query = LookupQuery(
  text: 'went',
  mode: LookupMode.enEn,
  sentence: _sentence,
);

class _Provider implements LookupProvider {
  new(this.id, this.mode)
    : info = ProviderInfo(name: id.value, isOnline: false, modes: {mode});

  @override
  final ProviderId id;
  @override
  final ProviderInfo info;
  final LookupMode mode;

  @override
  bool supports(LookupMode m) => m == mode;

  @override
  Future<LookupResult> lookup(LookupQuery query, {CancelToken? cancel}) =>
      throw UnimplementedError();
}

/// Answers an article of three senses (the first with HTML) in both modes and
/// records like `LookupSelection.record`: the event, with the gloss when one
/// is passed, goes to [journal].
class _Selection implements LookupSelection {
  new(this.journal);

  final FakeLookupJournal journal;
  final events = <LookupEvent>[];

  @override
  Future<LookupOutcome> call({
    required String text,
    LookupMode? mode,
    String? sentence,
    Locator? locator,
    ProviderId? provider,
    CancelToken? cancel,
  }) async {
    final m = mode ?? LookupMode.enEn;
    final event = LookupEvent(
      id: LookupEventId('e${events.length}'),
      query: LookupQuery(text: text, mode: m, sentence: sentence),
      result: LookupResult(
        provider: m == LookupMode.enRu ? _ru : _en,
        headword: 'go',
        senses: [
          Sense(text: '<p>to <b>move</b> ${m.name}</p>'),
          const Sense(text: 'to become'),
          const Sense(text: 'a turn'),
        ],
      ),
      at: DateTime.utc(2026),
    );
    events.add(event);
    return LookupAnswered(
      event: event,
      wordLevel: const WordLevel(CefrLevel.a1),
      skipped: const [],
    );
  }

  @override
  Future<Term> record(
    LookupOutcome outcome, {
    ContextGloss? contextGloss,
  }) async {
    await journal.record(
      contextGloss == null
          ? outcome.event
          : outcome.event.copyWith(contextGloss: contextGloss),
    );
    return Term(
      origin: TermOrigin.lookup,
      id: const TermId('t'),
      normalized: 'went',
      language: 'en',
      lookupCount: 1,
      eventIds: [outcome.event.id],
      level: CefrLevel.a1,
    );
  }
}

class _Fixture {
  new() : selection = _Selection(FakeLookupJournal());

  final _Selection selection;
  final translator = FakeContextTranslator(
    gloss: ContextGloss(
      translation: 'отправился',
      note: 'Past of go: moved to a place.',
      senseIndex: 1,
      provider: const ProviderId('service/ollama'),
      mode: LookupMode.enEn,
      at: DateTime.utc(2024),
    ),
  );
  final clock = FakeClock(DateTime.utc(2026, 5));
  int settingsOpened = 0;

  FakeLookupJournal get journal => selection.journal;

  Future<void> open(
    WidgetTester tester, {
    LookupQuery query = _query,
    List<Override> more = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          lookupSelectionProvider.overrideWithValue(selection),
          contextTranslatorProvider.overrideWithValue(translator),
          lookupJournalProvider.overrideWithValue(journal),
          clockProvider.overrideWithValue(clock),
          ...TermSupport().overrides(),
          lookupProvidersProvider.overrideWithValue([
            _Provider(_en, LookupMode.enEn),
            _Provider(_ru, LookupMode.enRu),
          ]),
          ...more,
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: LookupSheet(
              query: query,
              onOpenSettings: () => settingsOpened++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> press(WidgetTester tester) async {
    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await tester.pump();
    await tester.pump();
  }
}

final Finder _button = find.byKey(const Key('lookup-context-button'));
final Finder _block = find.byKey(const Key('lookup-context-block'));
final Finder _highlight = find.byKey(const Key('lookup-sense-highlighted'));
final Finder _toggle = find.byKey(const Key('lookup-mode-toggle'));

void main() {
  testWidgets('no button without a sentence', (tester) async {
    final fixture = _Fixture();
    await fixture.open(
      tester,
      query: const LookupQuery(text: 'went', mode: LookupMode.enEn),
    );

    expect(find.text('1. to move enEn'), findsOneWidget);
    expect(_button, findsNothing);
  });

  testWidgets('no button for a phrase', (tester) async {
    final fixture = _Fixture();
    await fixture.open(
      tester,
      query: const LookupQuery(
        text: 'went to',
        mode: LookupMode.enEn,
        sentence: _sentence,
      ),
      more: [
        phraseProviderProvider.overrideWithValue(
          FakeLookupProvider(
            id: const ProviderId('deepl'),
            answers: const {
              'went to': LookupResult(
                provider: ProviderId('deepl'),
                senses: [Sense(text: 'ходил')],
              ),
            },
          ),
        ),
        phraseJournalProvider.overrideWithValue(FakePhraseJournal()),
      ],
    );

    expect(find.text('ходил'), findsOneWidget);
    expect(_button, findsNothing);
  });

  testWidgets('nothing is asked until the button is pressed', (tester) async {
    final fixture = _Fixture();
    await fixture.open(tester);

    expect(_button, findsOneWidget);
    expect(_block, findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(fixture.translator.calls, isEmpty);
  });

  testWidgets(
    'one request with the word, lemma, sentence, plain senses, mode',
    (tester) async {
      final fixture = _Fixture();
      await fixture.open(tester);
      await fixture.press(tester);

      final call = fixture.translator.calls.single;
      expect(call.word, 'went');
      expect(call.lemma, 'go');
      expect(call.sentence, _sentence);
      expect(call.mode, LookupMode.enEn);
      expect(call.senses, ['to move enEn', 'to become', 'a turn']);
      expect(call.context, isNull);
    },
  );

  testWidgets('the passage around the sentence goes with the question, also '
      'in the other mode (T-167)', (tester) async {
    const passage = 'It was late.\nHe went to the bank.';
    final fixture = _Fixture();
    await fixture.open(
      tester,
      query: const LookupQuery(
        text: 'went',
        mode: LookupMode.enEn,
        sentence: _sentence,
        context: passage,
      ),
    );
    await fixture.press(tester);
    await tester.tap(_toggle);
    await tester.pump();
    await tester.pump();
    await fixture.press(tester);

    expect(fixture.translator.calls, hasLength(2));
    for (final call in fixture.translator.calls) {
      expect(call.sentence, _sentence);
      expect(call.context, passage);
    }
    expect(fixture.translator.calls.map((c) => c.mode), [
      LookupMode.enEn,
      LookupMode.enRu,
    ]);
  });

  testWidgets('the answer: translation, note, source, the sense highlighted', (
    tester,
  ) async {
    final fixture = _Fixture();
    await fixture.open(tester);
    expect(_highlight, findsNothing);
    await fixture.press(tester);

    expect(_button, findsNothing);
    expect(
      find.descendant(of: _block, matching: find.text('отправился')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _block,
        matching: find.text('Past of go: moved to a place.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _block, matching: find.text('LLM (service)')),
      findsOneWidget,
    );
    expect(_highlight, findsOneWidget);
    expect(
      find.descendant(of: _highlight, matching: find.text('2. to become')),
      findsOneWidget,
    );
  });

  testWidgets('another source is shown by its own id; no sense: no mark', (
    tester,
  ) async {
    final fixture = _Fixture();
    fixture.translator.gloss = ContextGloss(
      translation: 'отправился',
      provider: const ProviderId('service/deepl'),
      mode: LookupMode.enEn,
      at: DateTime.utc(2024),
    );
    await fixture.open(tester);
    await fixture.press(tester);

    expect(find.text('service/deepl'), findsOneWidget);
    expect(find.byKey(const Key('lookup-context-note')), findsNothing);
    expect(_highlight, findsNothing);
  });

  testWidgets('loading shows a skeleton, the article stays', (tester) async {
    final fixture = _Fixture();
    fixture.translator.delay = const Duration(seconds: 1);
    await fixture.open(tester);
    await fixture.press(tester);

    expect(find.byKey(const Key('lookup-context-skeleton')), findsOneWidget);
    expect(find.text('1. to move enEn'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byKey(const Key('lookup-context-skeleton')), findsNothing);
    expect(find.text('отправился'), findsOneWidget);
  });

  testWidgets('a failure: short text and Retry; Retry asks again', (
    tester,
  ) async {
    final fixture = _Fixture();
    fixture.translator.failure = const ProviderUnavailable('network: down');
    await fixture.open(tester);
    await fixture.press(tester);

    expect(
      find.text('No connection. Check the network and try again.'),
      findsOneWidget,
    );
    expect(find.text('1. to move enEn'), findsOneWidget);
    expect(fixture.translator.calls, hasLength(1));

    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(fixture.translator.calls, hasLength(2));
    expect(find.text('Retry'), findsOneWidget);

    fixture.translator.failure = null;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(fixture.translator.calls, hasLength(3));
    expect(find.text('отправился'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a missing token: Open settings next to Retry', (tester) async {
    final fixture = _Fixture();
    fixture.translator.failure = const ProviderUnavailable('no_key');
    await fixture.open(tester);
    await fixture.press(tester);

    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    expect(fixture.settingsOpened, 1);
  });

  testWidgets('another mode: the button again; back: no new request', (
    tester,
  ) async {
    final fixture = _Fixture();
    await fixture.open(tester);
    await fixture.press(tester);
    expect(fixture.translator.calls, hasLength(1));

    await tester.tap(_toggle);
    await tester.pump();
    await tester.pump();
    expect(find.text('1. to move enRu'), findsOneWidget);
    expect(_block, findsNothing);
    expect(_button, findsOneWidget);

    await tester.tap(_toggle);
    await tester.pump();
    await tester.pump();
    expect(find.text('1. to move enEn'), findsOneWidget);
    expect(_block, findsOneWidget);
    expect(find.text('отправился'), findsOneWidget);
    expect(_button, findsNothing);
    expect(fixture.translator.calls, hasLength(1));
  });

  testWidgets('each mode is asked once, in its own mode', (tester) async {
    final fixture = _Fixture();
    await fixture.open(tester);
    await fixture.press(tester);

    await tester.tap(_toggle);
    await tester.pump();
    await tester.pump();
    await fixture.press(tester);
    expect(fixture.translator.calls.map((c) => c.mode), [
      LookupMode.enEn,
      LookupMode.enRu,
    ]);

    await tester.tap(_toggle);
    await tester.pump();
    await tester.pump();
    await tester.tap(_toggle);
    await tester.pump();
    await tester.pump();
    expect(_block, findsOneWidget);
    expect(fixture.translator.calls, hasLength(2));
  });

  group('the answer in the history', () {
    testWidgets('before the 2 s record: written with the event', (
      tester,
    ) async {
      final fixture = _Fixture();
      await fixture.open(tester);
      await fixture.press(tester);
      expect(await fixture.journal.get(const LookupEventId('e0')), isNull);

      await tester.pump(const Duration(seconds: 3));

      final event = await fixture.journal.get(const LookupEventId('e0'));
      final gloss = event!.contextGloss!;
      expect(gloss.translation, 'отправился');
      expect(gloss.senseIndex, 1);
      expect(gloss.at, fixture.clock.now());
    });

    testWidgets('after the 2 s record: added to the recorded event', (
      tester,
    ) async {
      final fixture = _Fixture();
      await fixture.open(tester);
      await tester.pump(const Duration(seconds: 3));
      final recorded = await fixture.journal.get(const LookupEventId('e0'));
      expect(recorded, isNotNull);
      expect(recorded!.contextGloss, isNull);

      await fixture.press(tester);
      await tester.pump();

      final event = await fixture.journal.get(const LookupEventId('e0'));
      expect(event!.contextGloss?.translation, 'отправился');
    });

    testWidgets('a slow answer that comes after the record is added', (
      tester,
    ) async {
      final fixture = _Fixture();
      fixture.translator.delay = const Duration(seconds: 4);
      await fixture.open(tester);
      await fixture.press(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(
        (await fixture.journal.get(const LookupEventId('e0')))!.contextGloss,
        isNull,
      );

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();

      expect(
        (await fixture.journal.get(const LookupEventId('e0')))!.contextGloss,
        isNotNull,
      );
    });

    testWidgets('a failure writes nothing', (tester) async {
      final fixture = _Fixture();
      fixture.translator.failure = const ProviderUnavailable('timeout');
      await fixture.open(tester);
      await fixture.press(tester);
      await tester.pump(const Duration(seconds: 3));

      final event = await fixture.journal.get(const LookupEventId('e0'));
      expect(event, isNotNull);
      expect(event!.contextGloss, isNull);
    });
  });

  group('contextRequestFor', () {
    LookupAnswered answered(List<Sense> senses, {String? headword}) =>
        LookupAnswered(
          event: LookupEvent(
            id: const LookupEventId('e'),
            query: _query,
            result: LookupResult(
              provider: _en,
              senses: senses,
              headword: headword,
            ),
            at: DateTime.utc(2026),
          ),
          wordLevel: const WordLevel(CefrLevel.a1),
          skipped: const [],
        );

    test('at most 30 senses, HTML removed, blank sentence is no request', () {
      final outcome = answered([
        for (var i = 0; i < 40; i++) Sense(text: '<i>sense</i> $i &amp; co'),
      ]);
      final request = contextRequestFor(query: _query, outcome: outcome)!;
      expect(request.senses, hasLength(30));
      expect(request.senses.first, 'sense 0 & co');
      expect(request.lemma, isNull);

      const blank = LookupQuery(
        text: 'went',
        mode: LookupMode.enEn,
        sentence: '  ',
      );
      expect(contextRequestFor(query: blank, outcome: outcome), isNull);
    });

    test('the context is trimmed, blank is none, and it is part of the '
        'key (T-167)', () {
      final outcome = answered(const [Sense(text: 'x')]);
      LookupQuery withContext(String? context) => LookupQuery(
        text: 'went',
        mode: LookupMode.enEn,
        sentence: _sentence,
        context: context,
      );
      final wide = contextRequestFor(
        query: withContext(' A.\nHe went to the bank. '),
        outcome: outcome,
      )!;
      expect(wide.context, 'A.\nHe went to the bank.');
      expect(wide.sentence, _sentence);
      expect(
        contextRequestFor(query: withContext('  '), outcome: outcome)!.context,
        isNull,
      );
      final plain = contextRequestFor(query: _query, outcome: outcome);
      expect(plain!.context, isNull);
      expect(wide, isNot(plain));
    });

    test('equal articles are equal requests', () {
      final a = contextRequestFor(
        query: _query,
        outcome: answered(const [Sense(text: 'x')], headword: 'go'),
      );
      final b = contextRequestFor(
        query: _query,
        outcome: answered(const [Sense(text: 'x')], headword: 'go'),
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('the highlight stays inside the senses', () {
      ContextGloss glossAt(int? index) => ContextGloss(
        translation: 'x',
        provider: const ProviderId('service/ollama'),
        mode: LookupMode.enEn,
        at: DateTime.utc(2024),
        senseIndex: index,
      );
      expect(highlightedSense(glossAt(1), 3), 1);
      expect(highlightedSense(glossAt(3), 3), isNull);
      expect(highlightedSense(glossAt(-1), 3), isNull);
      expect(highlightedSense(glossAt(null), 3), isNull);
      expect(highlightedSense(null, 3), isNull);
    });
  });
}
