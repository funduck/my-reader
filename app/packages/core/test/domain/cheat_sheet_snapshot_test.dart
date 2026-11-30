import 'dart:convert';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

CheatSheetSnapshot _snapshot({
  String book = 'b1',
  List<String> lemmas = const ['spice', 'flow'],
  Locator? from,
  Locator? to,
  List<CheatSheetItem> items = const [],
  DateTime? quizAt,
}) => CheatSheetSnapshot(
  book: BookId(book),
  shownAt: DateTime.utc(2024, 5, 6, 7, 8, 9, 10, 11),
  lemmas: lemmas,
  from: from,
  to: to,
  items: items,
  quizAt: quizAt,
);

Locator _at(int chapter, double progression) => Locator(
  book: const BookId('b1'),
  chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
  progression: progression,
  quote: const TextQuote(exact: 'spice', prefix: 'the ', suffix: ' must'),
);

const _items = [
  CheatSheetItem(
    text: 'spice',
    kind: CheatSheetItemKind.word,
    level: CefrLevel.c1,
    example: 'The spice must flow.',
    zipf: 3.4,
    lookupCount: 2,
  ),
  CheatSheetItem(
    text: 'give up',
    kind: CheatSheetItemKind.expression,
    level: CefrLevel.b2,
    translation: 'сдаться',
  ),
  CheatSheetItem(
    text: 'Arrakis',
    kind: CheatSheetItemKind.word,
    isProperName: true,
  ),
];

CheatSheetSnapshot _roundTrip(Map<String, Object?> json) =>
    CheatSheetSnapshot.fromJson(
      jsonDecode(jsonEncode(json)) as Map<String, Object?>,
    );

void main() {
  group('CheatSheetSnapshot', () {
    test('JSON round-trips, the time stays UTC', () {
      final s = _snapshot();
      final back = _roundTrip(s.toJson());
      expect(back, s);
      expect(back.shownAt.isUtc, isTrue);
      expect(back.lemmas, ['spice', 'flow']);
    });

    test('an empty list round-trips', () {
      final s = _snapshot(lemmas: const []);
      expect(_roundTrip(s.toJson()), s);
    });

    test('the piece and the whole rows round-trip', () {
      final s = _snapshot(from: _at(1, 0.1), to: _at(2, 0.5), items: _items);
      final back = _roundTrip(s.toJson());
      expect(back, s);
      expect(back.from, _at(1, 0.1));
      expect(back.to, _at(2, 0.5));
      expect(back.items, _items);
    });

    test('a snapshot of the old format has no piece and no rows', () {
      // As written before T-132: no from, to or items.
      final old = <String, Object?>{
        'book': 'b1',
        'shownAt': DateTime.utc(2024).microsecondsSinceEpoch,
        'lemmas': ['spice', 'flow'],
      };
      final back = CheatSheetSnapshot.fromJson(old);
      expect(back.from, isNull);
      expect(back.to, isNull);
      expect(back.items, isEmpty);
      expect(back.lemmas, ['spice', 'flow']);
    });

    test('quizAt round-trips in UTC and is left out while null', () {
      final at = DateTime.utc(2024, 6, 7, 8, 9, 10, 11, 12);
      final s = _snapshot(quizAt: at);
      final back = _roundTrip(s.toJson());
      expect(back, s);
      expect(back.quizAt, at);
      expect(back.quizAt!.isUtc, isTrue);
      expect(_snapshot().toJson().containsKey('quizAt'), isFalse);
    });

    test('a snapshot of the old format has no quizAt', () {
      // As written before T-139, even with the T-132 keys.
      final old = _snapshot(from: _at(1, 0.1), to: _at(2, 0.5)).toJson();
      expect(old.containsKey('quizAt'), isFalse);
      expect(CheatSheetSnapshot.fromJson(old).quizAt, isNull);
    });

    test('copyWith(quizAt) changes only quizAt', () {
      final s = _snapshot(from: _at(1, 0.1), to: _at(2, 0.5), items: _items);
      final at = DateTime.utc(2024, 6);
      expect(
        s.copyWith(quizAt: at),
        _snapshot(
          from: _at(1, 0.1),
          to: _at(2, 0.5),
          items: _items,
          quizAt: at,
        ),
      );
      expect(s.copyWith(), s);
    });

    test('the keys of the new fields are left out when they are empty', () {
      final json = _snapshot().toJson();
      expect(json.keys, ['book', 'shownAt', 'lemmas']);
    });

    test('equality and hashCode cover all fields, the order counts', () {
      expect(_snapshot(), _snapshot());
      expect(_snapshot().hashCode, _snapshot().hashCode);
      expect(_snapshot(), isNot(_snapshot(book: 'b2')));
      expect(_snapshot(), isNot(_snapshot(lemmas: const ['flow', 'spice'])));
      expect(_snapshot(), isNot(_snapshot(lemmas: const ['spice'])));
      expect(_snapshot(), isNot(_snapshot(from: _at(0, 0))));
      expect(_snapshot(), isNot(_snapshot(to: _at(0, 0))));
      expect(_snapshot(), isNot(_snapshot(items: _items)));
      expect(_snapshot(), isNot(_snapshot(quizAt: DateTime.utc(2024))));
      expect(
        _snapshot(quizAt: DateTime.utc(2024)).hashCode,
        _snapshot(quizAt: DateTime.utc(2024)).hashCode,
      );
      expect(
        _snapshot(items: _items).hashCode,
        _snapshot(items: _items).hashCode,
      );
    });

    test('the lists are copies and cannot be changed', () {
      final source = ['spice'];
      final rows = [_items.first];
      final s = _snapshot(lemmas: source, items: rows);
      source.add('flow');
      rows.add(_items.last);
      expect(s.lemmas, ['spice']);
      expect(s.items, [_items.first]);
      expect(() => s.lemmas.add('x'), throwsUnsupportedError);
      expect(() => s.items.add(_items.last), throwsUnsupportedError);
    });
  });

  group('CheatSheetItem JSON', () {
    test('every field round-trips', () {
      const item = CheatSheetItem(
        text: 'spice',
        kind: CheatSheetItemKind.expression,
        level: CefrLevel.b2,
        translation: 'пряность',
        example: 'The spice must flow.',
        zipf: 4,
        lookupCount: 3,
        isProperName: true,
      );
      final json =
          jsonDecode(jsonEncode(item.toJson())) as Map<String, Object?>;
      expect(CheatSheetItem.fromJson(json), item);
    });

    test('only the text is required, the rest takes defaults', () {
      final item = CheatSheetItem.fromJson(const {'text': 'spice'});
      expect(
        item,
        const CheatSheetItem(text: 'spice', kind: CheatSheetItemKind.word),
      );
    });

    test('an unknown level or kind falls back, a bad count is zero', () {
      final item = CheatSheetItem.fromJson(const {
        'text': 'spice',
        'kind': 'idiom',
        'level': 'z9',
        'lookupCount': 'many',
        'zipf': 3,
      });
      expect(item.kind, CheatSheetItemKind.word);
      expect(item.level, CefrLevel.unknown);
      expect(item.lookupCount, 0);
      expect(item.zipf, 3.0);
    });
  });
}
