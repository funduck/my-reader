import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

Locator _at(int chapter, double progression, {String book = 'b1'}) => Locator(
  book: BookId(book),
  chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
  progression: progression,
);

CheatSheetSnapshot _snapshot({Locator? to, DateTime? quizAt}) =>
    CheatSheetSnapshot(
      book: const BookId('b1'),
      shownAt: DateTime.utc(2024),
      lemmas: const ['spice'],
      from: _at(1, 0.1),
      to: to,
      quizAt: quizAt,
    );

void main() {
  group('shouldOfferQuiz', () {
    final snapshot = _snapshot(to: _at(2, 0.5));

    test('no snapshot: no', () {
      expect(shouldOfferQuiz(null, _at(5, 0)), isFalse);
    });

    test('a snapshot without the end of the piece: no', () {
      expect(shouldOfferQuiz(_snapshot(), _at(5, 0)), isFalse);
    });

    test('the reader is before the end: no', () {
      expect(shouldOfferQuiz(snapshot, _at(1, 0.9)), isFalse);
      expect(shouldOfferQuiz(snapshot, _at(2, 0.49)), isFalse);
      expect(shouldOfferQuiz(snapshot, _at(0, 0)), isFalse);
    });

    test('the reader is on the end: yes', () {
      expect(shouldOfferQuiz(snapshot, _at(2, 0.5)), isTrue);
    });

    test('the reader is past the end: yes', () {
      expect(shouldOfferQuiz(snapshot, _at(2, 0.51)), isTrue);
      expect(shouldOfferQuiz(snapshot, _at(3, 0)), isTrue);
    });

    test('the quiz was passed or dismissed: no, wherever the reader is', () {
      final done = _snapshot(to: _at(2, 0.5), quizAt: DateTime.utc(2024, 2));
      expect(shouldOfferQuiz(done, _at(2, 0.5)), isFalse);
      expect(shouldOfferQuiz(done, _at(9, 0)), isFalse);
    });

    test('a position in another book: no', () {
      expect(shouldOfferQuiz(snapshot, _at(9, 0, book: 'b2')), isFalse);
    });

    test('the quote and the chapter href do not count', () {
      const other = Locator(
        book: BookId('b1'),
        chapter: ChapterRef(href: 'other.xhtml', index: 2),
        progression: 0.5,
        quote: TextQuote(exact: 'x'),
      );
      expect(shouldOfferQuiz(snapshot, other), isTrue);
    });
  });
}
