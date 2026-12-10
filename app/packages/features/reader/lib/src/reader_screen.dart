import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

import 'book_search_controller.dart';
import 'cheat_sheet_marks.dart';
import 'display_sync.dart';
import 'highlights_wiring.dart';
import 'mark_menu.dart';
import 'providers.dart';
import 'quick_settings_sheet.dart';
import 'quiz_before_sheet.dart';
import 'quiz_before_sheet_dialog.dart';
import 'quiz_offer.dart';
import 'quiz_offer_widgets.dart';
import 'reader_app_bar.dart';
import 'reader_highlights_controller.dart';
import 'reader_lookup.dart';
import 'reader_panels.dart';
import 'reader_text_view.dart';
import 'reading_session.dart';
import 'search_panel.dart';
import 'system_chrome.dart';
import 'toc_screen.dart';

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
    this.onOpenQuiz,
    this.onOpenHistory,
    this.onOpenSettings,
    this.onOpenLibrary,
    super.key,
  });

  /// The book to read.
  final BookId bookId;

  /// Where to open the book; `null` resumes from the saved position.
  final Locator? locator;

  /// Called by the "Cheat sheet" button with the current position; without it
  /// the button is not shown.
  final void Function(Locator at)? onOpenCheatSheet;

  /// Opens the quiz of the last cheat sheet (T-141) and completes with whether
  /// it was saved; without it the quiz is not offered. After a saved quiz the
  /// reader is asked whether to start the next cheat sheet, which needs
  /// [onOpenCheatSheet] too.
  final Future<bool> Function()? onOpenQuiz;

  /// Called by the "History" button; without it the button is not shown.
  final VoidCallback? onOpenHistory;

  /// Called by the "Settings" button; without it the button is not shown.
  final VoidCallback? onOpenSettings;

  /// Called by the "Library" link of the drawer (T-169): a move to the
  /// library, not a screen over the reader; without it the link is not shown.
  final VoidCallback? onOpenLibrary;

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
  late final QuizOfferController _quiz;
  late final QuizBeforeSheet _beforeSheet = buildQuizBeforeSheet(
    ref,
    widget.bookId,
  );
  late final ProfileRepository _profiles;
  late final ReaderBars _bars;
  late final BookSearchController _search = BookSearchController(
    book: () => _session.opened,
    bookId: widget.bookId,
    current: () => _session.current,
    // On a phone the menu goes, so that the bar of the search mode shows.
    goTo: (at) async {
      _setMenu(visible: false);
      await _session.engine?.goTo(at);
    },
    highlight: _highlights.searchHitChanged,
  );

  /// The insets of the text, seen while the menu was hidden; kept while it
  /// is shown so that the text does not move. See [keptInsets].
  KeptInsets? _kept;

  Book? _book;
  LocalizedText? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _profiles = ref.read(profileRepositoryProvider);
    _bars = ReaderBars(ref.read(systemChromeProvider));
    _session = ReadingSession(
      bookId: widget.bookId,
      locator: widget.locator,
      openBook: ref.read(openBookProvider),
      saveProgress: ref.read(saveProgressProvider),
      engineFactory: ref.read(readerEngineFactoryProvider),
      onTextSelected: _lookup,
      onViewTapped: () => _setMenu(visible: !_bars.menuVisible),
      onMarkTapped: _markTapped,
      onPositionChanged: (at) => _highlights.chapterChanged(at.chapter),
    );
    _display = DisplaySync(profiles: _profiles);
    _highlights = buildHighlightsController(
      ref,
      bookId: widget.bookId,
      profiles: _profiles,
    );
    _marks = CheatSheetMarksSource(
      book: widget.bookId,
      cheatSheets: () => ref.read(cheatSheetLogProvider),
      onChanged: _highlights.cheatSheetMarksChanged,
    );
    _quiz = QuizOfferController(
      book: widget.bookId,
      cheatSheets: () => ref.read(cheatSheetLogProvider),
      position: _session.middle,
      now: () => ref.read(clockProvider).now(),
    );
    _bars.apply();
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
    if (widget.onOpenQuiz != null) _quiz.start();
    setState(() => _book = book);
    unawaited(_session.measureChapters());
    unawaited(
      _highlights.startDifficult(opened, chapter: _session.current?.chapter),
    );
  }

  void _setMenu({required bool visible}) {
    if (!_bars.phone || _bars.menuVisible == visible) return;
    setState(() => _bars.menuVisible = visible);
    _bars.apply();
  }

  /// Runs a menu button's [action]; the bars are back to normal until the
  /// screen is current again.
  void _leave(VoidCallback action) {
    _bars.leave();
    action();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.of(context)?.isCurrent ?? true) _bars.returned();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _session.flush();
      case AppLifecycleState.resumed:
        _bars.resumed();
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bars.apply(visible: true);
    unawaited(_marks.dispose());
    unawaited(_quiz.dispose());
    _search.dispose();
    _highlights.dispose();
    _display.dispose();
    unawaited(_session.close());
    super.dispose();
  }

  void _lookup(TextSelected selection) =>
      unawaited(showReaderLookup(this, _highlights, selection));

  /// A mark in the margin was tapped: its menu opens the saved cheat sheet or
  /// the quiz.
  void _markTapped(ReaderMark mark, Offset position) {
    final from = _marks.openAt;
    final openSheet = widget.onOpenCheatSheet;
    if (!mounted || from == null) return;
    if (openSheet == null && widget.onOpenQuiz == null) return;
    unawaited(
      showMarkMenu(
        context,
        at: position,
        onOpenCheatSheet: openSheet == null
            ? null
            : () => _openCheatSheet(from),
        onTakeQuiz: widget.onOpenQuiz == null ? null : _takeQuiz,
      ),
    );
  }

  /// [ReaderScreen.onOpenQuiz] with the bars back to normal first.
  Future<bool> Function()? get _openQuiz {
    final open = widget.onOpenQuiz;
    if (open == null) return null;
    return () {
      _bars.leave();
      return open();
    };
  }

  /// Opens the quiz; after a saved one asks whether to start the next cheat
  /// sheet from the current position.
  void _takeQuiz() {
    final open = _openQuiz;
    if (open == null) return;
    _session.flush();
    unawaited(
      _quiz.takeQuiz(
        openQuiz: open,
        askNext: () => mounted && widget.onOpenCheatSheet != null
            ? askStartNextCheatSheet(context)
            : Future.value(false),
        startNext: _openCheatSheet,
      ),
    );
  }

  /// Opens the cheat sheet at [target], or at `QuizOfferController.sheetStart`.
  void _openCheatSheet([Locator? target]) {
    final at = target ?? _quiz.sheetStart(_session.current);
    if (at != null) {
      _session.flush();
      _leave(() => widget.onOpenCheatSheet?.call(at));
    }
  }

  /// The "Cheat sheet" button: before a new sheet, asks about the quiz of the
  /// last one (T-144).
  void _openCheatSheetChecked() {
    final at = _quiz.sheetStart(_session.current);
    if (at == null) return;
    unawaited(
      _beforeSheet.open(
        at: at,
        openQuiz: _openQuiz,
        ask: () => mounted ? askQuizBeforeSheet(context) : Future.value(),
        openSheet: () => mounted ? _openCheatSheet(at) : null,
      ),
    );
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
    final appBar = _appBar(book);
    if (!_bars.phone) {
      return Scaffold(
        appBar: appBar,
        drawer: _drawer(),
        // The panel is always shown here, so it sits under the text instead
        // of over it: the end of a chapter ("Next chapter") stays reachable.
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: engine.buildView(context)),
                  _quizCard(panelVisible: false),
                  SearchModeBar(search: _search, visible: true),
                ],
              ),
            ),
            readerProgressBar(_session),
          ],
        ),
      );
    }
    return _fullscreen(appBar, engine);
  }

  ReaderAppBar _appBar(Book book) => ReaderAppBar(
    title: book.metadata.title,
    display: _display.display,
    onToggleMode: _display.toggleMode,
    onToggleTranslate: _display.toggleTranslate,
    onOpenQuickSettings: () => showQuickSettingsSheet(context, _display),
    onTogglePinned: _display.togglePinned,
    onOpenCheatSheet: _cheatSheetAction,
    onOpenHistory: _historyAction,
    onOpenSettings: _settingsAction,
  );

  /// The menu and drawer actions; `null` without the screen's callback.
  VoidCallback? get _cheatSheetAction =>
      widget.onOpenCheatSheet == null ? null : _openCheatSheetChecked;
  VoidCallback? get _historyAction =>
      widget.onOpenHistory == null ? null : () => _leave(widget.onOpenHistory!);
  VoidCallback? get _settingsAction => widget.onOpenSettings == null
      ? null
      : () => _leave(widget.onOpenSettings!);

  /// Fullscreen: the app bar lies over the text and slides in, so the text
  /// never changes its height or its place.
  Widget _fullscreen(PreferredSizeWidget appBar, ReaderEngine engine) {
    // Both insets are those of the hidden menu: the system bars that come
    // with the menu lie over the text, so the pages are not laid out again
    // (a new page height would move the text, as if a page was turned).
    final now = (
      insets: MediaQuery.viewPaddingOf(context),
      size: MediaQuery.sizeOf(context),
    );
    final kept = _kept = _bars.menuVisible
        ? (_kept ?? now)
        : keptInsets(_kept, now);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: SlidingAppBar(visible: _bars.menuVisible, child: appBar),
      drawer: _drawer(),
      body: Stack(
        children: [
          Positioned.fill(
            child: FullscreenTextView(
              engine: engine,
              menuVisible: _bars.menuVisible,
              insets: kept.insets,
              onHideMenu: () => _setMenu(visible: false),
            ),
          ),
          readerProgressPanel(_session, visible: _bars.menuVisible),
          _quizCard(panelVisible: _bars.menuVisible),
          SearchModeBar(search: _search, visible: !_bars.menuVisible),
        ],
      ),
    );
  }

  Widget _quizCard({required bool panelVisible}) => QuizOfferCard(
    offered: _quiz.offered,
    panelVisible: panelVisible,
    onTakeQuiz: _takeQuiz,
    onNotNow: () => unawaited(_quiz.decline()),
  );

  Widget _drawer() => TocDrawer(
    toc: _session.opened?.toc ?? const [],
    onOpenToc: _openToc,
    onOpenCheatSheet: _cheatSheetAction,
    onOpenHistory: _historyAction,
    onOpenSettings: _settingsAction,
    onOpenLibrary: widget.onOpenLibrary == null
        ? null
        : () => _leave(widget.onOpenLibrary!),
    search: _search,
  );

  /// The "Contents" link: the screen of the table of contents over the
  /// reader; a tapped entry takes the reader to its chapter.
  Future<void> _openToc() async {
    _bars.leave();
    final entry = await openTocScreen(
      context,
      toc: _session.opened?.toc ?? const [],
      chapter: _session.chapter.value,
    );
    if (entry != null) unawaited(_session.goTo(entry.chapter));
  }
}
