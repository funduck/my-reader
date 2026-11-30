/// Helpers for widget tests of screens that use `AppLocalizations`.
library;

import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.g.dart';

/// The English strings, for expectations: `englishStrings.libraryTitle`.
final AppLocalizations englishStrings = lookupAppLocalizations(
  const Locale('en'),
);

/// A `MaterialApp` with the app's localization delegates and locales, showing
/// [child] as its home.
///
/// Screens read texts from `AppLocalizations.of(context)`, which fails without
/// a delegate, so every widget test that draws a screen builds its app with
/// this (or copies [AppLocalizations.localizationsDelegates] into its own
/// `MaterialApp`).
MaterialApp localizedApp(Widget child, {ThemeData? theme}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: theme,
  home: child,
);
