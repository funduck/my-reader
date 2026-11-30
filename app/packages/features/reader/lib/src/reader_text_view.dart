import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

/// The text of the book in fullscreen reading: a drag over it hides the menu,
/// and the cutout of the camera stays free of text.
///
/// The bars are hidden, so the body would otherwise start at the very top;
/// [topPadding] is the top inset to keep.
class FullscreenTextView extends StatelessWidget {
  /// Creates the view of [engine].
  const new({
    required this.engine,
    required this.menuVisible,
    required this.topPadding,
    required this.onHideMenu,
    super.key,
  });

  /// Draws the text.
  final ReaderEngine engine;

  /// Whether the menu is shown now.
  final bool menuVisible;

  /// The top inset of the body.
  final double topPadding;

  /// Called when the reader drags the text while the menu is shown.
  final VoidCallback onHideMenu;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollStartNotification>(
      onNotification: (n) {
        if (n.dragDetails != null && menuVisible) onHideMenu();
        return false;
      },
      child: Builder(
        builder: (context) {
          final data = MediaQuery.of(context);
          return MediaQuery(
            data: data.copyWith(
              padding: data.padding.copyWith(top: topPadding),
            ),
            child: Builder(builder: engine.buildView),
          );
        },
      ),
    );
  }
}
