import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_reader/src/quiz_offer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = BookId('b1');
  final now = DateTime.utc(2024, 6, 1, 10);
  late FakeCheatSheetLog log;
  late ValueNotifier<Locator?> position;
  late QuizOfferController offer;

  Locator at(int chapter, double progression) => Locator(
    book: id,
    chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
    progression: progression,
  );

  final to = at(1, 0.6);

  Future<void> saveSheet({Locator? end, int hour = 12}) => log.save(
    CheatSheetSnapshot(
      book: id,
      shownAt: DateTime.utc(2024, 5, 1, hour),
      lemmas: const ['cargo'],
      from: at(1, 0.2),
      to: end,
    ),
  );

  Future<void> moveTo(Locator? place) async {
    position.value = place;
    await pumpEventQueue();
  }

  setUp(() async {
    log = FakeCheatSheetLog();
    position = ValueNotifier(at(0, 0));
    offer = QuizOfferController(
      book: id,
      cheatSheets: () => log,
      position: position,
      now: () => now,
    );
  });

  tearDown(() => offer.dispose());

  group('the card', () {
    test(
      'appears when the position crosses the end of the cheat sheet',
      () async {
        await saveSheet(end: to);
        offer.start();
        await pumpEventQueue();
        expect(offer.offered.value, isFalse);

        await moveTo(at(1, 0.5));
        expect(offer.offered.value, isFalse);
        await moveTo(to);
        expect(offer.offered.value, isTrue);
        await moveTo(at(2, 0));
        expect(offer.offered.value, isTrue);
        // Back before the end: not offered.
        await moveTo(at(1, 0.1));
        expect(offer.offered.value, isFalse);
      },
    );

    test('is not offered without a cheat sheet or without its end', () async {
      offer.start();
      await moveTo(at(3, 0));
      expect(offer.offered.value, isFalse);

      await saveSheet();
      await pumpEventQueue();
      expect(offer.offered.value, isFalse);
    });

    test('is not offered when the quiz was taken or declined', () async {
      await saveSheet(end: to);
      await log.markQuizzed(id, DateTime.utc(2024, 5, 2));
      offer.start();
      await moveTo(at(2, 0));
      expect(offer.offered.value, isFalse);
    });

    test(
      'a new cheat sheet starts over; a saved quiz hides the card',
      () async {
        await saveSheet(end: to);
        offer.start();
        await moveTo(at(2, 0));
        expect(offer.offered.value, isTrue);

        await log.markQuizzed(id, now);
        await pumpEventQueue();
        expect(offer.offered.value, isFalse);

        // The next cheat sheet ends further on: not yet.
        await saveSheet(end: at(3, 0.5), hour: 14);
        await pumpEventQueue();
        expect(offer.offered.value, isFalse);
        await moveTo(at(3, 0.5));
        expect(offer.offered.value, isTrue);
      },
    );

    test('no position yet, no card', () async {
      await saveSheet(end: to);
      offer.start();
      await moveTo(null);
      expect(offer.offered.value, isFalse);
    });
  });

  group('decline', () {
    test('writes quizAt into the snapshot and hides the card', () async {
      await saveSheet(end: to);
      offer.start();
      await moveTo(to);
      expect(offer.offered.value, isTrue);

      await offer.decline();
      await pumpEventQueue();
      expect(offer.offered.value, isFalse);
      final snapshot = await log.watch(id).first;
      expect(snapshot!.quizAt, now);
    });

    test('without a snapshot writes nothing', () async {
      offer.start();
      await offer.decline();
      expect(await log.watch(id).first, isNull);
    });
  });

  group('sheetStart (T-151)', () {
    test('not before the end of a passed sheet', () async {
      await saveSheet(end: to);
      offer.start();
      await pumpEventQueue();
      // Not passed yet: the position as it is.
      expect(offer.sheetStart(at(1, 0.5)), at(1, 0.5));

      await log.markQuizzed(id, now);
      await pumpEventQueue();
      expect(offer.sheetStart(at(1, 0.5)), to);
      expect(offer.sheetStart(at(2, 0)), at(2, 0));
      expect(offer.sheetStart(null), isNull);
    });
  });

  group('takeQuiz', () {
    Future<void> run({
      required bool? saved,
      required bool start,
      required List<String> calls,
    }) => offer.takeQuiz(
      openQuiz: () async {
        calls.add('quiz');
        return saved ?? false;
      },
      askNext: () async {
        calls.add('ask');
        return start;
      },
      startNext: () => calls.add('next'),
    );

    test('a saved quiz asks and starts the next cheat sheet', () async {
      final calls = <String>[];
      await run(saved: true, start: true, calls: calls);
      expect(calls, ['quiz', 'ask', 'next']);
    });

    test('"Later" starts nothing', () async {
      final calls = <String>[];
      await run(saved: true, start: false, calls: calls);
      expect(calls, ['quiz', 'ask']);
    });

    test('going back from the quiz asks nothing', () async {
      final calls = <String>[];
      await run(saved: false, start: true, calls: calls);
      expect(calls, ['quiz']);
    });

    test('a quiz that fails to open asks nothing', () async {
      final calls = <String>[];
      await offer.takeQuiz(
        openQuiz: () => Future<bool>.error(StateError('no route')),
        askNext: () async {
          calls.add('ask');
          return true;
        },
        startNext: () => calls.add('next'),
      );
      expect(calls, isEmpty);
    });
  });
}
