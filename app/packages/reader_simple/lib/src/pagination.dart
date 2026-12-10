import 'dart:math' as math;

import 'package:core/domain_books.dart';
import 'package:material_ui/material_ui.dart';

import 'inline_span.dart';
import 'page_cuts.dart';
import 'position.dart';
import 'reader_style.dart';

/// What in the surroundings changes how the text of a block is laid out: the
/// parts of the context that `SelectableText` and `Text` read.
@immutable
final class TextEnvironment {
  /// Creates an environment.
  const new({
    required this.base,
    required this.widthBasis,
    required this.heightBehavior,
    required this.scaler,
    required this.bold,
    required this.direction,
  });

  /// Reads the environment of [context].
  factory of(BuildContext context) {
    final defaults = DefaultTextStyle.of(context);
    return TextEnvironment(
      base: defaults.style,
      widthBasis: defaults.textWidthBasis,
      heightBehavior:
          defaults.textHeightBehavior ??
          DefaultTextHeightBehavior.maybeOf(context),
      scaler: MediaQuery.textScalerOf(context),
      bold: MediaQuery.boldTextOf(context),
      direction: Directionality.of(context),
    );
  }

  /// The inherited text style the block styles are merged into.
  final TextStyle base;

  /// The inherited width basis.
  final TextWidthBasis widthBasis;

  /// The inherited height behaviour.
  final TextHeightBehavior? heightBehavior;

  /// The text scaling of the system.
  final TextScaler scaler;

  /// Whether the system asks for bold text.
  final bool bold;

  /// The text direction.
  final TextDirection direction;

  @override
  bool operator ==(Object other) =>
      other is TextEnvironment &&
      other.base == base &&
      other.widthBasis == widthBasis &&
      other.heightBehavior == heightBehavior &&
      other.scaler == scaler &&
      other.bold == bold &&
      other.direction == direction;

  @override
  int get hashCode =>
      Object.hash(base, widthBasis, heightBehavior, scaler, bold, direction);
}

/// One line of the text of a paragraph or a heading, in the coordinates of
/// its block (the padding above the text included).
@immutable
final class PageLine {
  /// Creates a line.
  const new({
    required this.top,
    required this.bottom,
    required this.start,
    required this.end,
  });

  /// Top edge.
  final double top;

  /// Bottom edge; the top of the next line.
  final double bottom;

  /// Offset of the first character in the block text.
  final int start;

  /// Offset after the last character in the block text.
  final int end;
}

/// The part of the chapter a page shows: `[top, bottom)` of the column of all
/// blocks, and the blocks it touches.
typedef PageRange = ({double top, double bottom, int first, int last});

/// A chapter laid out as one column of blocks of known heights and cut into
/// pages at line boundaries (B-016).
///
/// The heights come from [TextPainter]s set up the way `SelectableText` sets up
/// its `RenderEditable`, so that a page shown with the real widgets ends on
/// the same line: the text width is reduced by the caret margin, the strut
/// comes from the text style, the style is merged into the inherited one.
/// An image has a fixed size, [pagedImageSize].
final class ChapterLayout {
  const new _({
    required this.width,
    required this.pageHeight,
    required this.tops,
    required this.heights,
    required this.lines,
    required this.starts,
    required this.windowTops,
    required this.windowBottoms,
  });

  /// Measures [document] in a column [width] wide and cuts it into pages
  /// [pageHeight] high.
  ///
  /// [images] holds the natural size of the image at each `src`, `null` for
  /// an image that could not be read.
  factory measure({
    required ContentDocument document,
    required ReaderStyle style,
    required TextEnvironment environment,
    required double width,
    required double pageHeight,
    required Map<String, Size?> images,
  }) {
    final measurer = _Measurer(style, environment, images, pageHeight);
    final inner = math.max<double>(
      0,
      width - 2 * style.settings.horizontalPadding,
    );
    final tops = <double>[];
    final heights = <double>[];
    final lines = <List<PageLine>?>[];
    final cuts = <PageCut>[];
    var y = 0.0;
    for (final block in document.blocks) {
      final blockLines = switch (block) {
        ParagraphBlock() || HeadingBlock() => <PageLine>[],
        _ => null,
      };
      final content = measurer.content(block, inner, lines: blockLines);
      const pad = ReaderStyle.blockPadding;
      final height = content.height + 2 * pad;
      tops.add(y);
      heights.add(height);
      lines.add(
        blockLines == null
            ? null
            : [
                for (final l in blockLines)
                  PageLine(
                    top: l.top + pad,
                    bottom: l.bottom + pad,
                    start: l.start,
                    end: l.end,
                  ),
              ],
      );
      for (final c in content.cuts) {
        // The end of the content is the end of the block.
        if (c < content.height - _eps) cuts.add(PageCut.line(y + pad + c));
      }
      y += height;
      cuts.add(PageCut.block(y));
    }
    final pages = paginate(cuts, y, pageHeight);
    return ChapterLayout._(
      width: width,
      pageHeight: pageHeight,
      tops: tops,
      heights: heights,
      lines: lines,
      starts: pages.starts,
      windowTops: pages.tops,
      windowBottoms: pages.bottoms,
    );
  }

