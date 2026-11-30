import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

import 'color_fields.dart';
import 'palette_colors.dart';
import 'texture_layer.dart';

/// Presets, colour fields and a sample paragraph of one palette (day or
/// night).
class PaletteEditor extends StatelessWidget {
  /// Creates the editor; widget keys start with [idPrefix].
  const new({
    required this.idPrefix,
    required this.title,
    required this.palette,
    required this.presets,
    required this.fontSize,
    required this.lineHeight,
    required this.texture,
    required this.textureOpacity,
    required this.onChanged,
    super.key,
  });

  /// Key prefix: `day` or `night`.
  final String idPrefix;

  /// Heading of the palette.
  final String title;

  /// The edited palette.
  final Palette palette;

  /// Ready `(text, background)` pairs.
  final List<(int, int)> presets;

  /// Font size of the sample.
  final double fontSize;

  /// Line height of the sample.
  final double lineHeight;

  /// Image of the chosen texture, drawn under the sample like in the reader.
  final ImageProvider? texture;

  /// Texture visibility, 0..1.
  final double textureOpacity;

  /// Called with the new palette on every change.
  final ValueChanged<Palette> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final ratio = contrastRatio(palette.text, palette.background);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        _presetRow(),
        const SizedBox(height: 8),
        _colorRow(l10n),
        const SizedBox(height: 8),
        _sample(l10n),
        if (ratio < minContrast)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              key: Key('$idPrefix-contrast-warning'),
              l10n.settingsLowContrast(ratio.toStringAsFixed(1)),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }

  Widget _presetRow() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < presets.length; i++)
          _Swatch(
            key: Key('$idPrefix-preset-$i'),
            palette: Palette(text: presets[i].$1, background: presets[i].$2),
            selected:
                palette.text == presets[i].$1 &&
                palette.background == presets[i].$2,
            onTap: () => onChanged(
              Palette(text: presets[i].$1, background: presets[i].$2),
            ),
          ),
      ],
    );
  }

  Widget _colorRow(AppLocalizations l10n) {
    void setBackground(int c) =>
        onChanged(Palette(text: palette.text, background: c));
    void setText(int c) =>
        onChanged(Palette(text: c, background: palette.background));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ColorButton(
          key: Key('$idPrefix-background-pick'),
          title: l10n.settingsPaletteBackground(title),
          value: palette.background,
          onPicked: setBackground,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: HexField(
            key: Key('$idPrefix-background'),
            label: l10n.settingsBackgroundHex,
            value: palette.background,
            onValid: setBackground,
          ),
        ),
        const SizedBox(width: 12),
        ColorButton(
          key: Key('$idPrefix-text-pick'),
          title: l10n.settingsPaletteText(title),
          value: palette.text,
          onPicked: setText,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: HexField(
            key: Key('$idPrefix-text'),
            label: l10n.settingsTextHex,
            value: palette.text,
            onValid: setText,
          ),
        ),
      ],
    );
  }

  Widget _sample(AppLocalizations l10n) {
    return Container(
      key: Key('$idPrefix-sample'),
      width: double.infinity,
      color: Color(palette.background),
      child: Stack(
        children: [
          if (texture != null)
            Positioned.fill(
              child: TextureLayer(
                image: texture!,
                background: Color(palette.background),
                opacity: textureOpacity,
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              l10n.settingsSampleText,
              style: TextStyle(
                color: Color(palette.text),
                fontSize: fontSize,
                height: lineHeight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const new({
    required this.palette,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final Palette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: AppLocalizations.of(context).settingsPaletteSemantics(
        formatHexColor(palette.text),
        formatHexColor(palette.background),
      ),
      child: InkResponse(
        onTap: onTap,
        radius: 28,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Color(palette.background),
            border: Border.all(
              color: selected ? outline : Colors.grey,
              width: selected ? 3 : 1,
            ),
          ),
          child: Text('Aa', style: TextStyle(color: Color(palette.text))),
        ),
      ),
    );
  }
}
