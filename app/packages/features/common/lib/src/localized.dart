import '../l10n/app_localizations.g.dart';

/// A message that is turned into text only when it is drawn.
///
/// Controllers and other code without a `BuildContext` keep failures as a
/// [LocalizedText] in their state; the screen calls it with the strings of
/// its locale: `state.error?.call(AppLocalizations.of(context))`.
typedef LocalizedText = String Function(AppLocalizations l10n);
