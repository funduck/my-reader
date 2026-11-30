import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

Locator _at(int chapter, double progression) => Locator(
  book: const BookId('b1'),
  chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
  progression: progression,
);

CheatSheetSnapshot _snapshot({Locator? to}) => CheatSheetSnapshot(
  book: const BookId('b1'),
  shownAt: DateTime.utc(2024),
  lemmas: const ['spice'],
  from: to == null ? null : _at(1, 0.2),
  to: to,
);

void main() {
  group('savedCheatSheetFor', () {
    test('no snapshot: build a new one', () {
      expect(savedCheatSheetFor(null, _at(1, 0.3)), isNull);
    });

    test('a snapshot saved before T-132 (no end): build a new one', () {
      expect(savedCheatSheetFor(_snapshot(), _at(1, 0.3)), isNull);
    });

    test('the reader is before the end of the piece: the saved one', () {
      final s = _snapshot(to: _at(1, 0.6));
      expect(savedCheatSheetFor(s, _at(1, 0.3)), same(s));
      // Before the piece even began, or in an earlier chapter.
      expect(savedCheatSheetFor(s, _at(1, 0.1)), same(s));
      expect(savedCheatSheetFor(s, _at(0, 0.99)), same(s));
    });

    test('the reader is at the end of the piece: build a new one', () {
      final s = _snapshot(to: _at(1, 0.6));
      expect(savedCheatSheetFor(s, _at(1, 0.6)), isNull);
    });

    test('the reader is past the end of the piece: build a new one', () {
      final s = _snapshot(to: _at(1, 0.6));
      expect(savedCheatSheetFor(s, _at(1, 0.61)), isNull);
      expect(savedCheatSheetFor(s, _at(2, 0)), isNull);
    });

    test('the end in a later chapter counts by the chapter first', () {
      final s = _snapshot(to: _at(3, 0.1));
      expect(savedCheatSheetFor(s, _at(2, 0.95)), same(s));
      expect(savedCheatSheetFor(s, _at(3, 0.2)), isNull);
    });

    test('an unknown position: build a new one', () {
      expect(savedCheatSheetFor(_snapshot(to: _at(1, 0.6)), null), isNull);
    });
  });
}
