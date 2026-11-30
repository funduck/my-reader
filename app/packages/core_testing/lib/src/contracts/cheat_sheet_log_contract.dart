import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:test/test.dart';

CheatSheetSnapshot _snapshot(
  String book,
  DateTime at, {
  List<String> lemmas = const ['spice', 'flow'],
}) => CheatSheetSnapshot(book: BookId(book), shownAt: at, lemmas: lemmas);

/// Behaviour every [CheatSheetLog] must have.
///
/// [create] returns a fresh, empty log for each test.
void cheatSheetLogContract(FutureOr<CheatSheetLog> Function() create) {
  group('CheatSheetLog contract', () {
    late CheatSheetLog log;
    const a = BookId('a');
    const b = BookId('b');
    final t0 = DateTime.utc(2024);

    setUp(() async => log = await create());

    test('watch emits null while nothing was saved', () async {
      expect(await log.watch(a).first, isNull);
    });

    test('save then watch returns an equal snapshot', () async {
      final s = _snapshot('a', t0);
      await log.save(s);
      final back = await log.watch(a).first;
      expect(back, s);
      expect(back?.shownAt.isUtc, isTrue);
    });

    test('the order and the content of the words are kept', () async {
      final s = _snapshot(
        'a',
        t0,
        lemmas: const ['give up', 'zebra', 'apple', 'Ünï'],
      );
      await log.save(s);
      expect((await log.watch(a).first)?.lemmas, [
        'give up',
        'zebra',
        'apple',
        'Ünï',
      ]);
    });

    test('the piece and the whole rows are kept', () async {
      Locator place(double progression) => Locator(
        book: a,
        chapter: const ChapterRef(href: 'c2.xhtml', index: 2),
        progression: progression,
        quote: const TextQuote(exact: 'spice', prefix: 'the ', suffix: ' must'),
      );
      final s = CheatSheetSnapshot(
        book: a,
        shownAt: t0,
        lemmas: const ['spice', 'give up'],
        from: place(0.1),
        to: place(0.6),
        items: const [
          CheatSheetItem(
            text: 'spice',
            kind: CheatSheetItemKind.word,
            level: CefrLevel.c1,
            example: 'The spice must flow.',
            zipf: 3.4,
            lookupCount: 2,
          ),
          CheatSheetItem(
            text: 'give up',
            kind: CheatSheetItemKind.expression,
            level: CefrLevel.b2,
            translation: 'сдаться',
          ),
        ],
      );
      await log.save(s);
      final back = await log.watch(a).first;
      expect(back, s);
      expect(back?.from, place(0.1));
      expect(back?.to, place(0.6));
      expect(back?.items.map((i) => i.text), ['spice', 'give up']);
    });

    test('a snapshot without a piece reads with null ends, no rows', () async {
      await log.save(_snapshot('a', t0));
      final back = await log.watch(a).first;
      expect(back?.from, isNull);
      expect(back?.to, isNull);
      expect(back?.items, isEmpty);
    });

    test('an empty list is a snapshot, not null', () async {
      final s = _snapshot('a', t0, lemmas: const []);
      await log.save(s);
      expect(await log.watch(a).first, s);
    });

    test('a new snapshot replaces the old one of the same book', () async {
      await log.save(_snapshot('a', t0));
      final newer = _snapshot(
        'a',
        t0.add(const Duration(hours: 1)),
        lemmas: const ['only'],
      );
      await log.save(newer);
      expect(await log.watch(a).first, newer);
    });

    test('books do not affect each other', () async {
      final sa = _snapshot('a', t0);
      final sb = _snapshot('b', t0, lemmas: const ['other']);
      await log.save(sa);
      await log.save(sb);
      expect(await log.watch(a).first, sa);
      expect(await log.watch(b).first, sb);
      await log.save(_snapshot('a', t0, lemmas: const []));
      expect(await log.watch(b).first, sb);
    });

    test('a snapshot has no quizAt until it is marked', () async {
      await log.save(_snapshot('a', t0));
      expect((await log.watch(a).first)?.quizAt, isNull);
    });

    test('markQuizzed sets only quizAt of the last snapshot', () async {
      Locator place(double progression) => Locator(
        book: a,
        chapter: const ChapterRef(href: 'c2.xhtml', index: 2),
        progression: progression,
      );
      final s = CheatSheetSnapshot(
        book: a,
        shownAt: t0,
        lemmas: const ['spice'],
        from: place(0.1),
        to: place(0.6),
        items: const [
          CheatSheetItem(text: 'spice', kind: CheatSheetItemKind.word),
        ],
      );
      final at = DateTime.utc(2024, 1, 2, 3, 4, 5, 6, 7);
      await log.save(s);
      await log.save(_snapshot('b', t0));
      await log.markQuizzed(a, at);
      final back = await log.watch(a).first;
      expect(back, s.copyWith(quizAt: at));
      expect(back?.quizAt, at);
      expect(back?.quizAt?.isUtc, isTrue);
      expect(await log.watch(b).first, _snapshot('b', t0));
    });

    test('markQuizzed converts the time to UTC', () async {
      await log.save(_snapshot('a', t0));
      await log.markQuizzed(a, DateTime.utc(2024, 5, 6, 7).toLocal());
      final back = await log.watch(a).first;
      expect(back?.quizAt, DateTime.utc(2024, 5, 6, 7));
      expect(back?.quizAt?.isUtc, isTrue);
    });

    test('markQuizzed without a snapshot does nothing', () async {
      await log.markQuizzed(a, t0);
      expect(await log.watch(a).first, isNull);
    });

    test('a new snapshot starts without quizAt', () async {
      await log.save(_snapshot('a', t0));
      await log.markQuizzed(a, t0);
      await log.save(_snapshot('a', t0.add(const Duration(hours: 1))));
      expect((await log.watch(a).first)?.quizAt, isNull);
    });

    test(
      'watch emits again after markQuizzed, only for its own book',
      () async {
        await log.save(_snapshot('a', t0));
        final emitted = <CheatSheetSnapshot?>[];
        final sub = log.watch(a).listen(emitted.add);
        addTearDown(sub.cancel);
        await pumpEventQueue();
        expect(emitted, hasLength(1));

        await log.markQuizzed(b, t0);
        await pumpEventQueue();
        expect(emitted, hasLength(1));

        await log.markQuizzed(a, t0);
        await pumpEventQueue();
        expect(emitted, hasLength(2));
        expect(emitted.last?.quizAt, t0);
      },
    );

    test('watch emits again after save, only for its own book', () async {
      final emitted = <CheatSheetSnapshot?>[];
      final sub = log.watch(a).listen(emitted.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(emitted, [null]);

      final s = _snapshot('a', t0);
      await log.save(s);
      await pumpEventQueue();
      expect(emitted, [null, s]);

      await log.save(_snapshot('b', t0));
      await pumpEventQueue();
      expect(emitted, [null, s]);
    });
  });
}
