import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';
import 'package:reader_simple/reader_simple.dart';
import 'package:reader_simple/src/block_view.dart';
import 'package:reader_simple/src/chapter_pages.dart' show pageTurnDuration;
import 'package:reader_simple/src/image_size.dart';
import 'package:reader_simple/src/interactions.dart';
import 'package:reader_simple/src/pagination.dart';
import 'package:reader_simple/src/position.dart';
import 'package:reader_simple/src/reader_style.dart';
import 'package:reader_simple/src/simple_reader_engine.dart'
    show positionInterval;

import 'fake_text_analyzer.dart';

const _bookId = BookId('book-1');

/// Paragraphs of different lengths with unique words `c<chapter>-p<p>-w<w>`.
ContentDocument _chapterDoc(int chapter, {int paragraphs = 30}) =>
    ContentDocument([
      for (var p = 0; p < paragraphs; p++)
        ParagraphBlock([
          TextInline(
            [for (var w = 0; w < 20 + (p * 37) % 140; w++) 'c$chapter-p$p-w$w']
                .join(' '),
          ),
        ]),
    ]);

/// A PNG header of [width] × [height]: enough for `imageSizeOf`.
Uint8List _png(int width, int height) {
  final bytes = ByteData(40);
  const magic = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (var i = 0; i < magic.length; i++) {
    bytes.setUint8(i, magic[i]);
  }
  bytes
    ..setUint32(16, width)
    ..setUint32(20, height);
  return bytes.buffer.asUint8List();
}

class _Book implements OpenedBook {
  new(this._docs, {this.resources = const {}})
    : spine = [
        for (var i = 0; i < _docs.length; i++)
          ChapterRef(href: 'c$i.xhtml', index: i),
      ];

  final List<ContentDocument> _docs;
  final Map<String, Uint8List> resources;

  @override
  final List<ChapterRef> spine;

  @override
  List<TocEntry> get toc => const [];

  @override
  Future<ContentDocument> chapter(ChapterRef ref) async => _docs[ref.index];

  @override
  Future<Uint8List> resource(String href) async =>
      resources[href] ?? (throw const FormatException('no resource'));

  @override
  Future<void> close() async {}
}

const _pages = ReaderSettings(pages: true);

class _Opened {
  new(this.engine, this.events);

  final SimpleReaderEngine engine;
  final List<ReaderEvent> events;

  List<Locator> get positions => [
    for (final e in events)
      if (e is PositionChanged) e.locator,
  ];
}

Future<_Opened> _open(
  WidgetTester tester, {
  OpenedBook? book,
  Locator? at,
  ReaderSettings settings = _pages,
  EdgeInsets insets = EdgeInsets.zero,
}) async {
  final engine = SimpleReaderEngine(analyzer: FakeTextAnalyzer());
  final events = <ReaderEvent>[];
  final sub = engine.events.listen(events.add);
  addTearDown(() async {
    await sub.cancel();
    await engine.dispose();
  });
  engine.applySettings(settings);
  await engine.load(
    book ?? _Book([_chapterDoc(0), _chapterDoc(1)]),
    bookId: _bookId,
    at: at,
  );
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(padding: insets),
        child: child!,
      ),
      home: Scaffold(body: Builder(builder: engine.buildView)),
    ),
  );
  await tester.pump();
  await tester.pump(positionInterval);
  return _Opened(engine, events);
}

/// The text boxes of the blocks of the page on the screen, top to bottom.
List<RenderEditable> _visibleEditables(WidgetTester tester) {
  final width = tester.getSize(find.byType(Scaffold)).width;
  final result = <RenderEditable>[];
  for (final element in find.byType(BlockView).evaluate()) {
    final box = element.renderObject! as RenderBox;
    final x = box.localToGlobal(Offset.zero).dx;
    // The neighbours of the page are built to the left and to the right.
    if (x < 0 || x >= width) continue;
    final editable = _editable(box);
    if (editable != null) result.add(editable);
  }
  return result..sort(
    (a, b) => a
        .localToGlobal(Offset.zero)
        .dy
        .compareTo(b.localToGlobal(Offset.zero).dy),
  );
}

/// The page number under the pages: `(page, count)`.
(int, int) _pageNumber(WidgetTester tester) {
  final text = tester.widget<Text>(find.byKey(const Key('page-number'))).data!;
  final parts = text.split(' / ');
  return (int.parse(parts[0]), int.parse(parts[1]));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  // Past the wait for a second tap and the position throttle.
  await tester.pump(positionInterval);
}

