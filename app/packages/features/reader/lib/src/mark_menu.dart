import 'package:material_ui/material_ui.dart';

/// What the small menu of a cheat sheet mark offers.
enum _MarkAction { openCheatSheet }

/// Label of the menu item that opens the saved cheat sheet.
const String openCheatSheetLabel = 'Open cheat sheet';

/// Shows the small menu of a cheat sheet mark (T-133) next to [at], a point
/// in global coordinates; "Open cheat sheet" calls [onOpenCheatSheet].
///
/// Completes when the menu is closed. "Take a quiz" joins it with B-012.
Future<void> showMarkMenu(
  BuildContext context, {
  required Offset at,
  required VoidCallback onOpenCheatSheet,
}) async {
  final overlay = Overlay.of(context).context.findRenderObject();
  if (overlay is! RenderBox) return;
  final action = await showMenu<_MarkAction>(
    context: context,
    position: RelativeRect.fromRect(
      overlay.globalToLocal(at) & Size.zero,
      Offset.zero & overlay.size,
    ),
    items: const [
      PopupMenuItem(
        value: _MarkAction.openCheatSheet,
        child: Text(openCheatSheetLabel),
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
