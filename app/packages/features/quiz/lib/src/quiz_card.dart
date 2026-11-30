import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

import 'quiz_gloss.dart';

/// One question of the quiz: the word with its sentence, the flag "To review"
/// and the two answers; after "Don't remember" the translation and "Next"
/// instead of the answers.
///
/// Draws what it is given; every action goes out through a callback.
class QuizCard extends StatelessWidget {
  /// Creates the card.
  const new({
    required this.item,
    required this.position,
    required this.total,
    required this.revealed,
    required this.gloss,
    required this.review,
    required this.onNext,
    required this.onReviewChanged,
    required this.onAnswer,
    super.key,
  });

  /// The question.
  final QuizItem item;

  /// The number of the card, from 1.
  final int position;

  /// How many cards the quiz has.
  final int total;

  /// Whether the translation is shown.
  final bool revealed;

  /// The translation to show once [revealed]; null means nobody asked yet.
  final QuizGloss? gloss;

  /// The flag "To review" of this card.
  final bool review;

  /// Called by "Next" under a shown translation.
  final VoidCallback onNext;

  /// Called with the new state of "To review".
  final ValueChanged<bool> onReviewChanged;

  /// Called with `true` for "Remember", `false` for "Don't remember".
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final sentence = item.sentence;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Text(
            l10n.quizProgress(position, total),
            key: const ValueKey('quiz-progress'),
            style: theme.textTheme.labelLarge,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          item.text,
          key: const ValueKey('quiz-text'),
          style: theme.textTheme.headlineMedium,
        ),
        if (sentence != null && sentence.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            sentence,
            key: const ValueKey('quiz-sentence'),
            style: theme.textTheme.bodyLarge,
          ),
        ],
        const SizedBox(height: 24),
        if (revealed) ...[
          _Translation(gloss: gloss),
          const SizedBox(height: 24),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ToggleButton(
            key: const ValueKey('quiz-review'),
            label: l10n.quizToReview,
            selected: review,
            onChanged: onReviewChanged,
          ),
        ),
        const SizedBox(height: 24),
        if (revealed)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              key: const ValueKey('quiz-next'),
              onPressed: onNext,
              child: Text(l10n.quizNext),
            ),
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton(
                key: const ValueKey('quiz-forget'),
                onPressed: () => onAnswer(false),
                child: Text(l10n.quizDontRemember),
              ),
              FilledButton(
                key: const ValueKey('quiz-remember'),
                onPressed: () => onAnswer(true),
                child: Text(l10n.quizRemember),
              ),
            ],
          ),
      ],
    );
  }
}

class _Translation extends StatelessWidget {
  const new({required this.gloss});

  final QuizGloss? gloss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.titleLarge;
    return switch (gloss) {
      GlossFound(:final text) => Text(
        text,
        key: const ValueKey('quiz-translation'),
        style: style,
      ),
      GlossMissing() => Text(
        l10n.quizNoTranslation,
        key: const ValueKey('quiz-no-translation'),
        style: style,
      ),
      GlossLoading() || null => const Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox.square(
          dimension: 28,
          child: CircularProgressIndicator(
            key: ValueKey('quiz-translation-loading'),
          ),
        ),
      ),
    };
  }
}
