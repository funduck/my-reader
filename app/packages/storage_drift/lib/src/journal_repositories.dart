import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:drift/drift.dart';

import 'database.dart';

/// [LookupJournal] on top of `AppDatabase`.
///
/// Events are listed newest first; among equal times the later record comes
/// first. The `level` filter matches events linked (through `term_events`) to a
/// term that has exactly that level.
final class DriftLookupJournal implements LookupJournal {
  /// Creates a journal over the database.
  new(this._db);

  final AppDatabase _db;

  @override
  Future<void> record(LookupEvent event) async {
    final locator = event.query.locator;
    await _db
        .into(_db.lookupEvents)
        .insert(
          LookupEventsCompanion.insert(
            id: event.id.value,
            at: event.at,
            queryText: event.query.text,
            mode: event.query.mode,
            sentence: Value(event.query.sentence),
            locator: Value(locator),
            bookId: Value(locator?.book.value),
            chapterHref: Value(locator?.chapter.href),
            chapterIndex: Value(locator?.chapter.index),
            provider: event.result.provider.value,
            transcription: Value(event.result.transcription),
            senses: event.result.senses,
            contextGloss: Value(event.contextGloss),
          ),
        );
  }

  @override
  Future<bool> setContextGloss(LookupEventId id, ContextGloss gloss) async {
    final updated =
        await (_db.update(_db.lookupEvents)
              ..where((t) => t.id.equals(id.value)))
            .write(LookupEventsCompanion(contextGloss: Value(gloss)));
    return updated > 0;
  }

  @override
  Future<LookupEvent?> get(LookupEventId id) async {
    final row = await (_db.select(
      _db.lookupEvents,
    )..where((t) => t.id.equals(id.value))).getSingleOrNull();
    return row == null ? null : _toEvent(row);
  }

  @override
  Stream<List<LookupEvent>> watch([
    LookupFilter filter = const LookupFilter(),
  ]) {
    final query = _db.select(_db.lookupEvents)
      ..where((t) => _matches(t, filter))
      ..orderBy(_newestFirst);
    return query.watch().map((rows) => rows.map(_toEvent).toList());
  }

  /// Returns the events linked to the term [id], newest first.
  Future<List<LookupEvent>> byTerm(TermId id) async {
    final linked = _db.selectOnly(_db.termEvents)
      ..addColumns([_db.termEvents.eventId])
      ..where(_db.termEvents.termId.equals(id.value));
    final rows =
        await (_db.select(_db.lookupEvents)
              ..where((t) => t.id.isInQuery(linked))
              ..orderBy(_newestFirst))
            .get();
    return rows.map(_toEvent).toList();
  }

  List<OrderingTerm Function($LookupEventsTable)> get _newestFirst => [
    (t) => OrderingTerm.desc(t.at),
    (t) => OrderingTerm.desc(CustomExpression<int>('${t.aliasedName}.rowid')),
  ];

  Expression<bool> _matches($LookupEventsTable t, LookupFilter f) {
    final conditions = <Expression<bool>>[
      if (f.book != null) t.bookId.equals(f.book!.value),
      if (f.chapter != null) ...[
        t.chapterHref.equals(f.chapter!.href),
        t.chapterIndex.equals(f.chapter!.index),
      ],
      if (f.from != null)
        t.at.isBiggerOrEqualValue(f.from!.microsecondsSinceEpoch),
      if (f.to != null) t.at.isSmallerThanValue(f.to!.microsecondsSinceEpoch),
      if (f.level != null) _hasTermLevel(t, f.level!),
    ];
    return conditions.fold(const Constant(true), (a, b) => a & b);
  }

  Expression<bool> _hasTermLevel($LookupEventsTable t, CefrLevel level) {
    final subquery = _db.selectOnly(_db.termEvents)
      ..join([
        innerJoin(_db.terms, _db.terms.id.equalsExp(_db.termEvents.termId)),
      ])
      ..addColumns([_db.termEvents.eventId])
      ..where(
        _db.termEvents.eventId.equalsExp(t.id) &
            _db.terms.level.equals(level.name),
      );
    return existsQuery(subquery);
  }

  LookupEvent _toEvent(LookupEventRow row) => LookupEvent(
    id: LookupEventId(row.id),
    query: LookupQuery(
      text: row.queryText,
      mode: row.mode,
      sentence: row.sentence,
      locator: row.locator,
    ),
    result: LookupResult(
      provider: ProviderId(row.provider),
      senses: row.senses,
      transcription: row.transcription,
    ),
    at: row.at,
    contextGloss: row.contextGloss,
  );
}

