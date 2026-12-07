import 'dart:convert';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:storage_drift/src/database.dart';
import 'package:test/test.dart';

import 'generated/schema.g.dart';

void main() {
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('a fresh v1 database migrates to the current schema', () async {
    final connection = await verifier.startAt(1);
    final db = AppDatabase(connection);
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);
  });

  test('onCreate builds exactly the dumped current schema', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);
  });

  test('v1 data survives migration to v2, new tables work', () async {
    final schema = await verifier.schemaAt(1);
    const locator = Locator(
      book: BookId('b1'),
      chapter: ChapterRef(href: 'c1.xhtml', index: 0),
      progression: 0.5,
    );
    final added = DateTime.utc(2024, 1, 2, 3, 4, 5).microsecondsSinceEpoch;
    schema.rawDatabase
      ..execute(
        'INSERT INTO books (id, title, author, language, format, file_path, '
        'content_hash, added_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        ['b1', 'Moby-Dick', 'Melville', 'en', 'epub', '/b1.epub', 'h1', added],
      )
      ..execute(
        'INSERT INTO reading_progress (book_id, locator, percent, updated_at) '
        'VALUES (?, ?, ?, ?)',
        ['b1', jsonEncode(locator.toJson()), 0.5, added],
      )
      ..execute('INSERT INTO profile (id, data) VALUES (1, ?)', [
        jsonEncode(const UserProfile(level: CefrLevel.c1).toJson()),
      ]);

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    // Tables created by the migration have the columns of the current schema.
    await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);

    final book = await db.bookRepository.get(const BookId('b1'));
    expect(book?.metadata.title, 'Moby-Dick');
    expect(book?.addedAt, DateTime.utc(2024, 1, 2, 3, 4, 5));
    final progress = await db.progressRepository.get(const BookId('b1'));
    expect(progress?.locator, locator);
    expect((await db.profileRepository.get()).level, CefrLevel.c1);

    // The new tables are empty and usable, including the unique lemma index.
    expect(await db.lookupJournal.watch().first, isEmpty);
    expect(await db.termRepository.watchAll().first, isEmpty);
    await db.termRepository.upsert(
      id: const TermId('t1'),
      lemma: 'run',
      language: 'en',
      event: const LookupEventId('e1'),
    );
    final again = await db.termRepository.upsert(
      id: const TermId('t2'),
      lemma: 'run',
      language: 'en',
      event: const LookupEventId('e2'),
    );
    expect(again.lookupCount, 2);
    expect(await db.termRepository.watchAll().first, hasLength(1));
  });

  test('v2 data survives migration to v3, the phrase table is empty', () async {
    final schema = await verifier.schemaAt(2);
    const locator = Locator(
      book: BookId('b1'),
      chapter: ChapterRef(href: 'c1.xhtml', index: 0),
      progression: 0.5,
    );
    final at = DateTime.utc(2024, 1, 2, 3, 4, 5);
    schema.rawDatabase
      ..execute(
        'INSERT INTO books (id, title, author, language, format, file_path, '
        'content_hash, added_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        ['b1', 'Moby-Dick', null, 'en', 'epub', '/b1.epub', 'h1', 1],
      )
      ..execute(
        'INSERT INTO lookup_events (id, at, query_text, mode, sentence, '
        'locator, book_id, chapter_href, chapter_index, provider, '
        'transcription, senses) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'e1',
          at.microsecondsSinceEpoch,
          'ran',
          'enRu',
          'He ran.',
          jsonEncode(locator.toJson()),
          'b1',
          'c1.xhtml',
          0,
          'stardict.test',
          null,
          jsonEncode([
            {'text': 'бежал', 'pos': null, 'examples': <String>[]},
          ]),
        ],
      )
      ..execute(
        'INSERT INTO terms (id, normalized, language, lookup_count, status, '
        'level) VALUES (?, ?, ?, ?, ?, ?)',
        ['t1', 'run', 'en', 1, 'learning', 'b1'],
      )
      ..execute(
        'INSERT INTO term_events (term_id, event_id, position) '
        'VALUES (?, ?, ?)',
        ['t1', 'e1', 0],
      );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    // `terms` gets its v6 column here, `phrase_lookups` is built with it.
    await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);

    expect(
      (await db.bookRepository.get(const BookId('b1')))?.metadata.title,
      'Moby-Dick',
    );
    final events = await db.lookupJournal.watch().first;
    expect(events.single.id, const LookupEventId('e1'));
    expect(events.single.query.locator, locator);
    final term = await db.termRepository.find('run', 'en');
    expect(term?.eventIds, [const LookupEventId('e1')]);
    expect(term?.review, isFalse);

    expect(await db.phraseJournal.watchAll().first, isEmpty);
    final phrase = PhraseLookup(
      id: const PhraseLookupId('p1'),
      text: 'gave up',
      translation: 'сдался',
      provider: const ProviderId('deepl'),
      at: at,
      locator: locator,
    );
    await db.phraseJournal.record(phrase);
    expect(await db.phraseJournal.byBook(const BookId('b1')), [phrase]);
  });

  test('v3 data survives migration to v4, the cheat sheet log works', () async {
    final schema = await verifier.schemaAt(3);
    const locator = Locator(
      book: BookId('b1'),
      chapter: ChapterRef(href: 'c1.xhtml', index: 0),
      progression: 0.5,
    );
    final at = DateTime.utc(2024, 1, 2, 3, 4, 5);
    schema.rawDatabase
      ..execute(
        'INSERT INTO books (id, title, author, language, format, file_path, '
        'content_hash, added_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        ['b1', 'Moby-Dick', null, 'en', 'epub', '/b1.epub', 'h1', 1],
      )
      ..execute(
        'INSERT INTO phrase_lookups (id, phrase, translation, provider, at, '
        'locator, book_id, sentence) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'p1',
          'gave up',
          'сдался',
          'deepl',
          at.microsecondsSinceEpoch,
          jsonEncode(locator.toJson()),
          'b1',
          null,
        ],
      );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    // The migration builds the table of the current schema, not v4.
    await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);

    expect(
      (await db.bookRepository.get(const BookId('b1')))?.metadata.title,
      'Moby-Dick',
    );
    final migrated = (await db.phraseJournal.byBook(const BookId('b1'))).single;
    expect(migrated.id, const PhraseLookupId('p1'));
    expect(migrated.review, isFalse);

    expect(await db.cheatSheetLog.watch(const BookId('b1')).first, isNull);
    final snapshot = CheatSheetSnapshot(
      book: const BookId('b1'),
      shownAt: at,
      lemmas: const ['spice', 'flow'],
    );
    await db.cheatSheetLog.save(snapshot);
    expect(await db.cheatSheetLog.watch(const BookId('b1')).first, snapshot);
  });

  test(
    'v4 snapshot reads without the new fields, a new one keeps them',
    () async {
      final schema = await verifier.schemaAt(4);
      final at = DateTime.utc(2024, 1, 2, 3, 4, 5);
      schema.rawDatabase
        ..execute(
          'INSERT INTO books (id, title, author, language, format, file_path, '
          'content_hash, added_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          ['b1', 'Moby-Dick', null, 'en', 'epub', '/b1.epub', 'h1', 1],
        )
        ..execute(
          'INSERT INTO cheat_sheet_snapshots (book_id, shown_at, lemmas) '
          'VALUES (?, ?, ?)',
          [
            'b1',
            at.microsecondsSinceEpoch,
            jsonEncode(['spice', 'flow']),
          ],
        );

      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);

      const book = BookId('b1');
      final old = await db.cheatSheetLog.watch(book).first;
      expect(old?.lemmas, ['spice', 'flow']);
      expect(old?.shownAt, at);
      expect(old?.from, isNull);
      expect(old?.to, isNull);
      expect(old?.items, isEmpty);
      expect(old?.quizAt, isNull);

      const from = Locator(
        book: book,
        chapter: ChapterRef(href: 'c1.xhtml', index: 1),
        progression: 0.2,
      );
      const to = Locator(
        book: book,
        chapter: ChapterRef(href: 'c1.xhtml', index: 1),
        progression: 0.6,
      );
      final snapshot = CheatSheetSnapshot(
        book: book,
        shownAt: at,
        lemmas: const ['spice'],
        from: from,
        to: to,
        items: const [
          CheatSheetItem(
            text: 'spice',
            kind: CheatSheetItemKind.word,
            level: CefrLevel.c1,
            example: 'The spice must flow.',
            zipf: 3.5,
          ),
        ],
      );
      await db.cheatSheetLog.save(snapshot);
      expect(await db.cheatSheetLog.watch(book).first, snapshot);
    },
  );

  test('v5 data survives migration to v6, the new fields work', () async {
    final schema = await verifier.schemaAt(5);
    const book = BookId('b1');
    const locator = Locator(
      book: book,
      chapter: ChapterRef(href: 'c1.xhtml', index: 1),
      progression: 0.5,
    );
    final at = DateTime.utc(2024, 1, 2, 3, 4, 5);
    schema.rawDatabase
      ..execute(
        'INSERT INTO books (id, title, author, language, format, file_path, '
        'content_hash, added_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        ['b1', 'Moby-Dick', null, 'en', 'epub', '/b1.epub', 'h1', 1],
      )
      ..execute(
        'INSERT INTO terms (id, normalized, language, lookup_count, status, '
        'level) VALUES (?, ?, ?, ?, ?, ?)',
        ['t1', 'run', 'en', 0, 'known', 'b1'],
      )
      ..execute(
        'INSERT INTO phrase_lookups (id, phrase, translation, provider, at, '
        'locator, book_id, sentence) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'p1',
          'gave up',
          'сдался',
          'deepl',
          at.microsecondsSinceEpoch,
          jsonEncode(locator.toJson()),
          'b1',
          'He gave up.',
        ],
      )
      ..execute(
        'INSERT INTO cheat_sheet_snapshots (book_id, shown_at, lemmas, '
        'from_locator, to_locator, items) VALUES (?, ?, ?, ?, ?, ?)',
        [
          'b1',
          at.microsecondsSinceEpoch,
          jsonEncode(['spice']),
          jsonEncode(locator.toJson()),
          jsonEncode(locator.toJson()),
          null,
        ],
      );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);

    // Old rows: not in the repetition, quiz not taken, the rest as it was.
    final term = await db.termRepository.find('run', 'en');
    expect(term?.status, TermStatus.known);
    expect(term?.review, isFalse);
    final phrase = (await db.phraseJournal.byBook(book)).single;
    expect(phrase.text, 'gave up');
    expect(phrase.review, isFalse);
    final snapshot = await db.cheatSheetLog.watch(book).first;
    expect(snapshot?.lemmas, ['spice']);
    expect(snapshot?.to, locator);
    expect(snapshot?.quizAt, isNull);

    // The new fields are written and read.
    await db.termRepository.save(term!.copyWith(review: true));
    expect((await db.termRepository.find('run', 'en'))?.review, isTrue);
    await db.phraseJournal.setReview(phrase.id, review: true);
    expect((await db.phraseJournal.byBook(book)).single.review, isTrue);
    await db.cheatSheetLog.markQuizzed(book, at);
    final marked = await db.cheatSheetLog.watch(book).first;
    expect(marked?.quizAt, at);
    expect(marked, snapshot?.copyWith(quizAt: at));
  });

  test('v6 terms get an origin from their lookup count', () async {
    final schema = await verifier.schemaAt(6);
    const insert =
        'INSERT INTO terms (id, normalized, language, lookup_count, status, '
        'level, review) VALUES (?, ?, ?, ?, ?, ?, ?)';
    schema.rawDatabase
      ..execute(insert, ['t1', 'run', 'en', 3, 'learning', 'b1', 0])
      ..execute(insert, ['t2', 'spice', 'en', 0, 'known', 'c1', 0])
      ..execute(insert, ['t3', 'gave up', 'en', 1, 'learning', 'unknown', 1]);

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);

    // Looked up at least once: `lookup`; never looked up: `cheatSheet`.
    final repository = db.termRepository;
    expect((await repository.find('run', 'en'))?.origin, TermOrigin.lookup);
    final spice = await repository.find('spice', 'en');
    expect(spice?.origin, TermOrigin.cheatSheet);
    expect(spice?.status, TermStatus.known);
    expect((await repository.find('gave up', 'en'))?.origin, TermOrigin.lookup);

    // The origin is written and read back.
    await repository.save(spice!.copyWith(origin: TermOrigin.lookup));
    expect((await repository.find('spice', 'en'))?.origin, TermOrigin.lookup);
  });

  test('v7 events and phrases survive v8, the new fields work', () async {
    final schema = await verifier.schemaAt(7);
    const book = BookId('b1');
    const locator = Locator(
      book: book,
      chapter: ChapterRef(href: 'c1.xhtml', index: 1),
      progression: 0.5,
    );
    final at = DateTime.utc(2024, 1, 2, 3, 4, 5);
    schema.rawDatabase
      ..execute(
        'INSERT INTO books (id, title, author, language, format, file_path, '
        'content_hash, added_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        ['b1', 'Moby-Dick', null, 'en', 'epub', '/b1.epub', 'h1', 1],
      )
      ..execute(
        'INSERT INTO lookup_events (id, at, query_text, mode, sentence, '
        'locator, book_id, chapter_href, chapter_index, provider, '
        'transcription, senses) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'e1',
          at.microsecondsSinceEpoch,
          'bank',
          'enRu',
          'The river bank.',
          jsonEncode(locator.toJson()),
          'b1',
          'c1.xhtml',
          1,
          'stardict',
          null,
          jsonEncode([
            {'text': 'берег', 'pos': 'n', 'examples': <String>[]},
          ]),
        ],
      )
      ..execute(
        'INSERT INTO phrase_lookups (id, phrase, translation, provider, at, '
        'locator, book_id, sentence, review) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'p1',
          'gave up',
          'сдался',
          'deepl',
          at.microsecondsSinceEpoch,
          jsonEncode(locator.toJson()),
          'b1',
          'He gave up.',
          1,
        ],
      );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.currentSchemaVersion);

    // Old rows are intact; the new fields are null.
    final journal = db.lookupJournal;
    final old = await journal.get(const LookupEventId('e1'));
    expect(old?.query.text, 'bank');
    expect(old?.query.sentence, 'The river bank.');
    expect(old?.result.senses.single.text, 'берег');
    expect(old?.at, at);
    expect(old?.contextGloss, isNull);
    final oldPhrase = (await db.phraseJournal.byBook(book)).single;
    expect(oldPhrase.text, 'gave up');
    expect(oldPhrase.translation, 'сдался');
    expect(oldPhrase.review, isTrue);
    expect(oldPhrase.note, isNull);

    // A gloss is added to the old event; a new event and phrase keep theirs.
    final gloss = ContextGloss(
      translation: 'берег',
      note: 'у реки',
      senseIndex: 0,
      provider: const ProviderId('service.ollama'),
      mode: LookupMode.enRu,
      at: at,
    );
    expect(
      await journal.setContextGloss(const LookupEventId('e1'), gloss),
      isTrue,
    );
    expect((await journal.get(const LookupEventId('e1')))?.contextGloss, gloss);
    await db.phraseJournal.record(
      PhraseLookup(
        id: const PhraseLookupId('p2'),
        text: 'give up',
        translation: 'сдаваться',
        provider: const ProviderId('deepl'),
        at: at,
        locator: locator,
        note: 'фразовый глагол',
      ),
    );
    final notes = {
      for (final p in await db.phraseJournal.byBook(book)) p.id.value: p.note,
    };
    expect(notes, {'p1': null, 'p2': 'фразовый глагол'});
  });
}
