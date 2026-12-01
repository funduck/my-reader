import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:features_common/testing.dart';
import 'package:features_history/features_history.dart';
import 'package:features_history/src/review_filter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _NoLevels implements LevelDictionary {
  @override
  WordLevel levelOf(String lemma, {String? pos}) =>
      const WordLevel(CefrLevel.unknown);
}

Locator _locator(String bookId) => Locator(
  book: BookId(bookId),
  chapter: const ChapterRef(href: 'c.xhtml', index: 0),
  progression: 0.5,
);

Term _term(
  String word, {
  bool review = false,
  TermStatus status = TermStatus.learning,
  List<String> events = const [],
}) => Term(
  origin: TermOrigin.lookup,
  id: TermId('t-$word'),
  normalized: word,
  language: 'en',
  lookupCount: events.length,
  eventIds: [for (final id in events) LookupEventId(id)],
  status: status,
  review: review,
);

PhraseLookup _phrase(String id, String text, {bool review = false}) =>
    PhraseLookup(
      id: PhraseLookupId(id),
      text: text,
      translation: 'tr of $text',
      provider: const ProviderId('deepl'),
      at: DateTime.utc(2024),
      locator: _locator('a'),
      review: review,
    );

void main() {
  group('filterHistoryEntries', () {
    final entries = [
      for (final t in [
        _term('a', review: true, status: TermStatus.known),
        _term('b', review: true),
        _term('c', status: TermStatus.known),
        _term('d'),
      ])
        HistoryEntry(term: t, contexts: const []),
    ];
    List<String> words({bool known = false, bool review = false}) => [
      for (final e in filterHistoryEntries(
        entries,
        knownOnly: known,
        reviewOnly: review,
      ))
        e.term.normalized,
    ];

    test('no filter keeps everything in order', () {
      expect(words(), ['a', 'b', 'c', 'd']);
    });

    test('review keeps the terms on the review list', () {
      expect(words(review: true), ['a', 'b']);
    });

    test('review and known together keep the terms that are both', () {
      expect(words(known: true, review: true), ['a']);
      expect(words(known: true), ['a', 'c']);
    });
  });

  test('filterHistoryPhrases keeps the phrases on the review list', () {
    final all = [
      _phrase('p1', 'one', review: true),
      _phrase('p2', 'two'),
      _phrase('p3', 'three', review: true),
    ];
    List<String> ids({required bool review}) => [
      for (final p in filterHistoryPhrases(all, reviewOnly: review)) p.id.value,
    ];
    expect(ids(review: false), ['p1', 'p2', 'p3']);
    expect(ids(review: true), ['p1', 'p3']);
  });

  group('screen', () {
    late FakeBookRepository books;
    late FakeLookupJournal journal;
    late FakeTermRepository terms;
    late FakePhraseJournal phrases;

    setUp(() {
      books = FakeBookRepository();
      journal = FakeLookupJournal();
      terms = FakeTermRepository();
      phrases = FakePhraseJournal();
    });

    Future<void> book(String id, String title) => books.save(
      Book(
        id: BookId(id),
        metadata: BookMetadata(title: title),
        format: BookFormat.epub,
        filePath: '/x/$id.epub',
        contentHash: 'h$id',
        addedAt: DateTime.utc(2024),
      ),
    );

    Future<void> lookup(String id, String word, String bookId) =>
        journal.record(
          LookupEvent(
            id: LookupEventId(id),
            query: LookupQuery(
              text: word,
              mode: LookupMode.enEn,
              locator: _locator(bookId),
            ),
            result: const LookupResult(
              provider: ProviderId('p'),
              senses: [Sense(text: 'x')],
            ),
            at: DateTime.utc(2024),
          ),
        );

    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookRepositoryProvider.overrideWithValue(books),
            lookupJournalProvider.overrideWithValue(journal),
            termRepositoryProvider.overrideWithValue(terms),
            phraseJournalProvider.overrideWithValue(phrases),
            levelDictionaryProvider.overrideWithValue(_NoLevels()),
            idGeneratorProvider.overrideWithValue(SeqIdGenerator()),
          ],
          child: localizedApp(const HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    final wordsFilter = find.byKey(const Key('history-review-filter'));
    final phrasesFilter = find.byKey(
      const Key('history-phrases-review-filter'),
    );
    final toggle = find.byKey(const Key('history-review-toggle'));

    Future<void> seedWords() async {
      await book('a', 'Dune');
      await book('b', 'Emma');
      await lookup('e1', 'sand', 'a');
      await lookup('e2', 'worm', 'a');
      await lookup('e3', 'tea', 'b');
      await terms.save(_term('sand', events: ['e1'], review: true));
      await terms.save(_term('worm', events: ['e2']));
      await terms.save(_term('tea', events: ['e3'], review: true));
    }

    testWidgets('the words filter shows only review terms, with the book', (
      tester,
    ) async {
      await seedWords();
      await pump(tester);
      expect(find.text('worm'), findsOneWidget);

      await tester.tap(wordsFilter);
      await tester.pumpAndSettle();
      expect(find.text('sand'), findsOneWidget);
      expect(find.text('tea'), findsOneWidget);
      expect(find.text('worm'), findsNothing);

      await tester.tap(find.widgetWithText(ToggleButton, 'Dune'));
      await tester.pumpAndSettle();
      expect(find.text('sand'), findsOneWidget);
      expect(find.text('tea'), findsNothing);
      expect(find.text('worm'), findsNothing);
    });

    testWidgets('an empty review filter shows its own hint', (tester) async {
      await book('a', 'Dune');
      await lookup('e1', 'sand', 'a');
      await terms.save(_term('sand', events: ['e1']));
      await pump(tester);
      await tester.tap(wordsFilter);
      await tester.pumpAndSettle();
      expect(find.text('Nothing to review.'), findsOneWidget);
    });

    testWidgets('a review term has a filled bookmark with a label', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await seedWords();
      await pump(tester);
      final on = find.descendant(
        of: find.widgetWithText(ExpansionTile, 'sand'),
        matching: toggle,
      );
      final off = find.descendant(
        of: find.widgetWithText(ExpansionTile, 'worm'),
        matching: toggle,
      );
      expect(tester.widget<IconButton>(on).isSelected, isTrue);
      expect(tester.widget<IconButton>(on).tooltip, 'Remove from review');
      expect(find.byIcon(Icons.bookmark), findsNWidgets(2));
      expect(tester.widget<IconButton>(off).isSelected, isFalse);
      expect(tester.widget<IconButton>(off).tooltip, 'Add to review');
      expect(tester.getSemantics(on).tooltip, contains('Remove from review'));
      expect(tester.getSemantics(off).tooltip, contains('Add to review'));
      semantics.dispose();
    });

    testWidgets('the row button writes the flag on a term, both ways', (
      tester,
    ) async {
      await seedWords();
      await pump(tester);
      Future<bool?> review(String w) async =>
          (await terms.find(w, 'en'))?.review;

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ExpansionTile, 'worm'),
          matching: toggle,
        ),
      );
      await tester.pumpAndSettle();
      expect(await review('worm'), isTrue);

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ExpansionTile, 'sand'),
          matching: toggle,
        ),
      );
      await tester.pumpAndSettle();
      expect(await review('sand'), isFalse);
    });

    testWidgets('the phrases filter shows only review phrases', (tester) async {
      await book('a', 'Dune');
      await phrases.record(_phrase('p1', 'gave up', review: true));
      await phrases.record(_phrase('p2', 'came by'));
      await pump(tester);
      await tester.tap(find.text('Phrases'));
      await tester.pumpAndSettle();
      expect(find.text('gave up'), findsOneWidget);
      expect(find.text('came by'), findsOneWidget);
      expect(find.byIcon(Icons.bookmark), findsOneWidget);

      await tester.tap(phrasesFilter);
      await tester.pumpAndSettle();
      expect(find.text('gave up'), findsOneWidget);
      expect(find.text('came by'), findsNothing);

      // Taking the flag off removes the row from the filtered list.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('gave up'), findsNothing);
      expect(find.text('Nothing to review.'), findsOneWidget);
    });

    testWidgets('the phrase button writes the flag', (tester) async {
      await phrases.record(_phrase('p1', 'gave up'));
      await pump(tester);
      await tester.tap(find.text('Phrases'));
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final all = await phrases.byBook(const BookId('a'));
      expect(all.single.review, isTrue);
    });
  });
}
