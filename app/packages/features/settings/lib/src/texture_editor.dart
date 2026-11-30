import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'background_texture.dart';
import 'display_update.dart';
import 'pref_slider.dart';
import 'texture_layer.dart';

final Logger _log = Logger('ReadingSection');

/// Saves [texture] and deletes the own image it replaces, if any.
Future<void> _setTexture(WidgetRef ref, BackgroundTexture texture) async {
  final repository = ref.read(profileRepositoryProvider);
  final directory = ref.read(backgroundsDirectoryProvider);
  try {
    BackgroundTexture old = const NoTexture();
    await repository.update((profile) {
      old = profile.display.texture;
      return profile.copyWith(
        display: profile.display.copyWith(texture: texture),
      );
    });
    await deleteUnusedBackground(old, texture, directory);
  } on Exception catch (e, s) {
    _log.warning('Cannot save the background texture', e, s);
  }
}

/// Row of texture samples and the "Texture visibility" slider.
class TextureEditor extends ConsumerStatefulWidget {
  /// Creates the editor for the current [display] preferences.
  const new({required this.display, super.key});

  /// Current display preferences.
  final DisplayPrefs display;

  @override
  ConsumerState<TextureEditor> createState() => _TextureEditorState();
}

class _TextureEditorState extends ConsumerState<TextureEditor> {
  String? _error;

  Future<void> _pickOwn() async {
    final l10n = AppLocalizations.of(context);
    final picker = ref.read(backgroundFilePickerProvider);
    final directory = ref.read(backgroundsDirectoryProvider);
    final path = await picker();
    if (path == null || !mounted) return;
    final result = await importBackground(path, directory);
    if (!mounted) return;
    switch (result) {
      case BackgroundImported(:final path):
        _log.info('Texture chosen: own image');
        setState(() => _error = null);
        await _setTexture(ref, FileTexture(path));
      case BackgroundTooLarge():
        setState(() => _error = l10n.settingsTextureTooLarge);
      case BackgroundFailed():
        setState(() => _error = l10n.settingsTextureUnreadable);
    }
  }

  void _choose(BackgroundTexture texture) {
    _log.info('Texture chosen: ${describeTexture(texture)}');
    setState(() => _error = null);
    unawaited(_setTexture(ref, texture));
  }

  @override
  Widget build(BuildContext context) {
    final display = widget.display;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.settingsBackgroundTexture, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        _samples(l10n),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _error!,
              key: const Key('texture-error'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 8),
        Text(l10n.settingsTextureVisibility),
        PrefSlider(
          key: const Key('texture-opacity'),
          min: 0,
          max: 1,
          divisions: 20,
          value: display.textureOpacity,
          onSave: (v) => unawaited(
            updateDisplay(
              ref,
              (d) => d.copyWith(textureOpacity: (v * 20).round() / 20),
            ),
          ),
        ),
      ],
    );
  }

  Widget _samples(AppLocalizations l10n) {
    final display = widget.display;
    final background = display.palette.background;
    final current = display.texture;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        _TextureSample(
          key: const Key('texture-none'),
          label: l10n.settingsTextureNone,
          background: background,
          opacity: display.textureOpacity,
          image: null,
          selected: current is NoTexture,
          onTap: () => _choose(const NoTexture()),
        ),
        for (final id in builtInTextureIds)
          _TextureSample(
            key: Key('texture-$id'),
            label: textureName(l10n, id),
            background: background,
            opacity: display.textureOpacity,
            image: textureImage(BuiltInTexture(id)),
            selected: current == BuiltInTexture(id),
            onTap: () => _choose(BuiltInTexture(id)),
          ),
        _TextureSample(
          key: const Key('texture-own'),
          label: l10n.settingsTextureOwn,
          background: background,
          opacity: display.textureOpacity,
          image: textureImage(current),
          selected: current is FileTexture,
          onTap: () => unawaited(_pickOwn()),
        ),
      ],
    );
  }
}

/// A square sample of a texture over the current page background, with its
/// name below; blended like the reader does (`overlay`).
class _TextureSample extends StatelessWidget {
  const new({
    required this.label,
    required this.background,
    required this.opacity,
    required this.image,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final int background;
  final double opacity;
  final ImageProvider? image;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.primary;
    final color = Color(background);
    return Semantics(
      button: true,
      selected: selected,
      label: AppLocalizations.of(context).settingsTextureSemantics(label),
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(8),
              ),
              // Above the picture, otherwise the texture covers the frame.
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: selected ? outline : Colors.grey,
                  width: selected ? 3 : 1,
                ),
              ),
              child: image == null
                  ? null
                  : TextureLayer(
                      image: image!,
                      background: color,
                      opacity: opacity,
                    ),
            ),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
