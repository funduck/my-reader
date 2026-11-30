import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_reader/src/cheat_sheet_marks.dart';
import 'package:features_reader/src/reader_highlights_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_api/reader_api.dart';

import 'support/fake_engine.dart';

void main() {
  const id = BookId('b1');
  Locator at(int chapter, double progression) => Locator(
    book: id,
    chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
    progression: progression,
  );

  CheatSheetSnapshot snapshot({Locator? from, Locator? to, int hour = 12}) =>
      CheatSheetSnapshot(
        book: id,
        shownAt: DateTime.utc(2024, 5, 1, hour),
        lemmas: const ['cargo'],
        from: from,
        to: to,
      );

  ReaderMark start(Locator at) =>
      ReaderMark(kind: ReaderMarkKind.cheatSheetStart, at: at);
  ReaderMark end(Locator at) =>
      ReaderMark(kind: ReaderMarkKind.cheatSheetEnd, at: at);

  group('cheatSheetMarks', () {
    test('no snapshot, no marks', () {
      expect(cheatSheetMarks(null), isEmpty);
    });

    test('a snapshot saved before T-132 has no marks', () {
      expect(cheatSheetMarks(snapshot()), isEmpty);
    });

    test('from and to give a start and an end mark', () {
      final marks = cheatSheetMarks(snapshot(from: at(1, 0.2), to: at(1, 0.6)));
      expect(marks, [start(at(1, 0.2)), end(at(1, 0.6))]);
    });

    test('without to there is the start mark only', () {
      expect(cheatSheetMarks(snapshot(from: at(1, 0.2))), [start(at(1, 0.2))]);
    });

    test('to without from gives nothing: the menu would have nowhere to '
        'open', () {
      expect(cheatSheetMarks(snapshot(to: at(1, 0.6))), isEmpty);
    });
  });

  group('CheatSheetMarksSource', () {
    late FakeCheatSheetLog log;
    late List<List<ReaderMark>> reported;
    late CheatSheetMarksSource source;

    setUp(() {
      log = FakeCheatSheetLog();
      reported = [];
      source = CheatSheetMarksSource(
        book: id,
        cheatSheets: () => log,
        onChanged: reported.add,
      );
    });

    tearDown(() => source.dispose());

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('reports the marks of the last snapshot and its from', () async {
      await log.save(snapshot(from: at(0, 0.1), to: at(0, 0.3)));
      source.start();
      await settle();
      expect(reported, [
        [start(at(0, 0.1)), end(at(0, 0.3))],
      ]);
      expect(source.openAt, at(0, 0.1));
    });

    test('a new snapshot replaces the marks', () async {
      source.start();
      await log.save(snapshot(from: at(0, 0.1), to: at(0, 0.3)));
      await settle();
      await log.save(snapshot(from: at(1, 0.5), to: at(1, 0.9), hour: 13));
      await settle();
      expect(reported.last, [start(at(1, 0.5)), end(at(1, 0.9))]);
      expect(source.openAt, at(1, 0.5));
    });

    test('an old snapshot without from and to takes the marks off', () async {
      source.start();
      await log.save(snapshot(from: at(0, 0.1), to: at(0, 0.3)));
      await settle();
      await log.save(snapshot(hour: 13));
      await settle();
      expect(reported.last, isEmpty);
      expect(source.openAt, isNull);
    });

    test(
      'nothing is reported without a snapshot or for the same marks',
      () async {
        source.start();
        await settle();
        expect(reported, isEmpty);
        await log.save(snapshot(from: at(0, 0.1), to: at(0, 0.3)));
        await settle();
        // Other words, the same piece: the marks stay as they were.
        await log.save(snapshot(from: at(0, 0.1), to: at(0, 0.3), hour: 13));
        await settle();
        expect(reported, hasLength(1));
      },
    );

    test('a log that cannot be fetched leaves the reader without marks', () {
      final broken = CheatSheetMarksSource(
        book: id,
        cheatSheets: () => throw StateError('not wired'),
        onChanged: reported.add,
      )..start();
      expect(reported, isEmpty);
      expect(broken.openAt, isNull);
    });

    test('nothing is reported after dispose', () async {
      source.start();
      await source.dispose();
      await log.save(snapshot(from: at(0, 0.1)));
      await settle();
      expect(reported, isEmpty);
    });
  });

  group('marks in the highlights', () {
    final marks = [start(at(0, 0.1)), end(at(0, 0.3))];

    test('composeHighlights passes the marks on, whatever the switches', () {
      final h = composeHighlights(
        cheatSheetMarks: marks,
        prefs: const HighlightPrefs(enabled: false),
      );
      expect(h.marks, marks);
      expect(h.ranges, isEmpty);
      expect(h.words, isEmpty);
      expect(composeHighlights(), ReaderHighlights.none);
    });

    test('the controller sends the marks once attached and replaces them', () {
      final engine = FakeEngine();
      final controller = ReaderHighlightsController(
        profiles: FakeProfileRepository(),
        wordSource: (_) => throw StateError('not wired'),
        difficultTracker: (_, _) => throw StateError('not wired'),
      )..cheatSheetMarksChanged(marks);
      expect(engine.highlights, isEmpty);

      controller.attach(engine);
      expect(engine.highlights.single.marks, marks);

      controller.cheatSheetMarksChanged([start(at(2, 0))]);
      expect(engine.highlights.last.marks, [start(at(2, 0))]);

      controller.cheatSheetMarksChanged(const []);
      expect(engine.highlights.last, ReaderHighlights.none);

      controller
        ..cheatSheetMarksChanged(const [])
        ..dispose();
      expect(
        engine.highlights,
        hasLength(3),
        reason: 'the same set is not resent',
      );
    });
  });
}
