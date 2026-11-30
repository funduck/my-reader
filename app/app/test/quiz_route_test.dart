import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_reader_app/bootstrap.dart';
import 'package:my_reader_app/router.dart';
import 'package:text_en/text_en.dart';

class _NoLevels implements LevelDictionary {
  @override
  WordLevel levelOf(String lemma, {String? pos}) =>
      const WordLevel(CefrLevel.unknown);
}

void main() {
  const book = BookId('b1');

  testWidgets('route ${Routes.quiz} pops with true after "Save"', (
    tester,
  ) async {
    final log = FakeCheatSheetLog();
    await log.save(
      CheatSheetSnapshot(
        book: book,
        shownAt: DateTime.utc(2024),
        lemmas: const ['dust'],
        items: const [
          CheatSheetItem(
            text: 'dust',
            kind: CheatSheetItemKind.word,
            translation: 'пыль',
            example: 'The dust settled.',
          ),
        ],
      ),
    );
    final terms = FakeTermRepository();
    await tester.pumpWidget(
      bootstrap(
        overrides: [
          ...buildOverrides(),
          bookRepositoryProvider.overrideWithValue(FakeBookRepository()),
          cheatSheetLogProvider.overrideWithValue(log),
          termRepositoryProvider.overrideWithValue(terms),
          textAnalyzerProvider.overrideWithValue(const EnglishTextAnalyzer()),
          levelDictionaryProvider.overrideWithValue(_NoLevels()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold)),
    );
    final result = container
        .read(routerProvider)
        .push<bool>(Routes.quizFor(book.value));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('dust'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('quiz-forget')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('quiz-next')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('quiz-save')));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    expect(await result, isTrue);
    expect(find.byKey(const ValueKey('quiz-save')), findsNothing);
    final dust = await tester.runAsync(() => terms.find('dust', 'en'));
    expect(dust?.review, isTrue);
    final snapshot = await tester.runAsync(() => log.watch(book).first);
    expect(snapshot?.quizAt, isNotNull);
  });
}
