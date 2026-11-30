import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:features_common/testing.dart';
import 'package:features_quiz/features_quiz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'quiz_fixture.dart';

void main() {
  late QuizPorts ports;
  var done = <bool>[];

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  Future<void> open(WidgetTester tester) async {
    done = [];
    await tester.pumpWidget(
      ProviderScope(
        overrides: ports.overrides,
        child: localizedApp(
          // The screen under test is the route behind a "back" button.
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const ValueKey('open'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => QuizScreen(
                        bookId: book,
                        onDone: ({required saved}) => done.add(saved),
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  Future<Term?> term(WidgetTester tester, String key) async {
    final found = await tester.runAsync<Term?>(
      () => ports.terms.find(key, 'en'),
    );
    return found;
  }

  testWidgets('two cards, the summary, "Save": flags and quizAt are written', (
    tester,
  ) async {
    ports = await QuizPorts.create();
    await ports.lookup('dust', 1);
    await ports.lookup('wind', 2);
    await open(tester);

    final strings = englishStrings;
    expect(find.text('dust'), findsOneWidget);
    expect(find.text('A sentence with dust.'), findsOneWidget);
    expect(find.text(strings.quizProgress(1, 2)), findsOneWidget);
    // The translation is hidden until asked.
    expect(find.text('tr-dust'), findsNothing);
    await tapKey(tester, 'quiz-reveal');
    expect(find.text('tr-dust'), findsOneWidget);
    await tapKey(tester, 'quiz-forget');

    expect(find.text('wind'), findsOneWidget);
    expect(find.text(strings.quizProgress(2, 2)), findsOneWidget);
    expect(find.text('tr-wind'), findsNothing);
    await tapKey(tester, 'quiz-remember');

    expect(find.text(strings.quizSummaryRemembered(1)), findsOneWidget);
    expect(find.text(strings.quizSummaryForgotten(1)), findsOneWidget);
    expect(find.byKey(const ValueKey('quiz-summary-review-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('quiz-summary-review-1')), findsOneWidget);
    // Nothing is written before "Save".
    expect(await term(tester, 'dust'), isNull);

    // Change my mind about "wind" in the summary.
    await tapKey(tester, 'quiz-summary-review-1');
    await tapKey(tester, 'quiz-save');
    await settle(tester);

    expect(done, [true]);
    expect((await term(tester, 'dust'))?.review, isTrue);
    expect((await term(tester, 'wind'))?.review, isTrue);
    final snapshot = await tester.runAsync(() => ports.log.watch(book).first);
    expect(snapshot?.quizAt, DateTime.utc(2024, 1, 2));
  });

  testWidgets('"back" before "Save" writes nothing and does not call onDone', (
    tester,
  ) async {
    ports = await QuizPorts.create();
    await ports.lookup('dust', 1);
    await open(tester);

    await tapKey(tester, 'quiz-forget');
    expect(find.byKey(const ValueKey('quiz-save')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('open')), findsOneWidget);
    expect(done, isEmpty);
    expect(await term(tester, 'dust'), isNull);
    final snapshot = await tester.runAsync(() => ports.log.watch(book).first);
    expect(snapshot?.quizAt, isNull);
  });

  testWidgets('the toggle on the card is on after "Don\'t remember" only', (
    tester,
  ) async {
    ports = await QuizPorts.create();
    await ports.lookup('dust', 1);
    await ports.lookup('wind', 2);
    await open(tester);

    await tapKey(tester, 'quiz-remember');
    await tapKey(tester, 'quiz-forget');
    // Summary: "dust" off, "wind" on.
    bool selected(String key) =>
        tester.widget<ToggleButton>(find.byKey(ValueKey(key))).selected;
    expect(selected('quiz-summary-review-0'), isFalse);
    expect(selected('quiz-summary-review-1'), isTrue);
  });

  testWidgets('an empty quiz: a message and "Done" that writes quizAt', (
    tester,
  ) async {
    ports = await QuizPorts.create();
    await open(tester);

    expect(find.text(englishStrings.quizEmpty), findsOneWidget);
    await tapKey(tester, 'quiz-done');
    await settle(tester);

    expect(done, [true]);
    final snapshot = await tester.runAsync(() => ports.log.watch(book).first);
    expect(snapshot?.quizAt, DateTime.utc(2024, 1, 2));
  });
}