  /// Width of the column.
  final double width;

  /// Height of a page.
  final double pageHeight;

  /// Top of each block in the column.
  final List<double> tops;

  /// Height of each block, its padding included.
  final List<double> heights;

  /// Lines of each paragraph and heading; `null` for other blocks.
  final List<List<PageLine>?> lines;

  /// Where each page starts in the column; the first is 0. A page starts at
  /// the top of a block or after a line.
  final List<double> starts;

  /// The top of what each page shows: [starts], below the padding of the
  /// block when the page starts at the top of a block (T-172).
  final List<double> windowTops;

  /// The bottom of what each page shows: the end of its last line, without
  /// the padding of the block (T-172).
  final List<double> windowBottoms;

  /// Height of the column.
  double get total => tops.isEmpty ? 0 : tops.last + heights.last;

  /// Number of pages; at least one.
  int get pageCount => starts.length;

  /// What page [page] shows.
  PageRange page(int page) {
    final top = windowTops[page];
    final bottom = windowBottoms[page];
    if (tops.isEmpty) return (top: 0, bottom: 0, first: 0, last: -1);
    final first = _blockAt(top);
    var last = first;
    while (last + 1 < tops.length && tops[last + 1] < bottom) {
      last++;
    }
    return (top: top, bottom: bottom, first: first, last: last);
  }

