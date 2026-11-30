import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_reader/src/quiz_before_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = BookId('b1');
  final now = DateTime.utc(2024, 6, 1, 10);
  late FakeCheatSheetLog log;
  late QuizBeforeSheet flow;
  late List<String> calls;

  Locator at(int chapter, double progression) => Locator(
    book: id,
    chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
    progression: progression,
  );

  Future<void> saveSheet({DateTime? quizAt}) => log.save(
    CheatSheetSnapshot(
      book: id,
      shownAt: DateTime.utc(2024, 5, 3),
      lemmas: const ['cargo'],
      from: at(1, 0.2),
      to: at(1, 0.6),
      quizAt: quizAt,
    ),
  );

  Future<void> run(
    Locator place, {
    QuizBeforeSheetChoice? choice,
    bool withQuiz = true,
    Future<bool> Function()? quiz,
  }) => flow.open(
    at: place,
    openQuiz: withQuiz
        ? quiz ??
              () async {
                calls.add('quiz');
                return true;
              }
        : null,
    ask: () async {
      calls.add('ask');
      return choice;
    },
    openSheet: () => calls.add('sheet'),
  );

  setUp(() {
    log = FakeCheatSheetLog();
    calls = [];
    flow = QuizBeforeSheet(book: id, cheatSheets: () => log, now: () => now);
  });

  test('no snapshot: the sheet opens at once', () async {
    await run(at(0, 0));
    expect(calls, ['sheet']);
  });

  test('before the end of the saved sheet: no question', () async {
    await saveSheet();
    await run(at(1, 0.3));
    expect(calls, ['sheet']);
  });

  test('the quiz was taken: no question', () async {
    await saveSheet(quizAt: now);
    await run(at(2, 0));
    expect(calls, ['sheet']);
  });

  test('past the end: asks; "take the quiz" opens quiz then sheet', () async {
    await saveSheet();
    await run(at(2, 0), choice: QuizBeforeSheetChoice.takeQuiz);
    expect(calls, ['ask', 'quiz', 'sheet']);
    expect((await log.watch(id).first)!.quizAt, isNull);
  });

  test('an unsaved quiz opens the sheet too', () async {
    await saveSheet();
    await run(
      at(2, 0),
      choice: QuizBeforeSheetChoice.takeQuiz,
      quiz: () async {
        calls.add('quiz');
        return false;
      },
    );
    expect(calls, ['ask', 'quiz', 'sheet']);
  });

  test('a quiz that fails to open stops the flow', () async {
    await saveSheet();
    await run(
      at(2, 0),
      choice: QuizBeforeSheetChoice.takeQuiz,
      quiz: () => Future<bool>.error(StateError('no route')),
    );
    expect(calls, ['ask']);
  });

  test('"skip" writes quizAt, then opens the sheet', () async {
    await saveSheet();
    await run(at(2, 0), choice: QuizBeforeSheetChoice.skip);
    expect(calls, ['ask', 'sheet']);
    expect((await log.watch(id).first)!.quizAt, now);
  });

  test('a closed question opens nothing and writes nothing', () async {
    await saveSheet();
    await run(at(2, 0));
    expect(calls, ['ask']);
    expect((await log.watch(id).first)!.quizAt, isNull);
  });

  test('without the quiz the sheet opens at once', () async {
    await saveSheet();
    await run(at(2, 0), withQuiz: false);
    expect(calls, ['sheet']);
  });
}
