import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.g.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.g.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @commonKnown.
  ///
  /// In en, this message translates to:
  /// **'Known'**
  String get commonKnown;

  /// No description provided for @commonUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get commonUndo;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get commonRemove;

  /// No description provided for @commonSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get commonSelect;

  /// No description provided for @commonOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get commonOpenSettings;

  /// No description provided for @commonPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String commonPercent(int percent);

  /// No description provided for @commonLevel.
  ///
  /// In en, this message translates to:
  /// **'Level {name}'**
  String commonLevel(String name);

  /// No description provided for @commonLevelAbout.
  ///
  /// In en, this message translates to:
  /// **'Level about {name}'**
  String commonLevelAbout(String name);

  /// No description provided for @commonDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get commonDecrease;

  /// No description provided for @commonIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get commonIncrease;

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'My reader'**
  String get appTitle;

  /// No description provided for @appDemoTitle.
  ///
  /// In en, this message translates to:
  /// **'My reader demo'**
  String get appDemoTitle;

  /// No description provided for @appDemoScenarios.
  ///
  /// In en, this message translates to:
  /// **'Demo scenarios'**
  String get appDemoScenarios;

  /// No description provided for @libraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get libraryTitle;

  /// No description provided for @libraryHistoryTooltip.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get libraryHistoryTooltip;

  /// No description provided for @librarySettingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get librarySettingsTooltip;

  /// No description provided for @libraryImportBook.
  ///
  /// In en, this message translates to:
  /// **'Import book'**
  String get libraryImportBook;

  /// No description provided for @libraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No books yet. Import an EPUB.'**
  String get libraryEmpty;

  /// No description provided for @libraryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Library is unavailable: {error}'**
  String libraryUnavailable(String error);

  /// No description provided for @libraryAdded.
  ///
  /// In en, this message translates to:
  /// **'Added: {title}'**
  String libraryAdded(String title);

  /// No description provided for @libraryAlreadyIn.
  ///
  /// In en, this message translates to:
  /// **'Already in the library: {title}'**
  String libraryAlreadyIn(String title);

  /// No description provided for @libraryBookMenuTooltip.
  ///
  /// In en, this message translates to:
  /// **'Book menu'**
  String get libraryBookMenuTooltip;

  /// No description provided for @libraryDeleteBookTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete book?'**
  String get libraryDeleteBookTitle;

  /// No description provided for @libraryDeleteBookBody.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" will be removed from the library together with its reading position and cheat sheet. Your lookup history will stay.'**
  String libraryDeleteBookBody(String title);

  /// No description provided for @libraryBookDeleted.
  ///
  /// In en, this message translates to:
  /// **'Book deleted'**
  String get libraryBookDeleted;

  /// No description provided for @libraryUnsupportedFile.
  ///
  /// In en, this message translates to:
  /// **'This file is not a supported book.'**
  String get libraryUnsupportedFile;

  /// No description provided for @libraryCannotReadFile.
  ///
  /// In en, this message translates to:
  /// **'Could not read the file: {message}'**
  String libraryCannotReadFile(String message);

  /// No description provided for @historyTitle.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyTitle;

  /// No description provided for @historyTabWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get historyTabWords;

  /// No description provided for @historyTabPhrases.
  ///
  /// In en, this message translates to:
  /// **'Phrases'**
  String get historyTabPhrases;

  /// No description provided for @historyAllBooks.
  ///
  /// In en, this message translates to:
  /// **'All books'**
  String get historyAllBooks;

  /// No description provided for @historyNoKnownWords.
  ///
  /// In en, this message translates to:
  /// **'No known words.'**
  String get historyNoKnownWords;

  /// No description provided for @historyNoLookups.
  ///
  /// In en, this message translates to:
  /// **'No lookups yet.'**
  String get historyNoLookups;

  /// No description provided for @historyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'History is unavailable: {error}'**
  String historyUnavailable(String error);

  /// No description provided for @historyKnownRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed from known: {word}'**
  String historyKnownRemoved(String word);

  /// No description provided for @historyRemoveKnownTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove from known'**
  String get historyRemoveKnownTooltip;

  /// No description provided for @historyLookupCount.
  ///
  /// In en, this message translates to:
  /// **'×{count}'**
  String historyLookupCount(int count);

  /// No description provided for @historyPhraseDeleted.
  ///
  /// In en, this message translates to:
  /// **'Phrase deleted'**
  String get historyPhraseDeleted;

  /// No description provided for @historyPhrasesHint.
  ///
  /// In en, this message translates to:
  /// **'Select several words while reading to translate a phrase'**
  String get historyPhrasesHint;

  /// No description provided for @historyPhrasesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Phrases are unavailable: {error}'**
  String historyPhrasesUnavailable(String error);

  /// No description provided for @historyReviewFilter.
  ///
  /// In en, this message translates to:
  /// **'To review'**
  String get historyReviewFilter;

  /// No description provided for @historyNoReview.
  ///
  /// In en, this message translates to:
  /// **'Nothing to review.'**
  String get historyNoReview;

  /// No description provided for @historyReviewAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to review'**
  String get historyReviewAdd;

  /// No description provided for @historyReviewRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from review'**
  String get historyReviewRemove;

  /// No description provided for @lookupSomethingWrong.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get lookupSomethingWrong;

  /// No description provided for @lookupNothingFound.
  ///
  /// In en, this message translates to:
  /// **'Nothing found for \"{text}\".'**
  String lookupNothingFound(String text);

  /// No description provided for @lookupNoDictionary.
  ///
  /// In en, this message translates to:
  /// **'No dictionary available. Install a dictionary pack in settings.'**
  String get lookupNoDictionary;

  /// No description provided for @lookupModeEnRu.
  ///
  /// In en, this message translates to:
  /// **'English → Russian'**
  String get lookupModeEnRu;

  /// No description provided for @lookupModeEnEn.
  ///
  /// In en, this message translates to:
  /// **'English → English'**
  String get lookupModeEnEn;

  /// No description provided for @lookupDictionary.
  ///
  /// In en, this message translates to:
  /// **'Dictionary'**
  String get lookupDictionary;

  /// No description provided for @lookupDictionaryAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get lookupDictionaryAuto;

  /// No description provided for @lookupLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get lookupLoading;

  /// No description provided for @lookupPhraseNoKey.
  ///
  /// In en, this message translates to:
  /// **'Phrase translation needs the service token or a DeepL key'**
  String get lookupPhraseNoKey;

  /// No description provided for @lookupPhraseNetwork.
  ///
  /// In en, this message translates to:
  /// **'The translation service is unreachable'**
  String get lookupPhraseNetwork;

  /// No description provided for @lookupPhraseTimeout.
  ///
  /// In en, this message translates to:
  /// **'The translation service is unreachable'**
  String get lookupPhraseTimeout;

  /// No description provided for @lookupPhraseBadKey.
  ///
  /// In en, this message translates to:
  /// **'DeepL rejected the API key. Check it in settings.'**
  String get lookupPhraseBadKey;

  /// No description provided for @lookupPhraseQuota.
  ///
  /// In en, this message translates to:
  /// **'The DeepL quota of this key is used up.'**
  String get lookupPhraseQuota;

  /// No description provided for @lookupPhraseRateLimit.
  ///
  /// In en, this message translates to:
  /// **'Too many requests to DeepL. Wait a moment and try again.'**
  String get lookupPhraseRateLimit;

  /// No description provided for @lookupPhraseServerError.
  ///
  /// In en, this message translates to:
  /// **'DeepL has a problem. Try again later.'**
  String get lookupPhraseServerError;

  /// No description provided for @lookupPhraseOther.
  ///
  /// In en, this message translates to:
  /// **'The translation failed.'**
  String get lookupPhraseOther;

  /// No description provided for @lookupPhraseNotFound.
  ///
  /// In en, this message translates to:
  /// **'No translation for this phrase.'**
  String get lookupPhraseNotFound;

  /// No description provided for @lookupPhraseTooLong.
  ///
  /// In en, this message translates to:
  /// **'Select one sentence at most'**
  String get lookupPhraseTooLong;

  /// No description provided for @lookupPhraseBadToken.
  ///
  /// In en, this message translates to:
  /// **'The service rejected the token'**
  String get lookupPhraseBadToken;

  /// No description provided for @lookupPhraseServiceDisabled.
  ///
  /// In en, this message translates to:
  /// **'The service has no token set'**
  String get lookupPhraseServiceDisabled;

  /// No description provided for @lookupPhraseTurnedOff.
  ///
  /// In en, this message translates to:
  /// **'Phrase translation is turned off in settings.'**
  String get lookupPhraseTurnedOff;

  /// No description provided for @lookupPhraseProviderServiceLlm.
  ///
  /// In en, this message translates to:
  /// **'LLM (service)'**
  String get lookupPhraseProviderServiceLlm;

  /// No description provided for @lookupPhraseProviderServiceDeepl.
  ///
  /// In en, this message translates to:
  /// **'DeepL (service)'**
  String get lookupPhraseProviderServiceDeepl;

  /// No description provided for @lookupPhraseProviderDeepl.
  ///
  /// In en, this message translates to:
  /// **'DeepL (your key)'**
  String get lookupPhraseProviderDeepl;

  /// No description provided for @lookupContextButton.
  ///
  /// In en, this message translates to:
  /// **'In context'**
  String get lookupContextButton;

  /// No description provided for @lookupContextByLlm.
  ///
  /// In en, this message translates to:
  /// **'LLM (service)'**
  String get lookupContextByLlm;

  /// No description provided for @lookupContextNoKey.
  ///
  /// In en, this message translates to:
  /// **'Set the service token in settings to translate in context.'**
  String get lookupContextNoKey;

  /// No description provided for @lookupContextNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check the network and try again.'**
  String get lookupContextNetwork;

  /// No description provided for @lookupContextTimeout.
  ///
  /// In en, this message translates to:
  /// **'The service did not answer in time.'**
  String get lookupContextTimeout;

  /// No description provided for @lookupContextBadToken.
  ///
  /// In en, this message translates to:
  /// **'The service rejected the token. Check it in settings.'**
  String get lookupContextBadToken;

  /// No description provided for @lookupContextRateLimit.
  ///
  /// In en, this message translates to:
  /// **'Too many requests to the service. Wait a moment and try again.'**
  String get lookupContextRateLimit;

  /// No description provided for @lookupContextDisabled.
  ///
  /// In en, this message translates to:
  /// **'The service has no token set.'**
  String get lookupContextDisabled;

  /// No description provided for @lookupContextTurnedOff.
  ///
  /// In en, this message translates to:
  /// **'The service is turned off in settings.'**
  String get lookupContextTurnedOff;

  /// No description provided for @lookupContextServerError.
  ///
  /// In en, this message translates to:
  /// **'The service has a problem. Try again later.'**
  String get lookupContextServerError;

  /// No description provided for @lookupContextNotFound.
  ///
  /// In en, this message translates to:
  /// **'No meaning found for this word here.'**
  String get lookupContextNotFound;

  /// No description provided for @lookupContextOther.
  ///
  /// In en, this message translates to:
  /// **'The translation in context failed.'**
  String get lookupContextOther;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsProfileError.
  ///
  /// In en, this message translates to:
  /// **'Cannot load the profile: {error}'**
  String settingsProfileError(String error);

  /// No description provided for @settingsServiceUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an http:// or https:// address'**
  String get settingsServiceUrlInvalid;

  /// No description provided for @settingsServiceUrlSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot save: {error}'**
  String settingsServiceUrlSaveFailed(String error);

  /// No description provided for @settingsServiceAddress.
  ///
  /// In en, this message translates to:
  /// **'Service address'**
  String get settingsServiceAddress;

  /// No description provided for @settingsLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get settingsLearning;

  /// No description provided for @settingsDefaultMode.
  ///
  /// In en, this message translates to:
  /// **'Default lookup mode'**
  String get settingsDefaultMode;

  /// No description provided for @settingsModeEnRu.
  ///
  /// In en, this message translates to:
  /// **'EN → RU'**
  String get settingsModeEnRu;

  /// No description provided for @settingsModeEnEn.
  ///
  /// In en, this message translates to:
  /// **'EN → EN'**
  String get settingsModeEnEn;

  /// No description provided for @settingsMyLevel.
  ///
  /// In en, this message translates to:
  /// **'My level'**
  String get settingsMyLevel;

  /// No description provided for @settingsCheatSheetPiece.
  ///
  /// In en, this message translates to:
  /// **'Cheat sheet piece'**
  String get settingsCheatSheetPiece;

  /// No description provided for @settingsScopeChapter.
  ///
  /// In en, this message translates to:
  /// **'To end of chapter'**
  String get settingsScopeChapter;

  /// No description provided for @settingsScopePages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get settingsScopePages;

  /// No description provided for @settingsPacks.
  ///
  /// In en, this message translates to:
  /// **'Packs'**
  String get settingsPacks;

  /// No description provided for @settingsRefreshPacks.
  ///
  /// In en, this message translates to:
  /// **'Refresh packs'**
  String get settingsRefreshPacks;

  /// No description provided for @settingsPackNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get settingsPackNotInstalled;

  /// No description provided for @settingsPackInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed {version}'**
  String settingsPackInstalled(String version);

  /// No description provided for @settingsPackUpdatable.
  ///
  /// In en, this message translates to:
  /// **'Installed {installed}, update {offered}'**
  String settingsPackUpdatable(String installed, String offered);

  /// No description provided for @settingsPackDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {percent}%'**
  String settingsPackDownloading(int percent);

  /// No description provided for @settingsPackSizeMb.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String settingsPackSizeMb(String size);

  /// No description provided for @settingsPackUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get settingsPackUpdate;

  /// No description provided for @settingsPackDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get settingsPackDownload;

  /// No description provided for @settingsCannotReadPacks.
  ///
  /// In en, this message translates to:
  /// **'Cannot read packs: {error}'**
  String settingsCannotReadPacks(String error);

  /// No description provided for @settingsServiceUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Service is not reachable: {error}'**
  String settingsServiceUnreachable(String error);

  /// No description provided for @settingsDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed: {error}'**
  String settingsDownloadFailed(String error);

  /// No description provided for @settingsDictionaries.
  ///
  /// In en, this message translates to:
  /// **'Dictionaries'**
  String get settingsDictionaries;

  /// No description provided for @settingsImportStarDict.
  ///
  /// In en, this message translates to:
  /// **'Import StarDict'**
  String get settingsImportStarDict;

  /// No description provided for @settingsImportHint.
  ///
  /// In en, this message translates to:
  /// **'Pick the .ifo, .idx and .dict (or .dict.dz) files together.'**
  String get settingsImportHint;

  /// No description provided for @settingsNoDictionaries.
  ///
  /// In en, this message translates to:
  /// **'No dictionaries imported.'**
  String get settingsNoDictionaries;

  /// No description provided for @settingsDictionaryInfo.
  ///
  /// In en, this message translates to:
  /// **'{mode} · {count, plural, one{{count} word} other{{count} words}}'**
  String settingsDictionaryInfo(String mode, int count);

  /// No description provided for @settingsDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}'**
  String settingsDeleteTooltip(String name);

  /// No description provided for @settingsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String settingsDeleteTitle(String name);

  /// No description provided for @settingsDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'The imported copy is deleted; the original files stay where they are.'**
  String get settingsDeleteBody;

  /// No description provided for @settingsModeDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Which direction does it translate?'**
  String get settingsModeDialogTitle;

  /// No description provided for @settingsCannotReadDictionaries.
  ///
  /// In en, this message translates to:
  /// **'Cannot read dictionaries: {error}'**
  String settingsCannotReadDictionaries(String error);

  /// No description provided for @settingsNotStarDict.
  ///
  /// In en, this message translates to:
  /// **'Not a StarDict dictionary: {message}'**
  String settingsNotStarDict(String message);

  /// No description provided for @settingsCannotReadFiles.
  ///
  /// In en, this message translates to:
  /// **'Cannot read the files: {message}'**
  String settingsCannotReadFiles(String message);

  /// No description provided for @settingsCannotRemove.
  ///
  /// In en, this message translates to:
  /// **'Cannot remove: {error}'**
  String settingsCannotRemove(String error);

  /// No description provided for @settingsLookupOrder.
  ///
  /// In en, this message translates to:
  /// **'Lookup order'**
  String get settingsLookupOrder;

  /// No description provided for @settingsLookupOrderHint.
  ///
  /// In en, this message translates to:
  /// **'Dictionaries are tried from the top until one has the word. Drag to reorder.'**
  String get settingsLookupOrderHint;

  /// No description provided for @settingsProviderOnline.
  ///
  /// In en, this message translates to:
  /// **'online'**
  String get settingsProviderOnline;

  /// No description provided for @settingsProviderOffline.
  ///
  /// In en, this message translates to:
  /// **'offline'**
  String get settingsProviderOffline;

  /// No description provided for @settingsService.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get settingsService;

  /// No description provided for @settingsServiceHint.
  ///
  /// In en, this message translates to:
  /// **'Packs, phrase translation and \"in context\" come from this service. Leave the address empty to use {url}.'**
  String settingsServiceHint(String url);

  /// No description provided for @settingsServiceTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Service token'**
  String get settingsServiceTokenLabel;

  /// No description provided for @settingsTokenReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot read the saved token.'**
  String get settingsTokenReadFailed;

  /// No description provided for @settingsTokenSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved token: {token}'**
  String settingsTokenSaved(String token);

  /// No description provided for @settingsNoTokenSaved.
  ///
  /// In en, this message translates to:
  /// **'No token saved'**
  String get settingsNoTokenSaved;

  /// No description provided for @settingsEnterToken.
  ///
  /// In en, this message translates to:
  /// **'Enter the token'**
  String get settingsEnterToken;

  /// No description provided for @settingsTokenSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot save the token: {error}'**
  String settingsTokenSaveFailed(String error);

  /// No description provided for @settingsTokenRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot remove the token: {error}'**
  String settingsTokenRemoveFailed(String error);

  /// No description provided for @settingsDeepl.
  ///
  /// In en, this message translates to:
  /// **'DeepL (fallback)'**
  String get settingsDeepl;

  /// No description provided for @settingsDeeplEnabled.
  ///
  /// In en, this message translates to:
  /// **'Use DeepL'**
  String get settingsDeeplEnabled;

  /// No description provided for @settingsServiceEnabled.
  ///
  /// In en, this message translates to:
  /// **'Translate through the service'**
  String get settingsServiceEnabled;

  /// No description provided for @settingsServiceEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Phrases and \"in context\". Packs download from the service either way.'**
  String get settingsServiceEnabledHint;

  /// No description provided for @settingsDeeplHint.
  ///
  /// In en, this message translates to:
  /// **'Translates phrases only when the service is unavailable.'**
  String get settingsDeeplHint;

  /// No description provided for @settingsKeyReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot read the saved key.'**
  String get settingsKeyReadFailed;

  /// No description provided for @settingsKeySaved.
  ///
  /// In en, this message translates to:
  /// **'Saved key: {key}'**
  String settingsKeySaved(String key);

  /// No description provided for @settingsNoKeySaved.
  ///
  /// In en, this message translates to:
  /// **'No key saved'**
  String get settingsNoKeySaved;

  /// No description provided for @settingsEnterKey.
  ///
  /// In en, this message translates to:
  /// **'Enter the key'**
  String get settingsEnterKey;

  /// No description provided for @settingsKeySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot save the key: {error}'**
  String settingsKeySaveFailed(String error);

  /// No description provided for @settingsKeyRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot remove the key: {error}'**
  String settingsKeyRemoveFailed(String error);

  /// No description provided for @settingsDeeplKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'DeepL API key'**
  String get settingsDeeplKeyLabel;

  /// No description provided for @settingsGetFreeKey.
  ///
  /// In en, this message translates to:
  /// **'Get a free key: {url}'**
  String settingsGetFreeKey(String url);

  /// No description provided for @settingsHighlights.
  ///
  /// In en, this message translates to:
  /// **'Highlights'**
  String get settingsHighlights;

  /// No description provided for @settingsHighlightEnabled.
  ///
  /// In en, this message translates to:
  /// **'Highlight words in the text'**
  String get settingsHighlightEnabled;

  /// No description provided for @settingsHighlightDifficult.
  ///
  /// In en, this message translates to:
  /// **'Difficult words'**
  String get settingsHighlightDifficult;

  /// No description provided for @settingsHighlightCheatSheet.
  ///
  /// In en, this message translates to:
  /// **'Cheat sheet'**
  String get settingsHighlightCheatSheet;

  /// No description provided for @settingsHighlightLookedUp.
  ///
  /// In en, this message translates to:
  /// **'Looked up'**
  String get settingsHighlightLookedUp;

  /// No description provided for @settingsHighlightRecent.
  ///
  /// In en, this message translates to:
  /// **'Just translated'**
  String get settingsHighlightRecent;

  /// No description provided for @settingsFrequencyThreshold.
  ///
  /// In en, this message translates to:
  /// **'Word frequency threshold'**
  String get settingsFrequencyThreshold;

  /// No description provided for @settingsFrequencyHint.
  ///
  /// In en, this message translates to:
  /// **'Frequency in bars, 1 to 5, as on the cheat sheet. Words with fewer bars are left out of the cheat sheet and the difficult words highlight. 1 leaves everything in.'**
  String get settingsFrequencyHint;

  /// No description provided for @settingsReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get settingsReading;

  /// No description provided for @settingsFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get settingsFontSize;

  /// No description provided for @settingsLineSpacing.
  ///
  /// In en, this message translates to:
  /// **'Line spacing'**
  String get settingsLineSpacing;

  /// No description provided for @settingsDimming.
  ///
  /// In en, this message translates to:
  /// **'Dimming'**
  String get settingsDimming;

  /// No description provided for @settingsModeDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get settingsModeDay;

  /// No description provided for @settingsModeNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get settingsModeNight;

  /// No description provided for @settingsLayoutPages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get settingsLayoutPages;

  /// No description provided for @settingsLayoutScroll.
  ///
  /// In en, this message translates to:
  /// **'Scroll'**
  String get settingsLayoutScroll;

  /// No description provided for @settingsEdgeTaps.
  ///
  /// In en, this message translates to:
  /// **'Turn pages by tapping the screen edges'**
  String get settingsEdgeTaps;

  /// No description provided for @settingsDayPalette.
  ///
  /// In en, this message translates to:
  /// **'Day palette'**
  String get settingsDayPalette;

  /// No description provided for @settingsNightPalette.
  ///
  /// In en, this message translates to:
  /// **'Night palette'**
  String get settingsNightPalette;

  /// No description provided for @settingsPaletteBackground.
  ///
  /// In en, this message translates to:
  /// **'{palette}: background'**
  String settingsPaletteBackground(String palette);

  /// No description provided for @settingsPaletteText.
  ///
  /// In en, this message translates to:
  /// **'{palette}: text'**
  String settingsPaletteText(String palette);

  /// No description provided for @settingsBackgroundHex.
  ///
  /// In en, this message translates to:
  /// **'Background (HEX)'**
  String get settingsBackgroundHex;

  /// No description provided for @settingsTextHex.
  ///
  /// In en, this message translates to:
  /// **'Text (HEX)'**
  String get settingsTextHex;

  /// No description provided for @settingsSampleText.
  ///
  /// In en, this message translates to:
  /// **'The quick brown fox jumps over the lazy dog. Reading in your own language of colours is easier on the eyes.'**
  String get settingsSampleText;

  /// No description provided for @settingsLowContrast.
  ///
  /// In en, this message translates to:
  /// **'Low contrast: {ratio}:1, at least 4.5:1 is easier to read.'**
  String settingsLowContrast(String ratio);

  /// No description provided for @settingsPaletteSemantics.
  ///
  /// In en, this message translates to:
  /// **'Palette {text} on {background}'**
  String settingsPaletteSemantics(String text, String background);

  /// No description provided for @settingsColorButtonSemantics.
  ///
  /// In en, this message translates to:
  /// **'{title} {color}, pick on the colour wheel'**
  String settingsColorButtonSemantics(String title, String color);

  /// No description provided for @settingsHexInvalid.
  ///
  /// In en, this message translates to:
  /// **'Six hex digits, for example F4ECD8'**
  String get settingsHexInvalid;

  /// No description provided for @settingsTextureTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The image is larger than 5 MB. Choose a smaller one.'**
  String get settingsTextureTooLarge;

  /// No description provided for @settingsTextureUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Cannot read the image. Choose another one.'**
  String get settingsTextureUnreadable;

  /// No description provided for @settingsBackgroundTexture.
  ///
  /// In en, this message translates to:
  /// **'Background texture'**
  String get settingsBackgroundTexture;

  /// No description provided for @settingsTextureNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get settingsTextureNone;

  /// No description provided for @settingsTexturePaper.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get settingsTexturePaper;

  /// No description provided for @settingsTextureNoise.
  ///
  /// In en, this message translates to:
  /// **'Noise'**
  String get settingsTextureNoise;

  /// No description provided for @settingsTextureLinen.
  ///
  /// In en, this message translates to:
  /// **'Linen'**
  String get settingsTextureLinen;

  /// No description provided for @settingsTextureOwn.
  ///
  /// In en, this message translates to:
  /// **'Own…'**
  String get settingsTextureOwn;

  /// No description provided for @settingsTextureSemantics.
  ///
  /// In en, this message translates to:
  /// **'Texture {name}'**
  String settingsTextureSemantics(String name);

  /// No description provided for @settingsTextureVisibility.
  ///
  /// In en, this message translates to:
  /// **'Texture visibility'**
  String get settingsTextureVisibility;

  /// No description provided for @settingsFont.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get settingsFont;

  /// No description provided for @settingsFontSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsFontSystem;

  /// No description provided for @settingsFontFiles.
  ///
  /// In en, this message translates to:
  /// **'Font files…'**
  String get settingsFontFiles;

  /// No description provided for @settingsFontFolder.
  ///
  /// In en, this message translates to:
  /// **'Font folder…'**
  String get settingsFontFolder;

  /// No description provided for @settingsFontChooseFolderAgain.
  ///
  /// In en, this message translates to:
  /// **'Choose the folder again'**
  String get settingsFontChooseFolderAgain;

  /// No description provided for @settingsFontUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Cannot read the font file. Choose another.'**
  String get settingsFontUnreadable;

  /// No description provided for @settingsColorHexShort.
  ///
  /// In en, this message translates to:
  /// **'Six hex digits'**
  String get settingsColorHexShort;

  /// No description provided for @settingsColorBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness {percent}%'**
  String settingsColorBrightness(int percent);

  /// No description provided for @settingsColorHexLabel.
  ///
  /// In en, this message translates to:
  /// **'HEX'**
  String get settingsColorHexLabel;

  /// No description provided for @settingsColorWas.
  ///
  /// In en, this message translates to:
  /// **'Was {before}, now {after}'**
  String settingsColorWas(String before, String after);

  /// No description provided for @settingsColorWheel.
  ///
  /// In en, this message translates to:
  /// **'Colour wheel, hue {hue} degrees, saturation {saturation}%. Type the colour in the HEX field instead.'**
  String settingsColorWheel(int hue, int saturation);

  /// No description provided for @cheatsheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Cheat sheet'**
  String get cheatsheetTitle;

  /// No description provided for @cheatsheetTitleChapter.
  ///
  /// In en, this message translates to:
  /// **'To end of chapter'**
  String get cheatsheetTitleChapter;

  /// No description provided for @cheatsheetTitlePages.
  ///
  /// In en, this message translates to:
  /// **'Next ~{pages, plural, one{{pages} page} other{{pages} pages}}'**
  String cheatsheetTitlePages(int pages);

  /// No description provided for @cheatsheetLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not prepare the cheat sheet.'**
  String get cheatsheetLoadFailed;

  /// No description provided for @cheatsheetEmpty.
  ///
  /// In en, this message translates to:
  /// **'No unfamiliar words found.'**
  String get cheatsheetEmpty;

  /// No description provided for @cheatsheetRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get cheatsheetRead;

  /// No description provided for @cheatsheetKnow.
  ///
  /// In en, this message translates to:
  /// **'Know'**
  String get cheatsheetKnow;

  /// No description provided for @cheatsheetMarkedKnown.
  ///
  /// In en, this message translates to:
  /// **'Marked as known: {word}'**
  String cheatsheetMarkedKnown(String word);

  /// No description provided for @cheatsheetLookedUp.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Looked up {count} time} other{Looked up {count} times}}'**
  String cheatsheetLookedUp(int count);

  /// No description provided for @cheatsheetFrequency.
  ///
  /// In en, this message translates to:
  /// **'Frequency {bars} of {total}'**
  String cheatsheetFrequency(int bars, int total);

  /// No description provided for @cheatsheetAboveLevel.
  ///
  /// In en, this message translates to:
  /// **'Above level'**
  String get cheatsheetAboveLevel;

  /// No description provided for @cheatsheetWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get cheatsheetWords;

  /// No description provided for @cheatsheetPages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get cheatsheetPages;

  /// No description provided for @cheatsheetFewer.
  ///
  /// In en, this message translates to:
  /// **'Fewer'**
  String get cheatsheetFewer;

  /// No description provided for @cheatsheetMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get cheatsheetMore;

  /// No description provided for @cheatsheetSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved cheat sheet'**
  String get cheatsheetSavedTitle;

  /// No description provided for @cheatsheetSavedHint.
  ///
  /// In en, this message translates to:
  /// **'The list you read before. It stays until you finish it.'**
  String get cheatsheetSavedHint;

  /// No description provided for @cheatsheetStartNew.
  ///
  /// In en, this message translates to:
  /// **'Finish and start a new one'**
  String get cheatsheetStartNew;

  /// No description provided for @cheatsheetJumpToEnd.
  ///
  /// In en, this message translates to:
  /// **'To the end'**
  String get cheatsheetJumpToEnd;

  /// No description provided for @cheatsheetJumpToStart.
  ///
  /// In en, this message translates to:
  /// **'To the start'**
  String get cheatsheetJumpToStart;

  /// No description provided for @quizTitle.
  ///
  /// In en, this message translates to:
  /// **'Quiz'**
  String get quizTitle;

  /// No description provided for @quizLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not prepare the quiz.'**
  String get quizLoadFailed;

  /// No description provided for @quizEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing to check: no words are left in the cheat sheet.'**
  String get quizEmpty;

  /// No description provided for @quizDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get quizDone;

  /// No description provided for @quizNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get quizNext;

  /// No description provided for @quizNoTranslation.
  ///
  /// In en, this message translates to:
  /// **'No translation'**
  String get quizNoTranslation;

  /// No description provided for @quizRemember.
  ///
  /// In en, this message translates to:
  /// **'Remember'**
  String get quizRemember;

  /// No description provided for @quizDontRemember.
  ///
  /// In en, this message translates to:
  /// **'Don\'t remember'**
  String get quizDontRemember;

  /// No description provided for @quizToReview.
  ///
  /// In en, this message translates to:
  /// **'To review'**
  String get quizToReview;

  /// No description provided for @quizProgress.
  ///
  /// In en, this message translates to:
  /// **'{current} / {total}'**
  String quizProgress(int current, int total);

  /// No description provided for @quizSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get quizSummaryTitle;

  /// No description provided for @quizSummaryRemembered.
  ///
  /// In en, this message translates to:
  /// **'Remember: {count}'**
  String quizSummaryRemembered(int count);

  /// No description provided for @quizSummaryForgotten.
  ///
  /// In en, this message translates to:
  /// **'Don\'t remember: {count}'**
  String quizSummaryForgotten(int count);

  /// No description provided for @quizAnswerRemembered.
  ///
  /// In en, this message translates to:
  /// **'Remembered'**
  String get quizAnswerRemembered;

  /// No description provided for @quizAnswerForgotten.
  ///
  /// In en, this message translates to:
  /// **'Not remembered'**
  String get quizAnswerForgotten;

  /// No description provided for @quizSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get quizSave;

  /// No description provided for @quizSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Try again.'**
  String get quizSaveFailed;

  /// No description provided for @readerTitle.
  ///
  /// In en, this message translates to:
  /// **'Reader'**
  String get readerTitle;

  /// No description provided for @readerDayNight.
  ///
  /// In en, this message translates to:
  /// **'Day / Night'**
  String get readerDayNight;

  /// No description provided for @readerTranslateOn.
  ///
  /// In en, this message translates to:
  /// **'Translate: on'**
  String get readerTranslateOn;

  /// No description provided for @readerTranslateOff.
  ///
  /// In en, this message translates to:
  /// **'Translate: off'**
  String get readerTranslateOff;

  /// No description provided for @readerText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get readerText;

  /// No description provided for @readerCheatSheet.
  ///
  /// In en, this message translates to:
  /// **'Cheat sheet'**
  String get readerCheatSheet;

  /// No description provided for @readerHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get readerHistory;

  /// No description provided for @readerSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get readerSettings;

  /// No description provided for @readerMenu.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get readerMenu;

  /// No description provided for @readerTranslateOnSelect.
  ///
  /// In en, this message translates to:
  /// **'Translate on selection'**
  String get readerTranslateOnSelect;

  /// No description provided for @readerPin.
  ///
  /// In en, this message translates to:
  /// **'Pin to the top bar'**
  String get readerPin;

  /// No description provided for @readerUnpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin from the top bar'**
  String get readerUnpin;

  /// No description provided for @readerContents.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get readerContents;

  /// No description provided for @readerLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get readerLibrary;

  /// No description provided for @readerOpenCheatSheet.
  ///
  /// In en, this message translates to:
  /// **'Open cheat sheet'**
  String get readerOpenCheatSheet;

  /// No description provided for @readerQuizOfferTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'ve reached the end of the cheat sheet'**
  String get readerQuizOfferTitle;

  /// No description provided for @readerQuizTake.
  ///
  /// In en, this message translates to:
  /// **'Take a quiz'**
  String get readerQuizTake;

  /// No description provided for @readerQuizNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get readerQuizNotNow;

  /// No description provided for @readerNextCheatSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Start the next cheat sheet?'**
  String get readerNextCheatSheetTitle;

  /// No description provided for @readerNextCheatSheetStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get readerNextCheatSheetStart;

  /// No description provided for @readerNextCheatSheetLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get readerNextCheatSheetLater;

  /// No description provided for @quizBeforeSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t taken the quiz for the last cheat sheet'**
  String get quizBeforeSheetTitle;

  /// No description provided for @quizBeforeSheetTake.
  ///
  /// In en, this message translates to:
  /// **'Take the quiz'**
  String get quizBeforeSheetTake;

  /// No description provided for @quizBeforeSheetSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get quizBeforeSheetSkip;

  /// No description provided for @readerNoToc.
  ///
  /// In en, this message translates to:
  /// **'No table of contents.'**
  String get readerNoToc;

  /// No description provided for @readerSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get readerSearch;

  /// No description provided for @readerSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search in the book'**
  String get readerSearchHint;

  /// No description provided for @readerSearchSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get readerSearchSearching;

  /// No description provided for @readerSearchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches.'**
  String get readerSearchNoMatches;

  /// No description provided for @readerSearchMatches.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} match} other{{count} matches}}'**
  String readerSearchMatches(int count);

  /// No description provided for @readerSearchTooMany.
  ///
  /// In en, this message translates to:
  /// **'The first {count} matches'**
  String readerSearchTooMany(int count);

  /// No description provided for @readerSearchPosition.
  ///
  /// In en, this message translates to:
  /// **'{index} / {count}'**
  String readerSearchPosition(int index, String count);

  /// No description provided for @readerSearchPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get readerSearchPrevious;

  /// No description provided for @readerSearchNext.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get readerSearchNext;

  /// No description provided for @readerSearchReturn.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get readerSearchReturn;

  /// No description provided for @readerSearchReturnTooltip.
  ///
  /// In en, this message translates to:
  /// **'Back to where you were'**
  String get readerSearchReturnTooltip;

  /// No description provided for @readerSearchResults.
  ///
  /// In en, this message translates to:
  /// **'Search results'**
  String get readerSearchResults;

  /// No description provided for @readerSearchClose.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get readerSearchClose;

  /// No description provided for @readerProgress.
  ///
  /// In en, this message translates to:
  /// **'Reading progress'**
  String get readerProgress;

  /// No description provided for @readerProgressWithTitle.
  ///
  /// In en, this message translates to:
  /// **'{title} · {percent}'**
  String readerProgressWithTitle(String title, String percent);

  /// No description provided for @readerFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get readerFontSize;

  /// No description provided for @readerLineSpacing.
  ///
  /// In en, this message translates to:
  /// **'Line spacing'**
  String get readerLineSpacing;

  /// No description provided for @readerTopMargin.
  ///
  /// In en, this message translates to:
  /// **'Top margin'**
  String get readerTopMargin;

  /// No description provided for @readerBottomMargin.
  ///
  /// In en, this message translates to:
  /// **'Bottom margin'**
  String get readerBottomMargin;

  /// No description provided for @readerDimming.
  ///
  /// In en, this message translates to:
  /// **'Dimming'**
  String get readerDimming;

  /// No description provided for @readerHighlights.
  ///
  /// In en, this message translates to:
  /// **'Highlights'**
  String get readerHighlights;

  /// No description provided for @readerHighlightDifficult.
  ///
  /// In en, this message translates to:
  /// **'Difficult words'**
  String get readerHighlightDifficult;

  /// No description provided for @readerHighlightCheatSheet.
  ///
  /// In en, this message translates to:
  /// **'Cheat sheet'**
  String get readerHighlightCheatSheet;

  /// No description provided for @readerHighlightLookedUp.
  ///
  /// In en, this message translates to:
  /// **'Looked up'**
  String get readerHighlightLookedUp;

  /// No description provided for @readerHighlightRecent.
  ///
  /// In en, this message translates to:
  /// **'Just translated'**
  String get readerHighlightRecent;

  /// No description provided for @readerBookNotInLibrary.
  ///
  /// In en, this message translates to:
  /// **'This book is not in the library.'**
  String get readerBookNotInLibrary;

  /// No description provided for @readerBookCannotOpen.
  ///
  /// In en, this message translates to:
  /// **'The book cannot be opened.'**
  String get readerBookCannotOpen;

  /// No description provided for @readerBookCannotOpenReason.
  ///
  /// In en, this message translates to:
  /// **'The book cannot be opened: {reason}'**
  String readerBookCannotOpenReason(String reason);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
