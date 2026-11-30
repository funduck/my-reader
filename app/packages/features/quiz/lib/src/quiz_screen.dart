import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'quiz_card.dart';
import 'quiz_controller.dart';
import 'quiz_state.dart';
import 'quiz_summary.dart';

/// Called when the quiz is written; [saved] is always `true` for now.
typedef QuizDoneCallback = void Function({required bool saved});

/// Self-assessment after a cheat sheet: the words of the last cheat sheet of
/// [bookId], except the known ones (T-140, T-143, B-012).
///
/// Each card shows the word and its sentence; the user may look at the
/// translation and answers "Remember" or "Don't remember" (the latter puts the
/// word on the review list). The result lists everything with a "To review"
/// toggle each; "Save" writes the changed flags and the time of the quiz, then
/// calls [onDone]. Going back without "Save" writes nothing and does not call
/// [onDone]. With nothing to ask, the screen says so and "Done" only writes the
/// time of the quiz.
class QuizScreen extends ConsumerWidget {
  /// Creates the screen.
  const new({required this.bookId, required this.onDone, super.key});

  /// The book.
  final BookId bookId;

  /// Called after the quiz was written.
  final QuizDoneCallback onDone;

  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final saved = await ref.read(quizProvider(bookId).notifier).save();
    if (saved && context.mounted) onDone(saved: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final quiz = ref.watch(quizProvider(bookId));
    final controller = ref.read(quizProvider(bookId).notifier);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.quizTitle)),
      body: quiz.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.quizLoadFailed),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => ref.invalidate(quizProvider(bookId)),
                child: Text(l10n.commonRetry),
              ),
            ],
          ),
        ),
        data: (state) => switch (state.stage) {
          QuizStage.empty => _Empty(
            failed: state.saveFailed,
            saving: state.saving,
            onDone: () => unawaited(_save(context, ref)),
          ),
          QuizStage.card => QuizCard(
            key: ValueKey('quiz-card-${state.index}'),
            item: state.current!,
            position: state.index + 1,
            total: state.items.length,
            revealed: state.revealed,
            gloss: state.glossOf(state.index),
            review: state.review[state.index],
            onReveal: controller.reveal,
            onReviewChanged: (value) =>
                controller.setReview(state.index, review: value),
            onAnswer: (remembered) => controller.answer(remembered: remembered),
          ),
          QuizStage.summary => QuizSummary(
            state: state,
            onReviewChanged: controller.setReview,
            onSave: () => unawaited(_save(context, ref)),
          ),
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const new({required this.failed, required this.saving, required this.onDone});

  final bool failed;
  final bool saving;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.quizEmpty, textAlign: TextAlign.center),
            if (failed) ...[
              const SizedBox(height: 8),
              Text(
                l10n.quizSaveFailed,
                key: const ValueKey('quiz-save-failed'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('quiz-done'),
              onPressed: saving ? null : onDone,
              child: Text(l10n.quizDone),
            ),
          ],
        ),
      ),
    );
  }
}
