import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'lookup_providers.dart';
import 'sheet_parts.dart';

/// Sheet of a phrase (more than one word): translation from the phrase
/// provider only, no mode toggle, no level, no dictionary choice (T-094).
class PhraseView extends ConsumerWidget {
  /// Creates the sheet for the phrase of [query].
  const new({
    required this.query,
    required this.onOpenSettings,
    required this.scrollController,
    super.key,
  });

  /// What is translated.
  final LookupQuery query;

  /// Called by the settings button when no translator is available.
  final VoidCallback? onOpenSettings;

  /// Controller of the enclosing draggable sheet, or `null`.
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SheetFrame(
    controller: scrollController,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          query.text.trim(),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 4),
        PhraseResult(query: query, onOpenSettings: onOpenSettings),
      ],
    ),
  );
}

/// The translation of [query] by the phrase provider (the service or DeepL):
/// skeleton, answer or failure. The answer goes to the phrase journal after
/// 2 s on screen.
///
/// Used by [PhraseView] and under a word the dictionaries do not know.
class PhraseResult extends ConsumerWidget {
  /// Creates the result of [query].
  const new({required this.query, required this.onOpenSettings, super.key});

  /// What is translated.
  final LookupQuery query;

  /// Called by the settings button when no translator is available.
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final outcome = ref.watch(phraseOutcomeProvider(query));
    void retry() => ref.invalidate(phraseOutcomeProvider(query));
    return switch (outcome) {
      AsyncLoading() => const Skeleton(),
      AsyncError() => Message(
        text: l10n.lookupSomethingWrong,
        action: TextButton(onPressed: retry, child: Text(l10n.commonRetry)),
      ),
      AsyncData(:final value) => switch (value) {
        PhraseTranslated() => RecordAfterView(
          key: ValueKey(value.id),
          record: () async {
            await ref.read(translatePhraseProvider).record(value);
          },
          child: _PhraseAnswer(outcome: value),
        ),
        PhraseFailed(:final kind) => _PhraseFailure(
          kind: kind,
          onRetry: retry,
          onOpenSettings: onOpenSettings,
        ),
      },
    };
  }
}

class _PhraseAnswer extends StatelessWidget {
  const new({required this.outcome});

  final PhraseTranslated outcome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final note = outcome.note;
    // The name comes from the result: the service answers as `service/<x>`,
    // DeepL as `deepl`; an unknown id is shown as it is.
    final name = switch (outcome.provider.value) {
      'service/ollama' => l10n.lookupPhraseProviderServiceLlm,
      'service/deepl' => l10n.lookupPhraseProviderServiceDeepl,
      'deepl' => l10n.lookupPhraseProviderDeepl,
      final other => other,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(outcome.translation, style: theme.textTheme.titleMedium),
        if (note != null) ...[
          const SizedBox(height: 4),
          Text(
            note,
            key: const Key('phrase-note'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(name, style: theme.textTheme.labelSmall),
      ],
    );
  }
}

class _PhraseFailure extends StatelessWidget {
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
    final text = switch (kind) {
      PhraseFailureKind.noKey => l10n.lookupPhraseNoKey,
      PhraseFailureKind.network => l10n.lookupPhraseNetwork,
      PhraseFailureKind.timeout => l10n.lookupPhraseTimeout,
      PhraseFailureKind.badKey => l10n.lookupPhraseBadKey,
      PhraseFailureKind.quota => l10n.lookupPhraseQuota,
      PhraseFailureKind.rateLimit => l10n.lookupPhraseRateLimit,
      PhraseFailureKind.serverError => l10n.lookupPhraseServerError,
      PhraseFailureKind.other => l10n.lookupPhraseOther,
      PhraseFailureKind.notFound => l10n.lookupPhraseNotFound,
      PhraseFailureKind.tooLong => l10n.lookupPhraseTooLong,
      PhraseFailureKind.badToken => l10n.lookupPhraseBadToken,
      PhraseFailureKind.serviceDisabled => l10n.lookupPhraseServiceDisabled,
      PhraseFailureKind.turnedOff => l10n.lookupPhraseTurnedOff,
    };
    final settings = FilledButton(
      onPressed: onOpenSettings,
      child: Text(l10n.commonOpenSettings),
    );
    final retry = TextButton(onPressed: onRetry, child: Text(l10n.commonRetry));
    return Message(
      text: text,
      action: switch (kind) {
        PhraseFailureKind.noKey => settings,
        PhraseFailureKind.badKey => Wrap(
          spacing: 8,
          children: [settings, retry],
        ),
        PhraseFailureKind.badToken || PhraseFailureKind.turnedOff => settings,
        PhraseFailureKind.notFound || PhraseFailureKind.tooLong => null,
        _ => retry,
      },
    );
  }
}
