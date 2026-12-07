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
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final outcome = ref.watch(phraseOutcomeProvider(query));
    void retry() => ref.invalidate(phraseOutcomeProvider(query));
    return SheetFrame(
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
          switch (outcome) {
            AsyncLoading() => const Skeleton(),
            AsyncError() => Message(
              text: l10n.lookupSomethingWrong,
              action: TextButton(
                onPressed: retry,
                child: Text(l10n.commonRetry),
              ),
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
          },
        ],
      ),
    );
  }
}

class _PhraseAnswer extends ConsumerWidget {
  const new({required this.outcome});

  final PhraseTranslated outcome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final name = ref.watch(phraseProviderProvider).info.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(outcome.translation, style: theme.textTheme.titleMedium),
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
      // The service's own codes; their texts come with the service phrases
      // (T-159).
      PhraseFailureKind.badToken => l10n.lookupPhraseBadKey,
      PhraseFailureKind.serviceDisabled => l10n.lookupPhraseOther,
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
        PhraseFailureKind.badKey || PhraseFailureKind.badToken => Wrap(
          spacing: 8,
          children: [settings, retry],
        ),
        PhraseFailureKind.notFound || PhraseFailureKind.tooLong => null,
        _ => retry,
      },
    );
  }
}
