import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'display_update.dart';
import 'font_editor.dart';
import 'palette_colors.dart';
import 'palette_editor.dart';
import 'pref_slider.dart';
import 'texture_editor.dart';
import 'texture_layer.dart';

/// The "Reading" section: size, spacing, dimming, mode, pages or scrolling,
/// palettes and the background texture.
class ReadingSection extends ConsumerWidget {
  /// Creates the section for the current [display] preferences.
  const new({required this.display, super.key});

  /// Current display preferences.
  final DisplayPrefs display;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.settingsReading,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        _fontSizeRow(l10n, ref),
        const SizedBox(height: 8),
        ..._sliders(l10n, ref),
        const SizedBox(height: 16),
        FontEditor(display: display),
        const SizedBox(height: 8),
        _modeButton(l10n, ref),
        const SizedBox(height: 16),
        _layoutButton(l10n, ref),
        if (display.pages)
          SwitchListTile(
            key: const Key('edge-taps'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.settingsEdgeTaps),
            value: display.edgeTaps,
            onChanged: (v) =>
                unawaited(updateDisplay(ref, (d) => d.copyWith(edgeTaps: v))),
          ),
        const SizedBox(height: 16),
        _palette(
          ref,
          idPrefix: 'day',
          title: l10n.settingsDayPalette,
          palette: display.day,
          presets: dayPresets,
          onChanged: (p) =>
              (d) => d.copyWith(day: p),
        ),
        const SizedBox(height: 16),
        _palette(
          ref,
          idPrefix: 'night',
          title: l10n.settingsNightPalette,
          palette: display.night,
          presets: nightPresets,
          onChanged: (p) =>
              (d) => d.copyWith(night: p),
        ),
        const SizedBox(height: 16),
        TextureEditor(display: display),
      ],
    );
  }

  Widget _fontSizeRow(AppLocalizations l10n, WidgetRef ref) {
    void step(double delta) => unawaited(
      updateDisplay(ref, (d) => d.copyWith(fontSize: d.fontSize + delta)),
    );
    return Row(
      children: [
        Expanded(child: Text(l10n.settingsFontSize)),
        OutlinedButton(
          onPressed: display.fontSize <= DisplayPrefs.minFontSize
              ? null
              : () => step(-1),
          child: const Text('A−'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(display.fontSize.round().toString()),
        ),
        OutlinedButton(
          onPressed: display.fontSize >= DisplayPrefs.maxFontSize
              ? null
              : () => step(1),
          child: const Text('A+'),
        ),
      ],
    );
  }

  List<Widget> _sliders(AppLocalizations l10n, WidgetRef ref) {
    return [
      Text(l10n.settingsLineSpacing),
      PrefSlider(
        key: const Key('line-height'),
        min: DisplayPrefs.minLineHeight,
        max: DisplayPrefs.maxLineHeight,
        divisions: 15,
        value: display.lineHeight,
        onSave: (v) => unawaited(
          updateDisplay(
            ref,
            (d) => d.copyWith(lineHeight: (v * 10).round() / 10),
          ),
        ),
      ),
      Text(l10n.settingsDimming),
      PrefSlider(
        key: const Key('dim'),
        min: 0,
        max: DisplayPrefs.maxDim,
        divisions: 16,
        value: display.dim,
        onSave: (v) => unawaited(
          updateDisplay(ref, (d) => d.copyWith(dim: (v * 20).round() / 20)),
        ),
      ),
    ];
  }

  Widget _modeButton(AppLocalizations l10n, WidgetRef ref) {
    return SegmentedButton<DisplayMode>(
      segments: [
        ButtonSegment(
          value: DisplayMode.day,
          label: Text(l10n.settingsModeDay),
        ),
        ButtonSegment(
          value: DisplayMode.night,
          label: Text(l10n.settingsModeNight),
        ),
      ],
      selected: {display.mode},
      onSelectionChanged: (s) =>
          unawaited(updateDisplay(ref, (d) => d.copyWith(mode: s.first))),
    );
  }

  /// Pages turned sideways or one scrolled column (B-016).
  Widget _layoutButton(AppLocalizations l10n, WidgetRef ref) {
    return SegmentedButton<bool>(
      key: const Key('layout'),
      segments: [
        ButtonSegment(value: true, label: Text(l10n.settingsLayoutPages)),
        ButtonSegment(value: false, label: Text(l10n.settingsLayoutScroll)),
      ],
      selected: {display.pages},
      onSelectionChanged: (s) =>
          unawaited(updateDisplay(ref, (d) => d.copyWith(pages: s.first))),
    );
  }

  Widget _palette(
    WidgetRef ref, {
    required String idPrefix,
    required String title,
    required Palette palette,
    required List<(int, int)> presets,
    required DisplayPrefs Function(DisplayPrefs) Function(Palette) onChanged,
  }) {
    return PaletteEditor(
      idPrefix: idPrefix,
      title: title,
      palette: palette,
      presets: presets,
      fontSize: display.fontSize,
      lineHeight: display.lineHeight,
      texture: textureImage(display.texture),
      textureOpacity: display.textureOpacity,
      onChanged: (p) => unawaited(updateDisplay(ref, onChanged(p))),
    );
  }
}
