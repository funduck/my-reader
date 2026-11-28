import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:flutter/widgets.dart';
import 'package:reader_api/reader_api.dart';

/// A [ReaderEngine] that records what it is given and emits events on demand.
class FakeEngine implements ReaderEngine {
  final _events = StreamController<ReaderEvent>.broadcast(sync: true);

  /// Every `load` call.
  final List<({OpenedBook book, BookId bookId, Locator? at})> loads = [];

  /// Every `goTo` call.
  final List<Locator> goTos = [];

  /// Every `applySettings` call.
  final List<ReaderSettings> settings = [];

  /// Every `highlight` call.
  final List<ReaderHighlights> highlights = [];

  /// Whether `dispose` was called.
  bool disposed = false;

  /// Completes `load` when set; until then `load` waits.
  Completer<void>? loadGate;

  /// Sends [event] to the listeners.
  void emit(ReaderEvent event) => _events.add(event);

  @override
  Widget buildView(BuildContext context) => const SizedBox();

  @override
  Future<void> load(
    OpenedBook book, {
    required BookId bookId,
    Locator? at,
  }) async {
    loads.add((book: book, bookId: bookId, at: at));
    await loadGate?.future;
  }

  @override
  Future<void> goTo(Locator locator) async => goTos.add(locator);

  @override
  void applySettings(ReaderSettings settings) => this.settings.add(settings);

  @override
  void highlight(ReaderHighlights highlights) =>
      this.highlights.add(highlights);

  @override
  Stream<ReaderEvent> get events => _events.stream;

  @override
  Future<void> dispose() async {
    disposed = true;
    await _events.close();
  }
}
