import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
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
              text: 'Something went wrong.',
              action: TextButton(onPressed: retry, child: const Text('Retry')),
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
    final text = switch (kind) {
      PhraseFailureKind.noKey => 'Phrase translation needs a DeepL API key',
      PhraseFailureKind.network =>
        'No connection. Check the network and try again.',
      PhraseFailureKind.timeout => 'DeepL did not answer in time.',
      PhraseFailureKind.badKey =>
        'DeepL rejected the API key. Check it in settings.',
      PhraseFailureKind.quota => 'The DeepL quota of this key is used up.',
      PhraseFailureKind.rateLimit =>
        'Too many requests to DeepL. Wait a moment and try again.',
      PhraseFailureKind.serverError => 'DeepL has a problem. Try again later.',
      PhraseFailureKind.other => 'The translation failed.',
      PhraseFailureKind.notFound => 'No translation for this phrase.',
      PhraseFailureKind.tooLong => 'Select one sentence at most',
    };
    final settings = FilledButton(
      onPressed: onOpenSettings,
      child: const Text('Open settings'),
    );
    final retry = TextButton(onPressed: onRetry, child: const Text('Retry'));
    return Message(
      text: text,
      action: switch (kind) {
        PhraseFailureKind.noKey => settings,
        PhraseFailureKind.badKey => Wrap(
          spacing: 8,
          children: [settings, retry],
        ),
        PhraseFailureKind.notFound || PhraseFailureKind.tooLong => null,
        _ => retry,
      },
    );
  }
}
