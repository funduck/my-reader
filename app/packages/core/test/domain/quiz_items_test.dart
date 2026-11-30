import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:test/test.dart';

const _book = BookId('b1');
final _shown = DateTime.utc(2024, 1, 1, 12);

DateTime _t(int minutes) => _shown.add(Duration(minutes: minutes));

Locator _place({String book = 'b1'}) => Locator(
  book: BookId(book),
  chapter: const ChapterRef(href: 'c1.xhtml', index: 1),
  progression: 0.3,
);

LookupEvent _event(
  String id,
  String text,
  DateTime at, {
  String book = 'b1',
  bool noLocator = false,
  String? sentence,
  List<String> senses = const ['перевод'],
}) => LookupEvent(
  id: LookupEventId(id),
  query: LookupQuery(
    text: text,
    mode: LookupMode.enRu,
    sentence: sentence ?? 'Sentence with $text.',
    locator: noLocator ? null : _place(book: book),
  ),
  result: LookupResult(
    provider: const ProviderId('p'),
    senses: [for (final s in senses) Sense(text: s)],
  ),
  at: at,
);

PhraseLookup _phrase(
  String id,
  String text,
  DateTime at, {
  String book = 'b1',
  String translation = 'фраза',
  bool review = false,
}) => PhraseLookup(
  id: PhraseLookupId(id),
  text: text,
  translation: translation,
  provider: const ProviderId('deepl'),
  at: at,
  locator: _place(book: book),
  sentence: 'Sentence with $text.',
  review: review,
);

Term _term(
  String key, {
  TermStatus status = TermStatus.learning,
  bool review = false,
}) => Term(
  id: TermId('t-$key'),
  normalized: key,
  language: 'en',
  lookupCount: 1,
  eventIds: const [],
  status: status,
  review: review,
);

/// Like `termKey`: a word loses a trailing `s`, a phrase is lower-cased and
/// its spaces are collapsed.
String _key(String text) {
  final words = text.toLowerCase().trim().split(RegExp(r'\s+'));
  if (words.length > 1) return words.join(' ');
  final word = words.single;
  return word.endsWith('s') ? word.substring(0, word.length - 1) : word;
}

CheatSheetSnapshot get _snapshot =>
    CheatSheetSnapshot(book: _book, shownAt: _shown, lemmas: const ['spice']);

List<QuizItem> _select({
  List<LookupEvent> events = const [],
  List<PhraseLookup> phrases = const [],
  List<Term> terms = const [],
}) => selectQuizItems(
  _snapshot,
  events: events,
  phrases: phrases,
  terms: terms,
  keyOf: _key,
);

List<String> _keys(List<QuizItem> items) => [for (final i in items) i.key];

