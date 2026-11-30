import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Stops the text from scrolling the chapter list when its selection changes
/// (T-107).
///
/// Every selection change makes `EditableText` ask the enclosing scrollables
/// to bring the caret into view (`RenderObject.showOnScreen` with a rect): a
/// post-frame reveal padded by `scrollPadding` and the handle size, and, for
/// a drag, a reveal of the dragged end. In a list of paragraphs that moves
/// the page under the finger: a hold near the screen edge scrolls, a drag that
/// ends below the screen scrolls, and the collapse of the selection after
/// "Translate" (caret to offset 0) jumps back to the start of a paragraph
/// that is partly above the screen. Requests without a rect come from
/// accessibility ("show this node") and pass through.
class KeepScroll extends SingleChildRenderObjectWidget {
  /// Wraps [child].
  const new({required super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKeepScroll();
}

class _RenderKeepScroll extends RenderProxyBox {
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    if (rect != null) return;
    super.showOnScreen(
      descendant: descendant,
      rect: rect,
      duration: duration,
      curve: curve,
    );
  }
}
