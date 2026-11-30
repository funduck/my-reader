import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_quiz/features_quiz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'quiz_fixture.dart';

/// A log whose "quiz done" mark cannot be written.
class _FailingLog implements CheatSheetLog {
  new(this._inner);

  final CheatSheetLog _inner;

  @override
  Future<void> markQuizzed(BookId book, DateTime at) =>
      Future.error(StateError('disk full'));

  @override
  Future<void> save(CheatSheetSnapshot snapshot) => _inner.save(snapshot);

  @override
  Stream<CheatSheetSnapshot?> watch(BookId book) => _inner.watch(book);
}

void main() {
  late QuizPorts ports;
  late ProviderContainer container;

  QuizController controller() => container.read(quizProvider(book).notifier);

  Future<void> start() async {
    container = ProviderContainer(overrides: ports.overrides);
    addTearDown(container.dispose);
    container.listen(quizProvider(book), (_, _) {});
    await container.read(quizProvider(book).future);
  }

  Future<QuizController> open({bool withSnapshot = true}) async {
    ports = await QuizPorts.create(withSnapshot: withSnapshot);
    await ports.lookup('dust', 1);
    await ports.lookup('wind', 2);
    await ports.phrase('p1', 'so be it', 3);
    await start();
    return controller();
  }

  QuizState state() => container.read(quizProvider(book)).requireValue;

  Future<CheatSheetSnapshot?> snapshot() => ports.log.watch(book).first;

  test(
    'the items are the words and phrases translated after the sheet',
    () async {
      await open();
      expect(state().items.map((i) => i.key), ['dust', 'wind', 'so be it']);
      expect(state().stage, QuizStage.card);
    },
  );

  test('no saved cheat sheet: nothing to ask', () async {
    await open(withSnapshot: false);
    expect(state().stage, QuizStage.empty);
  });

  test('known terms are not asked', () async {
    ports = await QuizPorts.create();
    await ports.lookup('dust', 1);
    await ports.lookup('wind', 2);
    await _markKnown(ports, 'wind');
    await start();
    expect(state().items.map((i) => i.key), ['dust']);
  });

  test('answers walk through the cards to the summary', () async {
    final quiz = await open();
    quiz.reveal();
    expect(state().revealed, isTrue);
    quiz.answer(remembered: true);
    expect(state().index, 1);
    expect(state().revealed, isFalse);
    quiz
      ..answer(remembered: false)
      ..answer(remembered: false);
    expect(state().stage, QuizStage.summary);
    expect(state().rememberedCount, 1);
    expect(state().forgottenCount, 2);
  });

  test('"Don\'t remember" switches the flag on by default', () async {
    final quiz = await open();
    quiz.answer(remembered: false);
    expect(state().review, [true, false, false]);
  });

  test(
    'save writes only the changed flags, then the time of the quiz',
    () async {
      final quiz = await open();
      quiz
        ..answer(remembered: false) // dust: on
        ..answer(remembered: true) // wind: unchanged
        ..answer(remembered: false) // phrase: on
        ..setReview(2, review: false); // changed my mind about the phrase
      expect(await quiz.save(), isTrue);

      final dust = await ports.terms.find('dust', 'en');
      expect(dust?.review, isTrue);
      expect(await ports.terms.find('wind', 'en'), isNull);
      final phrase = (await ports.phrases.byBook(book)).single;
      expect(phrase.review, isFalse);
      expect((await snapshot())?.quizAt, DateTime.utc(2024, 1, 2));
    },
  );

  test('a phrase flag is written to the phrase journal', () async {
    final quiz = await open();
    quiz
      ..answer(remembered: true)
      ..answer(remembered: true)
      ..answer(remembered: false);
    await quiz.save();
    expect((await ports.phrases.byBook(book)).single.review, isTrue);
    expect(await ports.terms.find('so be it', 'en'), isNull);
  });

  test('an empty quiz only writes the time of the quiz', () async {
    ports = await QuizPorts.create();
    await start();
    final quiz = controller();
    expect(state().stage, QuizStage.empty);
    expect(await quiz.save(), isTrue);
    expect((await snapshot())?.quizAt, DateTime.utc(2024, 1, 2));
  });

  test('nothing is written before save', () async {
    final quiz = await open();
    quiz
      ..answer(remembered: false)
      ..answer(remembered: false)
      ..answer(remembered: false);
    expect(await ports.terms.watchAll().first, isEmpty);
    expect((await snapshot())?.quizAt, isNull);
  });

  test('a failed save says so and can be repeated', () async {
    ports = await QuizPorts.create();
    await ports.lookup('dust', 1);
    ports.logPort = _FailingLog(ports.log);
    await start();
    final quiz = controller()..answer(remembered: false);
    expect(await quiz.save(), isFalse);
    expect(state().saveFailed, isTrue);
    expect(state().saving, isFalse);
    // The flag was written before the failing step; the retry is harmless.
    expect(await quiz.save(), isFalse);
  });
}

Future<void> _markKnown(QuizPorts ports, String key) => ports.terms.save(
  Term(
    id: TermId('t-$key'),
    normalized: key,
    language: 'en',
    lookupCount: 1,
    eventIds: const [],
    status: TermStatus.known,
  ),
);
