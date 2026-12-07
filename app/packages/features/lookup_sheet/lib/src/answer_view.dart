import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'context_providers.dart';
import 'context_request.dart';
import 'context_section.dart';
import 'lookup_providers.dart';
import 'simple_html.dart';

/// Writes the shown [outcome] to the history with the answer of "In context"
/// to it, if the reader asked.
Future<void> recordShownOutcome(
  ProviderContainer container,
  LookupQuery query,
  LookupOutcome outcome,
) {
  final request = switch (outcome) {
    LookupAnswered() => contextRequestFor(query: query, outcome: outcome),
    LookupUnanswered() => null,
  };
  return recordLookupWithGloss(
    selection: container.read(lookupSelectionProvider),
    outcome: outcome,
    currentGloss: () =>
        request == null ? null : container.read(contextGlossProvider(request)),
    explain: () => container.read(explainInContextProvider),
  );
}

/// A dictionary article with the "In context" section under it.
class AnswerView extends ConsumerWidget {
  /// Creates the view of [outcome], shown in the mode of [query].
  const new({
    required this.outcome,
    required this.query,
    required this.onOpenSettings,
    super.key,
  });

  /// The answer of the dictionary.
  final LookupAnswered outcome;

  /// The query of the mode shown (it has the sentence).
  final LookupQuery query;

  /// Called by the settings button of a failed "In context".
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final result = outcome.result;
    final providers = ref.watch(lookupProvidersProvider);
    var providerName = result.provider.value;
    for (final p in providers) {
      if (p.id == result.provider) providerName = p.info.name;
    }
    final transcription = result.transcription;
    final headword = result.headword;
    final request = contextRequestFor(query: query, outcome: outcome);
    final highlighted = highlightedSense(
      request == null ? null : ref.watch(contextGlossProvider(request)),
      request?.senses.length ?? 0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The entry is for a base form of the tapped word (B-036): `→ go`
        // under `went`.
        if (headword != null) ...[
          Text(
            '→ $headword',
            key: const Key('lookup-headword'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
        ],
        if (transcription != null) ...[
          Text(transcription, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
        ],
        for (final (i, sense) in result.senses.indexed)
          _SenseView(
            number: i + 1,
            sense: sense,
            highlighted: i == highlighted,
          ),
        Text(providerName, style: theme.textTheme.labelSmall),
        if (request != null) ...[
          const SizedBox(height: 12),
          ContextSection(
            request: request,
            eventId: outcome.event.id,
            onOpenSettings: onOpenSettings,
          ),
        ],
      ],
    );
  }
}

/// One numbered sense of an answer: part of speech, text, examples.
class _SenseView extends StatelessWidget {
  const new({
    required this.number,
    required this.sense,
    required this.highlighted,
  });

  final int number;
  final Sense sense;

  /// The sense that fits the sentence, by the answer of "In context".
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final partOfSpeech = sense.partOfSpeech;
    return Container(
      key: highlighted ? const Key('lookup-sense-highlighted') : null,
      margin: const EdgeInsets.only(bottom: 12),
      padding: highlighted ? const EdgeInsets.all(8) : EdgeInsets.zero,
      decoration: highlighted
          ? BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (partOfSpeech != null)
            Text(
              partOfSpeech,
              style: theme.textTheme.labelMedium?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
          if (looksLikeHtml(sense.text))
            SimpleHtml(sense.text, prefix: '$number. ')
          else
            Text('$number. ${sense.text}'),
          for (final example in sense.examples)
            Text(
              example,
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
        ],
      ),
    );
  }
}