  /// The page that shows the point [y] of the column.
  int pageAt(double y) {
    var lo = 0;
    var hi = starts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      if (starts[mid] <= y + _eps) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  /// Where in the column [position] is: the top of its line.
  double yOf(BlockPosition position) {
    if (tops.isEmpty) return 0;
    final block = position.block.clamp(0, tops.length - 1);
    final top = tops[block];
    final blockLines = lines[block];
    if (blockLines == null || blockLines.isEmpty || position.offset <= 0) {
      return top;
    }
    var line = blockLines.first;
    for (final l in blockLines) {
      if (l.start > position.offset) break;
      line = l;
    }
    return top + line.top;
  }

  /// The block and line at the point [y] of the column, as
  /// `ViewportBridge.visibleAt` reports it.
  ({BlockPosition position, int? lineEnd})? positionAt(double y) {
    if (tops.isEmpty) return null;
    final block = _blockAt(y);
    final blockLines = lines[block];
    if (blockLines == null || blockLines.isEmpty) {
      return (position: BlockPosition(block, 0), lineEnd: null);
    }
    final local = y - tops[block];
    var line = blockLines.first;
    for (final l in blockLines) {
      if (l.top > local + _eps) break;
      line = l;
    }
    return (position: BlockPosition(block, line.start), lineEnd: line.end);
  }

  int _blockAt(double y) {
    var lo = 0;
    var hi = tops.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      if (tops[mid] <= y + _eps) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  static const double _eps = 0.01;
}

/// Measures blocks the way `BlockView` draws them.
class _Measurer {
  new(this.style, this.environment, this.images, this.pageHeight);

  final ReaderStyle style;
  final TextEnvironment environment;
  final Map<String, Size?> images;
  final double pageHeight;

  // `RenderEditable` keeps this much of the width for the caret:
  // `_kCaretGap` (1) plus the default `cursorWidth` of `SelectableText` (2).
  static const double _caretMargin = 3;

  /// Height of [block] without its padding and where a page may end inside
  /// it; fills [lines] with the lines of a paragraph or a heading.
  ({double height, List<double> cuts}) content(
    Block block,
    double width, {
    List<PageLine>? lines,
  }) => switch (block) {
    ParagraphBlock(:final inlines) => _text(
      inlines,
      style.body,
      TextAlign.justify,
      width,
      lines,
    ),
    HeadingBlock(:final level, :final inlines) => _text(
      inlines,
      style.heading(level),
      TextAlign.start,
      width,
      lines,
    ),
    QuoteBlock(:final blocks) => _quote(blocks, width),
    ListBlock(:final ordered, :final items) => _list(ordered, items, width),
    ImageBlock(:final src) => _image(src, width),
  };

  ({double height, List<double> cuts}) _text(
    List<Inline> inlines,
    TextStyle textStyle,
    TextAlign align,
    double width,
    List<PageLine>? lines,
  ) {
    var effective = environment.base.merge(textStyle);
    if (environment.bold) {
      effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final painter = TextPainter(
      text: TextSpan(style: effective, children: [inlineSpan(inlines, style)]),
      textAlign: align,
      textDirection: environment.direction,
      textScaler: environment.scaler,
      strutStyle: const StrutStyle().inheritFromTextStyle(effective),
      textWidthBasis: environment.widthBasis,
      textHeightBehavior: environment.heightBehavior,
    )..layout(maxWidth: math.max(0, width - _caretMargin));
    try {
      final cuts = <double>[];
      var top = 0.0;
      for (final metrics in painter.computeLineMetrics()) {
        final bottom = top + metrics.height;
        if (lines != null) {
          final at = painter.getPositionForOffset(
            Offset(metrics.left + 1, (top + bottom) / 2),
          );
          final range = painter.getLineBoundary(at);
          lines.add(
            PageLine(
              top: top,
              bottom: bottom,
              start: range.start < 0 ? 0 : range.start,
              end: range.end < 0 ? 0 : range.end,
            ),
          );
        }
        cuts.add(bottom);
        top = bottom;
      }
      return (height: painter.height, cuts: cuts);
    } finally {
      painter.dispose();
    }
  }

  ({double height, List<double> cuts}) _quote(
    List<Block> blocks,
    double width,
  ) {
    final cuts = <double>[];
    var y = 0.0;
    for (final b in blocks) {
      final part = content(b, math.max(0, width - 12));
      y += 4;
      for (final c in part.cuts) {
        cuts.add(y + c);
      }
      y += part.height + 4;
      cuts.add(y);
    }
    return (height: y, cuts: cuts);
  }

  ({double height, List<double> cuts}) _list(
    bool ordered,
    List<List<Inline>> items,
    double width,
  ) {
    final marker = style.settings.fontSize * 2;
    final cuts = <double>[];
    var y = 0.0;
    for (var i = 0; i < items.length; i++) {
      final text = _text(
        items[i],
        style.body,
        TextAlign.justify,
        math.max(0, width - marker),
        null,
      );
      final row = math.max(
        text.height,
        _markerHeight(ordered ? '${i + 1}.' : '•', marker),
      );
      for (final c in text.cuts) {
        cuts.add(y + c);
      }
      y += row;
      cuts.add(y);
    }
    return (height: y, cuts: cuts);
  }

  /// Height of the number or bullet of a list item, a plain `Text` in a box
  /// [width] wide: a long number wraps.
  double _markerHeight(String marker, double width) {
    var effective = environment.base.merge(style.body);
    if (environment.bold) {
      effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final painter = TextPainter(
      text: TextSpan(text: marker, style: effective),
      textDirection: environment.direction,
      textScaler: environment.scaler,
      textWidthBasis: environment.widthBasis,
      textHeightBehavior: environment.heightBehavior,
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  ({double height, List<double> cuts}) _image(String src, double width) => (
    height: pagedImageSize(images[src], width, pageHeight, style).height,
    cuts: const [],
  );
}

/// What a page needs to draw an image at the size it was measured at.
@immutable
final class PagedImages {
  /// Creates the sizes for pages [pageHeight] high.
  const new({required this.natural, required this.pageHeight});

  /// The natural size of each image by `src`; `null` when unknown.
  final Map<String, Size?> natural;

  /// Height of a page.
  final double pageHeight;
}

/// The size an image of [natural] size is drawn at on a page [pageHeight]
/// high in a column [width] wide: the natural size scaled down to fit both.
/// An image of unknown size (`null`) gets the room of two lines for its
/// caption.
Size pagedImageSize(
  Size? natural,
  double width,
  double pageHeight,
  ReaderStyle style,
) {
  if (natural == null) {
    return Size(width, 2 * style.settings.fontSize * style.settings.lineHeight);
  }
  // A page shows no padding above and below the image.
  final maxHeight = math.max<double>(1, pageHeight);
  final scale = math.min<double>(
    1,
    math.min(width / natural.width, maxHeight / natural.height),
  );
  return natural * scale;
}
