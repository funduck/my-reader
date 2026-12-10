import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:logging/logging.dart';
import 'package:reader_api/reader_api.dart';

import 'difficult_words.dart';
import 'word_highlights.dart';

final Logger _log = Logger('ReaderHighlightsController');

/// Builds every kind of highlight of the reader into one [ReaderHighlights].
///
/// `focus` holds [marks] (a place opened from a route link) and [looking]
/// (the word whose translation is open); `recent` holds [recent]. Word kinds
/// follow the switches of [prefs]: none while `prefs.enabled` is off. Empty
/// kinds are left out, so with nothing to show the result equals
/// [ReaderHighlights.none]. The `cheatSheet` words are drawn only inside
/// `words.cheatSheetWindow` (`ReaderHighlights.wordScopes`, T-146); without a
/// window, everywhere. [cheatSheetMarks] go to `ReaderHighlights.marks`
/// as they are: they are signs on the margin, not word highlights, so the
/// switches of [prefs] do not touch them.
ReaderHighlights composeHighlights({
  List<ReaderMark> cheatSheetMarks = const [],
  List<Locator> marks = const [],
  Locator? looking,
  Locator? recent,
  HighlightPrefs prefs = const HighlightPrefs(),
  WordHighlightSets words = const WordHighlightSets(),
  Set<String> difficult = const {},
}) {
  final focus = [...marks, ?looking];
  bool on(bool kind, Set<String> set) =>
      prefs.enabled && kind && set.isNotEmpty;
  return ReaderHighlights(
    ranges: {
      if (focus.isNotEmpty) HighlightKind.focus: focus,
      if (recent != null) HighlightKind.recent: [recent],
    },
    words: {
      if (on(prefs.cheatSheet, words.cheatSheet))
        HighlightKind.cheatSheet: words.cheatSheet,
      if (on(prefs.lookedUp, words.lookedUp))
        HighlightKind.lookedUp: words.lookedUp,
      if (on(prefs.difficult, difficult)) HighlightKind.difficult: difficult,
    },
    wordScopes: {
      if (on(prefs.cheatSheet, words.cheatSheet) &&
          words.cheatSheetWindow != null)
        HighlightKind.cheatSheet: words.cheatSheetWindow!,
    },
    marks: cheatSheetMarks,
  );
}

/// Creates the source of the `cheatSheet` and `lookedUp` lemma sets.
typedef WordSourceFactory = WordHighlightSource Function(
  void Function(WordHighlightSets) onChanged,
);

/// Creates the tracker of the `difficult` lemmas of [book].
typedef DifficultTrackerFactory = DifficultWordsTracker Function(
  OpenedBook book,
  void Function(Set<String>) onChanged,
);

/// Holds what the reader highlights and gives the engine the whole set.
///
/// The one place that calls `ReaderEngine.highlight`; a new kind of
/// highlight is a new input here and a line in [composeHighlights]. Nothing
/// is sent before [attach], after [dispose], or when the set equals the one
/// the engine already has.
final class ReaderHighlightsController {
  /// Creates the controller; the sources are created only by [attach] and
  /// [startDifficult], so their ports are not read before the book is open.
  new({
    required this._profiles,
    required WordSourceFactory wordSource,
    required DifficultTrackerFactory difficultTracker,
    this.recentDuration = recentPulseDuration,
  }) : _wordSourceFactory = wordSource,
       _difficultFactory = difficultTracker;

  /// How long a just translated word stays `recent`; the engine pulses it
  /// for that long and draws nothing after it.
  final Duration recentDuration;

  final ProfileRepository _profiles;
  final WordSourceFactory _wordSourceFactory;
  final DifficultTrackerFactory _difficultFactory;

  ReaderEngine? _engine;
  bool _disposed = false;
  ReaderHighlights _applied = ReaderHighlights.none;

  List<Locator> _marks = const [];
  Locator? _searchHit;
  Locator? _looking;
  Locator? _recent;
  Timer? _recentTimer;
  int _lookups = 0;
  HighlightPrefs _prefs = const HighlightPrefs();
  WordHighlightSets _words = const WordHighlightSets();
  Set<String> _difficult = const {};
  List<ReaderMark> _cheatSheetMarks = const [];

  WordHighlightSource? _wordSource;
  StreamSubscription<UserProfile>? _profileSub;
  DifficultWordsTracker? _tracker;

