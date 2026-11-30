import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final Logger _log = Logger('HighlightsSection');

Future<void> _updateHighlights(
  WidgetRef ref,
  HighlightPrefs Function(HighlightPrefs) change,
) async {
  final repository = ref.read(profileRepositoryProvider);
  try {
    await repository.update(
      (profile) => profile.copyWith(highlights: change(profile.highlights)),
    );
  } on Object catch (e, s) {
    _log.severe('Cannot save the highlight settings', e, s);
  }
}

/// The "Highlights" section: the switches of the text highlights and the
/// frequency threshold shared with the cheat sheet.
class HighlightsSection extends ConsumerWidget {
  /// Creates the section for the current [highlights] preferences.
  const new({required this.highlights, super.key});

  /// Current highlight preferences.
  final HighlightPrefs highlights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kindsOn = highlights.enabled;

    Widget kind(
      Key key,
      String label,
      bool value,
      HighlightPrefs Function(HighlightPrefs, bool) apply,
    ) => SwitchListTile(
      key: key,
      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 0),
      title: Text(label),
      value: value,
      onChanged: kindsOn
          ? (v) => unawaited(_updateHighlights(ref, (h) => apply(h, v)))
          : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Highlights', style: Theme.of(context).textTheme.titleMedium),
        SwitchListTile(
          key: const Key('highlights-enabled'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Highlight words in the text'),
          value: highlights.enabled,
          onChanged: (v) =>
              unawaited(_updateHighlights(ref, (h) => h.copyWith(enabled: v))),
        ),
        kind(
          const Key('highlight-difficult'),
          'Difficult words',
          highlights.difficult,
          (h, v) => h.copyWith(difficult: v),
        ),
        kind(
          const Key('highlight-cheat-sheet'),
          'Cheat sheet',
          highlights.cheatSheet,
          (h, v) => h.copyWith(cheatSheet: v),
        ),
        kind(
          const Key('highlight-looked-up'),
          'Looked up',
          highlights.lookedUp,
          (h, v) => h.copyWith(lookedUp: v),
        ),
        kind(
          const Key('highlight-recent'),
          'Just translated',
          highlights.recent,
          (h, v) => h.copyWith(recent: v),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(child: Text('Word frequency threshold')),
            NumberStepper(
              key: const Key('frequency-threshold'),
              value: highlights.minFrequencyBars,
              min: minHighlightBars,
              max: maxHighlightBars,
              label: 'Word frequency threshold',
              onChanged: (bars) => unawaited(
                _updateHighlights(
                  ref,
                  (h) => h.copyWith(minFrequencyBars: bars),
                ),
              ),
            ),
          ],
        ),
        Text(
          'Frequency in bars, 1 to 5, as on the cheat sheet. Words with fewer '
          'bars are left out of the cheat sheet and the difficult words '
          'highlight. 1 leaves everything in.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
