import 'package:core/domain_books.dart';
import 'package:core/ports.dart';

import 'interactions.dart';
import 'position.dart';

/// Words wanted on each side of the selection's sentence (T-167).
const int contextMinWords = 10;

/// Longest passage [contextAround] builds, in UTF-16 code units (T-167).
const int contextMaxLength = 1000;

final RegExp _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

typedef _Range = ({int start, int end});

/// The text widgets of [document] in reading order, as the reader draws
/// them: paragraphs, headings, each part of a quote and each list item.
/// Images are not text and are left out.
List<TextTarget> textTargets(ContentDocument document) {
  final targets = <TextTarget>[];
  void add(int index, Block block, int base) {
    switch (block) {
      case ParagraphBlock(:final inlines) || HeadingBlock(:final inlines):
        targets.add(
          TextTarget(block: index, base: base, text: inlinesText(inlines)),
        );
      case QuoteBlock(:final blocks):
        var at = base;
        for (final b in blocks) {
          add(index, b, at);
          at += blockText(b).length + 1;
        }
      case ListBlock(:final items):
        var at = base;
        for (final item in items) {
          final text = inlinesText(item);
          targets.add(TextTarget(block: index, base: at, text: text));
          at += text.length + 1;
        }
      case ImageBlock():
        break;
    }
  }

  for (var i = 0; i < document.blocks.length; i++) {
    add(i, document.blocks[i], 0);
  }
  return targets;
}

/// The sentence and the passage around `target.text.substring(start, end)`
/// in the chapter [document] (T-167): `sentence` is what `sentenceAround`
/// gives, `context` what [contextAround] gives. Without the document, or when
/// [target] is not one of its text widgets, only [target] is used.
({String sentence, String context}) selectionTexts(
  TextAnalyzer analyzer,
  ContentDocument? document,
  TextTarget target,
  int start,
  int end,
) {
  final targets = document == null
      ? const <TextTarget>[]
      : textTargets(document);
  final index = targets.indexWhere(
    (t) => t.block == target.block && t.base == target.base,
  );
  if (index < 0) return _around(analyzer, [target.text], 0, start, end);
  return _around(
    analyzer,
    [for (final t in targets) t.text],
    index,
    start,
    end,
  );
}

/// The passage of the chapter around the selection
/// `paragraphs[paragraph].substring(start, end)`.
///
/// [paragraphs] are the texts of the chapter's text widgets in order. The
/// passage starts as the sentences that hold the selection, exactly as
/// `sentenceAround` gives them. Then whole sentences are added before and
/// after it, one per side in turn, until each side has at least [minWords]
/// words (a word is a run of letters or digits). When a paragraph runs out
/// the neighbouring paragraphs are taken; the chapter is the limit. A
/// sentence that would make the passage longer than [maxLength] is not
/// added and that side stops growing. Paragraphs are joined by `\n`.
String contextAround(
  TextAnalyzer analyzer,
  List<String> paragraphs,
  int paragraph,
  int start,
  int end, {
  int minWords = contextMinWords,
  int maxLength = contextMaxLength,
}) => _around(
  analyzer,
  paragraphs,
  paragraph,
  start,
  end,
  minWords: minWords,
  maxLength: maxLength,
).context;

({String sentence, String context}) _around(
  TextAnalyzer analyzer,
  List<String> paragraphs,
  int paragraph,
  int start,
  int end, {
  int minWords = contextMinWords,
  int maxLength = contextMaxLength,
}) {
  final passage = _Passage(analyzer, paragraphs, paragraph, start, end);
  final sides = [passage.before().iterator, passage.after().iterator];
  final words = [0, 0];
  final open = [true, true];
  var grew = true;
  while (grew) {
    grew = false;
    for (var i = 0; i < sides.length; i++) {
      if (!open[i] || words[i] >= minWords) continue;
      final added = sides[i].moveNext()
          ? passage.add(sides[i].current, maxLength)
          : null;
      if (added == null) {
        open[i] = false;
      } else {
        words[i] += added;
        grew = true;
      }
    }
  }
  return (sentence: passage.sentence, context: passage.text);
}