/// [PhraseJournal] on top of `AppDatabase`.
///
/// Entries are listed newest first; among equal times the later record comes
/// first.
final class DriftPhraseJournal implements PhraseJournal {
  /// Creates a journal over the database.
  new(this._db);

  final AppDatabase _db;

  @override
  Future<void> record(PhraseLookup phrase) async {
    await _db
        .into(_db.phraseLookups)
        .insert(
          PhraseLookupsCompanion.insert(
            id: phrase.id.value,
            phrase: phrase.text,
            translation: phrase.translation,
            provider: phrase.provider.value,
            at: phrase.at,
            locator: phrase.locator,
            bookId: phrase.locator.book.value,
            sentence: Value(phrase.sentence),
            review: Value(phrase.review),
            note: Value(phrase.note),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  @override
  Stream<List<PhraseLookup>> watchAll() =>
      _newestFirst(_db.select(_db.phraseLookups))
          .watch()
          .map((rows) => rows.map(_toPhrase).toList());

  @override
  Future<List<PhraseLookup>> byBook(BookId book) async {
    final rows = await _newestFirst(
      _db.select(_db.phraseLookups)..where((t) => t.bookId.equals(book.value)),
    ).get();
    return rows.map(_toPhrase).toList();
  }

  @override
  Future<void> setReview(PhraseLookupId id, {required bool review}) async {
    await (_db.update(_db.phraseLookups)..where((t) => t.id.equals(id.value)))
        .write(PhraseLookupsCompanion(review: Value(review)));
  }

  @override
  Future<void> delete(PhraseLookupId id) async {
    await (_db.delete(
      _db.phraseLookups,
    )..where((t) => t.id.equals(id.value))).go();
  }

  SimpleSelectStatement<$PhraseLookupsTable, PhraseLookupRow> _newestFirst(
    SimpleSelectStatement<$PhraseLookupsTable, PhraseLookupRow> query,
  ) => query
    ..orderBy([
      (t) => OrderingTerm.desc(t.at),
      (t) => OrderingTerm.desc(CustomExpression<int>('${t.aliasedName}.rowid')),
    ]);

  PhraseLookup _toPhrase(PhraseLookupRow row) => PhraseLookup(
    id: PhraseLookupId(row.id),
    text: row.phrase,
    translation: row.translation,
    provider: ProviderId(row.provider),
    at: row.at,
    locator: row.locator,
    sentence: row.sentence,
    review: row.review,
    note: row.note,
  );
}

/// [CheatSheetLog] on top of `AppDatabase`: one row per book, replaced on save.
final class DriftCheatSheetLog implements CheatSheetLog {
  /// Creates a log over the database.
  new(this._db);

  final AppDatabase _db;

  @override
  Future<void> save(CheatSheetSnapshot snapshot) => _db
      .into(_db.cheatSheetSnapshots)
      .insertOnConflictUpdate(
        CheatSheetSnapshotsCompanion.insert(
          bookId: snapshot.book.value,
          shownAt: snapshot.shownAt,
          lemmas: snapshot.lemmas,
          fromLocator: Value(snapshot.from),
          toLocator: Value(snapshot.to),
          items: Value(snapshot.items),
          quizAt: Value(snapshot.quizAt),
        ),
      );

  @override
  Future<void> markQuizzed(BookId book, DateTime at) async {
    await (_db.update(_db.cheatSheetSnapshots)
          ..where((t) => t.bookId.equals(book.value)))
        .write(CheatSheetSnapshotsCompanion(quizAt: Value(at.toUtc())));
  }

  @override
  Stream<CheatSheetSnapshot?> watch(BookId book) =>
      (_db.select(_db.cheatSheetSnapshots)
            ..where((t) => t.bookId.equals(book.value)))
          .watchSingleOrNull()
          .map(
            (row) => row == null
                ? null
                : CheatSheetSnapshot(
                    book: BookId(row.bookId),
                    shownAt: row.shownAt,
                    lemmas: row.lemmas,
                    from: row.fromLocator,
                    to: row.toLocator,
                    items: row.items ?? const [],
                    quizAt: row.quizAt,
                  ),
          )
          // drift re-runs the query on any change of the table.
          .distinct();
}
