import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core_testing/core_testing.dart';
import 'package:fake_async/fake_async.dart';
import 'package:features_common/testing.dart';
import 'package:features_reader/src/reading_session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_api/reader_api.dart';

import 'support/fake_engine.dart';

void main() {
  const id = BookId('b1');
  late FakeBookRepository books;
  late FakeProgressRepository progress;
  late FakeBookFormatAdapter adapter;
  late List<FakeEngine> engines;
  late List<String> selected;
  late int taps;
  late List<(ReaderMark, Offset)> markTaps;

  Locator at(int chapter, double progression) => Locator(
    book: id,
    chapter: ChapterRef(href: 'chapter${chapter + 1}.xhtml', index: chapter),
    progression: progression,
  );

  setUp(() async {
    books = FakeBookRepository();
    progress = FakeProgressRepository();
    adapter = FakeBookFormatAdapter()
      ..register(
        '/x/b1.epub',
        const BookMetadata(title: 'Dune'),
        chapters: ['One.', 'Two two.', 'Three three three.'],
      );
    engines = [];
    selected = [];
    taps = 0;
    markTaps = [];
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

  ReadingSession session({BookId bookId = id, Locator? locator}) =>
      ReadingSession(
        bookId: bookId,
        locator: locator,
        openBook: OpenBook(
          adapters: [adapter],
          books: books,
          progress: progress,
        ),
        saveProgress: SaveProgress(progress: progress, clock: FakeClock()),
        engineFactory: () {
          final engine = FakeEngine();
          engines.add(engine);
          return engine;
        },
        onTextSelected: (selection) => selected.add(selection.text),
        onViewTapped: () => taps++,
        onMarkTapped: (mark, position) => markTaps.add((mark, position)),
      );

  group('start', () {
    test('opens at the start of the first chapter without a saved '
        'position', () async {
      final s = session();
      final started = await s.start();
      expect(started, isA<SessionOpened>());
      expect((started as SessionOpened).book.metadata.title, 'Dune');
      expect(engines.single.loads.single.at, isNull);
      expect(s.current, at(0, 0));
      expect(s.position.value, at(0, 0));
      await s.close();
    });

    test('resumes from the saved position', () async {
      await SaveProgress(progress: progress, clock: FakeClock())(
        at(1, 0.5),
        chapterCount: 3,
      );
      final s = session();
      await s.start();
      expect(engines.single.loads.single.at, at(1, 0.5));
      expect(s.current, at(1, 0.5));
      await s.close();
    });

    test('the locator of the route wins over the saved position', () async {
      await SaveProgress(progress: progress, clock: FakeClock())(
        at(1, 0.5),
        chapterCount: 3,
      );
      final s = session(locator: at(2, 0.25));
      await s.start();
      expect(engines.single.loads.single.at, at(2, 0.25));
      expect(s.current, at(2, 0.25));
      await s.close();
    });

    test('a missing book fails with a message and creates no engine', () async {
      final s = session(bookId: const BookId('nope'));
      final started = await s.start();
      expect(
        started,
        isA<SessionFailed>().having(
          (f) => f.message(englishStrings),
          'message',
          'This book is not in the library.',
        ),
      );
      expect(engines, isEmpty);
      await s.close();
    });

    test('closed while the engine loads: the engine is released', () async {
      final gate = Completer<void>();
      final s = ReadingSession(
        bookId: id,
        openBook: OpenBook(
          adapters: [adapter],
          books: books,
          progress: progress,
        ),
        saveProgress: SaveProgress(progress: progress, clock: FakeClock()),
        engineFactory: () => FakeEngine()..loadGate = gate,
      );
      final started = s.start();
      await pumpEventQueue();
      final engine = s.engine! as FakeEngine;
      await s.close();
      gate.complete();
      expect(await started, isA<SessionClosed>());
      expect(engine.disposed, isTrue);
    });
  });

  group('events', () {
    test('selection and taps go to the callbacks', () async {
      final s = session();
      await s.start();
      engines.single
        ..emit(TextSelected(text: 'dune', at: at(0, 0), sentence: 'Dune.'))
        ..emit(const ViewTapped(position: Offset.zero, size: Size(10, 10)));
      expect(selected, ['dune']);
      expect(taps, 1);
      await s.close();
    });

    test('a tap on a mark goes to its callback, not to the view tap', () async {
      final s = session();
      await s.start();
      final mark = ReaderMark(kind: ReaderMarkKind.cheatSheetEnd, at: at(1, 0));
      engines.single.emit(MarkTapped(mark: mark, position: const Offset(3, 4)));
      expect(markTaps, [(mark, const Offset(3, 4))]);
      expect(taps, 0);
      await s.close();
    });

    test('a position updates the position and the chapter', () async {
      final s = session();
      await s.start();
      expect(s.chapter.value, isNull);
      engines.single.emit(PositionChanged(at(2, 0.1)));
      expect(s.current, at(2, 0.1));
      expect(s.chapter.value, 2);
      await s.close();
    });

    test(
      'middle comes from the event, else from the locator (T-150)',
      () async {
        final s = session();
        await s.start();
        expect(s.middle.value, s.current);
        engines.single.emit(PositionChanged(at(2, 0.1), middle: at(2, 0.15)));
        expect(s.middle.value, at(2, 0.15));
        expect(s.current, at(2, 0.1));
        engines.single.emit(PositionChanged(at(2, 0.2)));
        expect(s.middle.value, at(2, 0.2));
        await s.close();
      },
    );
  });

  group('saving', () {
    test('saves saveDebounce after the last position', () {
      fakeAsync((async) {
        final s = session();
        unawaited(s.start());
        async.flushMicrotasks();
        engines.single.emit(PositionChanged(at(1, 0.1)));
        async.elapse(const Duration(milliseconds: 600));
        engines.single.emit(PositionChanged(at(1, 0.2)));
        async.elapse(const Duration(milliseconds: 600));
        Locator? saved;
        unawaited(progress.get(id).then((p) => saved = p?.locator));
        async.flushMicrotasks();
        expect(saved, isNull);
        async.elapse(const Duration(milliseconds: 400));
        unawaited(progress.get(id).then((p) => saved = p?.locator));
        async.flushMicrotasks();
        expect(saved, at(1, 0.2));
        unawaited(s.close());
        async.flushMicrotasks();
      });
    });

    test('flush saves at once, with the measured chapter lengths', () async {
      final s = session();
      await s.start();
      await s.measureChapters();
      expect(s.lengths.value, hasLength(3));
      engines.single.emit(PositionChanged(at(1, 0)));
      s.flush();
      await pumpEventQueue();
      final saved = await progress.get(id);
      expect(saved?.locator, at(1, 0));
      // By lengths, not by chapter count (that would be 1 / 3).
      final lengths = s.lengths.value!;
      expect(
        saved?.percent,
        closeTo(lengths[0] / lengths.reduce((a, b) => a + b), 0.001),
      );
      await s.close();
    });

    test('close saves the last position and releases the engine', () async {
      final s = session();
      await s.start();
      engines.single.emit(PositionChanged(at(2, 0.5)));
      await s.close();
      await pumpEventQueue();
      expect((await progress.get(id))?.locator, at(2, 0.5));
      expect(engines.single.disposed, isTrue);
      expect(s.isClosed, isTrue);
    });

    test('goTo moves the engine to the start of the chapter', () async {
      final s = session();
      await s.start();
      await s.goTo(at(2, 0.7).chapter);
      expect(engines.single.goTos, [at(2, 0)]);
      await s.close();
    });
  });
}
