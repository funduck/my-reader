import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Offset;
import 'package:logging/logging.dart';
import 'package:reader_api/reader_api.dart';

final Logger _log = Logger('ReadingSession');

/// How long the position must stay unchanged before it is saved.
const Duration saveDebounce = Duration(seconds: 1);

/// How [ReadingSession.start] ended.
sealed class SessionStart {
  const new();
}

/// The book is open and the engine has loaded it.
final class SessionOpened extends SessionStart {
  /// Creates the value.
  const new(this.book);

  /// The book from the library.
  final Book book;
}

/// The book cannot be shown; [message] is for the reader, in the language of
/// the screen.
final class SessionFailed extends SessionStart {
  /// Creates the value.
  const new(this.message);

  /// What went wrong, turned into words by the screen.
  final LocalizedText message;
}

/// The session was closed before the book was open.
final class SessionClosed extends SessionStart {
  /// Creates the value.
  const new();
}

/// One open book in the reader: the engine, the position and its saving.
///
/// The position is restored on [start] (from `locator` if given, else from
/// the saved progress, else the start of the first chapter) and saved
/// [saveDelay] after the last [PositionChanged], on [flush] and on [close].
/// The engine's other events go to [onTextSelected], [onViewTapped] and
/// [onMarkTapped].
final class ReadingSession {
  /// Creates the session; nothing is opened before [start].
  new({
    required this.bookId,
    required this._openBook,
    required this._saveProgress,
    required this._engineFactory,
    this.locator,
    this.saveDelay = saveDebounce,
    this.onTextSelected,
    this.onViewTapped,
    this.onMarkTapped,
    this.onPositionChanged,
  });

  /// The book to read.
  final BookId bookId;

  /// Where to open the book; `null` resumes from the saved position.
  final Locator? locator;

  /// How long the position must stay unchanged before it is saved.
  final Duration saveDelay;

  /// The reader selected `text` at `at` in `sentence`.
  final void Function(String text, Locator at, String sentence)? onTextSelected;

  /// The reader tapped the text outside a selection.
  final VoidCallback? onViewTapped;

  /// The reader tapped a mark in the margin; `position` is where it is on the
  /// screen (T-133).
  final void Function(ReaderMark mark, Offset position)? onMarkTapped;

  /// The engine reported a new position.
  final void Function(Locator at)? onPositionChanged;

  final OpenBook _openBook;
  final SaveProgress _saveProgress;
  final ReaderEngine Function() _engineFactory;

  ReaderEngine? _engine;
  OpenedBook? _opened;
  StreamSubscription<ReaderEvent>? _events;
  Timer? _debounce;
  Locator? _pending;
  bool _closed = false;

  /// The last known position: reported by the engine, else where it opened.
  Locator? get current => _position.value;

  /// The position for the progress panel.
  ValueListenable<Locator?> get position => _position;
  final ValueNotifier<Locator?> _position = ValueNotifier(null);

  /// How far the reader has read: the middle of the screen from the last
  /// [PositionChanged] (T-150), its start when the engine does not tell, and
  /// where the book opened until the engine reports.
  ValueListenable<Locator?> get middle => _middle;
  final ValueNotifier<Locator?> _middle = ValueNotifier(null);

  /// Chapter index of the last [PositionChanged]; `null` until there is one.
  ValueListenable<int?> get chapter => _chapter;
  final ValueNotifier<int?> _chapter = ValueNotifier(null);

  /// Text length of every chapter once [measureChapters] has finished; until
  /// then the fraction of the book is estimated by chapter count.
  ValueListenable<List<int>?> get lengths => _lengths;
  final ValueNotifier<List<int>?> _lengths = ValueNotifier(null);

  /// The engine; set once [start] has created it.
  ReaderEngine? get engine => _engine;

  /// The opened book; set once [start] has opened it.
  OpenedBook? get opened => _opened;

  /// Whether [close] was called.
  bool get isClosed => _closed;

