import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'lookup_providers.dart';

/// What the word sheet works with for one state of its controls (T-129).
///
/// Built by [planLookupView]; [chooseOutcome] and [canSwitchMode] read it.
final class LookupView {
  /// Creates the value.
  const new({
    required this.source,
    required this.query,
    required this.otherQuery,
    required this.candidates,
    required this.provider,
    required this.hasOther,
  });

  /// What the reader looked up, in the mode the sheet opened with.
  final LookupQuery source;

  /// The query of the mode shown now.
  final LookupQuery query;

  /// The query of the mode the sheet did not open with.
  final LookupQuery otherQuery;

  /// Providers that serve the mode shown now, in registration order.
  final List<LookupProvider> candidates;

  /// The provider picked by the reader, or `null` for the chain ("Auto").
  final ProviderId? provider;

  /// Whether some provider serves the other mode.
  final bool hasOther;

  /// The mode the sheet opened with.
  LookupMode get original => source.mode;

  /// The mode the sheet did not open with.
  LookupMode get other => otherQuery.mode;

  /// Whether the mode shown now is the one the sheet opened with.
  bool get inOriginal => query.mode == original;
}

/// The other lookup mode: EN→RU for EN→EN and back.
LookupMode otherMode(LookupMode mode) =>
    mode == LookupMode.enRu ? LookupMode.enEn : LookupMode.enRu;

/// Works out the [LookupView] of [source] shown in [mode] with the provider
/// [picked] by the reader among [providers].
///
/// A pick that does not serve [mode] (after a switch) falls back to `null`,
/// that is "Auto".
LookupView planLookupView({
  required LookupQuery source,
  required LookupMode mode,
  required List<LookupProvider> providers,
  ProviderId? picked,
}) {
  LookupQuery inMode(LookupMode m) => LookupQuery(
    text: source.text,
    mode: m,
    sentence: source.sentence,
    locator: source.locator,
    context: source.context,
  );
  final other = otherMode(source.mode);
  final candidates = [
    for (final p in providers)
      if (p.supports(mode)) p,
  ];
  return LookupView(
    source: source,
    query: inMode(mode),
    otherQuery: inMode(other),
    candidates: candidates,
    provider: candidates.any((p) => p.id == picked) ? picked : null,
    hasOther: providers.any((p) => p.supports(other)),
  );
}

/// The outcome the sheet shows for [view].
///
/// - a picked provider: its own lookup of the query shown;
/// - the original mode: [base], the chain of the source query;
/// - the other mode: a ready outcome of the background [probe] (an answer,
///   or "nothing found" from every offline provider); loading while it runs;
///   else (no offline provider, an unclear or failed probe) the chain of the
///   other query.
///
/// [watch] gives the outcome of a request; it is called only for the request
/// shown, so the sheet listens to nothing else.
AsyncValue<LookupOutcome> chooseOutcome(
  LookupView view, {
  required AsyncValue<LookupOutcome> base,
  required AsyncValue<LookupOutcome?>? probe,
  required AsyncValue<LookupOutcome> Function(LookupRequest request) watch,
}) {
  final provider = view.provider;
  if (provider != null) {
    return watch((query: view.query, provider: provider));
  }
  if (view.inOriginal) return base;
  return switch (probe) {
    AsyncData<LookupOutcome?>(value: final ready?) => AsyncData(ready),
    AsyncLoading<LookupOutcome?>() => const AsyncLoading(),
    // Nothing offline to ask, or the probe was inconclusive: ask for real.
    _ => watch((query: view.otherQuery, provider: null)),
  };
}

/// Whether the background [probe] found that the other mode has nothing.
bool nothingInOther(AsyncValue<LookupOutcome?>? probe) => switch (probe) {
  AsyncData<LookupOutcome?>(value: LookupUnanswered(isNotFound: true)) => true,
  _ => false,
};

/// Whether the mode toggle is active: going back to the original mode is
/// always possible; going on is not when the other mode has nothing.
bool canSwitchMode(LookupView view, AsyncValue<LookupOutcome?>? probe) =>
    !(view.inOriginal && nothingInOther(probe));
