import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:features_common/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_sheet/lookup_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'term_support.dart';

const _query = LookupQuery(text: 'ephemeral', mode: LookupMode.enEn);
const _providerId = ProviderId('fake.dict');

class _FakeProvider implements LookupProvider {
  @override
  ProviderId get id => _providerId;

  @override
  ProviderInfo get info => const ProviderInfo(
    name: 'Fake Dictionary',
    isOnline: false,
    modes: {LookupMode.enEn},
  );

  @override
  bool supports(LookupMode mode) => mode == LookupMode.enEn;

  @override
  Future<LookupResult> lookup(LookupQuery query, {CancelToken? cancel}) =>
      throw UnimplementedError();
}

/// Fake scenario: returns what [answer] produces; records calls.
class _FakeSelection implements LookupSelection {
  new(this.answer);

  final Future<LookupOutcome> Function() answer;
  final calls = <String>[];
  final modes = <LookupMode?>[];
  final providers = <ProviderId?>[];

  /// Events passed to `record`, in order: what the journal would hold.
  final recorded = <LookupEvent>[];

  @override
  Future<LookupOutcome> call({
    required String text,
    LookupMode? mode,
    String? sentence,
    Locator? locator,
    ProviderId? provider,
    CancelToken? cancel,
  }) {
    calls.add(text);
    modes.add(mode);
    providers.add(provider);
    return answer();
  }

  @override
  Future<Term> record(
    LookupOutcome outcome, {
    ContextGloss? contextGloss,
  }) async {
    recorded.add(outcome.event);
    return _term(outcome.level);
  }
}

LookupEvent _event(LookupResult result) => LookupEvent(
  id: const LookupEventId('e1'),
  query: _query,
  result: result,
  at: DateTime.utc(2026),
);

Term _term(CefrLevel level) => Term(
  origin: TermOrigin.lookup,
  id: const TermId('t1'),
  normalized: 'ephemeral',
  language: 'en',
  lookupCount: 1,
  eventIds: const [LookupEventId('e1')],
  level: level,
);

LookupOutcome _answered({
  CefrLevel level = CefrLevel.c1,
  bool estimated = false,
  String? headword,
}) => LookupAnswered(
  event: _event(
    LookupResult(
      provider: _providerId,
      headword: headword,
      transcription: '/ɪˈfem(ə)rəl/',
      senses: const [
        Sense(
          text: 'lasting a very short time',
          partOfSpeech: 'adjective',
          examples: ['Fame is ephemeral.'],
        ),
        Sense(text: 'a short-lived thing', partOfSpeech: 'noun'),
      ],
    ),
  ),
  wordLevel: WordLevel(level, estimated: estimated),
  skipped: const [],
);

LookupOutcome _unanswered(List<ProviderAttempt> attempts) => LookupUnanswered(
  event: _event(const LookupResult(provider: _providerId, senses: [])),
  wordLevel: const WordLevel(CefrLevel.unknown),
  failure: ChainFailure(attempts),
);

late TermSupport support;

const _llmId = ProviderId('service/ollama');

final _llm = FakeLookupProvider(
  id: _llmId,
  info: const ProviderInfo(
    name: 'Service',
    isOnline: true,
    modes: {LookupMode.enRu},
  ),
  answers: const {
    'ephemeral': LookupResult(
      provider: _llmId,
      senses: [Sense(text: 'мимолётный')],
    ),
  },
);

