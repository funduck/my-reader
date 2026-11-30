import 'package:features_common/features_common.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// How far the card lifts when the progress panel is under it.
const double _panelLift = 72;

/// The card at the bottom of the text that offers the quiz (T-141); it lies
/// over the text, so the text does not move.
///
/// While it is shown, a barrier over the text takes every pointer event:
/// the text does not scroll and words cannot be tapped until the reader
/// picks "Take a quiz" or "Not now".
class QuizOfferCard extends StatelessWidget {
  /// Creates the card; it is not shown while [offered] is false.
  const new({
    required this.offered,
    required this.panelVisible,
    required this.onTakeQuiz,
    required this.onNotNow,
    super.key,
  });

  /// Whether the card is offered.
  final ValueListenable<bool> offered;

  /// Whether the progress panel is shown at the bottom; the card keeps above
  /// it.
  final bool panelVisible;

  /// "Take a quiz".
  final VoidCallback onTakeQuiz;

  /// "Not now".
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: offered,
    builder: (context, shown, _) {
      // Positioned even when empty: an unpositioned child would shrink the
      // Stack of the text to its own size.
      if (!shown) {
        return const Positioned(left: 0, bottom: 0, child: SizedBox.shrink());
      }
      return Positioned.fill(
        child: Stack(
          children: [
            const ModalBarrier(
              key: ValueKey('reader-quiz-offer-barrier'),
              dismissible: false,
            ),
            _card(context),
          ],
        ),
      );
    },
  );

  Widget _card(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Positioned(
      left: 16,
      right: 16,
      bottom: panelVisible ? _panelLift : 16,
      child: SafeArea(
        top: false,
        child: Card(
          key: const ValueKey('reader-quiz-offer'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.readerQuizOfferTitle),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: onNotNow,
                      child: Text(l10n.readerQuizNotNow),
                    ),
                    FilledButton(
                      onPressed: onTakeQuiz,
                      child: Text(l10n.readerQuizTake),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks whether to start the next cheat sheet after a saved quiz; `true` for
/// "Start", `false` for "Later" or a dismissed dialog.
Future<bool> askStartNextCheatSheet(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final start = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.readerNextCheatSheetTitle),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.readerNextCheatSheetLater),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.readerNextCheatSheetStart),
        ),
      ],
    ),
  );
  return start ?? false;
}
