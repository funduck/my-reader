import 'dart:ui' show Tristate;

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_cheatsheet/features_cheatsheet.dart';
import 'package:features_common/features_common.dart';
import 'package:features_common/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeGenerator implements CheatSheetGenerator {
  final List<({Locator from, Locator to})> calls = [];

  @override
  Future<CheatSheet> generate({
    required String text,
    required Locator from,
    required Locator to,
    Set<String> knownTerms = const {},
    CancelToken? cancel,
  }) async {
    calls.add((from: from, to: to));
    return CheatSheet(
      from: from,
      to: to,
      items: [for (final w in _words(3)) _item(w)],
    );
  }
}

class _Analyzer implements TextAnalyzer {
  @override
  List<SentenceSpan> sentences(String text) => [SentenceSpan(0, text.length)];

  @override
  List<TextToken> tokens(String text) => [
    for (final m in RegExp('[A-Za-z0-9]+').allMatches(text))
      TextToken(m[0]!, m.start, m.end),
  ];

  @override
  String lemma(String word) => word.toLowerCase();
}

class _NoLevels implements LevelDictionary {
  @override
  WordLevel levelOf(String lemma, {String? pos}) =>
      const WordLevel(CefrLevel.unknown);
}

List<String> _words(int count) => [
  for (var i = 1; i <= count; i++) 'w${i.toString().padLeft(2, '0')}',
];

CheatSheetItem _item(String text) => CheatSheetItem(
  text: text,
  kind: CheatSheetItemKind.word,
  level: CefrLevel.c1,
  zipf: 3,
  translation: 'tr-$text',
  example: 'Say $text now.',
);

