import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

/// What the small menu of a cheat sheet mark offers.
enum _MarkAction { openCheatSheet, takeQuiz }

/// Shows the small menu of a cheat sheet mark (T-133) next to [at], a point
/// in global coordinates; "Open cheat sheet" calls [onOpenCheatSheet] and
/// "Take a quiz" (T-141) calls [onTakeQuiz]. An item without its callback is
/// not shown; "Take a quiz" is offered even after the quiz was taken.
///
/// Completes when the menu is closed.
Future<void> showMarkMenu(
  BuildContext context, {
  required Offset at,
  VoidCallback? onOpenCheatSheet,
  VoidCallback? onTakeQuiz,
}) async {
  final l10n = AppLocalizations.of(context);
  final overlay = Overlay.of(context).context.findRenderObject();
  if (overlay is! RenderBox) return;
  final action = await showMenu<_MarkAction>(
    context: context,
    position: RelativeRect.fromRect(
      overlay.globalToLocal(at) & Size.zero,
      Offset.zero & overlay.size,
    ),
    items: [
      if (onOpenCheatSheet != null)
        PopupMenuItem(
          value: _MarkAction.openCheatSheet,
          child: Text(l10n.readerOpenCheatSheet),
        ),
      if (onTakeQuiz != null)
        PopupMenuItem(
          value: _MarkAction.takeQuiz,
          child: Text(l10n.readerQuizTake),
        ),
    ],
  );
  switch (action) {
    case _MarkAction.openCheatSheet:
      onOpenCheatSheet?.call();
    case _MarkAction.takeQuiz:
      onTakeQuiz?.call();
    case null:
      break;
  }
}
