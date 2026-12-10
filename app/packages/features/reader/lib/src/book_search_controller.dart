import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import 'book_search.dart';

final Logger _log = Logger('BookSearchController');

/// The search in the book of the reader and the moves between its matches.
///
/// [search] collects the hits in the background. [select] moves the engine
/// to a hit and highlights it; the first move remembers where the reader was
/// ([returnPoint]), so that [returnBack] can go there again. While that
/// place is kept the reader is in the search mode ([active]): the screen
/// shows the previous / next buttons. [exit] leaves the mode where the
/// reader is now.
class BookSearchController extends ChangeNotifier {
  /// Creates the controller.
  ///
  /// `book` gives the opened book (`null` before it is open), `current` the
  /// place being read, `goTo` moves the engine and `highlight` marks the
  /// selected hit (`null` takes the mark off).
  new({
    required this._book,
    required this.bookId,
    required this._current,
    required this._goTo,
    required this._highlight,
    this.limit = maxSearchHits,
  });

  /// The book searched.
  final BookId bookId;

  /// The most hits one search collects.
  final int limit;

  final OpenedBook? Function() _book;
  final Locator? Function() _current;
  final Future<void> Function(Locator at) _goTo;
  final void Function(Locator? at) _highlight;

  BookSearchIndex? _index;
  int _generation = 0;
  bool _disposed = false;

  /// The last query searched, trimmed.
  String get query => _query;
  String _query = '';

  /// The hits found so far, in book order.
  List<SearchHit> get hits => _hits;
  List<SearchHit> _hits = const [];

  /// Whether the search is still reading the book.
  bool get searching => _searching;
  bool _searching = false;

  /// Whether the search stopped at [limit] hits.
  bool get truncated => _hits.length >= limit;

  /// Index in [hits] of the hit shown, `null` before one is chosen.
  int? get selected => _selected;
  int? _selected;

  /// Where the reader was before the first move to a hit; `null` outside
  /// the search mode.
  Locator? get returnPoint => _returnPoint;
  Locator? _returnPoint;

  /// Whether the reader is in the search mode.
  bool get active => _returnPoint != null;

  /// Whether [next] has a hit to go to.
  bool get hasNext => (_selected ?? -1) + 1 < _hits.length;

  /// Whether [previous] has a hit to go to.
  bool get hasPrevious => (_selected ?? 0) > 0;

  /// Searches the book for [query]; an earlier search stops. The hits come
  /// into [hits] chapter by chapter. The selected hit and its mark are
  /// dropped; the search mode and its [returnPoint] stay.
  Future<void> search(String query) async {
    final generation = ++_generation;
    _query = query.trim();
    _hits = const [];
    _setSelected(null);
    final book = _book();
    if (_query.isEmpty || book == null) {
      _searching = false;
      _notify();
      return;
    }
    final index = _index ??= BookSearchIndex(book, bookId: bookId);
    _searching = true;
    _notify();
    bool stale() => _disposed || generation != _generation;
    try {
      await for (final found in index.search(
        _query,
        limit: limit,
        shouldStop: stale,
      )) {
        if (stale()) return;
        _hits = [..._hits, ...found];
        _notify();
      }
    } on Object catch (e, s) {
      _log.warning('Searching the book failed', e, s);
    }
    if (stale()) return;
    _searching = false;
    _notify();
  }

  /// Moves to hit [index] and highlights it; the first move remembers where
  /// the reader was.
  Future<void> select(int index) async {
    if (index < 0 || index >= _hits.length) return;
    _returnPoint ??= _current();
    // Without a known place the mode would have nothing to return to; keep
    // it on anyway with the hit itself.
    _returnPoint ??= _hits[index].at;
    _setSelected(index);
    _notify();
    await _move(_hits[index].at);
  }

  /// Moves to the hit after the selected one (the first, if none is).
  Future<void> next() async {
    if (hasNext) await select((_selected ?? -1) + 1);
  }

  /// Moves to the hit before the selected one.
  Future<void> previous() async {
    if (hasPrevious) await select(_selected! - 1);
  }

  /// Leaves the search mode and goes back to [returnPoint].
  Future<void> returnBack() async {
    final back = _returnPoint;
    exit();
    if (back != null) await _move(back);
  }

  /// Leaves the search mode where the reader is; the hits stay for the next
  /// look at the results.
  void exit() {
    if (_returnPoint == null && _selected == null) return;
    _returnPoint = null;
    _setSelected(null);
    _notify();
  }

  void _setSelected(int? index) {
    final changed = _selected != index;
    _selected = index;
    if (changed || index != null) {
      _highlight(index == null ? null : _hits[index].at);
    }
  }

  Future<void> _move(Locator at) async {
    try {
      await _goTo(at);
    } on Object catch (e, s) {
      _log.warning('Going to a search hit failed', e, s);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
