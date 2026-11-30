import 'package:core/domain_lookup.dart';
import 'package:features_quiz/features_quiz.dart';
import 'package:flutter_test/flutter_test.dart';

QuizItem _item(String key, {bool review = false, String? translation}) =>
    QuizItem(key: key, text: key, translation: translation, review: review);

void main() {
  group('QuizState', () {
    test('no items: the empty stage', () {
      final state = QuizState.start(const []);
      expect(state.stage, QuizStage.empty);
      expect(state.current, isNull);
      expect(state.changes, isEmpty);
    });

    test('starts at the first card with the flags of the items', () {
      final state = QuizState.start([_item('a'), _item('b', review: true)]);
      expect(state.stage, QuizStage.card);
      expect(state.index, 0);
      expect(state.revealed, isFalse);
      expect(state.review, [false, true]);
      expect(state.changes, isEmpty);
    });

    test('"Don\'t remember" shows the translation; "Next" goes on', () {
      var state = QuizState.start([_item('a'), _item('b')]);
      state = state.answer(remembered: false);
      expect(state.index, 0);
      expect(state.revealed, isTrue);
      // A second answer on a shown translation is ignored.
      expect(state.answer(remembered: true), same(state));
      state = state.next();
      expect(state.index, 1);
      expect(state.revealed, isFalse);
      expect(state.next(), same(state));
    });

    test('"Remember" goes straight to the next card', () {
      final state = QuizState.start([_item('a'), _item('b')]);
      final after = state.answer(remembered: true);
      expect(after.index, 1);
      expect(after.revealed, isFalse);
    });

    test('"Remember" leaves the flag, "Don\'t remember" switches it on', () {
      var state = QuizState.start([_item('a'), _item('b')]);
      state = state.answer(remembered: true);
      expect(state.review, [false, false]);
      state = state.answer(remembered: false).next();
      expect(state.review, [false, true]);
      expect(state.remembered, {0: true, 1: false});
    });

    test('a flag set by hand on the card survives the answer', () {
      var state = QuizState.start([_item('a'), _item('b')]);
      state = state.setReview(0, review: true).answer(remembered: true);
      expect(state.review[0], isTrue);
      // The user switched it off on purpose, then said "Don't remember".
      state = state
          .setReview(1, review: false)
          .answer(remembered: false)
          .next();
      expect(state.review[1], isFalse);
    });

    test('after the last card the stage is the summary with the counts', () {
      var state = QuizState.start([_item('a'), _item('b'), _item('c')]);
      state = state
          .answer(remembered: true)
          .answer(remembered: false)
          .next()
          .answer(remembered: false)
          .next();
      expect(state.stage, QuizStage.summary);
      expect(state.current, isNull);
      expect(state.rememberedCount, 1);
      expect(state.forgottenCount, 2);
    });

    test('the summary can change a flag; changes are against the start', () {
      var state = QuizState.start([
        _item('a'),
        _item('b', review: true),
        _item('c'),
      ]);
      state = state
          .answer(remembered: false)
          .next() // a: on
          .answer(remembered: true) // b: stays on
          .answer(remembered: false)
          .next(); // c: on
      expect(state.changes.map((c) => c.item.key), ['a', 'c']);
      // Switch c back off and b off: c is as at the start, b changed.
      state = state.setReview(2, review: false).setReview(1, review: false);
      expect(
        [for (final c in state.changes) (c.item.key, c.review)],
        [('a', true), ('b', false)],
      );
    });

    test('answer after the last card and a bad index change nothing', () {
      final state = QuizState.start([_item('a')]).answer(remembered: true);
      expect(state.answer(remembered: false).next().remembered, {0: true});
      expect(state.setReview(5, review: true), same(state));
    });

    test(
      'the translation of a row wins; a missing one waits for the lookup',
      () {
        var state = QuizState.start([
          _item('a', translation: 'tr-a'),
          _item('b'),
        ]);
        expect(state.glossOf(0), const GlossFound('tr-a'));
        expect(state.glossOf(1), isNull);
        state = state.withGloss(1, const GlossLoading());
        expect(state.glossOf(1), isA<GlossLoading>());
        state = state.withGloss(1, const GlossFound('tr-b'));
        expect(state.glossOf(1), const GlossFound('tr-b'));
        // A lookup never replaces the translation of the row.
        state = state.withGloss(0, const GlossMissing());
        expect(state.glossOf(0), const GlossFound('tr-a'));
        expect(state.glossOf(5), isNull);
      },
    );
  });
}
