import 'package:core/domain_books.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

import 'highlights.dart';
import 'reader_style.dart';

/// Builds the span for [inlines]: italic, bold and link runs nest.
///
/// [highlights] are ranges in the text of [inlines]; where they overlap, the
/// kind declared first wins. Only the underline of a kind is drawn here, as
/// text style: the backgrounds are plates behind the text (`HighlightPlates`).
TextSpan inlineSpan(
  List<Inline> inlines,
  ReaderStyle style, {
  List<BlockHighlight> highlights = const [],
}) {
  final builder = _SpanBuilder(style, highlights);
  return TextSpan(children: [for (final i in inlines) builder.span(i)]);
}

class _SpanBuilder {
  new(this.style, this.highlights);

  final ReaderStyle style;
  final List<BlockHighlight> highlights;

  /// Offset in the text of the inlines of the next character.
  int _at = 0;

  InlineSpan span(Inline inline) => switch (inline) {
    TextInline(:final text) => _text(text),
    ItalicInline(:final children) => TextSpan(
      style: const TextStyle(fontStyle: FontStyle.italic),
      children: [for (final c in children) span(c)],
    ),
    BoldInline(:final children) => TextSpan(
      style: const TextStyle(fontWeight: FontWeight.bold),
      children: [for (final c in children) span(c)],
    ),
    LinkInline(:final children) => TextSpan(
      style: TextStyle(
        color: style.link,
        decoration: TextDecoration.underline,
        decorationColor: style.link,
      ),
      children: [for (final c in children) span(c)],
    ),
  };

  InlineSpan _text(String text) {
    final from = _at;
    final to = from + text.length;
    _at = to;
    final cuts = <int>{0, text.length};
    var touched = false;
    for (final (:start, :end, :kind) in highlights) {
      if (end <= from || start >= to) continue;
      // Backgrounds are plates and need no cut; but where an underline is
      // drawn, the kind that wins must be found for every piece.
      if (style.highlightOf(kind).underline != null) touched = true;
      cuts
        ..add((start - from).clamp(0, text.length))
        ..add((end - from).clamp(0, text.length));
    }
    if (!touched) return TextSpan(text: text);
    final sorted = cuts.toList()..sort();
    return TextSpan(
      children: [
        for (var i = 0; i + 1 < sorted.length; i++)
          TextSpan(
            text: text.substring(sorted[i], sorted[i + 1]),
            style: _styleOf(from + sorted[i], from + sorted[i + 1]),
          ),
      ],
    );
  }

  /// The style of the kind that has priority over the text `[start, end)`,
  /// or `null` when nothing marks it.
  TextStyle? _styleOf(int start, int end) {
    HighlightKind? best;
    for (final h in highlights) {
      if (h.start <= start && end <= h.end) {
        if (best == null || h.kind.index < best.index) best = h.kind;
      }
    }
    return best == null ? null : style.highlightOf(best).textStyle;
  }
}
