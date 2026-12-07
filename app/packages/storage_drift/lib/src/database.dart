import 'dart:io';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'book_repositories.dart';
import 'converters.dart';
import 'journal_repositories.dart';
import 'tables.dart';
import 'term_repository.dart';

part 'database.g.dart';

/// The application database: one SQLite file behind all repositories.
///
/// Create it with [openDatabase] or [openInMemory]. Tables and generated row
/// classes are internal to this package; the outside sees only the
/// repositories.
@DriftDatabase(
  tables: [
    Books,
    ReadingProgressTable,
    ProfileTable,
    LookupEvents,
    Terms,
    TermEvents,
    PhraseLookups,
    CheatSheetSnapshots,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the database on the query executor.
  new(super.e);

  /// Current schema version; bump it and add a step to [migration] together.
  static const int currentSchemaVersion = 8;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // v2: lookup journal and terms.
        await m.createTable(lookupEvents);
        await m.createTable(terms);
        await m.createTable(termEvents);
        // Indexes declared with @TableIndex are separate entities.
        await m.create(lookupEventsAt);
        await m.create(lookupEventsBook);
        await m.create(termsLemma);
        await m.create(termEventsEvent);
      }
      if (from < 3) {
        // v3: phrase journal.
        await m.createTable(phraseLookups);
        await m.create(phraseLookupsAt);
        await m.create(phraseLookupsBook);
      }
      if (from < 4) {
        // v4: the last cheat sheet of each book.
        await m.createTable(cheatSheetSnapshots);
      }
      if (from == 4) {
        // v5: the piece and the rows of the saved cheat sheet. Nullable, so
        // old rows stay valid and read as "no piece, no rows". Only from v4:
        // `createTable` above already builds the table with these columns.
        await m.addColumn(cheatSheetSnapshots, cheatSheetSnapshots.fromLocator);
        await m.addColumn(cheatSheetSnapshots, cheatSheetSnapshots.toLocator);
        await m.addColumn(cheatSheetSnapshots, cheatSheetSnapshots.items);
      }
      // v6: the repetition flag and the quiz mark. Only for the tables that
      // already exist at `from`: `createTable` above builds the later ones
      // with these columns. A boolean column has a default, so old rows are
      // valid.
      if (from >= 2 && from < 6) {
        await m.addColumn(terms, terms.review);
      }
      if (from >= 3 && from < 6) {
        await m.addColumn(phraseLookups, phraseLookups.review);
      }
      if (from >= 4 && from < 6) {
        await m.addColumn(cheatSheetSnapshots, cheatSheetSnapshots.quizAt);
      }
      // v7: where the term came from. Only where `terms` already exists at
      // `from` (a later `createTable` builds it with the column). The column
      // is added with the default `lookup`; terms that were never looked up
      // (marked from a cheat sheet) are `cheatSheet`.
      if (from >= 2 && from < 7) {
        await m.addColumn(terms, terms.origin);
        await customStatement(
          "UPDATE terms SET origin = 'cheatSheet' WHERE lookup_count = 0",
        );
      }
      // v8: the meaning in context on the lookup event and the note of a
      // phrase. Nullable, so old rows stay valid and read as null. Only where
      // the table already exists at `from`.
      if (from >= 2 && from < 8) {
        await m.addColumn(lookupEvents, lookupEvents.contextGloss);
      }
      if (from >= 3 && from < 8) {
        await m.addColumn(phraseLookups, phraseLookups.note);
      }
    },
  );

  /// Journal of lookups; also lists events of one term.
  DriftLookupJournal get lookupJournal => DriftLookupJournal(this);

  /// Journal of translated phrases.
  DriftPhraseJournal get phraseJournal => DriftPhraseJournal(this);

  /// The last cheat sheet shown for each book.
  DriftCheatSheetLog get cheatSheetLog => DriftCheatSheetLog(this);

  /// Terms aggregated from the journal.
  DriftTermRepository get termRepository => DriftTermRepository(this);

  /// Library of books.
  BookRepository get bookRepository => DriftBookRepository(this);

  /// Reading positions.
  ProgressRepository get progressRepository => DriftProgressRepository(this);

  /// Profile and settings.
  ProfileRepository get profileRepository => DriftProfileRepository(this);
}

/// Opens (creating if needed) the database file at [path].
AppDatabase openDatabase(String path) =>
    AppDatabase(NativeDatabase(File(path)));

/// Opens an empty database in memory; for tests.
AppDatabase openInMemory() => AppDatabase(NativeDatabase.memory());
