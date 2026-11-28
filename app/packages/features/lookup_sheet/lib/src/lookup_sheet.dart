import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'known_toggle.dart';
import 'lookup_providers.dart';
import 'lookup_view.dart';
import 'phrase_view.dart';
import 'sheet_parts.dart';
import 'simple_html.dart';

/// How long a result must stay on screen before the lookup is written to the
/// history and counted in the term (T-086).
const Duration minLookupViewDuration = Duration(seconds: 2);

/// Share of the screen height the sheet opens at (B-018). It does not shrink
/// to short content, so switching the mode never changes its height.
const double lookupSheetInitialSize = 0.66;

/// Share of the screen height the sheet can be pulled up to.
const double lookupSheetMaxSize = 0.9;

/// Opens the lookup sheet for [query] and returns when it is closed.
///
/// The sheet appears at once with a skeleton and fills in when the lookup
/// finishes. The lookup is recorded in the history by
/// `LookupSelection.record` once the result has been on screen for
/// [minLookupViewDuration]; closing the sheet earlier records nothing.
/// [onOpenSettings] is called after the sheet closes when the user taps the
/// settings button of the "dictionary unavailable" state.
///
/// The sheet opens at [lookupSheetInitialSize] of the screen whatever the
/// content; longer content scrolls, and the sheet can be pulled up to
/// [lookupSheetMaxSize] and stays there while the mode is switched.
Future<void> showLookupSheet(
  BuildContext context,
  LookupQuery query, {
  VoidCallback? onOpenSettings,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: lookupSheetInitialSize,
      // Pulled down to the default minimum (25 %), the sheet closes.
      maxChildSize: lookupSheetMaxSize,
      builder: (_, controller) => LookupSheet(
        query: query,
        scrollController: controller,
        onOpenSettings: () {
          Navigator.of(sheetContext).pop();
          onOpenSettings?.call();
        },
      ),
    ),
  );
}

/// Content of the lookup sheet; shown by [showLookupSheet].
class LookupSheet extends ConsumerStatefulWidget {
  /// Creates the content for [query].
  const new({
    required this.query,
    this.onOpenSettings,
    this.scrollController,
    super.key,
  });

  /// What is looked up.
  final LookupQuery query;

  /// Called by the settings button when no dictionary is available.
  final VoidCallback? onOpenSettings;

  /// Controller of the [DraggableScrollableSheet] the content is in; `null`
  /// — the content is not in one and takes at most 70 % of the screen.
  final ScrollController? scrollController;

  @override
  ConsumerState<LookupSheet> createState() => _LookupSheetState();
}

class _LookupSheetState extends ConsumerState<LookupSheet> {
  late LookupMode _mode = widget.query.mode;

  /// Provider picked by the user; `null` is the chain in the profile order.
  ProviderId? _provider;

  @override
  Widget build(BuildContext context) {
    final source = widget.query;
    if (!isSingleWord(source.text)) {
      return PhraseView(
        query: source,
        onOpenSettings: widget.onOpenSettings,
        scrollController: widget.scrollController,
      );
    }
    final all = ref.watch(lookupProvidersProvider);
    final view = planLookupView(
      source: source,
      mode: _mode,
      providers: all,
      picked: _provider,
    );
    final (:base, :probe, :outcome) = _watchOutcomes(view);
    return SheetFrame(
      controller: widget.scrollController,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _WordHeader(
            view: view,
            level: (outcome.value ?? base.value)?.wordLevel,
            onSwitchMode: canSwitchMode(view, probe)
                ? () => setState(
                    () => _mode = view.inOriginal ? view.other : view.original,
                  )
                : null,
          ),
          const SizedBox(height: 4),
          _OutcomeBody(
            text: view.query.text,
            outcome: outcome,
            onOpenSettings: widget.onOpenSettings,
          ),
          if (view.candidates.length > 1) ...[
            const SizedBox(height: 8),
            _ProviderPicker(
              providers: view.candidates,
              selected: view.provider,
              onChanged: (id) => setState(() => _provider = id),
            ),
          ],
        ],
      ),
    );
  }

  /// Watches the lookups [view] needs and picks the one to show.
  ({
    AsyncValue<LookupOutcome> base,
    AsyncValue<LookupOutcome?>? probe,
    AsyncValue<LookupOutcome> outcome,
  })
  _watchOutcomes(LookupView view) {
    // The chain of the opening mode stays watched, so switching back and
    // forth never repeats it.
    final base = ref.watch(
      lookupOutcomeProvider((query: view.source, provider: null)),
    );
    final probe = view.hasOther
        ? ref.watch(otherModeProbeProvider(view.otherQuery))
        : null;
    final outcome = chooseOutcome(
      view,
      base: base,
      probe: probe,
      watch: (request) => ref.watch(lookupOutcomeProvider(request)),
    );
    return (base: base, probe: probe, outcome: outcome);
  }
}

