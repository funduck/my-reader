import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

const _book = BookId('b1');
final _shown = DateTime.utc(2024, 1, 1, 12);

CheatSheetItem _row(
  String text, {
  String? translation,
  String? example,
  CheatSheetItemKind kind = CheatSheetItemKind.word,
}) => CheatSheetItem(
  text: text,
  kind: kind,
  translation: translation,
  example: example,
);

Term _term(
  String key, {
  TermStatus status = TermStatus.learning,
  bool review = false,
}) => Term(
  origin: TermOrigin.lookup,
  id: TermId('t-$key'),
  normalized: key,
  language: 'en',
  lookupCount: 1,
  eventIds: const [],
  status: status,
  review: review,
);

/// Like `termKey`: a word loses a trailing `s`, an expression is lower-cased
/// and its spaces are collapsed.
String _key(String text) {
  final words = text.toLowerCase().trim().split(RegExp(r'\s+'));
  if (words.length > 1) return words.join(' ');
  final word = words.single;
  return word.endsWith('s') ? word.substring(0, word.length - 1) : word;
}

CheatSheetSnapshot _snapshot({
  List<CheatSheetItem> items = const [],
  List<String> lemmas = const [],
}) => CheatSheetSnapshot(
  book: _book,
  shownAt: _shown,
  lemmas: lemmas,
  items: items,
);

List<QuizItem> _select(
  CheatSheetSnapshot snapshot, {
  List<Term> terms = const [],
}) => selectQuizItems(snapshot, terms: terms, keyOf: _key);

List<String> _keys(List<QuizItem> items) => [for (final i in items) i.key];

void main() {
  group('selectQuizItems', () {
    test('an empty cheat sheet: nothing', () {
      expect(_select(_snapshot()), isEmpty);
    });

    test('the rows of the snapshot, in the order shown', () {
      final items = _select(
        _snapshot(
          items: [
            _row('zebra', translation: 'зебра', example: 'A zebra ran.'),
            _row('give up', kind: CheatSheetItemKind.expression),
            _row('Spice', example: 'The Spice flows.'),
          ],
          lemmas: const ['zebra', 'give up', 'Spice'],
        ),
      );
      expect(items, const [
        QuizItem(
          key: 'zebra',
          text: 'zebra',
          translation: 'зебра',
          sentence: 'A zebra ran.',
        ),
        QuizItem(key: 'give up', text: 'give up'),
        QuizItem(key: 'spice', text: 'Spice', sentence: 'The Spice flows.'),
      ]);
    });

    test('known words are left out, learning and ignored stay', () {
      final items = _select(
        _snapshot(
          items: [
            _row('run'),
            _row('jump'),
            _row('swim'),
            _row('give up', kind: CheatSheetItemKind.expression),
          ],
        ),
        terms: [
          _term('run', status: TermStatus.known),
          _term('jump', status: TermStatus.ignored),
          _term('swim'),
          _term('give up', status: TermStatus.known),
        ],
      );
      expect(_keys(items), ['jump', 'swim']);
    });

    test('a snapshot with only lemmas: the words, no context', () {
      final items = _select(
        _snapshot(lemmas: const ['spice', 'dune', 'run']),
        terms: [_term('dune', status: TermStatus.known)],
      );
      expect(items, const [
        QuizItem(key: 'spice', text: 'spice'),
        QuizItem(key: 'run', text: 'run'),
      ]);
    });

    test('rows win over lemmas when the snapshot has them', () {
      final items = _select(
        _snapshot(items: [_row('one')], lemmas: const ['one', 'two']),
      );
      expect(_keys(items), ['one']);
    });

    test('an empty translation and an empty example are no data', () {
      final items = _select(
        _snapshot(
          items: [_row('spice', translation: ' ', example: '')],
        ),
      );
      expect(items.single.translation, isNull);
      expect(items.single.sentence, isNull);
    });

    test('rows with one key are one item: the first one', () {
      final items = _select(
        _snapshot(
          items: [
            _row('spice', example: 'First.'),
            _row('other'),
            _row('spices', example: 'Second.'),
          ],
        ),
      );
      expect(_keys(items), ['spice', 'other']);
      expect(items.first.sentence, 'First.');
    });

    test('review comes from the term', () {
      final items = _select(
        _snapshot(items: [_row('run'), _row('jump'), _row('swim')]),
        terms: [_term('run', review: true), _term('jump')],
      );
      expect([for (final i in items) i.review], [true, false, false]);
    });

    test('the result cannot be changed and the snapshot is not', () {
      final snapshot = _snapshot(items: [_row('b'), _row('a')]);
      final items = _select(snapshot);
      expect(() => items.add(items.first), throwsUnsupportedError);
      expect([for (final i in snapshot.items) i.text], ['b', 'a']);
    });

    test('QuizItem equality covers all fields', () {
      QuizItem make({
        String text = 't',
        String? translation = 'x',
        String? sentence,
        bool review = false,
      }) => QuizItem(
        key: 'k',
        text: text,
        translation: translation,
        sentence: sentence,
        review: review,
      );
      expect(make(), make());
      expect(make().hashCode, make().hashCode);
      expect(make(), isNot(make(text: 'u')));
      expect(make(), isNot(make(translation: null)));
      expect(make(), isNot(make(sentence: 's')));
      expect(make(), isNot(make(review: true)));
    });
  });
}
