import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:reader_api/reader_api.dart';

final Logger _log = Logger('WordHighlightSource');

/// The lemma sets of the word highlights of one book (T-119, T-146).
@immutable
final class WordHighlightSets {
  /// Creates the sets.
  const new({
    this.cheatSheet = const {},
    this.lookedUp = const {},
    this.cheatSheetWindow,
  });

  /// Lemmas of the last cheat sheet of the book that are not looked up.
  final Set<String> cheatSheet;

  /// Lemmas of the words looked up first by a translation, in any book.
  final Set<String> lookedUp;

  /// The piece of the book where [cheatSheet] is drawn: the `from..to` of the
  /// last cheat sheet; `null` — everywhere (no snapshot, or one made before
  /// T-132 that has no ends).
  final LocatorRange? cheatSheetWindow;

  @override
  bool operator ==(Object other) =>
      other is WordHighlightSets &&
      setEquals(other.cheatSheet, cheatSheet) &&
      setEquals(other.lookedUp, lookedUp) &&
      other.cheatSheetWindow == cheatSheetWindow;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(cheatSheet),
    Object.hashAllUnordered(lookedUp),
    cheatSheetWindow,
  );
}

/// Watches the cheat sheet log and the terms, and tells the owner the lemma
/// sets of the `cheatSheet` and `lookedUp` highlights of one book whenever
/// they change (B-029, decision 14).
///
/// `lookedUp` — the terms that came first from a translation
/// (`TermOrigin.lookup`), of any book. `cheatSheet` — the lemmas of the last
/// cheat sheet of the book whose term came from a cheat sheet or does not
/// exist yet; their window is the `from..to` of that snapshot. The sets do
/// not overlap: a cheat sheet word that was looked up is only `lookedUp`.
/// Terms marked as known are in neither set. Lemmas use the key of
/// `Term.normalized`, so they match the lemmas the engine looks
/// for; cheat sheet lemmas are already lemmas and are only lower-cased. A
/// phrase (more than one word) is never a lemma. Nothing is reported until
/// the first value of both sources has arrived, so a late cheat sheet does
/// not flash its words as "looked up".
class WordHighlightSource {
  /// Creates the source; call [start] to begin watching.
  new({
    required this.book,
    required this._cheatSheets,
    required this._terms,
    required this._analyzer,
    required this.onChanged,
    this.language = 'en',
  });

  /// The book whose cheat sheet is watched.
  final BookId book;

  /// Language of the terms that are marked.
  final String language;

  /// Called with the new sets after every change.
  final void Function(WordHighlightSets sets) onChanged;

  final CheatSheetLog _cheatSheets;
  final TermRepository _terms;
  final TextAnalyzer _analyzer;

  StreamSubscription<CheatSheetSnapshot?>? _sheetSub;
  StreamSubscription<List<Term>>? _termsSub;

  bool _closed = false;
  bool _sheetSeen = false;
  bool _termsSeen = false;
  CheatSheetSnapshot? _snapshot;
  Map<String, Term> _byLemma = const {};
  WordHighlightSets? _last;

  /// Starts watching.
  void start() {
    _sheetSub = _cheatSheets
        .watch(book)
        .listen(
          _onSnapshot,
          onError: (Object e, StackTrace s) =>
              _log.warning('Watching the cheat sheet log failed', e, s),
        );
    _termsSub = _terms.watchAll().listen(
      _onTerms,
      onError: (Object e, StackTrace s) =>
          _log.warning('Watching the terms failed', e, s),
    );
  }

  /// Stops watching; `onChanged` is not called afterwards.
  Future<void> dispose() async {
    _closed = true;
    await _sheetSub?.cancel();
    await _termsSub?.cancel();
  }

  void _onSnapshot(CheatSheetSnapshot? snapshot) {
    if (_closed) return;
    _sheetSeen = true;
    _snapshot = snapshot;
    _emit();
  }

  void _onTerms(List<Term> terms) {
    if (_closed) return;
    _termsSeen = true;
    _byLemma = {
      for (final term in terms)
        if (term.language == language) term.normalized: term,
    };
    _emit();
  }

  bool _isWord(String text) => _analyzer.tokens(text).length == 1;

  void _emit() {
    if (!(_sheetSeen && _termsSeen)) return;
    final looked = <String>{
      for (final term in _byLemma.values)
        if (term.origin == TermOrigin.lookup &&
            term.status != TermStatus.known &&
            _isWord(term.normalized))
          term.normalized,
    };
    final snapshot = _snapshot;
    final sheet = <String>{};
    for (final text in snapshot?.lemmas ?? const <String>[]) {
      final lemma = text.toLowerCase();
      final term = _byLemma[lemma];
      if (!_isWord(text)) continue;
      if (term != null &&
          (term.origin == TermOrigin.lookup ||
              term.status == TermStatus.known)) {
        continue;
      }
      sheet.add(lemma);
    }
    final window = snapshot == null
        ? null
        : LocatorRange(from: snapshot.from, to: snapshot.to);
    final sets = WordHighlightSets(
      cheatSheet: sheet,
      lookedUp: looked,
      cheatSheetWindow: window == null || window.isUnbounded ? null : window,
    );
    if (sets == _last) return;
    _last = sets;
    onChanged(sets);
  }
}
