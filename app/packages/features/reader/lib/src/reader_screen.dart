import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

import 'cheat_sheet_marks.dart';
import 'difficult_words.dart';
import 'display_sync.dart';
import 'mark_menu.dart';
import 'providers.dart';
import 'quick_settings_sheet.dart';
import 'reader_highlights_controller.dart';
import 'reader_panels.dart';
import 'reading_session.dart';
import 'system_chrome.dart';
import 'word_highlights.dart';

final Logger _log = Logger('ReaderScreen');

/// Shows a book: the engine's view, the table of contents in a side drawer.
///
/// The position is restored on open (from [locator] if given, else from the
/// saved progress) and saved [saveDebounce] after the last change, when the
/// app goes to the background and when the screen is closed.
class ReaderScreen extends ConsumerStatefulWidget {
  /// Creates the screen for [bookId]; [locator] opens it at that place.
  const new({
    required this.bookId,
    this.locator,
    this.onOpenCheatSheet,
    this.onOpenHistory,
    this.onOpenSettings,
    super.key,
  });

  /// The book to read.
  final BookId bookId;

  /// Where to open the book; `null` resumes from the saved position.
  final Locator? locator;

  /// Called by the "Cheat sheet" button with the current position; without it
  /// the button is not shown.
  final void Function(Locator at)? onOpenCheatSheet;

  /// Called by the "History" button; without it the button is not shown.
  final VoidCallback? onOpenHistory;

  /// Called by the "Settings" button; without it the button is not shown.
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

/// Wires [ReadingSession], [DisplaySync] and [ReaderHighlightsController] to
/// the widgets; it keeps only the state of the view: the menu and the system
/// bars on a phone (T-087).
class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  late final ReadingSession _session;
  late final DisplaySync _display;
  late final ReaderHighlightsController _highlights;
  late final CheatSheetMarksSource _marks;
  late final ProfileRepository _profiles;
  late final SystemChromeGateway _chrome;

  /// Fullscreen reading (T-087): only on a phone. On a desktop the menu is
  /// always shown and `SystemChrome` is not touched.
  late final bool _phone;

  /// Whether the menu (the app bar and the system bars) is shown; phone only.
  bool _menuVisible = false;

  /// The screen left through a menu button and is not back yet.
  bool _away = false;

  /// The last top inset seen while the menu was hidden; kept while it is
  /// shown so that the text does not move.
  double _hiddenTop = 0;

