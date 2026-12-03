import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

import 'quiz_gloss.dart';
import 'quiz_layout.dart';
import 'quiz_state.dart';

/// The result of the quiz: how many words are remembered and not, the list of
/// all items with a "To review" toggle each, and "Save" under the list.
class QuizSummary extends StatelessWidget {
  /// Creates the result of [state].
  const new({
    required this.state,
    required this.onReviewChanged,
    required this.onSave,
    super.key,
  });

  /// The finished quiz.
  final QuizState state;

  /// Called with the item index and the new state of its toggle.
  final void Function(int index, {required bool review}) onReviewChanged;

  /// Called by "Save".
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(24),
            itemCount: state.items.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.quizSummaryTitle,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.quizSummaryRemembered(state.rememberedCount),
                      key: const ValueKey('quiz-summary-remembered'),
                    ),
                    Text(
                      l10n.quizSummaryForgotten(state.forgottenCount),
                      key: const ValueKey('quiz-summary-forgotten'),
                    ),
                    const SizedBox(height: 16),
                  ],
                );
              }
              final index = i - 1;
              return _Row(
                state: state,
                index: index,
                onReviewChanged: (value) =>
                    onReviewChanged(index, review: value),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, quizBottomGap),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.saveFailed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l10n.quizSaveFailed,
                      key: const ValueKey('quiz-save-failed'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                FilledButton(
                  key: const ValueKey('quiz-save'),
                  onPressed: state.saving ? null : onSave,
                  child: Text(l10n.quizSave),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const new({
    required this.state,
    required this.index,
    required this.onReviewChanged,
  });

  final QuizState state;
  final int index;
  final ValueChanged<bool> onReviewChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final item = state.items[index];
    final remembered = state.remembered[index] ?? false;
    final gloss = switch (state.glossOf(index)) {
      GlossFound(:final text) => text,
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.text, style: Theme.of(context).textTheme.titleMedium),
                if (gloss != null) Text(gloss),
                Text(
                  remembered
                      ? l10n.quizAnswerRemembered
                      : l10n.quizAnswerForgotten,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ToggleButton(
            key: ValueKey('quiz-summary-review-$index'),
            label: l10n.quizToReview,
            selected: state.review[index],
            onChanged: onReviewChanged,
          ),
        ],
      ),
    );
  }
}
