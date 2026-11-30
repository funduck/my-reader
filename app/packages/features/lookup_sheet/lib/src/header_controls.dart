import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

/// Compact button with the current mode (`RU` / `EN`); a press switches to the
/// other one. `onPressed: null` makes it inactive.
class ModeToggle extends StatelessWidget {
  /// Creates the button for the current [mode].
  const new({required this.mode, required this.onPressed, super.key});

  /// The current mode.
  final LookupMode mode;

  /// Called by a press; `null` makes the button inactive.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (short, full) = switch (mode) {
      LookupMode.enRu => ('RU', l10n.lookupModeEnRu),
      LookupMode.enEn => ('EN', l10n.lookupModeEnEn),
    };
    return Tooltip(
      message: full,
      excludeFromSemantics: true,
      child: OutlinedButton.icon(
        key: const Key('lookup-mode-toggle'),
        style: compactButtonStyle,
        onPressed: onPressed,
        // The swap arrows say "press to switch"; the text says which side.
        icon: const Icon(Icons.swap_horiz, size: 18),
        label: Semantics(
          label: full,
          excludeSemantics: true,
          child: Text(short),
        ),
      ),
    );
  }
}

/// The "Dictionary" row: the provider the lookup is pinned to, or "Auto".
class ProviderPicker extends StatelessWidget {
  /// Creates the row for [providers] with [selected] chosen.
  const new({
    required this.providers,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  /// The providers of the current mode.
  final List<LookupProvider> providers;

  /// The chosen provider, `null` for "Auto".
  final ProviderId? selected;

  /// Called with the new choice.
  final ValueChanged<ProviderId?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Text(
          l10n.lookupDictionary,
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(width: 12),
        Flexible(
          child: DropdownButton<ProviderId?>(
            key: const Key('lookup-provider'),
            value: selected,
            isExpanded: true,
            items: [
              DropdownMenuItem<ProviderId?>(
                child: Text(l10n.lookupDictionaryAuto),
              ),
              for (final p in providers)
                DropdownMenuItem<ProviderId?>(
                  value: p.id,
                  child: Text(p.info.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