  Book? _book;
  LocalizedText? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _profiles = ref.read(profileRepositoryProvider);
    _chrome = ref.read(systemChromeProvider);
    _session = ReadingSession(
      bookId: widget.bookId,
      locator: widget.locator,
      openBook: ref.read(openBookProvider),
      saveProgress: ref.read(saveProgressProvider),
      engineFactory: ref.read(readerEngineFactoryProvider),
      onTextSelected: _lookup,
      onViewTapped: () => _setMenu(visible: !_menuVisible),
      onMarkTapped: _markTapped,
      onPositionChanged: (at) => _highlights.chapterChanged(at.chapter),
    );
    _display = DisplaySync(profiles: _profiles);
    _highlights = ReaderHighlightsController(
      profiles: _profiles,
      wordSource: (onChanged) => WordHighlightSource(
        book: widget.bookId,
        cheatSheets: ref.read(cheatSheetLogProvider),
        journal: ref.read(lookupJournalProvider),
        terms: ref.read(termRepositoryProvider),
        analyzer: ref.read(textAnalyzerProvider),
        onChanged: onChanged,
      ),
      difficultTracker: (book, onChanged) => DifficultWordsTracker(
        bookId: widget.bookId,
        book: book,
        useCase: () => ChapterDifficultWords(
          generator: ref.read(cheatSheetGeneratorProvider),
        ),
        terms: () => ref.read(termRepositoryProvider),
        onChanged: onChanged,
      ),
    );
    _marks = CheatSheetMarksSource(
      book: widget.bookId,
      cheatSheets: () => ref.read(cheatSheetLogProvider),
      onChanged: _highlights.cheatSheetMarksChanged,
    );
    _phone =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    _applyBars();
    _highlights.watchProfile(_profiles.watch());
    _display.watchProfile(_profiles.watch());
    unawaited(_start());
  }

  Future<void> _start() async {
    final started = await _session.start();
    switch (started) {
      case SessionFailed(:final message):
        if (mounted) setState(() => _error = message);
        return;
      case SessionClosed():
        return;
      case SessionOpened():
        break;
    }
    if (!mounted) return;
    try {
      await _show(started.book);
    } on Object catch (e, s) {
      _log.severe('Opening ${widget.bookId} failed', e, s);
      if (mounted) setState(() => _error = (l10n) => l10n.readerBookCannotOpen);
    }
  }

  /// Applies the display settings and the highlights to the loaded engine
  /// and shows [book].
  Future<void> _show(Book book) async {
    final engine = _session.engine!;
    final opened = _session.opened!;
    UserProfile? profile;
    if (!_display.loaded) {
      profile = await _profiles.get();
      if (!mounted) return;
    }
    await _display.attach(engine, profile: profile);
    if (!mounted) return;
    // A place opened from a route link (history) is marked in the text.
    final target = widget.locator;
    _highlights.attach(engine, marks: [?target], prefs: profile?.highlights);
    _marks.start();
    setState(() => _book = book);
    unawaited(_session.measureChapters());
    unawaited(
      _highlights.startDifficult(opened, chapter: _session.current?.chapter),
    );
  }

  /// Puts the system bars in the state of [_menuVisible], or of [visible].
  void _applyBars({bool? visible}) {
    if (!_phone) return;
    final mode = (visible ?? _menuVisible)
        ? SystemUiMode.edgeToEdge
        : SystemUiMode.immersiveSticky;
    unawaited(
      _chrome.setMode(mode).catchError((Object e, StackTrace s) {
        _log.warning('Switching the system bars failed', e, s);
      }),
    );
  }

  void _setMenu({required bool visible}) {
    if (!_phone || _menuVisible == visible) return;
    setState(() => _menuVisible = visible);
    _applyBars();
  }

  /// Runs a menu button's [action]; the bars are back to normal until the
  /// screen is current again.
  void _leave(VoidCallback action) {
    _away = true;
    _applyBars(visible: true);
    action();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_away && (ModalRoute.of(context)?.isCurrent ?? true)) {
      _away = false;
      _applyBars();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _session.flush();
      case AppLifecycleState.resumed:
        // Android may bring the bars back while the app is in the background.
        if (!_menuVisible && !_away) _applyBars();
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _applyBars(visible: true);
    unawaited(_marks.dispose());
    _highlights.dispose();
    _display.dispose();
    unawaited(_session.close());
    super.dispose();
  }

  void _lookup(String text, Locator at, String sentence) {
    if (!mounted) return;
    unawaited(_showLookup(text, at, sentence));
  }

  /// Shows the lookup of [text]; while it is open, [at] is marked in the
  /// text so that the reader sees which word the tap hit; after it closes the
  /// word stays marked for a while as `recent`.
  Future<void> _showLookup(String text, Locator at, String sentence) async {
    final lookup = _highlights.lookupStarted(at);
    try {
      await ref.read(lookupPresenterProvider)(
        context,
        text: text,
        at: at,
        sentence: sentence,
      );
    } on Object catch (e, s) {
      _log.severe('Showing the lookup of "$text" failed', e, s);
    } finally {
      if (mounted) unawaited(_highlights.lookupClosed(at, lookup));
    }
  }

  /// A mark in the margin was tapped: its menu opens the saved cheat sheet.
  void _markTapped(ReaderMark mark, Offset position) {
    final from = _marks.openAt;
    if (!mounted || from == null || widget.onOpenCheatSheet == null) return;
    unawaited(
      showMarkMenu(
        context,
        at: position,
        onOpenCheatSheet: () => _openCheatSheet(from),
      ),
    );
  }

  void _openQuickSettings() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => QuickSettingsSheet(
        display: _display.display,
        onChanged: _display.change,
      ),
    );
  }

  /// Opens the cheat sheet at [target], or at the current position.
  void _openCheatSheet([Locator? target]) {
    final at = target ?? _session.current;
    if (at != null) {
      _session.flush();
      _leave(() => widget.onOpenCheatSheet?.call(at));
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final engine = _session.engine;
    final error = _error;
    final l10n = AppLocalizations.of(context);
    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.readerTitle)),
        body: Center(child: Text(error(l10n))),
      );
    }
    if (book == null || engine == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.readerTitle)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final appBar = AppBar(
      title: Text(book.metadata.title),
      actions: [
        ValueListenableBuilder<DisplayPrefs>(
          valueListenable: _display.display,
          builder: (context, prefs, _) => IconButton(
            icon: Icon(
              prefs.mode == DisplayMode.day
                  ? Icons.light_mode
                  : Icons.dark_mode,
            ),
            tooltip: l10n.readerDayNight,
            onPressed: _display.toggleMode,
          ),
        ),
        ValueListenableBuilder<DisplayPrefs>(
          valueListenable: _display.display,
          builder: (context, prefs, _) => IconButton(
            // On: filled button with a check mark; off: plain icon.
            isSelected: prefs.translateOnSelect,
            icon: const Icon(Icons.translate),
            selectedIcon: const Badge(
              label: Icon(Icons.check, size: 10),
              child: Icon(Icons.translate),
            ),
            style: prefs.translateOnSelect
                ? IconButton.styleFrom(
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .secondaryContainer,
                  )
                : null,
            tooltip: prefs.translateOnSelect
                ? l10n.readerTranslateOn
                : l10n.readerTranslateOff,
            onPressed: _display.toggleTranslate,
          ),
        ),
        IconButton(
          icon: const Text('Aa'),
          tooltip: l10n.readerText,
          onPressed: _openQuickSettings,
        ),
        if (widget.onOpenCheatSheet != null)
          IconButton(
            icon: const Icon(Icons.lightbulb_outline),
            tooltip: l10n.readerCheatSheet,
            onPressed: _openCheatSheet,
          ),
        if (widget.onOpenHistory != null)
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: l10n.readerHistory,
            onPressed: () => _leave(widget.onOpenHistory!),
          ),
        if (widget.onOpenSettings != null)
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l10n.readerSettings,
            onPressed: () => _leave(widget.onOpenSettings!),
          ),
      ],
    );
    if (!_phone) {
      return Scaffold(
        appBar: appBar,
        drawer: _drawer(),
        body: Stack(
          children: [
            Positioned.fill(child: engine.buildView(context)),
            _progressPanel(visible: true),
          ],
        ),
      );
    }
    // Fullscreen: the app bar lies over the text and slides in, so the text
    // never changes its height or its place.
    final top = MediaQuery.viewPaddingOf(context).top;
    if (!_menuVisible) _hiddenTop = top;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: SlidingAppBar(visible: _menuVisible, child: appBar),
      drawer: _drawer(),
      body: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollStartNotification>(
              onNotification: (n) {
                if (n.dragDetails != null && _menuVisible) {
                  _setMenu(visible: false);
                }
                return false;
              },
              child: Builder(
                builder: (context) {
                  final data = MediaQuery.of(context);
                  // The cutout of the camera stays free of text; the bars
                  // are hidden, so the body would otherwise start at the
                  // very top.
                  return MediaQuery(
                    data: data.copyWith(
                      padding: data.padding.copyWith(top: _hiddenTop),
                    ),
                    child: Builder(builder: engine.buildView),
                  );
                },
              ),
            ),
          ),
          _progressPanel(visible: _menuVisible),
        ],
      ),
    );
  }

  /// The bottom panel with the progress of the book (T-104); it lies over the
  /// text, so the text does not move.
  Widget _progressPanel({required bool visible}) => Positioned(
    left: 0,
    right: 0,
    bottom: 0,
    child: SlidingPanel(
      visible: visible,
      child: ProgressPanel(
        toc: _session.opened?.toc ?? const [],
        chapterCount: _session.opened?.spine.length ?? 0,
        position: _session.position,
        lengths: _session.lengths,
      ),
    ),
  );

  Widget _drawer() => TocDrawer(
    toc: _session.opened?.toc ?? const [],
    chapter: _session.chapter,
    onSelect: (entry) {
      Navigator.of(context).pop();
      unawaited(_session.goTo(entry.chapter));
    },
  );
}
