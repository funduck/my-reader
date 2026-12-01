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
    ports = await QuizPorts.create(
      withSnapshot: withSnapshot,
      items: [
        row('dust'),
        row('wind', translation: 'ветер'),
        row('spice'),
      ],
    );
    await start();
    return controller();
  }

  QuizState state() => container.read(quizProvider(book)).requireValue;

  Future<CheatSheetSnapshot?> snapshot() => ports.log.watch(book).first;

  test('the items are the rows of the cheat sheet, in its order', () async {
    await open();
    expect(state().items.map((i) => i.key), ['dust', 'wind', 'spice']);
    expect(state().items.first.sentence, 'A sentence with dust.');
    expect(state().stage, QuizStage.card);
  });

  test('no saved cheat sheet: nothing to ask', () async {
    await open(withSnapshot: false);
    expect(state().stage, QuizStage.empty);
  });

  test('known terms are not asked', () async {
    ports = await QuizPorts.create(items: [row('dust'), row('wind')]);
    await _markKnown(ports, 'wind');
    await start();
    expect(state().items.map((i) => i.key), ['dust']);
  });

  test('a translation of the row is shown with no lookup', () async {
    final quiz = await open();
    quiz
      ..answer(remembered: true)
      ..answer(remembered: false);
    expect(state().revealed, isTrue);
    expect(state().glossOf(1), const GlossFound('ветер'));
    expect(ports.dictionary.calls, isEmpty);
  });

  test(
    'without a translation the chain is asked once, then it is kept',
    () async {
      final quiz = await open();
      ports.teach('dust', 'пыль');
      ports.dictionary.delay = const Duration(milliseconds: 10);
      quiz.answer(remembered: false);
      expect(state().revealed, isTrue);
      expect(state().glossOf(0), isA<GlossLoading>());
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state().glossOf(0), const GlossFound('пыль'));
      expect(ports.dictionary.calls, hasLength(1));
      expect(ports.dictionary.calls.single.text, 'dust');
      // The lookup is not a translation of the reader: nothing is written.
      expect(await ports.terms.watchAll().first, isEmpty);
    },
  );

  test('a word no dictionary has: "No translation"', () async {
    final quiz = await open();
    quiz.answer(remembered: false);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(state().glossOf(0), isA<GlossMissing>());
  });

  test('a failing dictionary is "No translation" too', () async {
    final quiz = await open();
    ports.dictionary.failure = const ProviderUnavailable('offline');
    quiz.answer(remembered: false);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(state().glossOf(0), isA<GlossMissing>());
  });

  test('answers walk through the cards to the summary', () async {
    final quiz = await open();
    quiz.answer(remembered: false);
    expect(state().revealed, isTrue);
    expect(state().index, 0);
    quiz.next();
    expect(state().index, 1);
    expect(state().revealed, isFalse);
    quiz
      ..answer(remembered: true)
      ..answer(remembered: false)
      ..next();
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
        ..next()
        ..answer(remembered: true) // wind: unchanged
        ..answer(remembered: false) // spice: on
        ..next()
        ..setReview(2, review: false); // changed my mind about spice
      expect(await quiz.save(), isTrue);

      final dust = await ports.terms.find('dust', 'en');
      expect(dust?.review, isTrue);
      expect(await ports.terms.find('wind', 'en'), isNull);
      expect(await ports.terms.find('spice', 'en'), isNull);
      expect((await snapshot())?.quizAt, DateTime.utc(2024, 1, 2));
    },
  );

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
      ..next()
      ..answer(remembered: false)
      ..next()
      ..answer(remembered: false);
    expect(await ports.terms.watchAll().first, isEmpty);
    expect((await snapshot())?.quizAt, isNull);
  });

  test('a failed save says so and can be repeated', () async {
    ports = await QuizPorts.create(items: [row('dust')]);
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
    origin: TermOrigin.lookup,
    id: TermId('t-$key'),
    normalized: key,
    language: 'en',
    lookupCount: 1,
    eventIds: const [],
    status: TermStatus.known,
  ),
);
