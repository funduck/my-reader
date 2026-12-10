import 'package:material_ui/material_ui.dart';

import 'reader_style.dart';

/// A place where a page may end in the column of blocks (B-016, T-172).
///
/// The column keeps [ReaderStyle.blockPadding] above and below every block,
/// but a page does not show the padding of the block at its top and at its
/// bottom: the first line of a page is at its very top and the last line at
/// its very bottom. [pos] is where the next page starts in the column;
/// [visible] is where the text of this page ends. They differ by the
/// padding when the cut is the end of a block.
@immutable
final class PageCut {
  /// A cut after a line inside a block: the page ends and the next one
  /// starts at [pos].
  const new line(this.pos) : visible = pos, blockEnd = false;

  /// A cut at the end of a block, [pos] being the top of the next block.
  const new block(this.pos)
    : visible = pos - ReaderStyle.blockPadding,
      blockEnd = true;

  /// Where the next page starts in the column.
  final double pos;

  /// Where what this page shows ends in the column.
  final double visible;

  /// Whether the cut is the end of a block, so the next page starts at the
  /// top of the padding of a block.
  final bool blockEnd;
}

/// The pages of a column: where each starts in the column (its raw top), and
/// the window `[top, bottom)` of the column it shows.
typedef PageWindows = ({
  List<double> starts,
  List<double> tops,
  List<double> bottoms,
});

/// Cuts a column [total] high into pages [height] high.
///
/// [cuts] are sorted. Each page ends at the lowest of them that fits, or is
/// cut at its full height when nothing fits (an image or a line taller than
/// a page). A page that starts at the top of a block begins below the
/// padding of that block; the last one ends above the padding of the last
/// block.
PageWindows paginate(
  List<PageCut> cuts,
  double total,
  double height, {
  double eps = 0.01,
}) {
  const pad = ReaderStyle.blockPadding;
  final starts = <double>[0];
  final tops = <double>[if (total > 0) pad else 0];
  final bottoms = <double>[];
  final end = total > 0 ? total - pad : 0.0;
  if (height <= 0) {
    bottoms.add(end);
    return (starts: starts, tops: tops, bottoms: bottoms);
  }
  var top = tops.first;
  var i = 0;
  while (top + height < end - eps) {
    final limit = top + height + eps;
    PageCut? best;
    while (i < cuts.length && cuts[i].visible <= limit) {
      if (cuts[i].visible > top + eps) best = cuts[i];
      i++;
    }
    final double start;
    if (best != null) {
      bottoms.add(best.visible);
      start = best.pos;
      top = best.blockEnd ? start + pad : start;
    } else {
      start = top + height;
      bottoms.add(start);
      top = start;
    }
    starts.add(start);
    tops.add(top);
  }
  bottoms.add(end);
  return (starts: starts, tops: tops, bottoms: bottoms);
}
