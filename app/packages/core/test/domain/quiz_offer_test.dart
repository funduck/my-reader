import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

Locator _at(int chapter, double progression, {String book = 'b1'}) => Locator(
  book: BookId(book),
  chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
  progression: progression,
);

CheatSheetSnapshot _snapshot({
  Locator? to,
  DateTime? quizAt,
  List<String> lemmas = const ['spice'],
  List<CheatSheetItem> items = const [],
}) => CheatSheetSnapshot(
  book: const BookId('b1'),
  shownAt: DateTime.utc(2024),
  lemmas: lemmas,
  items: items,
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

  group('shouldAskQuizBeforeNewSheet', () {
    final snapshot = _snapshot(to: _at(2, 0.5));

    test('no snapshot: no', () {
      expect(shouldAskQuizBeforeNewSheet(null, _at(5, 0)), isFalse);
    });

    test('an empty snapshot: no', () {
      final empty = _snapshot(to: _at(2, 0.5), lemmas: const []);
      expect(shouldAskQuizBeforeNewSheet(empty, _at(5, 0)), isFalse);
    });

    test('the quiz was passed or dismissed: no', () {
      final done = _snapshot(to: _at(2, 0.5), quizAt: DateTime.utc(2024, 2));
      expect(shouldAskQuizBeforeNewSheet(done, _at(5, 0)), isFalse);
    });

    test('before the end the saved sheet opens: no', () {
      expect(shouldAskQuizBeforeNewSheet(snapshot, _at(1, 0.9)), isFalse);
      expect(shouldAskQuizBeforeNewSheet(snapshot, _at(2, 0.49)), isFalse);
    });

    test('on the end or after it a new sheet is built: yes', () {
      expect(shouldAskQuizBeforeNewSheet(snapshot, _at(2, 0.5)), isTrue);
      expect(shouldAskQuizBeforeNewSheet(snapshot, _at(3, 0)), isTrue);
    });

    test('a snapshot without the end builds a new sheet: yes', () {
      expect(shouldAskQuizBeforeNewSheet(_snapshot(), _at(0, 0)), isTrue);
    });

    test('words as items count the same as lemmas', () {
      final withItems = _snapshot(
        to: _at(2, 0.5),
        lemmas: const [],
        items: const [
          CheatSheetItem(text: 'spice', kind: CheatSheetItemKind.word),
        ],
      );
      expect(shouldAskQuizBeforeNewSheet(withItems, _at(3, 0)), isTrue);
    });
  });

  group('hasUntakenQuiz', () {
    test('words and no quizAt: yes', () {
      expect(hasUntakenQuiz(_snapshot(to: _at(2, 0.5))), isTrue);
    });

    test('no snapshot, no words or quizAt set: no', () {
      expect(hasUntakenQuiz(null), isFalse);
      expect(hasUntakenQuiz(_snapshot(lemmas: const [])), isFalse);
      expect(hasUntakenQuiz(_snapshot(quizAt: DateTime.utc(2024, 2))), isFalse);
    });
  });

  group('nextCheatSheetBound (T-151)', () {
    const book = BookId('b1');
    final passed = _snapshot(to: _at(2, 0.5), quizAt: DateTime.utc(2025));

    test('from the end of a passed sheet or after it: its end', () {
      expect(nextCheatSheetBound(passed, book, _at(2, 0.5)), _at(2, 0.5));
      expect(nextCheatSheetBound(passed, book, _at(3, 0)), _at(2, 0.5));
    });

    test('from inside the passed sheet: no bound', () {
      expect(nextCheatSheetBound(passed, book, _at(2, 0.3)), isNull);
    });

    test('no quiz yet, no end, no snapshot, another book: no bound', () {
      final from = _at(3, 0);
      expect(
        nextCheatSheetBound(_snapshot(to: _at(2, 0.5)), book, from),
        isNull,
      );
      expect(
        nextCheatSheetBound(_snapshot(quizAt: DateTime.utc(2025)), book, from),
        isNull,
      );
      expect(nextCheatSheetBound(null, book, from), isNull);
      expect(nextCheatSheetBound(passed, const BookId('b2'), from), isNull);
    });
  });

  group('nextCheatSheetFrom (T-151)', () {
    const book = BookId('b1');
    final passed = _snapshot(to: _at(2, 0.5), quizAt: DateTime.utc(2025));

    test('before the end of a passed sheet: its end', () {
      expect(nextCheatSheetFrom(passed, book, _at(2, 0.3)), _at(2, 0.5));
      expect(nextCheatSheetFrom(passed, book, _at(1, 0.9)), _at(2, 0.5));
    });

    test('at or after the end, or no passed sheet: the position', () {
      expect(nextCheatSheetFrom(passed, book, _at(2, 0.5)), _at(2, 0.5));
      expect(nextCheatSheetFrom(passed, book, _at(3, 0)), _at(3, 0));
      expect(
        nextCheatSheetFrom(_snapshot(to: _at(2, 0.5)), book, _at(2, 0.3)),
        _at(2, 0.3),
      );
      expect(nextCheatSheetFrom(null, book, _at(2, 0.3)), _at(2, 0.3));
    });
  });
}
