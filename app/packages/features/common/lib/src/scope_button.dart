import 'package:core/domain_lookup.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.g.dart';

/// The piece of text a cheat sheet covers, as one button (T-149): it shows the
/// current mode, and a press switches to the next one in a circle, "Pages" →
/// "To end of chapter" → "Pages". The page count is a separate field.
///
/// One button instead of two segments: the segments and the page field did
/// not fit the width of a phone.
class CheatSheetScopeButton extends StatelessWidget {
  /// Creates the button for [scope].
  const new({required this.scope, required this.onChanged, super.key});

  /// The mode shown.
  final CheatSheetScope scope;

  /// Called with the next mode; "Pages" starts from
  /// [CheatSheetScope.defaultScope].
  final ValueChanged<CheatSheetScope> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (label, next) = switch (scope) {
      CheatSheetPages() => (
        l10n.settingsScopePages,
        const CheatSheetChapter() as CheatSheetScope,
      ),
      CheatSheetChapter() => (
        l10n.settingsScopeChapter,
        CheatSheetScope.defaultScope,
      ),
    };
    return OutlinedButton.icon(
      onPressed: () => onChanged(next),
      icon: const Icon(Icons.sync_alt, size: 18),
      label: Text(label),
    );
  }
}
