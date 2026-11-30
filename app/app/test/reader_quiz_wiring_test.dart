import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_reader_app/bootstrap.dart';
import 'package:my_reader_app/router.dart';
import 'package:reader_api/reader_api.dart';
import 'package:text_en/text_en.dart';

class _FakeEngine implements ReaderEngine {
  final _events = StreamController<ReaderEvent>.broadcast();

  void emit(ReaderEvent event) => _events.add(event);

  @override
  Widget buildView(BuildContext context) => const Text('engine view');

  @override
  Future<void> load(
    OpenedBook book, {
    required BookId bookId,
    Locator? at,
  }) async {}

  @override
  Future<void> goTo(Locator locator) async {}

  @override
  void applySettings(ReaderSettings settings) {}

  @override
  void highlight(ReaderHighlights highlights) {}

  @override
  Stream<ReaderEvent> get events => _events.stream;

  @override
  Future<void> dispose() async {
    await _events.close();
  }
}

class _NoLevels implements LevelDictionary {
  @override
  WordLevel levelOf(String lemma, {String? pos}) =>
      const WordLevel(CefrLevel.unknown);
}

void main() {
  const id = BookId('b1');
  late FakeCheatSheetLog log;
  late List<_FakeEngine> engines;

  Locator at(int chapter, double progression) => Locator(
    book: id,
    chapter: ChapterRef(href: 'chapter${chapter + 1}.xhtml', index: chapter),
    progression: progression,
  );

  Future<void> pumpReader(WidgetTester tester) async {
    engines = [];
    log = FakeCheatSheetLog();
    final books = FakeBookRepository();
    final adapter = FakeBookFormatAdapter()
      ..register(
        '/x/b1.epub',
        const BookMetadata(title: 'Dune'),
        chapters: ['One.', 'Two.', 'Three.', 'Four.'],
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
    await log.save(
      CheatSheetSnapshot(
        book: id,
        shownAt: DateTime.utc(2024, 5),
        lemmas: const ['cargo'],
        from: at(0, 0.1),
        to: at(1, 0.5),
      ),
    );
    await tester.pumpWidget(
      bootstrap(
        overrides: [
          ...buildOverrides(),
          bookRepositoryProvider.overrideWithValue(books),
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
          progressRepositoryProvider.overrideWithValue(
            FakeProgressRepository(),
          ),
          bookFormatsProvider.overrideWithValue([adapter]),
          lookupJournalProvider.overrideWithValue(FakeLookupJournal()),
          phraseJournalProvider.overrideWithValue(FakePhraseJournal()),
          termRepositoryProvider.overrideWithValue(FakeTermRepository()),
          textAnalyzerProvider.overrideWithValue(const EnglishTextAnalyzer()),
          levelDictionaryProvider.overrideWithValue(_NoLevels()),
          cheatSheetLogProvider.overrideWithValue(log),
          readerEngineFactoryProvider.overrideWithValue(() {
            final engine = _FakeEngine();
            engines.add(engine);
            return engine;
          }),
          routerProvider.overrideWith(
            (ref) => createRouter(initialLocation: Routes.readerAt('b1')),
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    engines.single.emit(PositionChanged(at(2, 0.1)));
    await tester.pump();
    await tester.pump();
  }

  GoRouter routerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Text).first))
          .read(routerProvider);

  String location(GoRouter router) =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;

  Future<void> openQuiz(WidgetTester tester) async {
    await tester.tap(find.text('Take a quiz'));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('the card opens the quiz route; a saved quiz asks about the '
      'next cheat sheet', (tester) async {
    await pumpReader(tester);
    final router = routerOf(tester);
    expect(location(router), Routes.readerAt('b1'));

    await openQuiz(tester);
    expect(location(router), Routes.quizFor('b1'));

    router.pop(true);
    await tester.pumpAndSettle();
    expect(location(router), Routes.readerAt('b1'));
    expect(find.text('Start the next cheat sheet?'), findsOneWidget);

    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(location(router), startsWith(Routes.cheatsheetFor('b1')));
  });

  testWidgets('going back from the quiz asks nothing', (tester) async {
    await pumpReader(tester);
    final router = routerOf(tester);

    await openQuiz(tester);
    expect(location(router), Routes.quizFor('b1'));

    router.pop();
    await tester.pumpAndSettle();
    expect(location(router), Routes.readerAt('b1'));
    expect(find.text('Start the next cheat sheet?'), findsNothing);
  });
}