/// The passage being built: a range of text in each paragraph it covers.
class _Passage {
  new(this._analyzer, this._paragraphs, this._paragraph, int start, int end) {
    final text = _paragraphs[_paragraph];
    _core = _coreRange(_piecesOf(_paragraph), text, start, end);
    _ranges[_paragraph] = _core;
    _length = _core.end - _core.start;
  }

  final TextAnalyzer _analyzer;
  final List<String> _paragraphs;
  final int _paragraph;
  final Map<int, List<_Range>> _pieces = {};
  final Map<int, _Range> _ranges = {};
  late final _Range _core;
  late int _length;

  List<_Range> _piecesOf(int p) =>
      _pieces[p] ??= _sentencePieces(_analyzer, _paragraphs[p]);

  /// The sentences that hold the selection.
  String get sentence =>
      _paragraphs[_paragraph].substring(_core.start, _core.end);

  /// The passage: the ranges in paragraph order, joined by `\n`.
  String get text {
    final order = _ranges.keys.toList()..sort();
    return [
      for (final p in order)
        _paragraphs[p].substring(_ranges[p]!.start, _ranges[p]!.end),
    ].join('\n');
  }

  /// Sentences before the core, nearest first; paragraphs are split lazily.
  Iterable<(int, _Range)> before() sync* {
    for (var p = _paragraph; p >= 0; p--) {
      final all = p == _paragraph
          ? _piecesOf(p).where((s) => s.end <= _core.start).toList()
          : _piecesOf(p);
      for (final s in all.reversed) {
        yield (p, s);
      }
    }
  }

  /// Sentences after the core, nearest first.
  Iterable<(int, _Range)> after() sync* {
    for (var p = _paragraph; p < _paragraphs.length; p++) {
      final all = p == _paragraph
          ? _piecesOf(p).where((s) => s.start >= _core.end)
          : _piecesOf(p);
      for (final s in all) {
        yield (p, s);
      }
    }
  }

  /// Adds the sentence [next]; the number of its words, or `null` when the
  /// passage would get longer than [maxLength].
  int? add((int, _Range) next, int maxLength) {
    final (p, s) = next;
    final old = _ranges[p];
    final grown = old == null
        ? s
        : (
            start: s.start < old.start ? s.start : old.start,
            end: s.end > old.end ? s.end : old.end,
          );
    final total =
        _length -
        (old == null ? -1 : old.end - old.start) +
        (grown.end - grown.start);
    if (total > maxLength) return null;
    _ranges[p] = grown;
    _length = total;
    return _word.allMatches(_paragraphs[p].substring(s.start, s.end)).length;
  }
}

/// The sentences of [text] as trimmed ranges; the whole trimmed text when
/// the analyzer finds none.
List<_Range> _sentencePieces(TextAnalyzer analyzer, String text) {
  final result = <_Range>[];
  for (final s in analyzer.sentences(text)) {
    final range = _trim(text, s.start, s.end);
    if (range != null) result.add(range);
  }
  if (result.isEmpty) {
    final whole = _trim(text, 0, text.length);
    if (whole != null) result.add(whole);
  }
  return result;
}

/// The range of `sentenceAround` for the selection `start..end`: from the
/// sentence with [start] to the one with the last character, or the whole
/// text when no sentence holds [start].
_Range _coreRange(List<_Range> sentences, String text, int start, int end) {
  _Range? first;
  _Range? last;
  final tail = end > start ? end - 1 : start;
  for (final s in sentences) {
    if (s.start <= start && start < s.end) first ??= s;
    if (s.start <= tail && tail < s.end) last = s;
  }
  final whole = _trim(text, 0, text.length) ?? (start: 0, end: 0);
  if (first == null) return whole;
  final to = (last ?? first).end;
  return (start: first.start, end: to < first.start ? first.start : to);
}

_Range? _trim(String text, int start, int end) {
  var lo = start.clamp(0, text.length);
  var hi = end.clamp(lo, text.length);
  while (lo < hi && text[lo].trim().isEmpty) {
    lo++;
  }
  while (hi > lo && text[hi - 1].trim().isEmpty) {
    hi--;
  }
  return lo < hi ? (start: lo, end: hi) : null;
}
