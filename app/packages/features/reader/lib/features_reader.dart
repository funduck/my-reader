/// Reader screen: shows a book with a `ReaderEngine`, table of contents,
/// restores and saves the reading position.
library;

export 'src/display_settings.dart' show readerSettingsFrom;
export 'src/display_sync.dart' show displaySaveDebounce;
export 'src/locator_param.dart' show encodeLocatorParam, parseLocatorParam;
export 'src/providers.dart'
    show
        LookupPresenter,
        lookupPresenterProvider,
        openBookProvider,
        saveProgressProvider;
export 'src/reader_screen.dart' show ReaderScreen;
export 'src/reading_session.dart' show saveDebounce;
export 'src/system_chrome.dart'
    show PlatformSystemChrome, SystemChromeGateway, systemChromeProvider;
