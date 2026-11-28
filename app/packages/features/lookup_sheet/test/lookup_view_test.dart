import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_sheet/lookup_sheet.dart';
import 'package:lookup_sheet/src/lookup_view.dart';

const _ru = ProviderId('ru');
const _en = ProviderId('en');
const _both = ProviderId('both');

FakeLookupProvider _provider(ProviderId id, Set<LookupMode> modes) =>
    FakeLookupProvider(
      id: id,
      info: ProviderInfo(name: id.value, isOnline: false, modes: modes),
    );

final FakeLookupProvider _ruOnly = _provider(_ru, {LookupMode.enRu});
final FakeLookupProvider _enOnly = _provider(_en, {LookupMode.enEn});
final FakeLookupProvider _bothModes = _provider(_both, {
  LookupMode.enRu,
  LookupMode.enEn,
});

const _source = LookupQuery(text: 'cat', mode: LookupMode.enRu);

LookupEvent _event(String id) => LookupEvent(
  id: LookupEventId(id),
  query: _source,
  result: const LookupResult(provider: _en, senses: []),
  at: DateTime.utc(2026),
);

LookupOutcome _answered(String id) => LookupAnswered(
  event: _event(id),
  wordLevel: const WordLevel(CefrLevel.b1),
  skipped: const [],
);

LookupOutcome _unanswered(String id, AttemptFailure failure) =>
    LookupUnanswered(
      event: _event(id),
      wordLevel: const WordLevel(CefrLevel.unknown),
      failure: ChainFailure([ProviderAttempt(_en, failure)]),
    );

void main() {
  group('planLookupView', () {
    test('candidates serve the mode shown, in registration order', () {
      final providers = [_ruOnly, _bothModes, _enOnly];
      final ru = planLookupView(
        source: _source,
        mode: LookupMode.enRu,
        providers: providers,
      );
      expect([for (final p in ru.candidates) p.id], [_ru, _both]);
      expect(ru.inOriginal, isTrue);
      expect(ru.hasOther, isTrue);
      final en = planLookupView(
        source: _source,
        mode: LookupMode.enEn,
        providers: providers,
      );
      expect([for (final p in en.candidates) p.id], [_both, _en]);
      expect(en.inOriginal, isFalse);
      expect(en.query.mode, LookupMode.enEn);
      expect(en.otherQuery.mode, LookupMode.enEn);
    });

    test('a pick that does not serve the mode falls back to Auto', () {
      final providers = [_ruOnly, _enOnly];
      expect(
        planLookupView(
          source: _source,
          mode: LookupMode.enRu,
          providers: providers,
          picked: _ru,
        ).provider,
        _ru,
      );
      expect(
        planLookupView(
          source: _source,
          mode: LookupMode.enEn,
          providers: providers,
          picked: _ru,
        ).provider,
        isNull,
      );
    });

    test('no provider of the other mode: hasOther is false', () {
      final view = planLookupView(
        source: _source,
        mode: LookupMode.enRu,
        providers: [_ruOnly],
      );
      expect(view.hasOther, isFalse);
    });
  });

  group('chooseOutcome', () {
    final base = AsyncData(_answered('base'));
    late List<LookupRequest> watched;

    AsyncValue<LookupOutcome> watch(LookupRequest request) {
      watched.add(request);
      return AsyncData(_answered('watched'));
    }

    setUp(() => watched = []);

    LookupView view(LookupMode mode, {ProviderId? picked}) => planLookupView(
      source: _source,
      mode: mode,
      providers: [_ruOnly, _enOnly, _bothModes],
      picked: picked,
    );

    test('the original mode without a pick shows base', () {
      final outcome = chooseOutcome(
        view(LookupMode.enRu),
        base: base,
        probe: const AsyncLoading(),
        watch: watch,
      );
      expect(outcome, base);
      expect(watched, isEmpty);
    });

    test('a picked provider asks only that provider, in either mode', () {
      for (final mode in LookupMode.values) {
        watched.clear();
        final v = view(mode, picked: _both);
        chooseOutcome(v, base: base, probe: null, watch: watch);
        expect(watched, [(query: v.query, provider: _both)], reason: '$mode');
      }
    });

    test('the other mode: the probe decides whether to ask for real', () {
      final ready = _answered('probe');
      final notFound = _unanswered('probe', AttemptFailure.notFound);
      final cases = <String, (AsyncValue<LookupOutcome?>?, Object)>{
        'a ready answer is shown': (AsyncData(ready), AsyncData(ready)),
        'a running probe is loading': (
          const AsyncLoading<LookupOutcome?>(),
          const AsyncLoading<LookupOutcome>(),
        ),
        'no offline provider asks the chain': (
          const AsyncData<LookupOutcome?>(null),
          #chain,
        ),
        'no probe at all asks the chain': (null, #chain),
        'nothing found by every offline provider is shown': (
          AsyncData(notFound),
          AsyncData(notFound),
        ),
        'a failed probe asks the chain': (
          AsyncError<LookupOutcome?>(StateError('x'), StackTrace.empty),
          #chain,
        ),
      };
      final v = view(LookupMode.enEn);
      for (final MapEntry(key: name, value: (probe, expected))
          in cases.entries) {
        watched.clear();
        final outcome = chooseOutcome(
          v,
          base: base,
          probe: probe,
          watch: watch,
        );
        if (expected == #chain) {
          expect(watched, [
            (query: v.otherQuery, provider: null),
          ], reason: name);
          expect(outcome.value?.event.id, const LookupEventId('watched'));
        } else {
          expect(watched, isEmpty, reason: name);
          expect(outcome, expected, reason: name);
        }
      }
    });
  });

  group('canSwitchMode', () {
    LookupView view(LookupMode mode) => planLookupView(
      source: _source,
      mode: mode,
      providers: [_ruOnly, _enOnly],
    );
    final notFound = AsyncData<LookupOutcome?>(
      _unanswered('p', AttemptFailure.notFound),
    );

    test('not onward when the other mode has nothing', () {
      expect(canSwitchMode(view(LookupMode.enRu), notFound), isFalse);
    });

    test('always back from the other mode', () {
      expect(canSwitchMode(view(LookupMode.enEn), notFound), isTrue);
    });

    test('onward while nothing is known about the other mode', () {
      final original = view(LookupMode.enRu);
      for (final probe in <AsyncValue<LookupOutcome?>?>[
        null,
        const AsyncLoading(),
        const AsyncData(null),
        AsyncData(_answered('p')),
        AsyncData(_unanswered('p', AttemptFailure.unavailable)),
      ]) {
        expect(canSwitchMode(original, probe), isTrue, reason: '$probe');
      }
    });
  });
}
