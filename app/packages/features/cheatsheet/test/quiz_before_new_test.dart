import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_cheatsheet/src/quiz_before_new.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = BookId('b1');
  final now = DateTime.utc(2024, 6, 1, 10);
  late FakeCheatSheetLog log;
  late QuizBeforeNewSheet flow;
  late List<String> calls;

  Future<void> saveSheet({
    DateTime? quizAt,
    List<String> lemmas = const ['a'],
  }) => log.save(
    CheatSheetSnapshot(
      book: id,
      shownAt: DateTime.utc(2024, 5, 3),
      lemmas: lemmas,
      quizAt: quizAt,
    ),
  );

  Future<void> run({
    QuizBeforeNewChoice? choice,
    bool withQuiz = true,
    Future<void> Function()? quiz,
  }) => flow.run(
    takeQuiz: withQuiz ? quiz ?? () async => calls.add('quiz') : null,
    ask: () async {
      calls.add('ask');
      return choice;
    },
    startNew: () => calls.add('new'),
  );

  setUp(() {
    log = FakeCheatSheetLog();
    calls = [];
    flow = QuizBeforeNewSheet(book: id, cheatSheets: () => log, now: () => now);
  });

  test('no snapshot or no words: starts at once', () async {
    await run();
    await saveSheet(lemmas: const []);
    await run();
    expect(calls, ['new', 'new']);
  });

  test('the quiz was taken: starts at once', () async {
    await saveSheet(quizAt: now);
    await run();
    expect(calls, ['new']);
  });

  test('an untaken quiz: "take the quiz" opens it, then starts', () async {
    await saveSheet();
    await run(choice: QuizBeforeNewChoice.takeQuiz);
    expect(calls, ['ask', 'quiz', 'new']);
    expect((await log.watch(id).first)!.quizAt, isNull);
  });

  test('a quiz that fails to open stops the flow', () async {
    await saveSheet();
    await run(
      choice: QuizBeforeNewChoice.takeQuiz,
      quiz: () => Future<void>.error(StateError('no route')),
    );
    expect(calls, ['ask']);
  });

  test('"skip" writes quizAt, then starts', () async {
    await saveSheet();
    await run(choice: QuizBeforeNewChoice.skip);
    expect(calls, ['ask', 'new']);
    expect((await log.watch(id).first)!.quizAt, now);
  });

  test('a closed question starts nothing and writes nothing', () async {
    await saveSheet();
    await run();
    expect(calls, ['ask']);
    expect((await log.watch(id).first)!.quizAt, isNull);
  });

  test('without the quiz callback: starts at once', () async {
    await saveSheet();
    await run(withQuiz: false);
    expect(calls, ['new']);
  });
}
