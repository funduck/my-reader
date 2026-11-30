import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

const book = BookId('b1');

/// When the cheat sheet of the fixture was shown.
final DateTime shown = DateTime.utc(2024, 1, 1, 12);

/// A moment [minutes] after [shown].
DateTime after(int minutes) => shown.add(Duration(minutes: minutes));

class _Analyzer implements TextAnalyzer {
  @override
  List<SentenceSpan> sentences(String text) => [SentenceSpan(0, text.length)];

  @override
  List<TextToken> tokens(String text) => [
    for (final m in RegExp('[A-Za-z0-9]+').allMatches(text))
      TextToken(m[0]!, m.start, m.end),
  ];

  @override
  String lemma(String word) => word.toLowerCase();
}

class _NoLevels implements LevelDictionary {
  @override
  WordLevel levelOf(String lemma, {String? pos}) =>
      const WordLevel(CefrLevel.unknown);
}

/// The ports a quiz reads and writes, as in-memory fakes.
class QuizPorts {
  new _();

  /// Creates the fixture; with [withSnapshot] the cheat sheet of [book] was
  /// shown at [shown].
  static Future<QuizPorts> create({bool withSnapshot = true}) async {
    final ports = QuizPorts._();
    if (withSnapshot) {
      await ports.log.save(
        CheatSheetSnapshot(book: book, shownAt: shown, lemmas: const ['spice']),
      );
    }
    return ports;
  }

  final FakeCheatSheetLog log = FakeCheatSheetLog();

  /// What the screen gets as the log, when a test replaces it (default [log]).
  CheatSheetLog? logPort;

  final FakeLookupJournal events = FakeLookupJournal();
  final FakePhraseJournal phrases = FakePhraseJournal();
  final FakeTermRepository terms = FakeTermRepository();
  final FakeClock clock = FakeClock(DateTime.utc(2024, 1, 2));

  /// Overrides for a `ProviderScope` or `ProviderContainer`.
  List<Override> get overrides => [
    cheatSheetLogProvider.overrideWithValue(logPort ?? log),
    lookupJournalProvider.overrideWithValue(events),
    phraseJournalProvider.overrideWithValue(phrases),
    termRepositoryProvider.overrideWithValue(terms),
    textAnalyzerProvider.overrideWithValue(_Analyzer()),
    levelDictionaryProvider.overrideWithValue(_NoLevels()),
    idGeneratorProvider.overrideWithValue(SeqIdGenerator(prefix: 'new')),
    clockProvider.overrideWithValue(clock),
  ];

  /// Records a lookup of the word [text] [minutes] after the cheat sheet.
  Future<void> lookup(String text, int minutes, {String? translation}) =>
      events.record(
        LookupEvent(
          id: LookupEventId('e-$text-$minutes'),
          query: LookupQuery(
            text: text,
            mode: LookupMode.enRu,
            sentence: 'A sentence with $text.',
            locator: const Locator(
              book: book,
              chapter: ChapterRef(href: 'c1.xhtml', index: 1),
              progression: 0.3,
            ),
          ),
          result: LookupResult(
            provider: const ProviderId('p'),
            senses: [Sense(text: translation ?? 'tr-$text')],
          ),
          at: after(minutes),
        ),
      );

  /// Records a translated phrase [minutes] after the cheat sheet.
  Future<void> phrase(String id, String text, int minutes) => phrases.record(
    PhraseLookup(
      id: PhraseLookupId(id),
      text: text,
      translation: 'tr-$text',
      provider: const ProviderId('deepl'),
      at: after(minutes),
      locator: const Locator(
        book: book,
        chapter: ChapterRef(href: 'c1.xhtml', index: 1),
        progression: 0.4,
      ),
      sentence: 'A sentence with $text.',
    ),
  );
}
