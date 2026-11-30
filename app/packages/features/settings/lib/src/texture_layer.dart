import 'dart:io';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

import 'background_texture.dart';

/// Image of [texture], or null when there is none to draw.
ImageProvider? textureImage(BackgroundTexture texture) => switch (texture) {
  NoTexture() => null,
  BuiltInTexture(:final id) => AssetImage(builtInTextureAsset(id)),
  FileTexture(:final path) => FileImage(File(path)),
};

/// Name of the built-in texture [id] for the screen.
String textureName(AppLocalizations l10n, String id) => switch (id) {
  'paper' => l10n.settingsTexturePaper,
  'noise' => l10n.settingsTextureNoise,
  'linen' => l10n.settingsTextureLinen,
  _ => '${id[0].toUpperCase()}${id.substring(1)}',
};

/// Short name of [texture] for the log.
String describeTexture(BackgroundTexture texture) => switch (texture) {
  NoTexture() => 'none',
  BuiltInTexture(:final id) => id,
  FileTexture() => 'own image',
};

/// The tiled [image] blended with [background] by `overlay`, like the reader
/// draws it.
class TextureLayer extends StatelessWidget {
  /// Creates the layer; [opacity] is the texture visibility, 0..1.
  const new({
    required this.image,
    required this.background,
    required this.opacity,
    super.key,
  });

  /// Tiled texture image.
  final ImageProvider image;

  /// Page background the image is blended with.
  final Color background;

  /// Texture visibility, 0..1.
  final double opacity;

  // `overlay` paints transparent pixels with [background] too, so without the
  // clip the filter floods everything up to the nearest clip (the whole
  // settings list).
  @override
  Widget build(BuildContext context) => ClipRect(
    child: ColorFiltered(
      colorFilter: ColorFilter.mode(background, BlendMode.overlay),
      child: DecoratedBox(
        decoration: BoxDecoration(
          image: DecorationImage(
            image: image,
            repeat: ImageRepeat.repeat,
            opacity: opacity,
            onError: (_, _) {},
          ),
        ),
      ),
    ),
  );
}
