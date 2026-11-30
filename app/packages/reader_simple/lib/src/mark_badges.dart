import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

import 'reader_style.dart';
import 'view_tap.dart';

/// Called with the tapped [mark] and the centre of its badge on the screen.
typedef MarkTapCallback = void Function(ReaderMark mark, Offset center);

/// The words a screen reader says for a mark of [kind] (T-133).
String markLabel(ReaderMarkKind kind) => switch (kind) {
  ReaderMarkKind.cheatSheetStart => 'Cheat sheet starts here',
  ReaderMarkKind.cheatSheetEnd => 'Cheat sheet ends here',
};

/// The icon of a mark of [kind]; the two kinds differ in shape, not only in
/// the side of the page they stand on.
IconData markIcon(ReaderMarkKind kind) => switch (kind) {
  ReaderMarkKind.cheatSheetStart => Icons.outlined_flag,
  ReaderMarkKind.cheatSheetEnd => Icons.sports_score,
};

/// [child], the padded text of a block, with the badges of [marks] in its
/// side margins (T-133).
///
/// A badge lies inside the margin, over no text, so the text does not move
/// and a tap on a word is not taken by it. The start of a cheat sheet is on
/// the start side of the page, the end on the other side. A tap on a badge is
/// not a tap on the view ([ViewTapDetector.ignore]).
class MarkBadges extends StatelessWidget {
  /// Creates the wrapper; without [marks] it only holds [child].
  const new({
    required this.marks,
    required this.style,
    required this.child,
    this.onTap,
    super.key,
  });

  /// The marks that belong to this block.
  final List<ReaderMark> marks;

  /// Colours and the width of the margin.
  final ReaderStyle style;

  /// Called when a badge is tapped; a badge without it only shows.
  final MarkTapCallback? onTap;

  /// The block.
  final Widget child;

  /// Height of the tap area of a badge.
  static const double badgeHeight = 32;

  /// Size of the icon.
  static const double iconSize = 14;

  @override
  Widget build(BuildContext context) {
    final width = math.max<double>(style.settings.horizontalPadding, 16);
    return Stack(
      children: [
        child,
        for (final mark in marks)
          PositionedDirectional(
            top: ReaderStyle.blockPadding,
            start: mark.kind == ReaderMarkKind.cheatSheetStart ? 0 : null,
            end: mark.kind == ReaderMarkKind.cheatSheetEnd ? 0 : null,
            width: width,
            height: badgeHeight,
            child: _Badge(mark: mark, color: style.link, onTap: onTap),
          ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const new({required this.mark, required this.color, required this.onTap});

  final ReaderMark mark;
  final Color color;
  final MarkTapCallback? onTap;

  void _tap(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    onTap?.call(mark, box.localToGlobal(box.size.center(Offset.zero)));
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: markLabel(mark.kind),
    excludeSemantics: true,
    onTap: onTap == null ? null : () => _tap(context),
    child: Listener(
      onPointerDown: (event) => ViewTapDetector.ignore(context, event.pointer),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null ? null : () => _tap(context),
        child: Center(
          child: Icon(
            markIcon(mark.kind),
            size: MarkBadges.iconSize,
            color: color,
          ),
        ),
      ),
    ),
  );
}
