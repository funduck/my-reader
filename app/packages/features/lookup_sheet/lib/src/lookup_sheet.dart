import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'answer_view.dart';
import 'context_providers.dart';
import 'header_controls.dart';
import 'known_toggle.dart';
import 'lookup_providers.dart';
import 'lookup_view.dart';
import 'phrase_view.dart';
import 'sheet_parts.dart';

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
    // Keeps the answers of "In context" while the mode is switched.
    ref.watch(contextSessionProvider);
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
            query: view.query,
            outcome: outcome,
            onOpenSettings: widget.onOpenSettings,
          ),
          if (view.candidates.length > 1) ...[
            const SizedBox(height: 8),
            ProviderPicker(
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

/// The first row: the word, its level, the mode toggle and "Known".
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
          ModeToggle(mode: view.query.mode, onPressed: onSwitchMode),
        ],
        // "Known" is always the rightmost.
        const SizedBox(width: 8),
        KnownToggle(text: view.source.text),
      ],
    );
  }
}

/// The result under the header: skeleton, error, answer or message.
class _OutcomeBody extends ConsumerWidget {
  const new({
    required this.query,
    required this.outcome,
    required this.onOpenSettings,
  });

  /// The query of the mode shown.
  final LookupQuery query;
  final AsyncValue<LookupOutcome> outcome;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return switch (outcome) {
      AsyncLoading() => const Skeleton(),
      AsyncError() => Message(
        text: l10n.lookupSomethingWrong,
        action: TextButton(
          onPressed: () => ref.invalidate(lookupOutcomeProvider),
          child: Text(l10n.commonRetry),
        ),
      ),
      AsyncData(:final value) => RecordAfterView(
        key: ValueKey(value.event.id),
        record: () => recordShownOutcome(
          ProviderScope.containerOf(context),
          query,
          value,
        ),
        child: switch (value) {
          LookupAnswered() => AnswerView(
            outcome: value,
            query: query,
            onOpenSettings: onOpenSettings,
          ),
          // No article: the word goes to the phrase provider (the service
          // LLM) at once, under the note why.
          LookupUnanswered(:final isNotFound) => _NoArticle(
            query: query,
            note: isNotFound
                ? Text(l10n.lookupNothingFound(query.text))
                : Row(
                    children: [
                      Expanded(child: Text(l10n.lookupNoDictionary)),
                      TextButton(
                        onPressed: onOpenSettings,
                        child: Text(l10n.commonOpenSettings),
                      ),
                    ],
                  ),
            onOpenSettings: onOpenSettings,
          ),
        },
      ),
    };
  }
}

/// A word no dictionary answered: a small note, then the translation by the
/// phrase provider, asked without a tap.
class _NoArticle extends StatelessWidget {
  const new({
    required this.query,
    required this.note,
    required this.onOpenSettings,
  });

  final LookupQuery query;
  final Widget note;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('lookup-no-article'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DefaultTextStyle.merge(
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          child: note,
        ),
        const SizedBox(height: 8),
        PhraseResult(query: query, onOpenSettings: onOpenSettings),
      ],
    );
  }
}