/// Pumps a page whose button opens the sheet.
Future<_FakeSelection> _open(
  WidgetTester tester,
  Future<LookupOutcome> Function() answer, {
  VoidCallback? onOpenSettings,
}) async {
  final selection = _FakeSelection(answer);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        lookupSelectionProvider.overrideWithValue(selection),
        ...support.overrides(),
        lookupProvidersProvider.overrideWithValue([_FakeProvider()]),
        // The service LLM: asked when no dictionary has the word.
        phraseProviderProvider.overrideWithValue(_llm),
        phraseJournalProvider.overrideWithValue(FakePhraseJournal()),
        clockProvider.overrideWithValue(FakeClock(DateTime.utc(2026, 3))),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => unawaited(
                showLookupSheet(
                  context,
                  _query,
                  onOpenSettings: onOpenSettings,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  return selection;
}

void main() {
  setUp(() => support = TermSupport());

  testWidgets('shows a skeleton at once, then the answer', (tester) async {
    final completer = Completer<LookupOutcome>();
    final selection = await _open(tester, () => completer.future);
    await tester.pump();

    expect(find.byKey(const Key('lookup-skeleton')), findsOneWidget);
    expect(find.text('ephemeral'), findsOneWidget);
    expect(find.text('lasting a very short time'), findsNothing);

    completer.complete(_answered());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lookup-skeleton')), findsNothing);
    expect(selection.calls, ['ephemeral']);
    expect(find.text('/ɪˈfem(ə)rəl/'), findsOneWidget);
    expect(find.text('adjective'), findsOneWidget);
    expect(find.text('noun'), findsOneWidget);
    expect(find.text('1. lasting a very short time'), findsOneWidget);
    expect(find.text('2. a short-lived thing'), findsOneWidget);
    expect(find.text('Fame is ephemeral.'), findsOneWidget);
    expect(find.text('C1'), findsOneWidget);
    expect(find.text('Fake Dictionary'), findsOneWidget);
  });

  testWidgets('names the base form when the entry is for it', (tester) async {
    await _open(tester, () async => _answered(headword: 'ephemera'));
    await tester.pumpAndSettle();

    final line = find.byKey(const Key('lookup-headword'));
    expect(line, findsOneWidget);
    expect(tester.widget<Text>(line).data, '→ ephemera');
    expect(find.text('1. lasting a very short time'), findsOneWidget);
  });

  testWidgets('no base form line when the form itself was found', (
    tester,
  ) async {
    await _open(tester, () async => _answered());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lookup-headword')), findsNothing);
  });

  testWidgets('hides the level label when the level is unknown', (
    tester,
  ) async {
    await _open(tester, () async => _answered(level: CefrLevel.unknown));
    await tester.pumpAndSettle();

    expect(find.text('1. lasting a very short time'), findsOneWidget);
    expect(find.byType(InfoLabel), findsNothing);
  });

  testWidgets('shows the level as the common label, not as a button', (
    tester,
  ) async {
    await _open(tester, () async => _answered());
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(LevelBadge),
        matching: find.byType(InfoLabel),
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(InfoLabel, 'C1'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(LevelBadge),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
  });

  testWidgets('"Known" is the common toggle button', (tester) async {
    await _open(tester, () async => _answered());
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(ToggleButton),
        matching: find.text('Known'),
      ),
      findsOneWidget,
    );
    expect(find.byType(FilterChip), findsNothing);
  });

  testWidgets('marks an estimated level with ≈', (tester) async {
    await _open(
      tester,
      () async => _answered(level: CefrLevel.b2, estimated: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('≈B2'), findsOneWidget);
    expect(find.text('B2'), findsNothing);
  });

  testWidgets('shows a list level without ≈', (tester) async {
    await _open(tester, () async => _answered(level: CefrLevel.b2));
    await tester.pumpAndSettle();

    expect(find.text('B2'), findsOneWidget);
    expect(find.textContaining('≈'), findsNothing);
  });

  testWidgets('shows "nothing found" when every provider found nothing', (
    tester,
  ) async {
    await _open(
      tester,
      () async => _unanswered(const [
        ProviderAttempt(_providerId, AttemptFailure.notFound),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nothing found for "ephemeral".'), findsOneWidget);
    expect(find.text('Open settings'), findsNothing);
  });

  testWidgets('asks the service LLM at once when no dictionary has the word', (
    tester,
  ) async {
    final calls = _llm.calls.length;
    await _open(
      tester,
      () async => _unanswered(const [
        ProviderAttempt(_providerId, AttemptFailure.notFound),
      ]),
    );
    await tester.pumpAndSettle();

    expect(_llm.calls.length, calls + 1);
    expect(find.text('мимолётный'), findsOneWidget);
    expect(find.text(englishStrings.lookupPhraseProviderServiceLlm), findsOne);
  });

  testWidgets('asks the service LLM when there is no dictionary', (
    tester,
  ) async {
    await _open(tester, () async => _unanswered(const []));
    await tester.pumpAndSettle();

    expect(find.text(englishStrings.lookupNoDictionary), findsOneWidget);
    expect(find.text('мимолётный'), findsOneWidget);
  });

  testWidgets('shows "no dictionary" with a settings button', (tester) async {
    var opened = 0;
    await _open(
      tester,
      () async => _unanswered(const [
        ProviderAttempt(_providerId, AttemptFailure.unavailable),
      ]),
      onOpenSettings: () => opened++,
    );
    await tester.pumpAndSettle();

    expect(find.text(englishStrings.lookupNoDictionary), findsOneWidget);
    await tester.tap(find.text(englishStrings.commonOpenSettings));
    await tester.pumpAndSettle();

    expect(opened, 1);
    expect(find.byType(LookupSheet), findsNothing);
  });

  testWidgets('shows "no dictionary" when no provider supports the mode', (
    tester,
  ) async {
    await _open(tester, () async => _unanswered(const []));
    await tester.pumpAndSettle();

    expect(find.text(englishStrings.lookupNoDictionary), findsOneWidget);
  });

  testWidgets('shows an error with retry for an unexpected failure', (
    tester,
  ) async {
    var attempts = 0;
    final selection = await _open(tester, () async {
      attempts++;
      if (attempts == 1) throw StateError('boom');
      return _answered();
    });
    await tester.pumpAndSettle();

    expect(find.text(englishStrings.lookupSomethingWrong), findsOneWidget);
    await tester.tap(find.text(englishStrings.commonRetry));
    await tester.pumpAndSettle();

    expect(selection.calls, ['ephemeral', 'ephemeral']);
    expect(find.text('1. lasting a very short time'), findsOneWidget);
  });

  group('known switch', () {
    Finder toggle() => find.byKey(const Key('lookup-known-toggle'));

    bool selected(WidgetTester tester) =>
        tester.widget<ToggleButton>(toggle()).selected;

    testWidgets('marks the word known at once and unmarks it', (tester) async {
      await _open(tester, () async => _answered());
      await tester.pumpAndSettle();
      expect(find.text('Known'), findsOneWidget);
      expect(selected(tester), isFalse);
      expect(await support.terms.find('ephemeral', 'en'), isNull);

      await tester.tap(toggle());
      await tester.pumpAndSettle();
      final term = await support.terms.find('ephemeral', 'en');
      expect(term?.status, TermStatus.known);
      expect(term?.lookupCount, 0);
      expect(selected(tester), isTrue);

      await tester.tap(toggle());
      await tester.pumpAndSettle();
      expect(
        (await support.terms.find('ephemeral', 'en'))?.status,
        TermStatus.learning,
      );
      expect(selected(tester), isFalse);
    });

    testWidgets('works while the lookup is still running', (tester) async {
      final completer = Completer<LookupOutcome>();
      await _open(tester, () => completer.future);
      // Lets the sheet slide in; the skeleton keeps animating, so no settle.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('lookup-skeleton')), findsOneWidget);

      await tester.tap(toggle());
      await tester.pump();
      expect(
        (await support.terms.find('ephemeral', 'en'))?.status,
        TermStatus.known,
      );
      expect(selected(tester), isTrue);
    });

    testWidgets('starts on for a word that is already known', (tester) async {
      await support.terms.save(
        const Term(
          origin: TermOrigin.lookup,
          id: TermId('t1'),
          normalized: 'ephemeral',
          language: 'en',
          lookupCount: 2,
          eventIds: [LookupEventId('e0'), LookupEventId('e9')],
          status: TermStatus.known,
        ),
      );
      await _open(tester, () async => _answered());
      await tester.pumpAndSettle();
      expect(selected(tester), isTrue);
    });

    testWidgets('follows a change made elsewhere', (tester) async {
      await _open(tester, () async => _answered());
      await tester.pumpAndSettle();
      expect(selected(tester), isFalse);

      await support.terms.save(
        const Term(
          origin: TermOrigin.lookup,
          id: TermId('t1'),
          normalized: 'ephemeral',
          language: 'en',
          lookupCount: 0,
          eventIds: [],
          status: TermStatus.known,
        ),
      );
      await tester.pumpAndSettle();
      expect(selected(tester), isTrue);
    });
  });

  testWidgets('closing the sheet cancels the running lookup', (tester) async {
    CancelToken? seen;
    final selection = _CancelSpy(onCall: (c) => seen = c);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          lookupSelectionProvider.overrideWithValue(selection),
          ...support.overrides(),
          lookupProvidersProvider.overrideWithValue([_FakeProvider()]),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(showLookupSheet(context, _query)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
    expect(seen, isNotNull);
    expect(seen!.isCancelled, isFalse);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.byType(LookupSheet), findsNothing);
    expect(seen!.isCancelled, isTrue);
  });
}

class _CancelSpy implements LookupSelection {
  new({required this.onCall});

  final void Function(CancelToken?) onCall;

  @override
  Future<LookupOutcome> call({
    required String text,
    LookupMode? mode,
    String? sentence,
    Locator? locator,
    ProviderId? provider,
    CancelToken? cancel,
  }) {
    onCall(cancel);
    return Completer<LookupOutcome>().future;
  }

  @override
  Future<Term> record(LookupOutcome outcome, {ContextGloss? contextGloss}) =>
      throw UnimplementedError();
}