Future<void> _tapAt(WidgetTester tester, double xFraction) async {
  final size = tester.getSize(find.byType(Scaffold));
  await tester.tapAt(Offset(size.width * xFraction, size.height / 2));
  await _settle(tester);
}

BlockPosition _hint(Locator l) {
  final parts = l.engineHint!.split(':');
  return BlockPosition(int.parse(parts[3]), int.parse(parts[4]));
}

/// The first `RenderEditable` at or below [root].
RenderEditable? _editable(RenderObject root) {
  if (root is RenderEditable) return root;
  RenderEditable? found;
  root.visitChildren((child) => found ??= _editable(child));
  return found;
}

void main() {
  group('ChapterLayout', () {
    // Everything a block can be, at a few sizes: the measured heights and
    // lines must be those of the widgets, or a page would cut a line.
    final doc = ContentDocument([
      const HeadingBlock(
        level: 1,
        inlines: [TextInline('A heading long enough to wrap twice')],
      ),
      ParagraphBlock([
        const TextInline('Plain text, '),
        const ItalicInline([TextInline('italic, ')]),
        const BoldInline([TextInline('bold and ')]),
        const LinkInline(href: 'x', children: [TextInline('a link. ')]),
        TextInline(List.filled(60, 'word').join(' ')),
      ]),
      const ParagraphBlock([TextInline('')]),
      ListBlock(
        ordered: true,
        items: [
          [TextInline(List.filled(30, 'item').join(' '))],
          const [TextInline('short')],
        ],
      ),
      QuoteBlock([
        ParagraphBlock([TextInline(List.filled(40, 'quoted').join(' '))]),
        const HeadingBlock(level: 3, inlines: [TextInline('Inside')]),
      ]),
      const ImageBlock(src: 'img.png', alt: 'An image'),
      const ImageBlock(src: 'broken.png', alt: 'Broken'),
    ]);

    for (final (fontSize, lineHeight, width) in [
      (18.0, 1.5, 612.0),
      (14.0, 1.2, 320.0),
      (27.0, 2.0, 500.0),
    ]) {
      testWidgets('matches the widgets at $fontSize/$lineHeight/$width', (
        tester,
      ) async {
        final style = ReaderStyle.fromSettings(
          ReaderSettings(fontSize: fontSize, lineHeight: lineHeight),
        );
        const natural = {'img.png': Size(1000, 400), 'broken.png': null};
        const pageHeight = 500.0;
        late ChapterLayout layout;
        final keys = [for (final _ in doc.blocks) GlobalKey()];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Builder(
                  builder: (context) {
                    layout = ChapterLayout.measure(
                      document: doc,
                      style: style,
                      environment: TextEnvironment.of(context),
                      width: width,
                      pageHeight: pageHeight,
                      images: natural,
                    );
                    return Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < doc.blocks.length; i++)
                              BlockView(
                                key: keys[i],
                                block: doc.blocks[i],
                                index: i,
                                style: style,
                                loadResource: (_) async => Uint8List(0),
                                interactions: _NoInteractions(),
                                pagedImages: const PagedImages(
                                  natural: natural,
                                  pageHeight: pageHeight,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < doc.blocks.length; i++) {
          final box = tester.renderObject<RenderBox>(find.byKey(keys[i]));
          expect(
            layout.heights[i],
            moreOrLessEquals(box.size.height, epsilon: 0.01),
            reason: 'height of block $i',
          );
          final lines = layout.lines[i];
          if (lines == null) continue;
          final editable = _editable(box)!;
          final origin = editable.localToGlobal(Offset.zero, ancestor: box);
          for (final line in lines) {
            final at = editable.getPositionForPoint(
              editable.localToGlobal(Offset(1, line.top - origin.dy + 1)),
            );
            expect(at.offset, line.start, reason: 'line of block $i');
          }
          if (lines.isNotEmpty) {
            expect(
              lines.last.bottom + ReaderStyle.blockPadding,
              moreOrLessEquals(box.size.height, epsilon: 0.01),
            );
          }
        }
        // The image is scaled to the column, the broken one keeps room for
        // its caption.
        expect(
          layout.heights[5],
          moreOrLessEquals(
            400 * (width - 32) / 1000 + 2 * ReaderStyle.blockPadding,
            epsilon: 0.01,
          ),
        );
      });
    }

    test('pages end on a line and are no taller than a page', () {
      TestWidgetsFlutterBinding.ensureInitialized();
      final layout = ChapterLayout.measure(
        document: _chapterDoc(0),
        style: ReaderStyle.fromSettings(const ReaderSettings()),
        environment: const TextEnvironment(
          base: TextStyle(),
          widthBasis: TextWidthBasis.parent,
          heightBehavior: null,
          scaler: TextScaler.noScaling,
          bold: false,
          direction: TextDirection.ltr,
        ),
        width: 400,
        pageHeight: 300,
        images: const {},
      );
      expect(layout.pageCount, greaterThan(5));
      final ends = <double>{
        for (var b = 0; b < layout.tops.length; b++) ...[
          layout.tops[b] + layout.heights[b],
          for (final l in layout.lines[b]!) ...[
            layout.tops[b] + l.top,
            layout.tops[b] + l.bottom,
          ],
        ],
      };
      for (var p = 0; p < layout.pageCount; p++) {
        final page = layout.page(p);
        expect(page.bottom - page.top, lessThanOrEqualTo(300.01));
        // A page starts at the top of a line: T-172 takes the padding of
        // the block off the top and the bottom of a page.
        expect(ends, contains(page.top), reason: 'page $p');
        if (p + 1 < layout.pageCount) {
          expect(ends, contains(page.bottom), reason: 'bottom of page $p');
        }
        // Every page but the last is filled to within one line.
        if (p + 1 < layout.pageCount) {
          expect(page.bottom - page.top, greaterThan(300 - 18 * 1.5 - 17));
        }
      }
      expect(
        layout.page(layout.pageCount - 1).bottom,
        layout.total - ReaderStyle.blockPadding,
      );
      // The top of a line is on the page that shows it.
      const at = BlockPosition(12, 200);
      final page = layout.page(layout.pageAt(layout.yOf(at)));
      expect(layout.yOf(at), inInclusiveRange(page.top, page.bottom));
      expect(layout.positionAt(layout.yOf(at))!.position.block, at.block);
    });

    test('a line taller than a page is cut at the page height', () {
      TestWidgetsFlutterBinding.ensureInitialized();
      final layout = ChapterLayout.measure(
        document: _chapterDoc(0, paragraphs: 3),
        style: ReaderStyle.fromSettings(const ReaderSettings(fontSize: 40)),
        environment: const TextEnvironment(
          base: TextStyle(),
          widthBasis: TextWidthBasis.parent,
          heightBehavior: null,
          scaler: TextScaler.noScaling,
          bold: false,
          direction: TextDirection.ltr,
        ),
        width: 400,
        pageHeight: 30,
        images: const {},
      );
      // A page ends at the page height inside a line, or at the line's end.
      // The padding of the blocks is not shown, the rest is cut in pages of
      // at most 30 px.
      final shown =
          layout.total - 2 * ReaderStyle.blockPadding * layout.tops.length;
      expect(layout.pageCount, greaterThanOrEqualTo((shown / 30).ceil()));
      for (var p = 0; p < layout.pageCount; p++) {
        final page = layout.page(p);
        expect(page.bottom - page.top, inInclusiveRange(0.01, 30.02));
      }
    });
  });

  group('imageSizeOf', () {
    test('reads PNG, GIF and JPEG headers', () {
      expect(imageSizeOf(_png(640, 480)), const Size(640, 480));
      final gif = Uint8List(32)
        ..setAll(0, 'GIF89a'.codeUnits)
        ..[6] = 0x20
        ..[8] = 0x10;
      expect(imageSizeOf(gif), const Size(32, 16));
      final jpeg = Uint8List.fromList([
        0xFF, 0xD8, //
        0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, // APP0 of 2 bytes
        0xFF, 0xC0, 0x00, 0x11, 0x08, 0x01, 0x2C, 0x02, 0x58, // 600 × 300
        ...List.filled(30, 0),
      ]);
      expect(imageSizeOf(jpeg), const Size(600, 300));
      expect(imageSizeOf(Uint8List(40)), isNull);
      expect(imageSizeOf(Uint8List(3)), isNull);
    });
  });

  group('pages', () {
    testWidgets('open on the first page with the page count', (tester) async {
      await _open(tester);
      final (page, count) = _pageNumber(tester);
      expect(page, 1);
      expect(count, greaterThan(3));
      expect(find.byType(PageView), findsOneWidget);
    });

    testWidgets('a tap on a side quarter turns the page at once', (
      tester,
    ) async {
      final opened = await _open(tester);
      final size = tester.getSize(find.byType(Scaffold));
      await tester.tapAt(Offset(size.width * 0.9, size.height / 2));
      await tester.pump();
      await tester.pump(pageTurnDuration);
      await tester.pump();
      expect(_pageNumber(tester).$1, 2);
      await _settle(tester);
      await _tapAt(tester, 0.9);
      expect(_pageNumber(tester).$1, 3);
      await _tapAt(tester, 0.1);
      expect(_pageNumber(tester).$1, 2);
      expect(opened.events.whereType<ViewTapped>(), isEmpty);
      // The middle shows the menu, as before.
      await _tapAt(tester, 0.5);
      expect(_pageNumber(tester).$1, 2);
      expect(opened.events.whereType<ViewTapped>(), hasLength(1));
    });

    testWidgets('without edgeTaps a side tap is a ViewTapped', (tester) async {
      final opened = await _open(
        tester,
        settings: _pages.copyWith(edgeTaps: false),
      );
      await _tapAt(tester, 0.9);
      expect(_pageNumber(tester).$1, 1);
      expect(opened.events.whereType<ViewTapped>(), hasLength(1));
    });

    testWidgets('a swipe turns the page, on the text and beside it', (
      tester,
    ) async {
      final opened = await _open(tester);
      final size = tester.getSize(find.byType(Scaffold));
      Future<void> swipe(double x, double dx) async {
        await tester.dragFrom(
          Offset(size.width * x, size.height / 3),
          Offset(size.width * dx, 0),
        );
        await _settle(tester);
      }

      await swipe(0.7, -0.6);
      expect(_pageNumber(tester).$1, 2);
      await swipe(0.7, -0.6);
      expect(_pageNumber(tester).$1, 3);
      await swipe(0.3, 0.6);
      expect(_pageNumber(tester).$1, 2);
      // Beside the column.
      await swipe(0.03, 0.6);
      expect(_pageNumber(tester).$1, 1);
      // A short slow drag springs back; a vertical one does nothing.
      await swipe(0.6, -0.1);
      expect(_pageNumber(tester).$1, 1);
      await tester.dragFrom(
        Offset(size.width / 2, size.height / 2),
        const Offset(0, -200),
      );
      await _settle(tester);
      expect(_pageNumber(tester).$1, 1);
      expect(opened.engine.hasSelection, isFalse);
    });

    testWidgets('keys turn pages', (tester) async {
      await _open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await _settle(tester);
      expect(_pageNumber(tester).$1, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(tester);
      expect(_pageNumber(tester).$1, 3);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await _settle(tester);
      expect(_pageNumber(tester).$1, 2);
    });

    testWidgets('the page shows the text of its place in the chapter', (
      tester,
    ) async {
      final opened = await _open(tester);
      await _tapAt(tester, 0.9);
      final locator = opened.positions.last;
      final at = _hint(locator);
      expect(at.block > 0 || at.offset > 0, isTrue);
      // The first word of the page is on screen, the last of the previous
      // page is not.
      final word = locator.quote!.exact.split(' ').first;
      expect(find.textContaining(word, findRichText: true), findsWidgets);
      // Reopened at that place, the same page is shown.
      final page = _pageNumber(tester).$1;
      await tester.pumpWidget(const SizedBox());
      final again = await _open(tester, at: locator);
      expect(_pageNumber(tester).$1, page);
      expect(_hint(again.positions.first), at);
    });

    testWidgets('past the last page the next chapter opens', (tester) async {
      final opened = await _open(tester);
      final count = _pageNumber(tester).$2;
      for (var i = 0; i < count; i++) {
        await _tapAt(tester, 0.9);
      }
      expect(
        opened.events.whereType<ChapterFinished>().single.chapter.index,
        0,
      );
      expect(_pageNumber(tester).$1, 1);
      expect(opened.positions.last.chapter.index, 1);
      // Back from the first page: the end of chapter 0.
      await _tapAt(tester, 0.1);
      await _settle(tester);
      expect(opened.positions.last.chapter.index, 0);
      expect(_pageNumber(tester).$1, greaterThan(1));
    });

    testWidgets('switching to scrolling keeps the place', (tester) async {
      final opened = await _open(tester);
      await _tapAt(tester, 0.9);
      await _tapAt(tester, 0.9);
      final at = _hint(opened.positions.last);
      opened.engine.applySettings(const ReaderSettings());
      await _settle(tester);
      expect(find.byType(PageView), findsNothing);
      expect(_hint(opened.engine.currentLocator()!), at);
      opened.engine.applySettings(_pages);
      await _settle(tester);
      expect(_hint(opened.engine.currentLocator()!), at);
    });

    testWidgets('a bigger font lays the chapter out again', (tester) async {
      final opened = await _open(tester);
      await _tapAt(tester, 0.9);
      await _tapAt(tester, 0.9);
      final (_, count) = _pageNumber(tester);
      final at = _hint(opened.positions.last);
      opened.engine.applySettings(_pages.copyWith(fontSize: 26));
      await _settle(tester);
      expect(_pageNumber(tester).$2, greaterThan(count));
      // The line that was on top is still on the page.
      final now = _hint(opened.engine.currentLocator()!);
      expect(now.block, at.block);
      expect(now.offset, lessThanOrEqualTo(at.offset));
    });

    testWidgets('a page height that changes and comes back keeps the page', (
      tester,
    ) async {
      // On Android the window may be shorter for a few frames when the app
      // comes back (the system bars); the page must not move back.
      addTearDown(tester.view.reset);
      final size = tester.view.physicalSize;
      final ratio = tester.view.devicePixelRatio;
      final opened = await _open(tester);
      for (var i = 0; i < 3; i++) {
        await _tapAt(tester, 0.9);
      }
      for (final shorter in [7.0, 19.0, 33.0, 51.0]) {
        final page = _pageNumber(tester).$1;
        final at = _hint(opened.engine.currentLocator()!);
        tester.view.physicalSize = size - Offset(0, shorter * ratio) as Size;
        await _settle(tester);
        // The line on top is still on the page while it is shorter.
        expect(_hint(opened.engine.currentLocator()!), at);
        tester.view.physicalSize = size;
        await _settle(tester);
        expect(_pageNumber(tester).$1, page, reason: '$shorter px');
        expect(_hint(opened.engine.currentLocator()!), at);
        expect(_hint(opened.positions.last), at);
      }
    });

    for (final (topPadding, bottomPadding) in [(48.0, 0.0), (0.0, 48.0)]) {
      testWidgets(
        'top $topPadding, bottom $bottomPadding shortens the page and adds '
        'pages',
        (tester) async {
          final opened = await _open(tester);
          final (_, count) = _pageNumber(tester);
          final pageView = find.byType(PageView);
          final height = tester.getSize(pageView).height;
          final top = tester.getTopLeft(pageView).dy;
          opened.engine.applySettings(
            _pages.copyWith(
              topPadding: topPadding,
              bottomPadding: bottomPadding,
            ),
          );
          await _settle(tester);
          expect(tester.getSize(pageView).height, height - 48);
          expect(tester.getTopLeft(pageView).dy, top + topPadding);
          expect(_pageNumber(tester).$2, greaterThan(count));
        },
      );
    }

    group('top and bottom margins apart (T-173)', () {
      const insets = EdgeInsets.only(top: 40, bottom: 24);
      final settings = _pages.copyWith(topPadding: 8, bottomPadding: 24);

      testWidgets('the first line is 8 px from the top of the view', (
        tester,
      ) async {
        await _open(tester, settings: settings, insets: insets);
        expect(tester.getTopLeft(find.byType(PageView)).dy, 8);
        final first = _visibleEditables(tester).first;
        expect(
          first.localToGlobal(Offset.zero).dy,
          moreOrLessEquals(8, epsilon: 0.01),
        );
      });

      testWidgets('the number stands 24 px under the page', (tester) async {
        await _open(tester, settings: settings, insets: insets);
        final pageBottom = tester.getBottomLeft(find.byType(PageView)).dy;
        final numberTop = tester
            .getTopLeft(find.byKey(const Key('page-number')))
            .dy;
        expect(numberTop - pageBottom, moreOrLessEquals(24, epsilon: 1));
      });

      testWidgets('the page is the view less both margins, the number and '
          'the bottom inset', (tester) async {
        await _open(tester, settings: settings, insets: insets);
        final view = tester.getSize(find.byType(Scaffold)).height;
        final number = tester.getSize(find.byKey(const Key('page-number')));
        expect(
          tester.getSize(find.byType(PageView)).height,
          moreOrLessEquals(
            view - 8 - 24 - number.height - insets.bottom,
            epsilon: 0.01,
          ),
        );
      });
    });

    group('vertical margins (T-172)', () {
      const insets = EdgeInsets.only(top: 40, bottom: 24);

      for (final margin in [0.0, 16.0]) {
        testWidgets('the first line is $margin px from the top edge', (
          tester,
        ) async {
          await _open(
            tester,
            settings: _pages.copyWith(
              topPadding: margin,
              bottomPadding: margin,
            ),
            insets: insets,
          );
          // Nothing of the system inset or of the padding of the block is
          // added above the first line.
          expect(tester.getTopLeft(find.byType(PageView)).dy, margin);
          final first = _visibleEditables(tester).first;
          expect(
            first.localToGlobal(Offset.zero).dy,
            moreOrLessEquals(margin, epsilon: 0.01),
          );
        });

        testWidgets('the number stands $margin px under the page', (
          tester,
        ) async {
          await _open(
            tester,
            settings: _pages.copyWith(
              topPadding: margin,
              bottomPadding: margin,
            ),
            insets: insets,
          );
          final pageBottom = tester.getBottomLeft(find.byType(PageView)).dy;
          final numberTop = tester
              .getTopLeft(find.byKey(const Key('page-number')))
              .dy;
          expect(numberTop - pageBottom, moreOrLessEquals(margin, epsilon: 1));
        });

        testWidgets(
          'pages of whole blocks: first line at the top, last line $margin px '
          'above the number',
          (tester) async {
            tester.view
              ..devicePixelRatio = 1
              ..physicalSize = const Size(400, 800);
            addTearDown(tester.view.reset);
            final book = _Book([
              ContentDocument([
                for (var i = 0; i < 60; i++)
                  ParagraphBlock([TextInline('short block $i')]),
              ]),
            ]);
            await _open(
              tester,
              book: book,
              settings: _pages.copyWith(
                topPadding: margin,
                bottomPadding: margin,
              ),
              insets: insets,
            );
            // Make the page hold exactly five blocks, so that no room is
            // left under the last line.
            final block = tester.getSize(find.byType(BlockView).first).height;
            final number = tester.getSize(find.byKey(const Key('page-number')));
            const blocks = 5;
            final pageHeight = blocks * block - 2 * ReaderStyle.blockPadding;
            tester.view.physicalSize = Size(
              400,
              pageHeight + 2 * margin + number.height + insets.bottom,
            );
            await _settle(tester);
            for (var page = 0; page < 3; page++) {
              final lines = _visibleEditables(tester);
              expect(lines, hasLength(blocks), reason: 'page $page');
              expect(
                lines.first.localToGlobal(Offset.zero).dy,
                moreOrLessEquals(margin, epsilon: 0.01),
                reason: 'first line of page $page',
              );
              final last = lines.last;
              final lastBottom = last
                  .localToGlobal(Offset(0, last.size.height))
                  .dy;
              final numberTop = tester
                  .getTopLeft(find.byKey(const Key('page-number')))
                  .dy;
              expect(
                numberTop - lastBottom,
                moreOrLessEquals(margin, epsilon: 0.5),
                reason: 'last line of page $page',
              );
              await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
              await _settle(tester);
            }
          },
        );

        testWidgets('the page is what is left, $margin px', (tester) async {
          await _open(
            tester,
            settings: _pages.copyWith(
              topPadding: margin,
              bottomPadding: margin,
            ),
            insets: insets,
          );
          final view = tester.getSize(find.byType(Scaffold)).height;
          final number = tester.getSize(find.byKey(const Key('page-number')));
          expect(
            tester.getSize(find.byType(PageView)).height,
            moreOrLessEquals(
              view - 2 * margin - number.height - insets.bottom,
              epsilon: 0.01,
            ),
          );
          // Only the bottom inset stays under the number.
          expect(
            tester.getBottomLeft(find.byKey(const Key('page-number'))).dy,
            moreOrLessEquals(view - insets.bottom, epsilon: 0.01),
          );
        });
      }
    });

    testWidgets('an image gets its natural size, scaled down', (tester) async {
      final book = _Book(
        [
          ContentDocument([
            const ImageBlock(src: 'a.png', alt: 'A'),
            ..._chapterDoc(0, paragraphs: 3).blocks,
          ]),
        ],
        resources: {'a.png': _png(2000, 1000)},
      );
      await _open(tester, book: book);
      final image = tester.getSize(find.byType(Image));
      const width = 18 * ReaderStyle.maxColumnEms - 32;
      expect(image.width, moreOrLessEquals(width, epsilon: 0.01));
      expect(image.height, moreOrLessEquals(width / 2, epsilon: 0.01));
    });
  });
}

class _NoInteractions implements TextInteractions {
  @override
  void selectionChanged(TextTarget target, {required bool active}) {}

  @override
  void textSelected(TextTarget target, int start, int end) {}
}
