import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:features_reader/features_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

import 'support/fake_engine.dart';

class _Chrome implements SystemChromeGateway {
  @override
  Future<void> setMode(SystemUiMode mode) async {}
}

class _Analyzer implements TextAnalyzer {
  @override
  List<SentenceSpan> sentences(String text) => [SentenceSpan(0, text.length)];

  @override
  List<TextToken> tokens(String text) => const [];

  @override
  String lemma(String word) => word.toLowerCase();
}

final _macOS = TargetPlatformVariant.only(TargetPlatform.macOS);
final _android = TargetPlatformVariant.only(TargetPlatform.android);

void main() {
  const id = BookId('b1');
  late FakeBookRepository books;
  late FakeBookFormatAdapter adapter;
  late List<FakeEngine> engines;

  /// Where the reader was before the search.
  const reading = Locator(
    book: id,
    chapter: ChapterRef(href: 'chapter2.xhtml', index: 1),
    progression: 0.5,
    quote: TextQuote(exact: 'No match.'),
  );

  setUp(() async {
    books = FakeBookRepository();
    adapter = FakeBookFormatAdapter()
      ..register(
        '/x/b1.epub',
        const BookMetadata(title: 'Dune'),
        chapters: ['A cat sat.', 'No match.', 'Cat and cat.', 'Four.'],
      );
    engines = [];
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

  Widget app() => ProviderScope(
    overrides: [
      bookRepositoryProvider.overrideWithValue(books),
      progressRepositoryProvider.overrideWithValue(FakeProgressRepository()),
      profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      cheatSheetLogProvider.overrideWithValue(FakeCheatSheetLog()),
      termRepositoryProvider.overrideWithValue(FakeTermRepository()),
      textAnalyzerProvider.overrideWithValue(_Analyzer()),
      bookFormatsProvider.overrideWithValue([adapter]),
      clockProvider.overrideWithValue(FakeClock()),
      systemChromeProvider.overrideWithValue(_Chrome()),
      readerEngineFactoryProvider.overrideWithValue(() {
        final engine = FakeEngine();
        engines.add(engine);
        return engine;
      }),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ReaderScreen(bookId: id),
    ),
  );

  /// Opens the book and reports [reading] as the place being read.
  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump();
    engines.single.emit(const PositionChanged(reading));
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Future<void> openDrawer(WidgetTester tester) async {
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
  }

  /// Opens the search in the drawer and searches for [query].
  Future<void> searchFor(WidgetTester tester, String query) async {
    await openDrawer(tester);
    await tester.tap(find.byKey(const ValueKey('reader-drawer-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('reader-search-field')),
      query,
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  Finder hit(int i) => find.byKey(ValueKey('reader-search-hit-$i'));
  Finder bar() => find.byKey(const ValueKey('reader-search-bar'));
  Finder button(String key) => find.byKey(ValueKey('reader-search-$key'));

  /// The `focus` places the engine was given last.
  List<Locator> focus() =>
      engines.single.highlights.last.ranges[HighlightKind.focus] ?? const [];

  String barText(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(of: button('results'), matching: find.byType(Text)),
      )
      .data!;

  testWidgets('the drawer search lists the hits with their context', (
    tester,
  ) async {
    await open(tester);
    await searchFor(tester, 'CAT');
    expect(find.text('3 matches'), findsOneWidget);
    expect(hit(0), findsOneWidget);
    expect(hit(2), findsOneWidget);
    final first = tester.widget<Text>(
      find.descendant(of: hit(0), matching: find.byType(Text)).first,
    );
    expect(first.textSpan!.toPlainText(), 'A cat sat.');
    expect(
      find.descendant(of: hit(2), matching: find.text('Chapter 3')),
      findsOneWidget,
    );
    // Back to the contents.
    await tester.tap(button('contents'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reader-drawer-toc')), findsOneWidget);
    await close(tester);
  }, variant: _macOS);

  testWidgets('no hits says so', (tester) async {
    await open(tester);
    await searchFor(tester, 'zebra');
    expect(find.text('No matches.'), findsOneWidget);
    expect(hit(0), findsNothing);
    await close(tester);
  }, variant: _macOS);

  testWidgets('a hit opens its place, marks it and starts the search mode', (
    tester,
  ) async {
    await open(tester);
    expect(bar(), findsNothing);
    await searchFor(tester, 'cat');
    await tester.tap(hit(1));
    await tester.pumpAndSettle();
    // The drawer is closed, the engine went to the hit and marks it.
    expect(find.byKey(const ValueKey('reader-search-field')), findsNothing);
    final target = engines.single.goTos.last;
    expect(target.chapter.index, 2);
    expect(target.quote?.exact, 'Cat');
    expect(focus(), [target]);
    expect(bar(), findsOneWidget);
    expect(barText(tester), '2 / 3');
    await close(tester);
  }, variant: _macOS);

  testWidgets('next and previous move between the hits', (tester) async {
    await open(tester);
    await searchFor(tester, 'cat');
    await tester.tap(hit(0));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(button('previous')).onPressed, isNull);
    await tester.tap(button('next'));
    await tester.pumpAndSettle();
    await tester.tap(button('next'));
    await tester.pumpAndSettle();
    expect(barText(tester), '3 / 3');
    expect(tester.widget<IconButton>(button('next')).onPressed, isNull);
    final third = engines.single.goTos.last;
    expect((third.chapter.index, third.quote?.exact), (2, 'cat'));
    expect(focus(), [third]);
    await tester.tap(button('previous'));
    await tester.pumpAndSettle();
    expect(barText(tester), '2 / 3');
    expect(engines.single.goTos.last.quote?.exact, 'Cat');
    await close(tester);
  }, variant: _macOS);

  testWidgets('"Back" returns to where the reader was before the search', (
    tester,
  ) async {
    await open(tester);
    await searchFor(tester, 'cat');
    await tester.tap(hit(0));
    await tester.pumpAndSettle();
    // The engine reports the new place; the place to return stays.
    engines.single.emit(PositionChanged(engines.single.goTos.last));
    await tester.tap(button('next'));
    await tester.pumpAndSettle();
    await tester.tap(button('return'));
    await tester.pumpAndSettle();
    expect(engines.single.goTos.last, reading);
    expect(focus(), isEmpty);
    expect(bar(), findsNothing);
    await close(tester);
  }, variant: _macOS);

  testWidgets('closing the search mode stays at the hit', (tester) async {
    await open(tester);
    await searchFor(tester, 'cat');
    await tester.tap(hit(2));
    await tester.pumpAndSettle();
    final moves = engines.single.goTos.length;
    await tester.tap(button('close'));
    await tester.pumpAndSettle();
    expect(engines.single.goTos, hasLength(moves));
    expect(focus(), isEmpty);
    expect(bar(), findsNothing);
    await close(tester);
  }, variant: _macOS);

  testWidgets('in the search mode the drawer opens on the hits', (
    tester,
  ) async {
    await open(tester);
    await searchFor(tester, 'cat');
    await tester.tap(hit(0));
    await tester.pumpAndSettle();
    await tester.tap(button('results'));
    await tester.pumpAndSettle();
    expect(hit(2), findsOneWidget);
    expect(tester.widget<ListTile>(hit(0)).selected, isTrue);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'cat',
    );
    await tester.tap(hit(2));
    await tester.pumpAndSettle();
    expect(barText(tester), '3 / 3');
    await close(tester);
  }, variant: _macOS);

  testWidgets('on a phone a hit hides the menu so that the bar shows', (
    tester,
  ) async {
    await open(tester);
    // Show the menu, as a tap on the text does.
    engines.single.emit(
      const ViewTapped(position: Offset.zero, size: Size.zero),
    );
    await tester.pumpAndSettle();
    await searchFor(tester, 'cat');
    await tester.tap(hit(0));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(AppBar)).bottom, lessThanOrEqualTo(0));
    expect(bar(), findsOneWidget);
    // The menu shown again hides the bar.
    engines.single.emit(
      const ViewTapped(position: Offset.zero, size: Size.zero),
    );
    await tester.pumpAndSettle();
    expect(bar(), findsNothing);
    await close(tester);
  }, variant: _android);
}