void main() {
  const id = BookId('b1');
  late FakeBookRepository books;
  late FakeBookFormatAdapter adapter;
  late FakeProfileRepository profiles;
  late FakeProgressRepository progress;
  late _FakeGenerator generator;
  late FakeTermRepository terms;
  late FakeCheatSheetLog log;
  var reads = 0;
  var quizzes = 0;
  Future<void> Function()? takeQuiz;
  final taps = <LookupQuery>[];

  Locator at(int chapter, double progression) => Locator(
    book: id,
    chapter: ChapterRef(href: 'chapter${chapter + 1}.xhtml', index: chapter),
    progression: progression,
  );

  setUp(() async {
    takeQuiz = null;
    books = FakeBookRepository();
    terms = FakeTermRepository();
    log = FakeCheatSheetLog();
    progress = FakeProgressRepository();
    generator = _FakeGenerator();
    adapter = FakeBookFormatAdapter()
      ..register(
        '/x/b1.epub',
        const BookMetadata(title: 'Dune'),
        chapters: ['The spice must flow.', 'Second chapter.'],
      );
    profiles = FakeProfileRepository(
      const UserProfile(level: CefrLevel.b1, cheatSheetLimit: 50),
    );
    await books.save(
      Book(
        id: id,
        metadata: const BookMetadata(title: 'Dune'),
        format: BookFormat.epub,
        filePath: '/x/b1.epub',
        contentHash: 'h',
        addedAt: DateTime.utc(2024),
      ),
    );
  });

  /// The snapshot of the last shown list, whose piece ends at [to].
  CheatSheetSnapshot snapshot({Locator? to, int rows = 3}) =>
      CheatSheetSnapshot(
        book: id,
        shownAt: DateTime.utc(2024, 3, 4),
        lemmas: _words(rows),
        from: to == null ? null : at(0, 0.1),
        to: to,
        items: [for (final w in _words(rows)) _item(w)],
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  Future<void> open(WidgetTester tester, {Locator? from}) async {
    reads = 0;
    quizzes = 0;
    taps.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookRepositoryProvider.overrideWithValue(books),
          progressRepositoryProvider.overrideWithValue(progress),
          bookFormatsProvider.overrideWithValue([adapter]),
          profileRepositoryProvider.overrideWithValue(profiles),
          termRepositoryProvider.overrideWithValue(terms),
          cheatSheetLogProvider.overrideWithValue(log),
          clockProvider.overrideWithValue(FakeClock(DateTime.utc(2024, 5))),
          textAnalyzerProvider.overrideWithValue(_Analyzer()),
          levelDictionaryProvider.overrideWithValue(_NoLevels()),
          idGeneratorProvider.overrideWithValue(SeqIdGenerator(prefix: 't')),
          cheatSheetGeneratorProvider.overrideWithValue(generator),
          lookupProvidersProvider.overrideWithValue([
            FakeLookupProvider(id: const ProviderId('fake')),
          ]),
        ],
        child: localizedApp(
          CheatSheetScreen(
            bookId: id,
            from: from,
            onRead: () => reads++,
            onWordTap: (_, query) => taps.add(query),
            onTakeQuiz: takeQuiz,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  final controls = find.byKey(const Key('cheatsheet-controls-toggle'));
  final caption = find.byKey(const Key('cheatsheet-saved-caption'));
  final jump = find.byKey(const Key('cheatsheet-jump'));

  Future<void> tapJump(WidgetTester tester) async {
    await tester.tap(jump);
    await tester.pumpAndSettle();
  }

  group('which sheet opens', () {
    testWidgets('the reader before the end of the piece: the saved list, '
        'without the settings, and nothing is built', (tester) async {
      await log.save(snapshot(to: at(1, 0.5)));

      await open(tester, from: at(0, 0.3));

      expect(caption, findsOneWidget);
      expect(find.text('w01'), findsOneWidget);
      expect(find.text('w03'), findsOneWidget);
      expect(controls, findsNothing);
      expect(find.byKey(const Key('cheatsheet-limit')), findsNothing);
      expect(find.byKey(const Key('cheatsheet-pages')), findsNothing);
      expect(generator.calls, isEmpty);
    });

    testWidgets('without `from` the saved reading position decides', (
      tester,
    ) async {
      await log.save(snapshot(to: at(1, 0.5)));
      await progress.save(
        ReadingProgress(
          locator: at(0, 0.2),
          percent: 0.1,
          updatedAt: DateTime.utc(2024, 3, 5),
        ),
      );

      await open(tester);

      expect(caption, findsOneWidget);
      expect(generator.calls, isEmpty);
    });

    testWidgets('the reader past the end of the piece: a new sheet', (
      tester,
    ) async {
      await log.save(snapshot(to: at(0, 0.5)));

      await open(tester, from: at(1, 0.1));

      expect(caption, findsNothing);
      expect(controls, findsOneWidget);
      expect(generator.calls.single.from.chapter.index, 1);
    });

    testWidgets('a snapshot of the old format: a new sheet', (tester) async {
      await log.save(snapshot());

      await open(tester, from: at(0, 0.3));

      expect(caption, findsNothing);
      expect(controls, findsOneWidget);
      expect(generator.calls, hasLength(1));
    });

    testWidgets('no snapshot: a new sheet', (tester) async {
      await open(tester, from: at(0, 0.3));

      expect(caption, findsNothing);
      expect(controls, findsOneWidget);
    });
  });

  group('the saved sheet', () {
    setUp(() async {
      await log.save(snapshot(to: at(1, 0.5)));
    });

    Finder known(String word) => find.byKey(Key('cheatsheet-known-$word'));

    bool selected(WidgetTester tester, String word) =>
        tester
            .getSemantics(known(word))
            .getSemanticsData()
            .flagsCollection
            .isToggled ==
        Tristate.isTrue;

    Future<List<Term>> storedTerms(WidgetTester tester) async =>
        (await tester.runAsync(() => terms.watchAll().first))!;

    testWidgets('"Know" writes the status, the row stays and is marked, '
        'a second press takes the mark off', (tester) async {
      await open(tester, from: at(0, 0.3));
      expect(selected(tester, 'w02'), isFalse);

      await tester.tap(known('w02'));
      await settle(tester);

      expect(find.text('w02'), findsOneWidget);
      expect(selected(tester, 'w02'), isTrue);
      expect(selected(tester, 'w01'), isFalse);
      final term = (await storedTerms(tester)).single;
      expect(term.normalized, 'w02');
      expect(term.status, TermStatus.known);

      await tester.tap(known('w02'));
      await settle(tester);

      expect(find.text('w02'), findsOneWidget);
      expect(selected(tester, 'w02'), isFalse);
      expect((await storedTerms(tester)).single.status, TermStatus.learning);
      // View only: the snapshot is not written.
      expect(log.saved, hasLength(1));
    });

    testWidgets('a word already known shows marked, taking the mark off '
        'makes it learning', (tester) async {
      await terms.save(
        const Term(
          origin: TermOrigin.lookup,
          id: TermId('t-w03'),
          normalized: 'w03',
          language: 'en',
          lookupCount: 1,
          eventIds: [],
          status: TermStatus.known,
        ),
      );

      await open(tester, from: at(0, 0.3));

      expect(selected(tester, 'w03'), isTrue);
      expect(selected(tester, 'w01'), isFalse);

      await tester.tap(known('w03'));
      await settle(tester);

      expect(find.text('w03'), findsOneWidget);
      expect(selected(tester, 'w03'), isFalse);
      expect((await storedTerms(tester)).single.status, TermStatus.learning);
    });

    testWidgets('a mark outlives the screen: reopened, the word is marked', (
      tester,
    ) async {
      await open(tester, from: at(0, 0.3));
      await tester.tap(known('w01'));
      await settle(tester);
      expect(selected(tester, 'w01'), isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await open(tester, from: at(0, 0.3));

      expect(selected(tester, 'w01'), isTrue);
      expect(selected(tester, 'w02'), isFalse);
    });

    testWidgets('a word tap goes to the lookup with the piece of the sheet', (
      tester,
    ) async {
      await open(tester, from: at(0, 0.3));

      await tester.tap(find.text('w01'));
      await settle(tester);

      expect(taps.single.text, 'w01');
      expect(taps.single.sentence, 'Say w01 now.');
      expect(taps.single.locator, at(0, 0.1));
    });

    testWidgets('"Read" only leaves, the snapshot stays', (tester) async {
      await open(tester, from: at(0, 0.3));

      await tester.tap(find.text('Read'));
      await settle(tester);

      expect(reads, 1);
      expect(log.saved, hasLength(1));
    });

    testWidgets('"Finish and start a new one" builds a new sheet from the '
        'position of the reader and writes nothing', (tester) async {
      await open(tester, from: at(0, 0.3));
      expect(generator.calls, isEmpty);

      await tester.tap(find.byKey(const Key('cheatsheet-start-new')));
      await settle(tester);

      expect(caption, findsNothing);
      expect(controls, findsOneWidget);
      expect(generator.calls.single.from.chapter.index, 0);
      expect(log.saved, hasLength(1));
      expect(reads, 0);

      // The new sheet saves only on "Read".
      await tester.tap(find.text('Read'));
      await settle(tester);
      expect(log.saved, hasLength(2));
      expect(log.saved.last.to, generator.calls.single.to);
      expect(reads, 1);
    });
  });

  group('quiz before a new sheet (T-144)', () {
    const question = "You haven't taken the quiz for the last cheat sheet";
    final startNew = find.byKey(const Key('cheatsheet-start-new'));

    setUp(() {
      takeQuiz = () async {
        quizzes++;
      };
    });

    Future<void> openSaved(WidgetTester tester, {DateTime? quizAt}) async {
      await log.save(snapshot(to: at(1, 0.5)).copyWith(quizAt: quizAt));
      await open(tester, from: at(0, 0.3));
      expect(caption, findsOneWidget);
      await tester.tap(startNew);
      await settle(tester);
    }

    Future<DateTime?> quizAt(WidgetTester tester) async =>
        (await tester.runAsync(() => log.watch(id).first))!.quizAt;

    testWidgets('an untaken quiz: asks, and the saved sheet stays', (
      tester,
    ) async {
      await openSaved(tester);

      expect(find.text(question), findsOneWidget);
      expect(find.text('Take the quiz'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(caption, findsOneWidget);
      expect(generator.calls, isEmpty);
    });

    testWidgets('"Skip" writes quizAt and builds the new sheet', (
      tester,
    ) async {
      await openSaved(tester);
      await tester.tap(find.text('Skip'));
      await settle(tester);

      expect(quizzes, 0);
      expect(await quizAt(tester), isNotNull);
      expect(caption, findsNothing);
      expect(controls, findsOneWidget);
      expect(generator.calls.single.from.chapter.index, 0);
    });

    testWidgets('"Take the quiz" opens the quiz, then builds the new sheet', (
      tester,
    ) async {
      await openSaved(tester);
      await tester.tap(find.text('Take the quiz'));
      await settle(tester);

      expect(quizzes, 1);
      expect(caption, findsNothing);
      expect(controls, findsOneWidget);
      expect(generator.calls, hasLength(1));
    });

    testWidgets('closing the question changes nothing', (tester) async {
      await openSaved(tester);
      await tester.tapAt(const Offset(2, 2));
      await settle(tester);

      expect(find.text(question), findsNothing);
      expect(caption, findsOneWidget);
      expect(quizzes, 0);
      expect(await quizAt(tester), isNull);
      expect(generator.calls, isEmpty);
    });

    testWidgets('the quiz was taken: no question', (tester) async {
      await openSaved(tester, quizAt: DateTime.utc(2024, 4));

      expect(find.text(question), findsNothing);
      expect(caption, findsNothing);
      expect(generator.calls, hasLength(1));
    });

    testWidgets('without the quiz callback: no question', (tester) async {
      takeQuiz = null;
      await openSaved(tester);

      expect(find.text(question), findsNothing);
      expect(caption, findsNothing);
      expect(generator.calls, hasLength(1));
    });
  });

  group('the jump button', () {
    Future<void> checkJump(WidgetTester tester) async {
      // At the top: leads to the end.
      expect(find.text('Read'), findsNothing);
      expect(find.byTooltip('To the end'), findsOneWidget);

      await tapJump(tester);

      expect(find.text('Read'), findsOneWidget);
      expect(find.byTooltip('To the start'), findsOneWidget);

      await tapJump(tester);

      expect(find.text('Read'), findsNothing);
      expect(find.byTooltip('To the end'), findsOneWidget);
      expect(find.text('w01'), findsOneWidget);
    }

    testWidgets('in the saved sheet: to the end, to the start', (tester) async {
      await log.save(snapshot(to: at(1, 0.5), rows: 40));
      await open(tester, from: at(0, 0.3));
      expect(caption, findsOneWidget);

      await checkJump(tester);
    });

    testWidgets('in a new sheet: to the end, to the start', (tester) async {
      generator = _FakeGenerator40();
      await open(tester, from: at(0, 0.3));
      expect(controls, findsOneWidget);

      await checkJump(tester);
    });

    testWidgets('a short list has no button', (tester) async {
      await log.save(snapshot(to: at(1, 0.5), rows: 1));
      await open(tester, from: at(0, 0.3));

      expect(jump, findsNothing);
    });

    testWidgets(
      '"Finish and start a new one" and a long new list: the button follows',
      (tester) async {
        generator = _FakeGenerator40();
        await log.save(snapshot(to: at(1, 0.5), rows: 40));
        await open(tester, from: at(0, 0.3));
        await tapJump(tester);
        expect(find.byTooltip('To the start'), findsOneWidget);
        await tapJump(tester);

        await tester.tap(find.byKey(const Key('cheatsheet-start-new')));
        await settle(tester);
        await tester.pumpAndSettle();

        expect(find.byTooltip('To the end'), findsOneWidget);
        await tapJump(tester);
        expect(find.text('Read'), findsOneWidget);
      },
    );
  });
}

/// A generator with 40 rows, so that the list scrolls.
class _FakeGenerator40 extends _FakeGenerator {
  @override
  Future<CheatSheet> generate({
    required String text,
    required Locator from,
    required Locator to,
    Set<String> knownTerms = const {},
    CancelToken? cancel,
  }) async {
    calls.add((from: from, to: to));
    return CheatSheet(
      from: from,
      to: to,
      items: [for (final w in _words(40)) _item(w)],
    );
  }
}
