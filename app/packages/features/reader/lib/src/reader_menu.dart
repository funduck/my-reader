import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

/// The items of the reader menu (B-024); [name] is the id kept in
/// [DisplayPrefs.pinnedActions].
enum ReaderMenuId {
  /// Day / night.
  dayNight,

  /// Translation on selection, a toggle.
  translate,

  /// The quick text settings ("Aa").
  text,

  /// The cheat sheet.
  cheatSheet,

  /// The history of translations.
  history,

  /// The settings screen.
  settings,
}

/// One item of the reader menu: shown in the gear dropdown and, when pinned,
/// as a button of the top bar.
class ReaderMenuItem {
  /// Creates an item.
  const new({
    required this.id,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected,
    this.selectedIcon,
    this.tooltip,
    this.pinnable = true,
  });

  /// Which item this is.
  final ReaderMenuId id;

  /// The icon of the button and of the dropdown entry.
  final Widget icon;

  /// The text of the dropdown entry.
  final String label;

  /// What the item does.
  final VoidCallback onPressed;

  /// The state of a toggle; `null` for a plain button.
  final bool? selected;

  /// The icon of a toggle that is on.
  final Widget? selectedIcon;

  /// The tooltip of the top bar button; [label] when `null`.
  final String? tooltip;

  /// Whether the item can be pinned to the top bar. "Settings" cannot: its
  /// gear would sit next to the gear of the dropdown.
  final bool pinnable;
}

/// The items of the reader menu in their fixed order; an item whose callback
/// is `null` is left out.
List<ReaderMenuItem> readerMenuItems(
  AppLocalizations l10n,
  DisplayPrefs prefs, {
  required VoidCallback onToggleMode,
  required VoidCallback onToggleTranslate,
  required VoidCallback onOpenQuickSettings,
  VoidCallback? onOpenCheatSheet,
  VoidCallback? onOpenHistory,
  VoidCallback? onOpenSettings,
}) => [
  ReaderMenuItem(
    id: ReaderMenuId.dayNight,
    icon: Icon(
      prefs.mode == DisplayMode.day ? Icons.light_mode : Icons.dark_mode,
    ),
    label: l10n.readerDayNight,
    onPressed: onToggleMode,
  ),
  ReaderMenuItem(
    id: ReaderMenuId.translate,
    icon: const Icon(Icons.translate),
    selectedIcon: const Badge(
      label: Icon(Icons.check, size: 10),
      child: Icon(Icons.translate),
    ),
    label: l10n.readerTranslateOnSelect,
    tooltip: prefs.translateOnSelect
        ? l10n.readerTranslateOn
        : l10n.readerTranslateOff,
    selected: prefs.translateOnSelect,
    onPressed: onToggleTranslate,
  ),
  ReaderMenuItem(
    id: ReaderMenuId.text,
    icon: const Text('Aa'),
    label: l10n.readerText,
    onPressed: onOpenQuickSettings,
  ),
  if (onOpenCheatSheet != null)
    ReaderMenuItem(
      id: ReaderMenuId.cheatSheet,
      icon: const Icon(Icons.lightbulb_outline),
      label: l10n.readerCheatSheet,
      onPressed: onOpenCheatSheet,
    ),
  if (onOpenHistory != null)
    ReaderMenuItem(
      id: ReaderMenuId.history,
      icon: const Icon(Icons.history),
      label: l10n.readerHistory,
      onPressed: onOpenHistory,
    ),
  if (onOpenSettings != null)
    ReaderMenuItem(
      id: ReaderMenuId.settings,
      icon: const Icon(Icons.settings_outlined),
      label: l10n.readerSettings,
      onPressed: onOpenSettings,
      pinnable: false,
    ),
];

/// The top bar button of a pinned [item].
Widget pinnedButton(BuildContext context, ReaderMenuItem item) {
  final selected = item.selected;
  return IconButton(
    key: ValueKey('reader-pinned-${item.id.name}'),
    // A toggle that is on: filled button with a check mark (T-089).
    isSelected: selected,
    icon: item.icon,
    selectedIcon: item.selectedIcon,
    style: selected ?? false
        ? IconButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
          )
        : null,
    tooltip: item.tooltip ?? item.label,
    onPressed: item.onPressed,
  );
}

/// The gear: a dropdown with every item of [items]; a tap runs the item and
/// closes the dropdown, the pin next to it pins or unpins the item and keeps
/// the dropdown open.
class ReaderMenuButton extends StatelessWidget {
  /// Creates the gear.
  const new({
    required this.items,
    required this.pinned,
    required this.onTogglePinned,
    super.key,
  });

  /// The items of the dropdown.
  final List<ReaderMenuItem> items;

  /// Ids of the pinned items.
  final List<String> pinned;

  /// Called with the id of the item whose pin was tapped.
  final ValueChanged<String> onTogglePinned;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MenuAnchor(
      menuChildren: [for (final item in items) _entry(l10n, item)],
      builder: (context, controller, _) => IconButton(
        icon: const Icon(Icons.settings),
        tooltip: l10n.readerMenu,
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }

  Widget _entry(AppLocalizations l10n, ReaderMenuItem item) {
    final isPinned = pinned.contains(item.id.name);
    final pin = !item.pinnable
        ? null
        : IconButton(
            key: ValueKey('reader-pin-${item.id.name}'),
            icon: Icon(isPinned ? Icons.push_pin : Icons.push_pin_outlined),
            tooltip: isPinned ? l10n.readerUnpin : l10n.readerPin,
            onPressed: () => onTogglePinned(item.id.name),
          );
    // A toggle that is on shows the same icon as its top bar button: the
    // translate icon with a check mark (T-089).
    final icon = (item.selected ?? false)
        ? item.selectedIcon ?? item.icon
        : item.icon;
    return MenuItemButton(
      key: ValueKey('reader-menu-${item.id.name}'),
      leadingIcon: SizedBox(width: 24, child: Center(child: icon)),
      trailingIcon: pin,
      onPressed: item.onPressed,
      child: Text(item.label),
    );
  }
}
