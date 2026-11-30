import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:features_reader/features_reader.dart' show encodeLocatorParam;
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

  /// The last cheat sheet of the book: words, ends at chapter 1, 0.5.
  CheatSheetSnapshot snapshot({DateTime? quizAt}) => CheatSheetSnapshot(
    book: id,
    shownAt: DateTime.utc(2024, 5),
    lemmas: const ['cargo'],
    items: const [CheatSheetItem(text: 'cargo', kind: CheatSheetItemKind.word)],
    from: at(0, 0.1),
    to: at(1, 0.5),
    quizAt: quizAt,
  );

  Future<void> pump(
    WidgetTester tester, {
    required String location,
    DateTime? quizAt,
  }) async {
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
    await log.save(snapshot(quizAt: quizAt));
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
            (ref) => createRouter(initialLocation: location),
          ),
        ],
      ),
    );
    await settle(tester);
  }

  GoRouter routerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Text).first))
          .read(routerProvider);

  String location(GoRouter router) =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;

  final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

  Future<void> pumpReaderPastTheEnd(WidgetTester tester) async {
    await pump(tester, location: Routes.readerAt('b1'));
    engines.single.emit(PositionChanged(at(2, 0.1)));
    await settle(tester);
    // The quiz card is the first offer; the button is the second.
    await tester.tap(find.byTooltip('Cheat sheet'));
    await settle(tester);
  }

  testWidgets('reader: "Take the quiz" opens the quiz, then the cheat sheet', (
    tester,
  ) async {
    await pumpReaderPastTheEnd(tester);
    expect(
      find.text("You haven't taken the quiz for the last cheat sheet"),
      findsOneWidget,
    );
    final router = routerOf(tester);

    await tester.tap(find.text('Take the quiz'));
    await settle(tester);
    expect(location(router), Routes.quizFor('b1'));

    // Back from the quiz, saved or not: the cheat sheet opens.
    router.pop(false);
    await settle(tester);
    expect(location(router), startsWith(Routes.cheatsheetFor('b1')));
  }, variant: mac);

  testWidgets('reader: "Skip" writes quizAt and opens the cheat sheet', (
    tester,
  ) async {
    await pumpReaderPastTheEnd(tester);
    await tester.tap(find.text('Skip'));
    await settle(tester);

    expect(location(routerOf(tester)), startsWith(Routes.cheatsheetFor('b1')));
    final last = await tester.runAsync(() => log.watch(id).first);
    expect(last!.quizAt, isNotNull);
  }, variant: mac);

  testWidgets('cheat sheet: "Finish and start a new one" asks, and the quiz '
      'route is the one of the reader', (tester) async {
    await pump(
      tester,
      location: Uri(
        path: Routes.cheatsheetFor('b1'),
        queryParameters: {'locator': encodeLocatorParam(at(0, 0.3))},
      ).toString(),
    );
    final router = routerOf(tester);
    expect(find.byKey(const Key('cheatsheet-saved-caption')), findsOneWidget);

    await tester.tap(find.byKey(const Key('cheatsheet-start-new')));
    await settle(tester);
    expect(
      find.text("You haven't taken the quiz for the last cheat sheet"),
      findsOneWidget,
    );

    await tester.tap(find.text('Take the quiz'));
    await settle(tester);
    expect(location(router), Routes.quizFor('b1'));

    router.pop(false);
    await settle(tester);
    expect(location(router), Routes.cheatsheetFor('b1'));
    expect(find.byKey(const Key('cheatsheet-saved-caption')), findsNothing);
  });

  testWidgets('cheat sheet: a taken quiz asks nothing', (tester) async {
    await pump(
      tester,
      location: Uri(
        path: Routes.cheatsheetFor('b1'),
        queryParameters: {'locator': encodeLocatorParam(at(0, 0.3))},
      ).toString(),
      quizAt: DateTime.utc(2024, 5, 2),
    );
    await tester.tap(find.byKey(const Key('cheatsheet-start-new')));
    await settle(tester);
    expect(
      find.text("You haven't taken the quiz for the last cheat sheet"),
      findsNothing,
    );
    expect(find.byKey(const Key('cheatsheet-saved-caption')), findsNothing);
  });
}

/// Lets the async work of the screens (log, repositories) finish.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(seconds: 1));
  }
}
