import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'context_providers.dart';
import 'context_request.dart';
import 'sheet_parts.dart';

final Logger _log = Logger('LookupSheet');

/// Provider id the service gives to an answer of its Ollama model.
const String _serviceLlm = 'service/ollama';

/// Under the dictionary article: the "In context" button, and after it was
/// pressed the block with the answer (T-161).
///
/// Nothing is asked until the button is pressed. [eventId] is the history
/// event of the article shown; the answer is added to it when it arrives
/// (`ExplainInContext.record`).
class ContextSection extends ConsumerWidget {
  /// Creates the section for [request].
  const new({
    required this.request,
    required this.eventId,
    required this.onOpenSettings,
    super.key,
  });

  /// The question the button asks.
  final ContextRequest request;

  /// History event of the shown article.
  final LookupEventId eventId;

  /// Called by the settings button of "no token" and "bad token".
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asked = ref.watch(askedContextProvider).contains(request);
    if (!asked) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          key: const Key('lookup-context-button'),
          onPressed: () => ref.read(askedContextProvider.notifier).ask(request),
          child: Text(AppLocalizations.of(context).lookupContextButton),
        ),
      );
    }
    return _ContextBlock(
      request: request,
      eventId: eventId,
      onOpenSettings: onOpenSettings,
    );
  }
}

/// The text under the answer: who answered.
String contextProviderLabel(AppLocalizations l10n, ProviderId provider) =>
    provider.value == _serviceLlm ? l10n.lookupContextByLlm : provider.value;

/// The short text of a failure of the context translator.
String contextFailureText(AppLocalizations l10n, PhraseFailureKind kind) =>
    switch (kind) {
      PhraseFailureKind.noKey => l10n.lookupContextNoKey,
      PhraseFailureKind.network => l10n.lookupContextNetwork,
      PhraseFailureKind.timeout => l10n.lookupContextTimeout,
      PhraseFailureKind.badKey ||
      PhraseFailureKind.badToken => l10n.lookupContextBadToken,
      PhraseFailureKind.quota ||
      PhraseFailureKind.rateLimit => l10n.lookupContextRateLimit,
      PhraseFailureKind.serviceDisabled => l10n.lookupContextDisabled,
      PhraseFailureKind.turnedOff => l10n.lookupContextTurnedOff,
      PhraseFailureKind.serverError => l10n.lookupContextServerError,
      PhraseFailureKind.notFound => l10n.lookupContextNotFound,
      PhraseFailureKind.other ||
      PhraseFailureKind.tooLong => l10n.lookupContextOther,
    };

class _ContextBlock extends ConsumerWidget {
  const new({
    required this.request,
    required this.eventId,
    required this.onOpenSettings,
  });

  final ContextRequest request;
  final LookupEventId eventId;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // An answer after the 2-second record goes into the event now; one
    // before it is picked up by the record itself (`recordLookupWithGloss`).
    ref.listen(contextGlossProvider(request), (_, gloss) {
      if (gloss != null) {
        unawaited(_store(ref.read(explainInContextProvider), gloss));
      }
    });
    final outcome = ref.watch(contextOutcomeProvider(request));
    void retry() => ref.invalidate(contextOutcomeProvider(request));
    final body = switch (outcome) {
      AsyncLoading() => const Skeleton(
        widths: [200, 140],
        barsKey: Key('lookup-context-skeleton'),
      ),
      AsyncError() => _Failure(
        kind: PhraseFailureKind.other,
        onRetry: retry,
        onOpenSettings: onOpenSettings,
      ),
      AsyncData(value: ContextFailed(:final kind)) => _Failure(
        kind: kind,
        onRetry: retry,
        onOpenSettings: onOpenSettings,
      ),
      AsyncData(value: ContextExplained(:final gloss)) => _Gloss(
        gloss: gloss,
        label: contextProviderLabel(l10n, gloss.provider),
      ),
    };
    final theme = Theme.of(context);
    return Container(
      key: const Key('lookup-context-block'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: body,
    );
  }

  Future<void> _store(ExplainInContext explain, ContextGloss gloss) async {
    try {
      await explain.record(eventId, gloss);
    } on Object catch (error, stack) {
      _log.warning('Saving the meaning in context failed', error, stack);
    }
  }
}

class _Gloss extends StatelessWidget {
  const new({required this.gloss, required this.label});

  final ContextGloss gloss;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = gloss.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          gloss.translation,
          key: const Key('lookup-context-translation'),
          style: theme.textTheme.titleMedium,
        ),
        if (note != null && note.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(note, key: const Key('lookup-context-note')),
        ],
        const SizedBox(height: 8),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}

class _Failure extends StatelessWidget {
  const new({
    required this.kind,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final PhraseFailureKind kind;
  final VoidCallback onRetry;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final needsSettings =
        kind == PhraseFailureKind.noKey ||
        kind == PhraseFailureKind.badKey ||
        kind == PhraseFailureKind.badToken ||
        kind == PhraseFailureKind.turnedOff;
    return Message(
      text: contextFailureText(l10n, kind),
      action: Wrap(
        spacing: 8,
        children: [
          if (needsSettings)
            FilledButton(
              onPressed: onOpenSettings,
              child: Text(l10n.commonOpenSettings),
            ),
          TextButton(onPressed: onRetry, child: Text(l10n.commonRetry)),
        ],
      ),
    );
  }
}
