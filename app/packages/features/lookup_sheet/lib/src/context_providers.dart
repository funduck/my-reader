import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart'
    show FutureProviderFamily, ProviderFamily;

import 'context_request.dart';

/// The scenario "what does this word mean here", built from the ports of
/// `features_common`. Throws `PortNotWiredError` until the app wires
/// `contextTranslatorProvider`.
final Provider<ExplainInContext> explainInContextProvider =
    Provider<ExplainInContext>(
      (ref) => ExplainInContext(
        translator: ref.watch(contextTranslatorProvider),
        clock: ref.watch(clockProvider),
        journal: ref.watch(lookupJournalProvider),
      ),
    );

/// The questions the reader asked in this sheet by pressing "In context".
///
/// Nothing is asked until a request is added here (T-161).
class AskedContext extends Notifier<Set<ContextRequest>> {
  @override
  Set<ContextRequest> build() => const {};

  /// Marks [request] as asked.
  void ask(ContextRequest request) => state = {...state, request};
}

/// See [AskedContext]. Lives as long as the sheet watches
/// [contextSessionProvider].
final NotifierProvider<AskedContext, Set<ContextRequest>> askedContextProvider =
    NotifierProvider.autoDispose<AskedContext, Set<ContextRequest>>(
      AskedContext.new,
    );

/// The answer to a [ContextRequest]; one run per request while the sheet is
/// open. Disposing the provider cancels the running request, refreshing it
/// repeats the request.
final FutureProviderFamily<ContextOutcome, ContextRequest>
contextOutcomeProvider = FutureProvider.autoDispose
    .family<ContextOutcome, ContextRequest>((ref, request) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref.watch(explainInContextProvider)(
        word: request.word,
        lemma: request.lemma,
        sentence: request.sentence,
        context: request.context,
        senses: request.senses,
        mode: request.mode,
        cancel: cancel,
      );
    }, retry: (_, _) => null);

/// Keeps the asked questions and their answers alive while the sheet is open.
///
/// The block of an answer is built only in the mode it was asked in; without
/// this watch the answer would be dropped when the reader switches the mode,
/// and asked again on the way back.
final Provider<Set<ContextRequest>> contextSessionProvider =
    Provider.autoDispose<Set<ContextRequest>>((ref) {
      final asked = ref.watch(askedContextProvider);
      for (final request in asked) {
        ref.watch(contextOutcomeProvider(request));
      }
      return asked;
    });

/// The answer to a [ContextRequest] when it was asked and came, else `null`.
final ProviderFamily<ContextGloss?, ContextRequest> contextGlossProvider =
    Provider.autoDispose.family<ContextGloss?, ContextRequest>((ref, request) {
      if (!ref.watch(askedContextProvider).contains(request)) return null;
      return switch (ref.watch(contextOutcomeProvider(request))) {
        AsyncData(value: ContextExplained(:final gloss)) => gloss,
        _ => null,
      };
    });
