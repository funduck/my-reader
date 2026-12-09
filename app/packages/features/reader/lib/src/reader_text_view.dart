import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

/// The insets of the screen and the size they were seen at.
typedef KeptInsets = ({EdgeInsets insets, Size size});

/// The insets the text keeps while the menu is hidden, from the [kept] ones
/// and those seen [now].
///
/// The system bars go away a few frames after the menu: until then the
/// insets are still those of the bars. So for the same screen size the
/// smaller inset of each side wins; a new size (a turn of the phone) takes
/// the insets as they are.
KeptInsets keptInsets(KeptInsets? kept, KeptInsets now) {
  if (kept == null || kept.size != now.size) return now;
  final a = kept.insets;
  final b = now.insets;
  return (
    insets: EdgeInsets.fromLTRB(
      b.left,
      a.top < b.top ? a.top : b.top,
      b.right,
      a.bottom < b.bottom ? a.bottom : b.bottom,
    ),
    size: now.size,
  );
}

/// The text of the book in fullscreen reading: a drag over it hides the menu,
/// and the cutout of the camera stays free of text.
///
/// The bars are hidden, so the body would otherwise start at the very top;
/// [insets] are the top and bottom insets to keep, the same while the menu
/// and the system bars are shown (the text does not move).
class FullscreenTextView extends StatelessWidget {
  /// Creates the view of [engine].
  const new({
    required this.engine,
    required this.menuVisible,
    required this.insets,
    required this.onHideMenu,
    super.key,
  });

  /// Draws the text.
  final ReaderEngine engine;

  /// Whether the menu is shown now.
  final bool menuVisible;

  /// The top and bottom insets of the body; left and right come from the
  /// screen.
  final EdgeInsets insets;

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
              padding: data.padding.copyWith(
                top: insets.top,
                bottom: insets.bottom,
              ),
            ),
            child: Builder(builder: engine.buildView),
          );
        },
      ),
    );
  }
}
