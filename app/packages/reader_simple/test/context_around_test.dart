import 'package:core/domain_books.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_simple/src/context_around.dart';
import 'package:reader_simple/src/interactions.dart';

import 'fake_text_analyzer.dart';

/// Sentence [i] of three words: `S<i> one<i> two<i>.`
String _s(int i) => 'S$i one$i two$i.';

/// Sentences [from]..[to] (exclusive) joined into one paragraph.
String _para(int from, int to) =>
    [for (var i = from; i < to; i++) _s(i)].join(' ');

/// The selection of [word] in paragraph [paragraph] of [paragraphs].
String _around(
  List<String> paragraphs,
  int paragraph,
  String word, {
  String? to,
}) {
  final text = paragraphs[paragraph];
  final start = text.indexOf(word);
  expect(start, greaterThanOrEqualTo(0), reason: '"$word" in "$text"');
  final end = to == null ? start + word.length : text.indexOf(to) + to.length;
  return contextAround(FakeTextAnalyzer(), paragraphs, paragraph, start, end);
}

final RegExp _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

int _words(String text) => _word.allMatches(text).length;

void main() {
  group('contextAround', () {
    test('a short sentence in the middle of a paragraph grows by whole '
        'sentences to 10 words on each side', () {
      final paragraph = _para(0, 13);
      final context = _around([paragraph], 0, 'one6');

      // Four three-word sentences make 12 words: the first count >= 10.
      expect(context, _para(2, 11));
      final sentence = _s(6);
      final at = context.indexOf(sentence);
      final before = context.substring(0, at);
      final after = context.substring(at + sentence.length);
      expect(_words(before), 12);
      expect(_words(after), 12);
    });

    test('a sentence with ten words before it stops at exactly ten', () {
      // 'A b c d e f g h i j.' is ten words.
      const ten = 'A b c d e f g h i j.';
      const paragraph = 'Far away. $ten Go now. $ten Far away.';
      final context = _around([paragraph], 0, 'Go');
      expect(context, '$ten Go now. $ten');
    });

    test('a short paragraph (a line of dialogue) takes the neighbours', () {
      final paragraphs = [
        _para(0, 3),
        '— Where to?',
        '— Home, he said.',
        '— Why?',
        '— Because.',
        _para(3, 7),
        _para(7, 9),
      ];
      final context = _around(paragraphs, 3, 'Why');

      expect(
        context,
        [
          _para(1, 3),
          '— Where to?',
          '— Home, he said.',
          '— Why?',
          '— Because.',
          _para(3, 6),
        ].join('\n'),
      );
    });

    test('growth stops at the start and the end of the chapter', () {
      final paragraphs = ['Go now.', _para(0, 2), 'Last one here.'];

      expect(
        _around(paragraphs, 0, 'Go'),
        ['Go now.', _para(0, 2), 'Last one here.'].join('\n'),
      );
      expect(
        _around(paragraphs, 2, 'Last'),
        ['Go now.', _para(0, 2), 'Last one here.'].join('\n'),
      );
    });

    test('the passage is not longer than 1000 characters; a sentence that '
        'does not fit stops that side', () {
      // One-word sentences of 300 characters keep both sides growing.
      String long(String c) => '${c * 299}.';
      final paragraph = [
        long('a'),
        long('b'),
        'Go now.',
        long('c'),
        long('d'),
        'Short one.',
      ].join(' ');
      final context = _around([paragraph], 0, 'Go');

      // b (308), c (609), a (910); d would make 1211 and is left out, and
      // "Short one." after it is not taken either.
      expect(context, [long('a'), long('b'), 'Go now.', long('c')].join(' '));
      expect(context.length, lessThanOrEqualTo(contextMaxLength));
      expect(context, isNot(contains('Short one')));
    });

    test('the limit counts the paragraph separators', () {
      final paragraphs = ['x' * 500, 'Go now.', 'y' * 492];
      // 500 + 1 + 7 = 508; 508 + 1 + 492 = 1001 does not fit.
      expect(_around(paragraphs, 1, 'Go'), '${'x' * 500}\nGo now.');
    });

    test('a selection over several sentences keeps them all and grows '
        'around them', () {
      final paragraph = _para(0, 14);
      final context = _around([paragraph], 0, 'one6', to: 'one7');

      expect(context, _para(2, 12));
      expect(
        sentenceAround(
          FakeTextAnalyzer(),
          paragraph,
          paragraph.indexOf('one6'),
          paragraph.indexOf('one7') + 4,
        ),
        '${_s(6)} ${_s(7)}',
      );
    });

    test('without neighbours the context is the sentence', () {
      const text = ' Go now. ';
      expect(_around([text], 0, 'Go'), 'Go now.');
      expect(
        sentenceAround(FakeTextAnalyzer(), text, 1, 3),
        _around([text], 0, 'Go'),
      );
    });

    test('blank paragraphs are skipped', () {
      expect(_around(['  ', 'Go now.', ''], 1, 'Go'), 'Go now.');
    });
  });

  group('selectionTexts', () {
    test('gives the sentence and the passage over the text widgets', () {
      final document = ContentDocument([
        const HeadingBlock(level: 1, inlines: [TextInline('Title')]),
        ParagraphBlock([TextInline(_s(0))]),
        const ImageBlock(src: 'i.png', alt: 'An image alt'),
        QuoteBlock([
          ParagraphBlock([TextInline(_s(1))]),
          const ParagraphBlock([TextInline('Go now.')]),
        ]),
        ListBlock(
          ordered: false,
          items: [
            [TextInline(_s(2))],
          ],
        ),
      ]);
      final targets = textTargets(document);
      expect(
        [for (final t in targets) (t.block, t.base, t.text)],
        [
          (0, 0, 'Title'),
          (1, 0, _s(0)),
          (3, 0, _s(1)),
          (3, _s(1).length + 1, 'Go now.'),
          (4, 0, _s(2)),
        ],
      );

      final go = targets[3];
      final texts = selectionTexts(FakeTextAnalyzer(), document, go, 0, 2);
      expect(texts.sentence, 'Go now.');
      expect(
        texts.context,
        ['Title', _s(0), _s(1), 'Go now.', _s(2)].join('\n'),
      );
    });

    test('a target outside the document uses only its own text', () {
      const target = TextTarget(block: 9, base: 0, text: 'A b. Go now. C d.');
      final texts = selectionTexts(FakeTextAnalyzer(), null, target, 5, 7);
      expect(texts.sentence, 'Go now.');
      expect(texts.context, 'A b. Go now. C d.');
    });
  });
}
