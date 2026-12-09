import 'package:core/domain_books.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

import 'highlights.dart';
import 'image_view.dart';
import 'interactions.dart';
import 'interactive_text.dart';
import 'mark_badges.dart';
import 'pagination.dart';
import 'position.dart';
import 'reader_style.dart';

/// One block of a chapter. A block is one list item of the reader, so the
/// reader's position is "block index plus character offset in the block".
class BlockView extends StatelessWidget {
  /// Creates the view of [block], which has index [index] in its chapter;
  /// [loadResource] feeds [ImageBlock]s, taps and selections go to
  /// [interactions], [highlights] are the ranges of the block text to mark.
  const new({
    required this.block,
    required this.index,
    required this.style,
    required this.loadResource,
    required this.interactions,
    this.highlights = const [],
    this.marks = const [],
    this.onMarkTap,
    this.pulse,
    this.pagedImages,
    super.key,
  });

  /// The block to draw.
  final Block block;

  /// Index of [block] in `ContentDocument.blocks`.
  final int index;

  /// Colours and sizes.
  final ReaderStyle style;

  /// Source of image bytes.
  final ResourceLoader loadResource;

  /// Receiver of taps and selections.
  final TextInteractions interactions;

  /// Ranges of `blockText(block)` drawn in the style of their kind.
  final List<BlockHighlight> highlights;

  /// The opacity of the `recent` plates (T-124); `null` — full.
  final Animation<double>? pulse;

  /// Marks drawn in the margin next to the block (T-133).
  final List<ReaderMark> marks;

  /// Called when one of [marks] is tapped.
  final MarkTapCallback? onMarkTap;

  /// On a page: images get the fixed size they were measured at (B-016);
  /// `null` when scrolling.
  final PagedImages? pagedImages;

  @override
  Widget build(BuildContext context) => MarkBadges(
    marks: marks,
    style: style,
    onTap: onMarkTap,
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: style.settings.horizontalPadding,
        vertical: ReaderStyle.blockPadding,
      ),
      child: _content(block, 0),
    ),
  );

  /// The widget of [block]; [base] is the offset of its text in the text of
  /// the whole block (non-zero for the parts of a quote).
  Widget _content(Block block, int base) => switch (block) {
    ParagraphBlock(:final inlines) => _text(inlines, style.body, base),
    HeadingBlock(:final level, :final inlines) => _text(
      inlines,
      style.heading(level),
      base,
      align: TextAlign.start,
    ),
    QuoteBlock(:final blocks) => DecoratedBox(
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: style.muted, width: 3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _quoteParts(blocks, base),
        ),
      ),
    ),
    ListBlock(:final ordered, :final items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _listItems(ordered, items, base),
    ),
    ImageBlock(:final src, :final alt) => _image(src, alt),
  };

  Widget _image(String src, String? alt) {
    final image = ImageView(
      src: src,
      alt: alt,
      style: style,
      loadResource: loadResource,
    );
    final paged = pagedImages;
    if (paged == null) return image;
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox.fromSize(
          size: pagedImageSize(
            paged.natural[src],
            constraints.maxWidth,
            paged.pageHeight,
            style,
          ),
          child: ClipRect(child: image),
        ),
      ),
    );
  }

  List<Widget> _quoteParts(List<Block> blocks, int base) {
    final parts = <Widget>[];
    var at = base;
    for (final b in blocks) {
      parts.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: _content(b, at),
        ),
      );
      at += blockText(b).length + 1;
    }
    return parts;
  }

  List<Widget> _listItems(bool ordered, List<List<Inline>> items, int base) {
    final rows = <Widget>[];
    var at = base;
    for (var i = 0; i < items.length; i++) {
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: style.settings.fontSize * 2,
              child: Text(
                ordered ? '${i + 1}.' : '•',
                style: style.body.copyWith(color: style.muted),
              ),
            ),
            Expanded(child: _text(items[i], style.body, at)),
          ],
        ),
      );
      at += inlinesText(items[i]).length + 1;
    }
    return rows;
  }

  /// Body text is justified (B-014, item 5); headings pass
  /// [TextAlign.start].
  Widget _text(
    List<Inline> inlines,
    TextStyle textStyle,
    int base, {
    TextAlign align = TextAlign.justify,
  }) {
    final text = inlinesText(inlines);
    final local = [
      for (final h in highlights)
        if (h.end > base && h.start < base + text.length)
          (start: h.start - base, end: h.end - base, kind: h.kind),
    ];
    return InteractiveText(
      target: TextTarget(block: index, base: base, text: text),
      inlines: inlines,
      readerStyle: style,
      highlights: local,
      pulse: pulse,
      style: textStyle,
      align: align,
      interactions: interactions,
    );
  }
}
