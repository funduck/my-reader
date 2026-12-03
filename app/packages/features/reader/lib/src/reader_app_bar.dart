import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'reader_menu.dart';

/// The app bar of the reader: the title, the pinned menu items and the gear
/// with all of them (B-024).
///
/// [display] feeds the day/night and translate items and the set of pinned
/// ones; the cheat sheet, history and settings items exist only when their
/// callback is given.
class ReaderAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates the app bar titled [title].
  const new({
    required this.title,
    required this.display,
    required this.onToggleMode,
    required this.onToggleTranslate,
    required this.onOpenQuickSettings,
    required this.onTogglePinned,
    this.onOpenCheatSheet,
    this.onOpenHistory,
    this.onOpenSettings,
    super.key,
  });

  /// The title of the book.
  final String title;

  /// The display settings the items reflect.
  final ValueListenable<DisplayPrefs> display;

  /// Called by the day/night item.
  final VoidCallback onToggleMode;

  /// Called by the translate-on-select item.
  final VoidCallback onToggleTranslate;

  /// Called by the "Aa" item.
  final VoidCallback onOpenQuickSettings;

  /// Called with the id of the item whose pin was tapped in the dropdown.
  final ValueChanged<String> onTogglePinned;

  /// Called by the "Cheat sheet" item; `null` leaves it out.
  final VoidCallback? onOpenCheatSheet;

  /// Called by the "History" item; `null` leaves it out.
  final VoidCallback? onOpenHistory;

  /// Called by the "Settings" item; `null` leaves it out.
  final VoidCallback? onOpenSettings;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DisplayPrefs>(
    valueListenable: display,
    builder: (context, prefs, _) {
      final items = readerMenuItems(
        AppLocalizations.of(context),
        prefs,
        onToggleMode: onToggleMode,
        onToggleTranslate: onToggleTranslate,
        onOpenQuickSettings: onOpenQuickSettings,
        onOpenCheatSheet: onOpenCheatSheet,
        onOpenHistory: onOpenHistory,
        onOpenSettings: onOpenSettings,
      );
      return AppBar(
        title: Text(title),
        actions: [
          for (final item in items)
            if (item.pinnable && prefs.pinnedActions.contains(item.id.name))
              pinnedButton(context, item),
          ReaderMenuButton(
            // Keyed: pinning adds buttons before it, the open dropdown stays.
            key: const ValueKey('reader-menu'),
            items: items,
            pinned: prefs.pinnedActions,
            onTogglePinned: onTogglePinned,
          ),
        ],
      );
    },
  );
}
