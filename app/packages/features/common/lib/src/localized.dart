import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.g.dart';

/// A message that is turned into text only when it is drawn.
///
/// Controllers and other code without a `BuildContext` keep failures as a
/// [LocalizedText] in their state; the screen calls it with the strings of
/// its locale: `state.error?.call(AppLocalizations.of(context))`.
typedef LocalizedText = String Function(AppLocalizations l10n);

/// Strings of the nearest [AppLocalizations], or the English ones when the
/// app has no delegate above [context].
///
/// Only for widgets of this package that screens without l10n still draw (the
/// cheat sheet and the reader until they move to `AppLocalizations`); screens
/// use `AppLocalizations.of(context)`, which fails loudly when the delegate is
/// missing.
AppLocalizations l10nOrEnglish(BuildContext context) =>
    Localizations.of<AppLocalizations>(context, AppLocalizations) ??
    lookupAppLocalizations(const Locale('en'));
