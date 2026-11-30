import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

/// What the small menu of a cheat sheet mark offers.
enum _MarkAction { openCheatSheet }

/// Shows the small menu of a cheat sheet mark (T-133) next to [at], a point
/// in global coordinates; "Open cheat sheet" calls [onOpenCheatSheet].
///
/// Completes when the menu is closed. "Take a quiz" joins it with B-012.
Future<void> showMarkMenu(
  BuildContext context, {
  required Offset at,
  required VoidCallback onOpenCheatSheet,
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
      PopupMenuItem(
        value: _MarkAction.openCheatSheet,
        child: Text(l10n.readerOpenCheatSheet),
      ),
    ],
  );
  switch (action) {
    case _MarkAction.openCheatSheet:
      onOpenCheatSheet();
    case null:
      break;
  }
}