/// The first row: the word, its level, the mode toggle and «Знаю».
class _WordHeader extends StatelessWidget {
  const new({
    required this.view,
    required this.level,
    required this.onSwitchMode,
  });

  final LookupView view;
  final WordLevel? level;

  /// `null` makes the mode toggle inactive.
  final VoidCallback? onSwitchMode;

  @override
  Widget build(BuildContext context) {
    final level = this.level;
    return Row(
      children: [
        Expanded(
          child: Text(
            view.query.text,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        if (level != null) LevelBadge(level: level),
        if (view.hasOther) ...[
          const SizedBox(width: 8),
          _ModeToggle(mode: view.query.mode, onPressed: onSwitchMode),
        ],
        // «Знаю» is always the rightmost.
        const SizedBox(width: 8),
        KnownToggle(text: view.source.text),
      ],
    );
  }
}

/// The result under the header: skeleton, error, answer or message.
class _OutcomeBody extends ConsumerWidget {
  const new({
    required this.text,
    required this.outcome,
    required this.onOpenSettings,
  });

  final String text;
  final AsyncValue<LookupOutcome> outcome;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (outcome) {
    AsyncLoading() => const Skeleton(),
    AsyncError() => Message(
      text: 'Something went wrong.',
      action: TextButton(
        onPressed: () => ref.invalidate(lookupOutcomeProvider),
        child: const Text('Retry'),
      ),
    ),
    AsyncData(:final value) => RecordAfterView(
      key: ValueKey(value.event.id),
      record: () => ref.read(lookupSelectionProvider).record(value),
      child: switch (value) {
        LookupAnswered() => _Answer(outcome: value),
        LookupUnanswered(isNotFound: true) => Message(
          text: 'Nothing found for "$text".',
        ),
        LookupUnanswered() => Message(
          text:
              'No dictionary available. '
              'Install a dictionary pack in settings.',
          action: FilledButton(
            onPressed: onOpenSettings,
            child: const Text('Open settings'),
          ),
        ),
      },
    ),
  };
}

/// Compact button with the current mode (`RU` / `EN`); a press switches to the
/// other one. `onPressed: null` makes it inactive.
class _ModeToggle extends StatelessWidget {
  const new({required this.mode, required this.onPressed});

  final LookupMode mode;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final (short, full) = switch (mode) {
      LookupMode.enRu => ('RU', 'English → Russian'),
      LookupMode.enEn => ('EN', 'English → English'),
    };
    return Tooltip(
      message: full,
      excludeFromSemantics: true,
      child: OutlinedButton.icon(
        key: const Key('lookup-mode-toggle'),
        style: compactButtonStyle,
        onPressed: onPressed,
        // The swap arrows say "press to switch"; the text says which side.
        icon: const Icon(Icons.swap_horiz, size: 18),
        label: Semantics(
          label: full,
          excludeSemantics: true,
          child: Text(short),
        ),
      ),
    );
  }
}

class _ProviderPicker extends StatelessWidget {
  const new({
    required this.providers,
    required this.selected,
    required this.onChanged,
  });

  final List<LookupProvider> providers;
  final ProviderId? selected;
  final ValueChanged<ProviderId?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text('Dictionary', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(width: 12),
        Flexible(
          child: DropdownButton<ProviderId?>(
            key: const Key('lookup-provider'),
            value: selected,
            isExpanded: true,
            items: [
              const DropdownMenuItem<ProviderId?>(child: Text('Auto')),
              for (final p in providers)
                DropdownMenuItem<ProviderId?>(
                  value: p.id,
                  child: Text(p.info.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _Answer extends ConsumerWidget {
  const new({required this.outcome});

  final LookupAnswered outcome;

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
          _SenseView(number: i + 1, sense: sense),
        Text(providerName, style: theme.textTheme.labelSmall),
      ],
    );
  }
}

/// One numbered sense of an answer: part of speech, text, examples.
class _SenseView extends StatelessWidget {
  const new({required this.number, required this.sense});

  final int number;
  final Sense sense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final partOfSpeech = sense.partOfSpeech;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