  /// Starts sending to [engine], which has loaded the book: [marks] are
  /// marked as `focus`, [prefs] (when given) replace the switches, and the
  /// lemma sets of the `cheatSheet` and `lookedUp` kinds start.
  void attach(
    ReaderEngine engine, {
    List<Locator> marks = const [],
    HighlightPrefs? prefs,
  }) {
    if (_disposed) return;
    _engine = engine;
    _marks = marks;
    if (prefs != null) _prefs = prefs;
    _apply();
    try {
      final source = _wordSourceFactory((sets) {
        _words = sets;
        _apply();
      });
      _wordSource = source;
      source.start();
    } on Object catch (e, s) {
      // The reader works without these highlights.
      _log.warning('Starting the word highlights failed', e, s);
    }
  }

  /// Starts the `difficult` kind for [book], at [chapter] if known; the
  /// profile is read once for the level and the switches.
  Future<void> startDifficult(OpenedBook book, {ChapterRef? chapter}) async {
    if (_disposed) return;
    try {
      final tracker = _difficultFactory(book, (words) {
        _difficult = words;
        _apply();
      });
      _tracker = tracker;
      final profile = await _profiles.get();
      if (_disposed) return;
      tracker.setProfile(profile);
      if (chapter != null) tracker.setChapter(chapter);
    } on Object catch (e, s) {
      _log.warning('Starting the difficult words failed', e, s);
    }
  }

  /// Follows [profiles] (`ProfileRepository.watch`) until [dispose].
  void watchProfile(Stream<UserProfile> profiles) {
    unawaited(_profileSub?.cancel());
    _profileSub = profiles.listen(
      profileChanged,
      onError: (Object e, StackTrace s) =>
          _log.warning('Watching the profile failed', e, s),
    );
  }

  /// The profile changed: new switches and a new level for `difficult`.
  void profileChanged(UserProfile profile) {
    _tracker?.setProfile(profile);
    if (profile.highlights == _prefs) return;
    _prefs = profile.highlights;
    _apply();
  }

  /// The marks of the last cheat sheet changed (T-133); they replace the
  /// previous ones.
  void cheatSheetMarksChanged(List<ReaderMark> marks) {
    _cheatSheetMarks = marks;
    _apply();
  }

  /// The search hit shown changed: [at] is marked as `focus` next to the
  /// place from a route link; `null` takes the mark off.
  void searchHitChanged(Locator? at) {
    _searchHit = at;
    _apply();
  }

  /// The reader moved to [chapter].
  void chapterChanged(ChapterRef chapter) => _tracker?.setChapter(chapter);

  /// The translation of [at] opened: [at] is marked as `focus` and an
  /// earlier `recent` word is taken off. Returns the number of this lookup
  /// for [lookupClosed].
  int lookupStarted(Locator at) {
    _clearRecent();
    _looking = at;
    _apply();
    return ++_lookups;
  }

  /// The translation of [at] (number [lookup]) closed: the `focus` mark goes,
  /// and [at] is `recent` for [recentDuration] if the profile has that
  /// highlight on and no newer lookup began meanwhile.
  Future<void> lookupClosed(Locator at, int lookup) async {
    if (_disposed) return;
    _looking = null;
    _apply();
    try {
      final prefs = (await _profiles.get()).highlights;
      if (_disposed || lookup != _lookups) return;
      if (!(prefs.enabled && prefs.recent)) return;
      _recent = at;
      _recentTimer = Timer(recentDuration, () {
        _recent = null;
        _recentTimer = null;
        _apply();
      });
      _apply();
    } on Object catch (e, s) {
      _log.warning('Marking the recent word failed', e, s);
    }
  }

  /// Stops the timer and the sources; nothing is sent afterwards.
  void dispose() {
    _disposed = true;
    unawaited(_profileSub?.cancel());
    _clearRecent();
    _tracker?.dispose();
    unawaited(_wordSource?.dispose());
  }

  void _clearRecent() {
    _recentTimer?.cancel();
    _recentTimer = null;
    _recent = null;
  }

  void _apply() {
    final engine = _engine;
    if (engine == null || _disposed) return;
    final highlights = composeHighlights(
      marks: [..._marks, ?_searchHit],
      looking: _looking,
      recent: _recent,
      prefs: _prefs,
      words: _words,
      difficult: _difficult,
      cheatSheetMarks: _cheatSheetMarks,
    );
    if (highlights == _applied) return;
    _applied = highlights;
    engine.highlight(highlights);
  }
}
