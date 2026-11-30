import 'package:material_ui/material_ui.dart';

import 'chapter_list.dart';
import 'simple_reader_engine.dart';
import 'view_tap.dart';

/// The widget returned by `SimpleReaderEngine.buildView`.
///
/// Rebuilds when the chapter or the style changes; the list keeps its scroll
/// position across style changes because its key depends on the chapter only.
class ReaderView extends StatelessWidget {
  /// Creates the view of [engine].
  const new({required this.engine, super.key});

  /// The engine whose state is shown.
  final SimpleReaderEngine engine;

  @override
  Widget build(BuildContext context) => ViewTapDetector(
    onTap: engine.viewTapped,
    hasSelection: () => engine.hasSelection,
    child: _content(),
  );

  Widget _content() => ListenableBuilder(
    listenable: Listenable.merge([
      engine.chapter,
      engine.style,
      engine.highlightsListenable,
    ]),
    builder: (context, _) {
      final style = engine.style.value;
      final chapter = engine.chapter.value;
      final settings = style.settings;
      final texture = settings.texture;
      return ColoredBox(
        color: style.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (texture != null)
              _TextureLayer(
                texture: texture,
                opacity: settings.textureOpacity,
                background: style.background,
              ),
            if (chapter != null)
              ChapterList(
                key: ValueKey(chapter.generation),
                engine: engine,
                chapter: chapter,
                style: style,
                highlights: engine.highlightsIn(chapter),
                recentEpoch: engine.recentEpoch,
                recentActive: engine.recentActive,
              ),
            if (settings.dim > 0)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: settings.dim),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// The tiled texture under the list, outside the scroll.
///
/// The image is blended with the page background by `overlay` (the same by
/// day and by night) and drawn with [opacity]. A mid-grey texture leaves the
/// background unchanged on average; lighter and darker pixels lighten and
/// darken it.
class _TextureLayer extends StatelessWidget {
  const new({
    required this.texture,
    required this.opacity,
    required this.background,
  });

  final ImageProvider texture;
  final double opacity;
  final Color background;

  // `overlay` paints transparent pixels with [background] too, so without the
  // clip the filter floods everything up to the nearest clip.
  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: RepaintBoundary(
      child: ClipRect(
        child: ColorFiltered(
          colorFilter: ColorFilter.mode(background, BlendMode.overlay),
          child: DecoratedBox(
            decoration: BoxDecoration(
              image: DecorationImage(
                image: texture,
                repeat: ImageRepeat.repeat,
                opacity: opacity,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