void main() {
  group('selectQuizItems', () {
    test('nothing translated: nothing', () {
      expect(_select(), isEmpty);
    });

    test('words and phrases of the book after the shown time', () {
      final items = _select(
        events: [_event('e1', 'Spice', _t(1), sentence: 'The Spice flows.')],
        phrases: [_phrase('p1', 'give up', _t(2), translation: 'сдаться')],
      );
      expect(items, [
        QuizItem(
          kind: QuizItemKind.word,
          key: 'spice',
          text: 'Spice',
          translation: 'перевод',
          sentence: 'The Spice flows.',
          at: _t(1),
        ),
        QuizItem(
          kind: QuizItemKind.phrase,
          key: 'give up',
          text: 'give up',
          translation: 'сдаться',
          sentence: 'Sentence with give up.',
          at: _t(2),
          phraseId: const PhraseLookupId('p1'),
        ),
      ]);
    });

    test('known words and phrases are left out, learning and ignored stay', () {
      final items = _select(
        events: [
          _event('e1', 'run', _t(1)),
          _event('e2', 'jump', _t(2)),
          _event('e3', 'swim', _t(3)),
        ],
        phrases: [
          _phrase('p1', 'give up', _t(4)),
          _phrase('p2', 'look out', _t(5)),
        ],
        terms: [
          _term('run', status: TermStatus.known),
          _term('jump', status: TermStatus.ignored),
          _term('swim'),
          _term('give up', status: TermStatus.known),
        ],
      );
      expect(_keys(items), ['jump', 'swim', 'look out']);
    });

    test('before the shown time, at it and in other books: out', () {
      final items = _select(
        events: [
          _event('e1', 'early', _t(-5)),
          _event('e2', 'same', _t(0)),
          _event('e3', 'other', _t(1), book: 'b2'),
          _event('e4', 'free', _t(2), noLocator: true),
          _event('e5', 'good', _t(3)),
        ],
        phrases: [
          _phrase('p1', 'too early', _t(-1)),
          _phrase('p2', 'other book', _t(1), book: 'b2'),
          _phrase('p3', 'good one', _t(4)),
        ],
      );
      expect(_keys(items), ['good', 'good one']);
    });

    test('an event without a translation is not a question', () {
      final items = _select(
        events: [
          _event('e1', 'nothing', _t(1), senses: const []),
          _event('e2', 'found', _t(2)),
        ],
      );
      expect(_keys(items), ['found']);
    });

    test('repeats are one item: the last data, the place of the first', () {
      final items = _select(
        events: [
          _event('e4', 'spice', _t(9), sentence: 'Last.', senses: ['c']),
          _event('e3', 'other', _t(5)),
          _event('e2', 'spices', _t(3), sentence: 'Middle.'),
          _event('e1', 'Spice', _t(1), sentence: 'First.', senses: ['a']),
        ],
      );
      expect(items, hasLength(2));
      expect(items.first.key, 'spice');
      expect(items.first.text, 'spice');
      expect(items.first.sentence, 'Last.');
      expect(items.first.translation, 'c');
      expect(items.first.at, _t(9));
      expect(items.last.key, 'other');
    });

    test('repeated phrases are one item, the id is the last entry', () {
      final items = _select(
        phrases: [
          _phrase('p2', 'Give  up', _t(8), translation: 'второй'),
          _phrase('p1', 'give up', _t(2), translation: 'первый'),
        ],
      );
      expect(items, hasLength(1));
      expect(items.single.phraseId, const PhraseLookupId('p2'));
      expect(items.single.translation, 'второй');
    });

    test('a word and a phrase with one key are two items', () {
      final items = _select(
        events: [_event('e1', 'give up', _t(1))],
        phrases: [_phrase('p1', 'give up', _t(2))],
      );
      expect(
        [for (final i in items) i.kind],
        [QuizItemKind.word, QuizItemKind.phrase],
      );
    });

    test('the order is the order of translation, whatever the input order', () {
      final events = [
        _event('e1', 'one', _t(1)),
        _event('e2', 'two', _t(4)),
        _event('e3', 'three', _t(6)),
      ];
      final phrases = [
        _phrase('p1', 'a b', _t(2)),
        _phrase('p2', 'c d', _t(5)),
      ];
      const expected = ['one', 'a b', 'two', 'c d', 'three'];
      expect(_keys(_select(events: events, phrases: phrases)), expected);
      expect(
        _keys(
          _select(
            events: events.reversed.toList(),
            phrases: phrases.reversed.toList(),
          ),
        ),
        expected,
      );
    });

    test(
      'equal times: the later in the newest-first list was made earlier',
      () {
        final items = _select(
          events: [_event('e2', 'second', _t(1)), _event('e1', 'first', _t(1))],
        );
        expect(_keys(items), ['first', 'second']);
      },
    );

    test('review comes from the term of a word and from the phrase entry', () {
      final items = _select(
        events: [_event('e1', 'run', _t(1)), _event('e2', 'jump', _t(2))],
        phrases: [
          _phrase('p1', 'give up', _t(3), review: true),
          _phrase('p2', 'look out', _t(4)),
        ],
        terms: [_term('run', review: true), _term('jump')],
      );
      expect([for (final i in items) i.review], [true, false, true, false]);
    });

    test('the result cannot be changed and the arguments are not', () {
      final events = [_event('e2', 'b', _t(2)), _event('e1', 'a', _t(1))];
      final items = _select(events: events);
      expect(() => items.add(items.first), throwsUnsupportedError);
      expect([for (final e in events) e.id.value], ['e2', 'e1']);
    });

    test('QuizItem equality covers all fields', () {
      QuizItem make({String text = 't', bool review = false}) => QuizItem(
        kind: QuizItemKind.word,
        key: 'k',
        text: text,
        translation: 'x',
        at: _t(1),
        review: review,
      );
      expect(make(), make());
      expect(make().hashCode, make().hashCode);
      expect(make(), isNot(make(text: 'u')));
      expect(make(), isNot(make(review: true)));
    });
  });
}
