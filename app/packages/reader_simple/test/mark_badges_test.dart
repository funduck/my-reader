import 'package:core/domain_books.dart';
import 'package:core_testing/core_testing.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';
import 'package:reader_simple/reader_simple.dart';
import 'package:reader_simple/src/mark_badges.dart';
import 'package:reader_simple/src/reader_view.dart' show ReaderView;

import 'fake_text_analyzer.dart';

const _bookId = BookId('book-1');
const _text = 'Alpha one is here.\n\nBeta two is here.\n\nGamma three is here.';

ReaderMark _mark(ReaderMarkKind kind, String exact, {int chapter = 0}) =>
    ReaderMark(
      kind: kind,
      at: Locator(
        book: _bookId,
        chapter: ChapterRef(
          href: 'chapter${chapter + 1}.xhtml',
          index: chapter,
        ),
        progression: 0,
        quote: TextQuote(exact: exact),
      ),
    );

final ReaderMark _start = _mark(ReaderMarkKind.cheatSheetStart, 'Beta two');
final ReaderMark _end = _mark(ReaderMarkKind.cheatSheetEnd, 'Gamma three');

final Finder _startIcon = find.byIcon(markIcon(ReaderMarkKind.cheatSheetStart));
final Finder _endIcon = find.byIcon(markIcon(ReaderMarkKind.cheatSheetEnd));

Future<(SimpleReaderEngine, List<ReaderEvent>)> _open(
  WidgetTester tester, {
  bool translate = false,
}) async {
  final engine = SimpleReaderEngine(analyzer: FakeTextAnalyzer())
    ..applySettings(ReaderSettings(translateOnSelect: translate));
  addTearDown(engine.dispose);
  final events = <ReaderEvent>[];
  final sub = engine.events.listen(events.add);
  addTearDown(sub.cancel);
  await engine.load(
    FakeOpenedBook(chapters: [_text, 'Other chapter.']),
    bookId: _bookId,
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Builder(builder: engine.buildView)),
    ),
  );
  await tester.pumpAndSettle();
  return (engine, events);
}

Finder _paragraph(String startsWith) => find.byWidgetPredicate(
  (w) =>
      w is SelectableText &&
      (w.textSpan?.toPlainText().startsWith(startsWith) ?? false),
);

Future<void> _tap(WidgetTester tester, Offset at) async {
  final gesture = await tester.startGesture(at);
  await tester.pump(const Duration(milliseconds: 50));
  await gesture.up();
  await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
}

void main() {
  testWidgets('without marks there is no badge', (tester) async {
    await _open(tester);
    expect(_startIcon, findsNothing);
    expect(_endIcon, findsNothing);
  });

  testWidgets('a badge stands in the margin of the paragraph of its place and '
      'the text does not move', (tester) async {
    final (engine, _) = await _open(tester);
    final before = tester.getRect(_paragraph('Beta'));

    engine.highlight(ReaderHighlights(marks: [_start, _end]));
    await tester.pumpAndSettle();

    final beta = tester.getRect(_paragraph('Beta'));
    final gamma = tester.getRect(_paragraph('Gamma'));
    expect(beta, before);
    final start = tester.getRect(_startIcon);
    final end = tester.getRect(_endIcon);
    // The start is in the start margin beside "Beta", the end in the end
    // margin beside "Gamma"; neither lies over the text.
    expect(start.right, lessThanOrEqualTo(beta.left));
    expect(start.center.dy, inInclusiveRange(beta.top, beta.bottom));
    expect(end.left, greaterThanOrEqualTo(gamma.right));
    expect(end.center.dy, inInclusiveRange(gamma.top, gamma.bottom));
  });

  test('the two kinds differ in shape and in words', () {
    expect(
      markIcon(ReaderMarkKind.cheatSheetStart),
      isNot(markIcon(ReaderMarkKind.cheatSheetEnd)),
    );
    expect(
      markLabel(ReaderMarkKind.cheatSheetStart),
      'Cheat sheet starts here',
    );
    expect(markLabel(ReaderMarkKind.cheatSheetEnd), 'Cheat sheet ends here');
  });

  testWidgets('the badges are announced to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    final (engine, _) = await _open(tester);
    engine.highlight(ReaderHighlights(marks: [_start, _end]));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Cheat sheet starts here'), findsOneWidget);
    expect(find.bySemanticsLabel('Cheat sheet ends here'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a mark of another chapter is not drawn; marks can be taken '
      'off', (tester) async {
    final (engine, _) = await _open(tester);
    engine.highlight(
      ReaderHighlights(
        marks: [_mark(ReaderMarkKind.cheatSheetStart, 'Beta', chapter: 1)],
      ),
    );
    await tester.pumpAndSettle();
    expect(_startIcon, findsNothing);

    engine.highlight(ReaderHighlights(marks: [_start]));
    await tester.pumpAndSettle();
    expect(_startIcon, findsOneWidget);

    engine.highlight(ReaderHighlights.none);
    await tester.pumpAndSettle();
    expect(_startIcon, findsNothing);
  });

  testWidgets('a tap on a badge gives MarkTapped and no ViewTapped', (
    tester,
  ) async {
    final (engine, events) = await _open(tester);
    engine.highlight(ReaderHighlights(marks: [_start, _end]));
    await tester.pumpAndSettle();

    final center = tester.getCenter(_endIcon);
    await _tap(tester, center);

    expect(events.whereType<ViewTapped>(), isEmpty);
    expect(events.whereType<TextSelected>(), isEmpty);
    final tapped = events.whereType<MarkTapped>().single;
    expect(tapped.mark, _end);
    expect((tapped.position - center).distance, lessThan(1));
  });

  testWidgets('a tap on a word beside a badge is a ViewTapped as before', (
    tester,
  ) async {
    final (engine, events) = await _open(tester);
    engine.highlight(ReaderHighlights(marks: [_start]));
    await tester.pumpAndSettle();

    final at = tester.getCenter(_paragraph('Beta'));
    await _tap(tester, at);

    expect(events.whereType<MarkTapped>(), isEmpty);
    expect(events.whereType<ViewTapped>(), [
      ViewTapped(position: at, size: tester.getSize(find.byType(ReaderView))),
    ]);
  });

  testWidgets('a hold on a word beside a badge still selects it', (
    tester,
  ) async {
    final (engine, events) = await _open(tester, translate: true);
    engine.highlight(ReaderHighlights(marks: [_start]));
    await tester.pumpAndSettle();

    final at = tester.getTopLeft(_paragraph('Beta')) + const Offset(8, 8);
    final gesture = await tester.startGesture(at);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 10));
    await gesture.up();
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));

    expect(events.whereType<MarkTapped>(), isEmpty);
    expect(events.whereType<ViewTapped>(), isEmpty);
    expect(events.whereType<TextSelected>().map((e) => e.text), ['Beta']);
  });
}
