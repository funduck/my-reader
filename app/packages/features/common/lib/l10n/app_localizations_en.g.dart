// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.g.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get commonKnown => 'Known';

  @override
  String get commonUndo => 'Undo';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonSave => 'Save';

  @override
  String get commonRemove => 'Remove';

  @override
  String get commonSelect => 'Select';

  @override
  String get commonOpenSettings => 'Open settings';

  @override
  String commonPercent(int percent) {
    return '$percent%';
  }

  @override
  String commonLevel(String name) {
    return 'Level $name';
  }

  @override
  String commonLevelAbout(String name) {
    return 'Level about $name';
  }

  @override
  String get commonDecrease => 'Decrease';

  @override
  String get commonIncrease => 'Increase';

  @override
  String get appTitle => 'My reader';

  @override
  String get appDemoTitle => 'My reader demo';

  @override
  String get appDemoScenarios => 'Demo scenarios';

  @override
  String get libraryTitle => 'Library';

  @override
  String get libraryHistoryTooltip => 'History';

  @override
  String get librarySettingsTooltip => 'Settings';

  @override
  String get libraryImportBook => 'Import book';

  @override
  String get libraryEmpty => 'No books yet. Import an EPUB.';

  @override
  String libraryUnavailable(String error) {
    return 'Library is unavailable: $error';
  }

  @override
  String libraryAdded(String title) {
    return 'Added: $title';
  }

  @override
  String libraryAlreadyIn(String title) {
    return 'Already in the library: $title';
  }

  @override
  String get libraryBookMenuTooltip => 'Book menu';

  @override
  String get libraryDeleteBookTitle => 'Delete book?';

  @override
  String libraryDeleteBookBody(String title) {
    return '\"$title\" will be removed from the library together with its reading position and cheat sheet. Your lookup history will stay.';
  }

  @override
  String get libraryBookDeleted => 'Book deleted';

  @override
  String get libraryUnsupportedFile => 'This file is not a supported book.';

  @override
  String libraryCannotReadFile(String message) {
    return 'Could not read the file: $message';
  }

  @override
  String get historyTitle => 'History';

  @override
  String get historyTabWords => 'Words';

  @override
  String get historyTabPhrases => 'Phrases';

  @override
  String get historyAllBooks => 'All books';

  @override
  String get historyNoKnownWords => 'No known words.';

  @override
  String get historyNoLookups => 'No lookups yet.';

  @override
  String historyUnavailable(String error) {
    return 'History is unavailable: $error';
  }

  @override
  String historyKnownRemoved(String word) {
    return 'Removed from known: $word';
  }

  @override
  String get historyRemoveKnownTooltip => 'Remove from known';

  @override
  String historyLookupCount(int count) {
    return '×$count';
  }

  @override
  String get historyPhraseDeleted => 'Phrase deleted';

  @override
  String get historyPhrasesHint =>
      'Select several words while reading to translate a phrase';

  @override
  String historyPhrasesUnavailable(String error) {
    return 'Phrases are unavailable: $error';
  }

  @override
  String get historyReviewFilter => 'To review';

  @override
  String get historyNoReview => 'Nothing to review.';

  @override
  String get historyReviewAdd => 'Add to review';

  @override
  String get historyReviewRemove => 'Remove from review';

  @override
  String get lookupSomethingWrong => 'Something went wrong.';

  @override
  String lookupNothingFound(String text) {
    return 'Nothing found for \"$text\".';
  }

  @override
  String get lookupNoDictionary =>
      'No dictionary available. Install a dictionary pack in settings.';

  @override
  String get lookupModeEnRu => 'English → Russian';

  @override
  String get lookupModeEnEn => 'English → English';

  @override
  String get lookupDictionary => 'Dictionary';

  @override
  String get lookupDictionaryAuto => 'Auto';

  @override
  String get lookupLoading => 'Loading';

  @override
  String get lookupPhraseNoKey =>
      'Phrase translation needs the service token or a DeepL key';

  @override
  String get lookupPhraseNetwork => 'The translation service is unreachable';

  @override
  String get lookupPhraseTimeout => 'The translation service is unreachable';

  @override
  String get lookupPhraseBadKey =>
      'DeepL rejected the API key. Check it in settings.';

  @override
  String get lookupPhraseQuota => 'The DeepL quota of this key is used up.';

  @override
  String get lookupPhraseRateLimit =>
      'Too many requests to DeepL. Wait a moment and try again.';

  @override
  String get lookupPhraseServerError => 'DeepL has a problem. Try again later.';

  @override
  String get lookupPhraseOther => 'The translation failed.';

  @override
  String get lookupPhraseNotFound => 'No translation for this phrase.';

  @override
  String get lookupPhraseTooLong => 'Select one sentence at most';

  @override
  String get lookupPhraseBadToken => 'The service rejected the token';

  @override
  String get lookupPhraseServiceDisabled => 'The service has no token set';

  @override
  String get lookupPhraseTurnedOff =>
      'Phrase translation is turned off in settings.';

  @override
  String get lookupPhraseProviderServiceLlm => 'LLM (service)';

  @override
  String get lookupPhraseProviderServiceDeepl => 'DeepL (service)';

  @override
  String get lookupPhraseProviderDeepl => 'DeepL (your key)';

  @override
  String get lookupContextButton => 'In context';

  @override
  String get lookupContextByLlm => 'LLM (service)';

  @override
  String get lookupContextNoKey =>
      'Set the service token in settings to translate in context.';

  @override
  String get lookupContextNetwork =>
      'No connection. Check the network and try again.';

  @override
  String get lookupContextTimeout => 'The service did not answer in time.';

  @override
  String get lookupContextBadToken =>
      'The service rejected the token. Check it in settings.';

  @override
  String get lookupContextRateLimit =>
      'Too many requests to the service. Wait a moment and try again.';

  @override
  String get lookupContextDisabled => 'The service has no token set.';

  @override
  String get lookupContextTurnedOff => 'The service is turned off in settings.';

  @override
  String get lookupContextServerError =>
      'The service has a problem. Try again later.';

  @override
  String get lookupContextNotFound => 'No meaning found for this word here.';

  @override
  String get lookupContextOther => 'The translation in context failed.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String settingsProfileError(String error) {
    return 'Cannot load the profile: $error';
  }

  @override
  String get settingsServiceUrlInvalid =>
      'Enter an http:// or https:// address';

  @override
  String settingsServiceUrlSaveFailed(String error) {
    return 'Cannot save: $error';
  }

  @override
  String get settingsServiceAddress => 'Service address';

  @override
  String get settingsLearning => 'Learning';

  @override
  String get settingsDefaultMode => 'Default lookup mode';

  @override
  String get settingsModeEnRu => 'EN → RU';

  @override
  String get settingsModeEnEn => 'EN → EN';

  @override
  String get settingsMyLevel => 'My level';

  @override
  String get settingsCheatSheetPiece => 'Cheat sheet piece';

  @override
  String get settingsScopeChapter => 'To end of chapter';

  @override
  String get settingsScopePages => 'Pages';

  @override
  String get settingsPacks => 'Packs';

  @override
  String get settingsRefreshPacks => 'Refresh packs';

  @override
  String get settingsPackNotInstalled => 'Not installed';

  @override
  String settingsPackInstalled(String version) {
    return 'Installed $version';
  }

  @override
  String settingsPackUpdatable(String installed, String offered) {
    return 'Installed $installed, update $offered';
  }

  @override
  String settingsPackDownloading(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String settingsPackSizeMb(String size) {
    return '$size MB';
  }

  @override
  String get settingsPackUpdate => 'Update';

  @override
  String get settingsPackDownload => 'Download';

  @override
  String settingsCannotReadPacks(String error) {
    return 'Cannot read packs: $error';
  }

  @override
  String settingsServiceUnreachable(String error) {
    return 'Service is not reachable: $error';
  }

  @override
  String settingsDownloadFailed(String error) {
    return 'Download failed: $error';
  }

  @override
  String get settingsDictionaries => 'Dictionaries';

  @override
  String get settingsImportStarDict => 'Import StarDict';

  @override
  String get settingsImportHint =>
      'Pick the .ifo, .idx and .dict (or .dict.dz) files together.';

  @override
  String get settingsNoDictionaries => 'No dictionaries imported.';

  @override
  String settingsDictionaryInfo(String mode, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count words',
      one: '$count word',
    );
    return '$mode · $_temp0';
  }

  @override
  String settingsDeleteTooltip(String name) {
    return 'Delete $name';
  }

  @override
  String settingsDeleteTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get settingsDeleteBody =>
      'The imported copy is deleted; the original files stay where they are.';

  @override
  String get settingsModeDialogTitle => 'Which direction does it translate?';

  @override
  String settingsCannotReadDictionaries(String error) {
    return 'Cannot read dictionaries: $error';
  }

  @override
  String settingsNotStarDict(String message) {
    return 'Not a StarDict dictionary: $message';
  }

  @override
  String settingsCannotReadFiles(String message) {
    return 'Cannot read the files: $message';
  }

  @override
  String settingsCannotRemove(String error) {
    return 'Cannot remove: $error';
  }

  @override
  String get settingsLookupOrder => 'Lookup order';

  @override
  String get settingsLookupOrderHint =>
      'Dictionaries are tried from the top until one has the word. Drag to reorder.';

  @override
  String get settingsProviderOnline => 'online';

  @override
  String get settingsProviderOffline => 'offline';

  @override
  String get settingsService => 'Service';

  @override
  String settingsServiceHint(String url) {
    return 'Packs, phrase translation and \"in context\" come from this service. Leave the address empty to use $url.';
  }

  @override
  String get settingsServiceTokenLabel => 'Service token';

  @override
  String get settingsTokenReadFailed => 'Cannot read the saved token.';

  @override
  String settingsTokenSaved(String token) {
    return 'Saved token: $token';
  }

  @override
  String get settingsNoTokenSaved => 'No token saved';

  @override
  String get settingsEnterToken => 'Enter the token';

  @override
  String settingsTokenSaveFailed(String error) {
    return 'Cannot save the token: $error';
  }

  @override
  String settingsTokenRemoveFailed(String error) {
    return 'Cannot remove the token: $error';
  }

  @override
  String get settingsDeepl => 'DeepL (fallback)';

  @override
  String get settingsDeeplEnabled => 'Use DeepL';

  @override
  String get settingsServiceEnabled => 'Translate through the service';

  @override
  String get settingsServiceEnabledHint =>
      'Phrases and \"in context\". Packs download from the service either way.';

  @override
  String get settingsDeeplHint =>
      'Translates phrases only when the service is unavailable.';

  @override
  String get settingsKeyReadFailed => 'Cannot read the saved key.';

  @override
  String settingsKeySaved(String key) {
    return 'Saved key: $key';
  }

  @override
  String get settingsNoKeySaved => 'No key saved';

  @override
  String get settingsEnterKey => 'Enter the key';

  @override
  String settingsKeySaveFailed(String error) {
    return 'Cannot save the key: $error';
  }

  @override
  String settingsKeyRemoveFailed(String error) {
    return 'Cannot remove the key: $error';
  }

  @override
  String get settingsDeeplKeyLabel => 'DeepL API key';

  @override
  String settingsGetFreeKey(String url) {
    return 'Get a free key: $url';
  }

  @override
  String get settingsHighlights => 'Highlights';

  @override
  String get settingsHighlightEnabled => 'Highlight words in the text';

  @override
  String get settingsHighlightDifficult => 'Difficult words';

  @override
  String get settingsHighlightCheatSheet => 'Cheat sheet';

  @override
  String get settingsHighlightLookedUp => 'Looked up';

  @override
  String get settingsHighlightRecent => 'Just translated';

  @override
  String get settingsFrequencyThreshold => 'Word frequency threshold';

  @override
  String get settingsFrequencyHint =>
      'Frequency in bars, 1 to 5, as on the cheat sheet. Words with fewer bars are left out of the cheat sheet and the difficult words highlight. 1 leaves everything in.';

  @override
  String get settingsReading => 'Reading';

  @override
  String get settingsFontSize => 'Font size';

  @override
  String get settingsLineSpacing => 'Line spacing';

  @override
  String get settingsDimming => 'Dimming';

  @override
  String get settingsModeDay => 'Day';

  @override
  String get settingsModeNight => 'Night';

  @override
  String get settingsLayoutPages => 'Pages';

  @override
  String get settingsLayoutScroll => 'Scroll';

  @override
  String get settingsEdgeTaps => 'Turn pages by tapping the screen edges';

  @override
  String get settingsDayPalette => 'Day palette';

  @override
  String get settingsNightPalette => 'Night palette';

  @override
  String settingsPaletteBackground(String palette) {
    return '$palette: background';
  }

  @override
  String settingsPaletteText(String palette) {
    return '$palette: text';
  }

  @override
  String get settingsBackgroundHex => 'Background (HEX)';

  @override
  String get settingsTextHex => 'Text (HEX)';

  @override
  String get settingsSampleText =>
      'The quick brown fox jumps over the lazy dog. Reading in your own language of colours is easier on the eyes.';

  @override
  String settingsLowContrast(String ratio) {
    return 'Low contrast: $ratio:1, at least 4.5:1 is easier to read.';
  }

  @override
  String settingsPaletteSemantics(String text, String background) {
    return 'Palette $text on $background';
  }

  @override
  String settingsColorButtonSemantics(String title, String color) {
    return '$title $color, pick on the colour wheel';
  }

  @override
  String get settingsHexInvalid => 'Six hex digits, for example F4ECD8';

  @override
  String get settingsTextureTooLarge =>
      'The image is larger than 5 MB. Choose a smaller one.';

  @override
  String get settingsTextureUnreadable =>
      'Cannot read the image. Choose another one.';

  @override
  String get settingsBackgroundTexture => 'Background texture';

  @override
  String get settingsTextureNone => 'None';

  @override
  String get settingsTexturePaper => 'Paper';

  @override
  String get settingsTextureNoise => 'Noise';

  @override
  String get settingsTextureLinen => 'Linen';

  @override
  String get settingsTextureOwn => 'Own…';

  @override
  String settingsTextureSemantics(String name) {
    return 'Texture $name';
  }

  @override
  String get settingsTextureVisibility => 'Texture visibility';

  @override
  String get settingsFont => 'Font';

  @override
  String get settingsFontSystem => 'System';

  @override
  String get settingsFontFiles => 'Font files…';

  @override
  String get settingsFontFolder => 'Font folder…';

  @override
  String get settingsFontChooseFolderAgain => 'Choose the folder again';

  @override
  String get settingsFontUnreadable =>
      'Cannot read the font file. Choose another.';

  @override
  String get settingsColorHexShort => 'Six hex digits';

  @override
  String settingsColorBrightness(int percent) {
    return 'Brightness $percent%';
  }

  @override
  String get settingsColorHexLabel => 'HEX';

  @override
  String settingsColorWas(String before, String after) {
    return 'Was $before, now $after';
  }

  @override
  String settingsColorWheel(int hue, int saturation) {
    return 'Colour wheel, hue $hue degrees, saturation $saturation%. Type the colour in the HEX field instead.';
  }

  @override
  String get cheatsheetTitle => 'Cheat sheet';

  @override
  String get cheatsheetTitleChapter => 'To end of chapter';

  @override
  String cheatsheetTitlePages(int pages) {
    String _temp0 = intl.Intl.pluralLogic(
      pages,
      locale: localeName,
      other: '$pages pages',
      one: '$pages page',
    );
    return 'Next ~$_temp0';
  }

  @override
  String get cheatsheetLoadFailed => 'Could not prepare the cheat sheet.';

  @override
  String get cheatsheetEmpty => 'No unfamiliar words found.';

  @override
  String get cheatsheetRead => 'Read';

  @override
  String get cheatsheetKnow => 'Know';

  @override
  String cheatsheetMarkedKnown(String word) {
    return 'Marked as known: $word';
  }

  @override
  String cheatsheetLookedUp(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Looked up $count times',
      one: 'Looked up $count time',
    );
    return '$_temp0';
  }

  @override
  String cheatsheetFrequency(int bars, int total) {
    return 'Frequency $bars of $total';
  }

  @override
  String get cheatsheetAboveLevel => 'Above level';

  @override
  String get cheatsheetWords => 'Words';

  @override
  String get cheatsheetPages => 'Pages';

  @override
  String get cheatsheetFewer => 'Fewer';

  @override
  String get cheatsheetMore => 'More';

  @override
  String get cheatsheetSavedTitle => 'Saved cheat sheet';

  @override
  String get cheatsheetSavedHint =>
      'The list you read before. It stays until you finish it.';

  @override
  String get cheatsheetStartNew => 'Finish and start a new one';

  @override
  String get cheatsheetJumpToEnd => 'To the end';

  @override
  String get cheatsheetJumpToStart => 'To the start';

  @override
  String get quizTitle => 'Quiz';

  @override
  String get quizLoadFailed => 'Could not prepare the quiz.';

  @override
  String get quizEmpty =>
      'Nothing to check: no words are left in the cheat sheet.';

  @override
  String get quizDone => 'Done';

  @override
  String get quizNext => 'Next';

  @override
  String get quizNoTranslation => 'No translation';

  @override
  String get quizRemember => 'Remember';

  @override
  String get quizDontRemember => 'Don\'t remember';

  @override
  String get quizToReview => 'To review';

  @override
  String quizProgress(int current, int total) {
    return '$current / $total';
  }

  @override
  String get quizSummaryTitle => 'Result';

  @override
  String quizSummaryRemembered(int count) {
    return 'Remember: $count';
  }

  @override
  String quizSummaryForgotten(int count) {
    return 'Don\'t remember: $count';
  }

  @override
  String get quizAnswerRemembered => 'Remembered';

  @override
  String get quizAnswerForgotten => 'Not remembered';

  @override
  String get quizSave => 'Save';

  @override
  String get quizSaveFailed => 'Could not save. Try again.';

  @override
  String get readerTitle => 'Reader';

  @override
  String get readerDayNight => 'Day / Night';

  @override
  String get readerTranslateOn => 'Translate: on';

  @override
  String get readerTranslateOff => 'Translate: off';

  @override
  String get readerText => 'Text';

  @override
  String get readerCheatSheet => 'Cheat sheet';

  @override
  String get readerHistory => 'History';

  @override
  String get readerSettings => 'Settings';

  @override
  String get readerMenu => 'Menu';

  @override
  String get readerTranslateOnSelect => 'Translate on selection';

  @override
  String get readerPin => 'Pin to the top bar';

  @override
  String get readerUnpin => 'Unpin from the top bar';

  @override
  String get readerContents => 'Contents';

  @override
  String get readerLibrary => 'Library';

  @override
  String get readerOpenCheatSheet => 'Open cheat sheet';

  @override
  String get readerQuizOfferTitle =>
      'You\'ve reached the end of the cheat sheet';

  @override
  String get readerQuizTake => 'Take a quiz';

  @override
  String get readerQuizNotNow => 'Not now';

  @override
  String get readerNextCheatSheetTitle => 'Start the next cheat sheet?';

  @override
  String get readerNextCheatSheetStart => 'Start';

  @override
  String get readerNextCheatSheetLater => 'Later';

  @override
  String get quizBeforeSheetTitle =>
      'You haven\'t taken the quiz for the last cheat sheet';

  @override
  String get quizBeforeSheetTake => 'Take the quiz';

  @override
  String get quizBeforeSheetSkip => 'Skip';

  @override
  String get readerNoToc => 'No table of contents.';

  @override
  String get readerSearch => 'Search';

  @override
  String get readerSearchHint => 'Search in the book';

  @override
  String get readerSearchSearching => 'Searching…';

  @override
  String get readerSearchNoMatches => 'No matches.';

  @override
  String readerSearchMatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches',
      one: '$count match',
    );
    return '$_temp0';
  }

  @override
  String readerSearchTooMany(int count) {
    return 'The first $count matches';
  }

  @override
  String readerSearchPosition(int index, String count) {
    return '$index / $count';
  }

  @override
  String get readerSearchPrevious => 'Previous match';

  @override
  String get readerSearchNext => 'Next match';

  @override
  String get readerSearchReturn => 'Back';

  @override
  String get readerSearchReturnTooltip => 'Back to where you were';

  @override
  String get readerSearchResults => 'Search results';

  @override
  String get readerSearchClose => 'Close search';

  @override
  String get readerProgress => 'Reading progress';

  @override
  String readerProgressWithTitle(String title, String percent) {
    return '$title · $percent';
  }

  @override
  String get readerFontSize => 'Font size';

  @override
  String get readerLineSpacing => 'Line spacing';

  @override
  String get readerTopMargin => 'Top margin';

  @override
  String get readerBottomMargin => 'Bottom margin';

  @override
  String get readerDimming => 'Dimming';

  @override
  String get readerHighlights => 'Highlights';

  @override
  String get readerHighlightDifficult => 'Difficult words';

  @override
  String get readerHighlightCheatSheet => 'Cheat sheet';

  @override
  String get readerHighlightLookedUp => 'Looked up';

  @override
  String get readerHighlightRecent => 'Just translated';

  @override
  String get readerBookNotInLibrary => 'This book is not in the library.';

  @override
  String get readerBookCannotOpen => 'The book cannot be opened.';

  @override
  String readerBookCannotOpenReason(String reason) {
    return 'The book cannot be opened: $reason';
  }
}