  /// Opens the book and loads it into a new engine.
  Future<SessionStart> start() async {
    try {
      final outcome = await _openBook(bookId);
      switch (outcome) {
        case BookNotFound():
          return SessionFailed((l10n) => l10n.readerBookNotInLibrary);
        case BookFileUnreadable(:final reason):
          return SessionFailed(
            (l10n) => l10n.readerBookCannotOpenReason(reason),
          );
        case BookOpened():
          return await _attach(outcome);
      }
    } on Object catch (e, s) {
      _log.severe('Opening $bookId failed', e, s);
      return SessionFailed((l10n) => l10n.readerBookCannotOpen);
    }
  }

  Future<SessionStart> _attach(BookOpened outcome) async {
    final opened = outcome.opened;
    if (_closed) {
      await opened.close();
      return const SessionClosed();
    }
    final engine = _engineFactory();
    _opened = opened;
    _engine = engine;
    _position.value = _middle.value =
        locator ??
        outcome.resumeAt ??
        (opened.spine.isEmpty
            ? null
            : Locator(
                book: bookId,
                chapter: opened.spine.first,
                progression: 0,
              ));
    _events = engine.events.listen(_onEvent);
    await engine.load(opened, bookId: bookId, at: locator ?? outcome.resumeAt);
    if (_closed) return const SessionClosed();
    return SessionOpened(outcome.book);
  }

  void _onEvent(ReaderEvent event) {
    switch (event) {
      case TextSelected(:final text, :final at, :final sentence):
        onTextSelected?.call(text, at, sentence);
      case ViewTapped():
        onViewTapped?.call();
      case MarkTapped(:final mark, :final position):
        onMarkTapped?.call(mark, position);
      case ChapterFinished():
        break;
      case PositionChanged(:final locator, :final middle):
        _position.value = locator;
        _middle.value = middle ?? locator;
        _chapter.value = locator.chapter.index;
        _pending = locator;
        _debounce?.cancel();
        _debounce = Timer(saveDelay, flush);
        onPositionChanged?.call(locator);
    }
  }

  /// Measures the chapters in the background; the fraction of the book then
  /// follows the text lengths. A failure keeps the estimate.
  Future<void> measureChapters() async {
    final opened = _opened;
    if (opened == null) return;
    try {
      final lengths = await measureChapterLengths(
        opened,
        shouldStop: () => _closed,
      );
      if (lengths != null && !_closed) _lengths.value = lengths;
    } on Object catch (e, s) {
      if (!_closed) _log.warning('Measuring the chapters failed', e, s);
    }
  }

  /// Moves the engine to the start of [chapter].
  Future<void> goTo(ChapterRef chapter) async {
    try {
      await _engine?.goTo(
        Locator(book: bookId, chapter: chapter, progression: 0),
      );
    } on Object catch (e, s) {
      _log.warning('Go to ${chapter.href} failed', e, s);
    }
  }

  /// Saves the last reported position now, if it is not saved yet.
  void flush() {
    _debounce?.cancel();
    _debounce = null;
    final at = _pending;
    final opened = _opened;
    if (at == null || opened == null) return;
    _pending = null;
    unawaited(
      _saveProgress(
        at,
        chapterCount: opened.spine.length,
        chapterLengths: _lengths.value,
      ).catchError((Object e, StackTrace s) {
        _log.severe('Saving the position failed', e, s);
      }),
    );
  }

  /// Saves the position, stops the events and releases the engine and the
  /// book; a [start] still running stops too.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    flush();
    // No event arrives once `cancel` is called, so the notifiers can go.
    unawaited(_events?.cancel());
    _position.dispose();
    _middle.dispose();
    _chapter.dispose();
    _lengths.dispose();
    try {
      await _engine?.dispose();
      await _opened?.close();
    } on Object catch (e, s) {
      _log.warning('Releasing the reader failed', e, s);
    }
  }
}
