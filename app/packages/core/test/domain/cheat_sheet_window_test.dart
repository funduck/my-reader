import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

Locator _at(int chapter, double progression, {String book = 'b1'}) => Locator(
  book: BookId(book),
  chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
  progression: progression,
);

CheatSheetSnapshot _snapshot({
  Locator? from,
  Locator? to,
  List<String> lemmas = const ['spice', 'gave up'],
}) => CheatSheetSnapshot(
  book: const BookId('b1'),
  shownAt: DateTime.utc(2024),
  lemmas: lemmas,
  from: from,
  to: to,
);

void main() {
  group('inCheatSheetWindow', () {
    final snapshot = _snapshot(from: _at(1, 0.2), to: _at(2, 0.5));

    test('no snapshot: outside', () {
      expect(inCheatSheetWindow(null, 'spice', _at(1, 0.5)), isFalse);
    });

    test('the word is not in the lemmas: outside', () {
      expect(inCheatSheetWindow(snapshot, 'salt', _at(1, 0.5)), isFalse);
    });

    test('the word is compared in lower case, phrases too', () {
      expect(inCheatSheetWindow(snapshot, 'Spice', _at(1, 0.5)), isTrue);
      expect(inCheatSheetWindow(snapshot, 'GAVE UP', _at(1, 0.5)), isTrue);
      final upper = _snapshot(lemmas: const ['Spice']);
      expect(inCheatSheetWindow(upper, 'spice', _at(1, 0.5)), isTrue);
    });

    test('before from: outside', () {
      expect(inCheatSheetWindow(snapshot, 'spice', _at(1, 0.19)), isFalse);
      expect(inCheatSheetWindow(snapshot, 'spice', _at(0, 0.9)), isFalse);
    });

    test('inside, ends included', () {
      expect(inCheatSheetWindow(snapshot, 'spice', _at(1, 0.2)), isTrue);
      expect(inCheatSheetWindow(snapshot, 'spice', _at(1, 0.9)), isTrue);
      expect(inCheatSheetWindow(snapshot, 'spice', _at(2, 0.5)), isTrue);
    });

    test('after to: outside', () {
      expect(inCheatSheetWindow(snapshot, 'spice', _at(2, 0.51)), isFalse);
      expect(inCheatSheetWindow(snapshot, 'spice', _at(3, 0)), isFalse);
    });

    test('a snapshot without from and to covers the whole book', () {
      final whole = _snapshot();
      expect(inCheatSheetWindow(whole, 'spice', _at(0, 0)), isTrue);
      expect(inCheatSheetWindow(whole, 'spice', _at(9, 1)), isTrue);
    });

    test('a snapshot without to covers everything from from', () {
      final open = _snapshot(from: _at(1, 0.2));
      expect(inCheatSheetWindow(open, 'spice', _at(1, 0.1)), isFalse);
      expect(inCheatSheetWindow(open, 'spice', _at(9, 1)), isTrue);
    });

    test('no place: outside', () {
      expect(inCheatSheetWindow(snapshot, 'spice', null), isFalse);
      expect(inCheatSheetWindow(_snapshot(), 'spice', null), isFalse);
    });

    test('a place in another book: outside', () {
      final other = _at(1, 0.5, book: 'b2');
      expect(inCheatSheetWindow(snapshot, 'spice', other), isFalse);
    });
  });
}
