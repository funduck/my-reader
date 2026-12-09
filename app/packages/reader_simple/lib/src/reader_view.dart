import 'package:material_ui/material_ui.dart';

import 'chapter_list.dart';
import 'chapter_pages.dart';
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
    onTap: _onTap,
    immediate: _turnsPage,
    hasSelection: () => engine.hasSelection,
    child: _content(),
  );

  /// With pages and `edgeTaps`, a tap on the left or the right quarter of the
  /// view turns the page back or forward (B-016); other taps are
  /// `ViewTapped`.
  bool _turnsPage(Offset position, Size size) {
    final settings = engine.style.value.settings;
    if (!settings.pages || !settings.edgeTaps) return false;
    return position.dx < size.width / 4 || position.dx > size.width * 3 / 4;
  }

  void _onTap(Offset position, Size size) {
    if (_turnsPage(position, size)) {
      engine.turnPage(position.dx < size.width / 2 ? -1 : 1);
      return;
    }
    engine.viewTapped(position, size);
  }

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
            if (chapter != null && settings.pages)
              ChapterPages(
                key: ValueKey(chapter.generation),
                engine: engine,
                chapter: chapter,
                style: style,
                highlights: engine.highlightsIn(chapter),
                recentEpoch: engine.recentEpoch,
                recentActive: engine.recentActive,
              )
            else if (chapter != null)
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
