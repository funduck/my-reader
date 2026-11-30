import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// The app bar of the reader: the title and the buttons of the header.
///
/// [display] feeds the day/night and translate-on-select buttons; the cheat
/// sheet, history and settings buttons are shown only when their callback is
/// given.
class ReaderAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates the app bar titled [title].
  const new({
    required this.title,
    required this.display,
    required this.onToggleMode,
    required this.onToggleTranslate,
    required this.onOpenQuickSettings,
    this.onOpenCheatSheet,
    this.onOpenHistory,
    this.onOpenSettings,
    super.key,
  });

  /// The title of the book.
  final String title;

  /// The display settings the day/night and translate buttons reflect.
  final ValueListenable<DisplayPrefs> display;

  /// Called by the day/night button.
  final VoidCallback onToggleMode;

  /// Called by the translate-on-select button.
  final VoidCallback onToggleTranslate;

  /// Called by the "Aa" button.
  final VoidCallback onOpenQuickSettings;

  /// Called by the "Cheat sheet" button; `null` hides it.
  final VoidCallback? onOpenCheatSheet;

  /// Called by the "History" button; `null` hides it.
  final VoidCallback? onOpenHistory;

  /// Called by the "Settings" button; `null` hides it.
  final VoidCallback? onOpenSettings;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppBar(
      title: Text(title),
      actions: [
        ValueListenableBuilder<DisplayPrefs>(
          valueListenable: display,
          builder: (context, prefs, _) => IconButton(
            icon: Icon(
              prefs.mode == DisplayMode.day
                  ? Icons.light_mode
                  : Icons.dark_mode,
            ),
            tooltip: l10n.readerDayNight,
            onPressed: onToggleMode,
          ),
        ),
        ValueListenableBuilder<DisplayPrefs>(
          valueListenable: display,
          builder: (context, prefs, _) => _translateButton(context, prefs),
        ),
        IconButton(
          icon: const Text('Aa'),
          tooltip: l10n.readerText,
          onPressed: onOpenQuickSettings,
        ),
        if (onOpenCheatSheet != null)
          IconButton(
            icon: const Icon(Icons.lightbulb_outline),
            tooltip: l10n.readerCheatSheet,
            onPressed: onOpenCheatSheet,
          ),
        if (onOpenHistory != null)
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: l10n.readerHistory,
            onPressed: onOpenHistory,
          ),
        if (onOpenSettings != null)
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l10n.readerSettings,
            onPressed: onOpenSettings,
          ),
      ],
    );
  }

  Widget _translateButton(BuildContext context, DisplayPrefs prefs) {
    final l10n = AppLocalizations.of(context);
    return IconButton(
      // On: filled button with a check mark; off: plain icon.
      isSelected: prefs.translateOnSelect,
      icon: const Icon(Icons.translate),
      selectedIcon: const Badge(
        label: Icon(Icons.check, size: 10),
        child: Icon(Icons.translate),
      ),
      style: prefs.translateOnSelect
          ? IconButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            )
          : null,
      tooltip: prefs.translateOnSelect
          ? l10n.readerTranslateOn
          : l10n.readerTranslateOff,
      onPressed: onToggleTranslate,
    );
  }
}
