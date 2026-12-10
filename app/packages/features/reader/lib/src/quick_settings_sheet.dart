import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'display_sync.dart';

final Logger _log = Logger('QuickSettingsSheet');

/// The highlight preferences of the saved profile, updated on every change.
final StreamProvider<HighlightPrefs> highlightPrefsProvider =
    StreamProvider.autoDispose<HighlightPrefs>(
      (ref) => ref
          .watch(profileRepositoryProvider)
          .watch()
          .map((profile) => profile.highlights)
          .distinct(),
      name: 'highlightPrefsProvider',
    );

/// Opens the [QuickSettingsSheet] over [context]; the owner of [display]
/// saves the changes.
void showQuickSettingsSheet(BuildContext context, DisplaySync display) {
  showModalBottomSheet<void>(
    context: context,
    builder: (_) =>
        QuickSettingsSheet(display: display.display, onChanged: display.change),
  );
}

/// Bottom sheet with the quick text settings: size, spacing, page margins,
/// dimming and the highlights.
///
/// Reads the current display preferences from [display] and reports every
/// change through [onChanged]; the owner updates [display] and saves with a
/// delay. The highlight switches read and save the profile themselves, at
/// once, like the "Day / Night" button.
class QuickSettingsSheet extends StatelessWidget {
  /// Creates the sheet.
  const new({required this.display, required this.onChanged, super.key});

  /// Current preferences; the sheet rebuilds when they change.
  final ValueListenable<DisplayPrefs> display;

  /// Called with the changed preferences.
  final ValueChanged<DisplayPrefs> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        child: ValueListenableBuilder<DisplayPrefs>(
          valueListenable: display,
          builder: (context, prefs, _) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(l10n.readerFontSize)),
                    OutlinedButton(
                      onPressed: prefs.fontSize <= DisplayPrefs.minFontSize
                          ? null
                          : () => onChanged(
                              prefs.copyWith(fontSize: prefs.fontSize - 1),
                            ),
                      child: const Text('A−'),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(prefs.fontSize.round().toString()),
                    ),
                    OutlinedButton(
                      onPressed: prefs.fontSize >= DisplayPrefs.maxFontSize
                          ? null
                          : () => onChanged(
                              prefs.copyWith(fontSize: prefs.fontSize + 1),
                            ),
                      child: const Text('A+'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(l10n.readerLineSpacing),
                Slider(
                  key: const Key('line-height'),
                  min: 1,
                  max: 2.5,
                  divisions: 15,
                  value: prefs.lineHeight.clamp(1, 2.5),
                  label: prefs.lineHeight.toStringAsFixed(1),
                  onChanged: (v) => onChanged(
                    prefs.copyWith(lineHeight: (v * 10).round() / 10),
                  ),
                ),
                Text(l10n.readerTopMargin),
                _MarginSlider(
                  key: const Key('top-margin'),
                  value: prefs.topMargin,
                  onChanged: (v) => onChanged(prefs.copyWith(topMargin: v)),
                ),
                Text(l10n.readerBottomMargin),
                _MarginSlider(
                  key: const Key('bottom-margin'),
                  value: prefs.bottomMargin,
                  onChanged: (v) => onChanged(prefs.copyWith(bottomMargin: v)),
                ),
                Text(l10n.readerDimming),
                Slider(
                  key: const Key('dim'),
                  max: DisplayPrefs.maxDim,
                  divisions: 16,
                  value: prefs.dim.clamp(0, DisplayPrefs.maxDim),
                  label: prefs.dim.toStringAsFixed(2),
                  onChanged: (v) =>
                      onChanged(prefs.copyWith(dim: (v * 20).round() / 20)),
                ),
                const SizedBox(height: 8),
                const _HighlightsSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Switches of the text highlights: all at once and each kind.
class _HighlightsSection extends ConsumerWidget {
  const new();

  /// Saves [change] applied to the stored highlight preferences.
  Future<void> _save(
    WidgetRef ref,
    HighlightPrefs Function(HighlightPrefs) change,
  ) async {
    final repository = ref.read(profileRepositoryProvider);
    try {
      await repository.update(
        (profile) => profile.copyWith(highlights: change(profile.highlights)),
      );
    } on Object catch (e, s) {
      _log.severe('Saving the highlight settings failed', e, s);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final prefs = ref.watch(highlightPrefsProvider).value;
    // Until the profile arrives every switch is off and inactive.
    final loaded = prefs != null;
    final p = prefs ?? const HighlightPrefs(enabled: false);
    final kindsOn = loaded && p.enabled;

    Widget kind(
      Key key,
      String label,
      bool value,
      HighlightPrefs Function(HighlightPrefs, bool) apply,
    ) => SwitchListTile(
      key: key,
      dense: true,
      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 0),
      title: Text(label),
      value: value,
      onChanged: kindsOn
          ? (v) => unawaited(_save(ref, (h) => apply(h, v)))
          : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: const Key('highlights-enabled'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.readerHighlights),
          value: p.enabled,
          onChanged: loaded
              ? (v) => unawaited(_save(ref, (h) => h.copyWith(enabled: v)))
              : null,
        ),
        kind(
          const Key('highlight-difficult'),
          l10n.readerHighlightDifficult,
          p.difficult,
          (h, v) => h.copyWith(difficult: v),
        ),
        kind(
          const Key('highlight-cheat-sheet'),
          l10n.readerHighlightCheatSheet,
          p.cheatSheet,
          (h, v) => h.copyWith(cheatSheet: v),
        ),
        kind(
          const Key('highlight-looked-up'),
          l10n.readerHighlightLookedUp,
          p.lookedUp,
          (h, v) => h.copyWith(lookedUp: v),
        ),
        kind(
          const Key('highlight-recent'),
          l10n.readerHighlightRecent,
          p.recent,
          (h, v) => h.copyWith(recent: v),
        ),
      ],
    );
  }
}

/// A page margin slider: 0..[DisplayPrefs.maxVerticalMargin] in steps of 4.
class _MarginSlider extends StatelessWidget {
  const new({required this.value, required this.onChanged, super.key});

  /// The margin in logical pixels.
  final double value;

  /// Gets the new margin, a multiple of 4.
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Slider(
    max: DisplayPrefs.maxVerticalMargin,
    divisions: 16,
    value: value.clamp(0, DisplayPrefs.maxVerticalMargin),
    label: value.round().toString(),
    onChanged: (v) => onChanged((v / 4).round() * 4.0),
  );
}
