import 'dart:convert';

import 'package:core/domain_books.dart';
import 'package:test/test.dart';

Locator _full() => const Locator(
  book: BookId('b1'),
  chapter: ChapterRef(href: 'ch1.xhtml#a', index: 3),
  progression: 0.25,
  quote: TextQuote(exact: 'word', prefix: 'a ', suffix: ' b'),
  engineHint: 'offset:42',
);

void main() {
  group('Locator', () {
    test('equal values are equal and share hashCode', () {
      expect(_full(), _full());
      expect(_full().hashCode, _full().hashCode);
    });

    test('each field takes part in equality', () {
      final base = _full();
      expect(base.copyWith(book: const BookId('b2')), isNot(base));
      expect(
        base.copyWith(chapter: const ChapterRef(href: 'x', index: 3)),
        isNot(base),
      );
      expect(base.copyWith(progression: 0.5), isNot(base));
      expect(
        base.copyWith(quote: const TextQuote(exact: 'other')),
        isNot(base),
      );
      expect(base.copyWith(engineHint: 'x'), isNot(base));
    });

    test('copyWith without arguments gives an equal copy', () {
      expect(_full().copyWith(), _full());
    });

    test('JSON round trip keeps all fields', () {
      final restored = Locator.fromJson(_full().toJson());
      expect(restored, _full());
      expect(restored.hashCode, _full().hashCode);
    });

    test('JSON round trip through a string keeps all fields', () {
      final text = jsonEncode(_full().toJson());
      final decoded = jsonDecode(text) as Map<String, Object?>;
      expect(Locator.fromJson(decoded), _full());
    });

    test('JSON round trip without optional fields', () {
      const bare = Locator(
        book: BookId('b1'),
        chapter: ChapterRef(href: 'c.xhtml', index: 0),
        progression: 0,
      );
      final json = bare.toJson();
      expect(json.containsKey('quote'), isFalse);
      expect(json.containsKey('engineHint'), isFalse);
      expect(Locator.fromJson(json), bare);
    });

    test('integer progression in JSON is read as double', () {
      final json = _full().toJson()..['progression'] = 1;
      expect(Locator.fromJson(json).progression, 1.0);
    });

    test('progression outside 0..1 is rejected', () {
      expect(
        () => Locator(
          book: const BookId('b'),
          chapter: const ChapterRef(href: 'c', index: 0),
          progression: 1.5,
        ),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('Locator position order', () {
    Locator at(int chapter, double progression, {String? href}) => Locator(
      book: const BookId('b1'),
      chapter: ChapterRef(href: href ?? 'c$chapter.xhtml', index: chapter),
      progression: progression,
    );

    test('the chapter decides first, then the progression', () {
      expect(at(1, 0.9).comparePosition(at(2, 0.1)), isNegative);
      expect(at(2, 0.1).comparePosition(at(1, 0.9)), isPositive);
      expect(at(2, 0.2).comparePosition(at(2, 0.7)), isNegative);
      expect(at(2, 0.7).comparePosition(at(2, 0.2)), isPositive);
      expect(at(0, 0).comparePosition(at(0, 0)), isZero);
    });

    test('quote, engine hint and href do not count', () {
      final a = _full();
      final b = a.copyWith(
        quote: const TextQuote(exact: 'other'),
        engineHint: 'offset:1',
        chapter: const ChapterRef(href: 'moved.xhtml', index: 3),
      );
      expect(a.comparePosition(b), isZero);
      expect(a.isBefore(b), isFalse);
    });

    test('isBefore is strict', () {
      expect(at(1, 0.5).isBefore(at(1, 0.6)), isTrue);
      expect(at(1, 0.5).isBefore(at(1, 0.5)), isFalse);
      expect(at(2, 0).isBefore(at(1, 1)), isFalse);
      expect(at(1, 1).isBefore(at(2, 0)), isTrue);
    });
  });

  group('TextQuote JSON', () {
    test('round trip', () {
      const q = TextQuote(exact: 'e', prefix: 'p', suffix: 's');
      expect(TextQuote.fromJson(q.toJson()), q);
    });

    test('missing prefix and suffix read as empty', () {
      expect(
        TextQuote.fromJson(const {'exact': 'e'}),
        const TextQuote(exact: 'e'),
      );
    });
  });

  group('ChapterRef', () {
    test('equality, copyWith and JSON', () {
      const c = ChapterRef(href: 'a', index: 1);
      expect(c, const ChapterRef(href: 'a', index: 1));
      expect(c.copyWith(index: 2), isNot(c));
      expect(ChapterRef.fromJson(c.toJson()), c);
    });
  });
}
