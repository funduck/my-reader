import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:drift/drift.dart';

import 'database.dart';

/// [TermRepository] on top of `AppDatabase`.
final class DriftTermRepository implements TermRepository {
  /// Creates a repository over the database.
  new(this._db);

  final AppDatabase _db;

  @override
  Future<Term?> find(String normalized, String language) async {
    final row =
        await (_db.select(_db.terms)..where(
              (t) =>
                  t.normalized.equals(normalized) & t.language.equals(language),
            ))
            .getSingleOrNull();
    return row == null ? null : (await _withEvents([row])).single;
  }

  /// Returns the term with the lemma [lemma] in [language], or null.
  Future<Term?> byLemma(String lemma, {String language = 'en'}) =>
      find(lemma, language);

  /// Returns the lemmas of all terms in [language], optionally only those
  /// with [status]; for filtering the cheat sheet.
  Future<Set<String>> allLemmas({
    String language = 'en',
    TermStatus? status,
  }) async {
    final query = _db.selectOnly(_db.terms)
      ..addColumns([_db.terms.normalized])
      ..where(
        _db.terms.language.equals(language) &
            (status == null
                ? const Constant(true)
                : _db.terms.status.equals(status.name)),
      );
    final rows = await query.get();
    return {for (final row in rows) row.read(_db.terms.normalized)!};
  }

  @override
  Stream<List<Term>> watchAll({TermStatus? status}) {
    final query = _db.select(_db.terms)
      ..where(
        (t) => status == null
            ? const Constant(true)
            : t.status.equals(status.name),
      )
      ..orderBy([
        (t) =>
            OrderingTerm.asc(CustomExpression<int>('${t.aliasedName}.rowid')),
      ]);
    return query.watch().asyncMap(_withEvents);
  }

  @override
  Future<void> save(Term term) => _db.transaction(() async {
    await _db
        .into(_db.terms)
        .insertOnConflictUpdate(
          TermsCompanion.insert(
            id: term.id.value,
            normalized: term.normalized,
            language: term.language,
            lookupCount: term.lookupCount,
            status: term.status,
            level: term.level,
            review: Value(term.review),
            origin: Value(term.origin),
          ),
        );
    await (_db.delete(
      _db.termEvents,
    )..where((t) => t.termId.equals(term.id.value))).go();
    await _db.batch((batch) {
      batch.insertAll(_db.termEvents, [
        for (final (i, event) in term.eventIds.indexed)
          TermEventsCompanion.insert(
            termId: term.id.value,
            eventId: event.value,
            position: i,
          ),
      ]);
    });
  });

  /// Registers one more lookup of [lemma]: creates the term with [id] if there
  /// is none, otherwise increments the counter of the existing one (its own id
  /// stays). The [event] is appended to the term's events and [level] replaces
  /// the stored one when known. Returns the saved term.
  Future<Term> upsert({
    required TermId id,
    required String lemma,
    required String language,
    required LookupEventId event,
    CefrLevel level = CefrLevel.unknown,
  }) => _db.transaction(() async {
    final existing = await find(lemma, language);
    final term = existing == null
        ? Term(
            id: id,
            normalized: lemma,
            language: language,
            lookupCount: 1,
            eventIds: [event],
            origin: TermOrigin.lookup,
            level: level,
          )
        : existing.copyWith(
            lookupCount: existing.lookupCount + 1,
            eventIds: [...existing.eventIds, event],
            level: level.isKnown ? level : existing.level,
          );
    await save(term);
    return term;
  });

  Future<List<Term>> _withEvents(List<TermRow> rows) async {
    if (rows.isEmpty) return const [];
    final links =
        await (_db.select(_db.termEvents)..orderBy([
              (t) => OrderingTerm.asc(t.termId),
              (t) => OrderingTerm.asc(t.position),
            ]))
            .get();
    final byTerm = <String, List<LookupEventId>>{};
    for (final link in links) {
      (byTerm[link.termId] ??= []).add(LookupEventId(link.eventId));
    }
    return [
      for (final row in rows)
        Term(
          id: TermId(row.id),
          normalized: row.normalized,
          language: row.language,
          lookupCount: row.lookupCount,
          eventIds: byTerm[row.id] ?? const [],
          status: row.status,
          level: row.level,
          review: row.review,
          origin: row.origin,
        ),
    ];
  }
}
