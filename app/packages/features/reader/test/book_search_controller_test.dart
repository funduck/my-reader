import 'package:core/domain_books.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_reader/src/book_search_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = BookId('b1');
  late FakeOpenedBook book;
  late List<Locator> moves;
  late List<Locator?> marks;
  late Locator? reading;
  late BookSearchController search;

  Locator at(int chapter, double progression) => Locator(
    book: id,
    chapter: ChapterRef(href: 'chapter${chapter + 1}.xhtml', index: chapter),
    progression: progression,
  );

  BookSearchController make({int limit = 500, bool opened = true}) =>
      BookSearchController(
        book: () => opened ? book : null,
        bookId: id,
        current: () => reading,
        goTo: (to) async => moves.add(to),
        highlight: marks.add,
        limit: limit,
      );

  setUp(() {
    book = FakeOpenedBook(
      chapters: ['A cat sat.', 'No match.', 'Cat and cat.'],
    );
    moves = [];
    marks = [];
    reading = at(1, 0.5);
    search = make();
  });

  tearDown(() => search.dispose());

  test('collects the hits of the whole book', () async {
    final states = <(bool, int)>[];
    search.addListener(
      () => states.add((search.searching, search.hits.length)),
    );
    await search.search('  CAT ');
    expect(search.query, 'CAT');
    expect(search.hits.map((h) => h.at.chapter.index), [0, 2, 2]);
    expect(search.searching, isFalse);
    expect(search.truncated, isFalse);
    // Searching first, then the hits chapter by chapter, then done.
    expect(states.first, (true, 0));
    expect(states, contains((true, 1)));
    expect(states.last, (false, 3));
    expect(moves, isEmpty);
    expect(search.active, isFalse);
  });

  test('a newer search replaces an earlier one still running', () async {
    final first = search.search('cat');
    final second = search.search('match');
    await Future.wait([first, second]);
    expect(search.query, 'match');
    expect(search.hits.single.match, 'match');
  });

  test('stops at the limit', () async {
    search.dispose();
    search = make(limit: 2);
    await search.search('cat');
    expect(search.hits, hasLength(2));
    expect(search.truncated, isTrue);
  });

  test('a blank query or a closed book finds nothing', () async {
    await search.search('  ');
    expect(search.hits, isEmpty);
    expect(search.searching, isFalse);
    search.dispose();
    search = make(opened: false);
    await search.search('cat');
    expect(search.hits, isEmpty);
  });

  test('select moves to the hit, marks it and remembers the place', () async {
    await search.search('cat');
    await search.select(1);
    final hit = search.hits[1].at;
    expect(moves, [hit]);
    expect(marks, [hit]);
    expect(search.selected, 1);
    expect(search.active, isTrue);
    expect(search.returnPoint, at(1, 0.5));
    expect(hit.quote?.exact, 'Cat');
  });

  test('next and previous walk the hits; the place to return stays the '
      'first one', () async {
    await search.search('cat');
    await search.next();
    expect(search.selected, 0);
    expect(search.hasPrevious, isFalse);
    reading = at(0, 0); // the engine moved
    await search.next();
    await search.next();
    expect(search.selected, 2);
    expect(search.hasNext, isFalse);
    await search.next();
    expect(search.selected, 2);
    await search.previous();
    expect(search.selected, 1);
    expect(moves, [
      search.hits[0].at,
      search.hits[1].at,
      search.hits[2].at,
      search.hits[1].at,
    ]);
    expect(search.returnPoint, at(1, 0.5));
  });

  test('returnBack goes to the remembered place and leaves the mode', () async {
    await search.search('cat');
    await search.select(2);
    await search.returnBack();
    expect(moves.last, at(1, 0.5));
    expect(search.active, isFalse);
    expect(search.selected, isNull);
    expect(marks.last, isNull);
    // The hits stay for the next look at the list.
    expect(search.hits, hasLength(3));
  });

  test('exit leaves the mode where the reader is', () async {
    await search.search('cat');
    await search.select(0);
    search.exit();
    expect(moves, [search.hits[0].at]);
    expect(search.active, isFalse);
    expect(marks, [search.hits[0].at, null]);
  });

  test(
    'a new search drops the selected hit but keeps the place to return',
    () async {
      await search.search('cat');
      await search.select(0);
      await search.search('match');
      expect(search.selected, isNull);
      expect(marks.last, isNull);
      expect(search.active, isTrue);
      await search.select(0);
      await search.returnBack();
      expect(moves.last, at(1, 0.5));
    },
  );

  test('without a known place the mode returns to the first hit', () async {
    reading = null;
    await search.search('cat');
    await search.select(1);
    expect(search.returnPoint, search.hits[1].at);
  });

  test('a failed move is logged, not thrown', () async {
    search.dispose();
    search = BookSearchController(
      book: () => book,
      bookId: id,
      current: () => reading,
      goTo: (_) => Future.error(StateError('engine gone')),
      highlight: marks.add,
    );
    await search.search('cat');
    await expectLater(search.select(0), completes);
    expect(search.selected, 0);
  });

  test('nothing is told after dispose', () async {
    final local = make();
    var told = 0;
    local.addListener(() => told++);
    final running = local.search('cat');
    local.dispose();
    await running;
    expect(told, 1); // only the start of the search
  });
}
