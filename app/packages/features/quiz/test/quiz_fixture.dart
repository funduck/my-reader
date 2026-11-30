import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

const book = BookId('b1');

/// When the cheat sheet of the fixture was shown.
final DateTime shown = DateTime.utc(2024, 1, 1, 12);

/// A row of the cheat sheet; the context is `A sentence with <text>.`.
CheatSheetItem row(String text, {String? translation}) => CheatSheetItem(
  text: text,
  kind: CheatSheetItemKind.word,
  translation: translation,
  example: 'A sentence with $text.',
);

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
  /// shown at [shown] with the rows [items].
  static Future<QuizPorts> create({
    bool withSnapshot = true,
    List<CheatSheetItem> items = const [],
  }) async {
    final ports = QuizPorts._();
    if (withSnapshot) {
      await ports.log.save(
        CheatSheetSnapshot(
          book: book,
          shownAt: shown,
          lemmas: [for (final item in items) item.text],
          items: items,
        ),
      );
    }
    return ports;
  }

  final FakeCheatSheetLog log = FakeCheatSheetLog();

  /// What the screen gets as the log, when a test replaces it (default [log]).
  CheatSheetLog? logPort;

  final FakeTermRepository terms = FakeTermRepository();
  final FakeProfileRepository profiles = FakeProfileRepository();
  final FakeClock clock = FakeClock(DateTime.utc(2024, 1, 2));

  /// The dictionary behind the chain: what a row without a translation gets.
  final FakeLookupProvider dictionary = FakeLookupProvider(
    id: const ProviderId('fake'),
  );

  /// Overrides for a `ProviderScope` or `ProviderContainer`.
  List<Override> get overrides => [
    cheatSheetLogProvider.overrideWithValue(logPort ?? log),
    termRepositoryProvider.overrideWithValue(terms),
    profileRepositoryProvider.overrideWithValue(profiles),
    lookupProvidersProvider.overrideWithValue([dictionary]),
    textAnalyzerProvider.overrideWithValue(_Analyzer()),
    levelDictionaryProvider.overrideWithValue(_NoLevels()),
    idGeneratorProvider.overrideWithValue(SeqIdGenerator(prefix: 'new')),
    clockProvider.overrideWithValue(clock),
  ];

  /// Makes the dictionary answer [text] with [translation].
  void teach(String text, String translation) {
    dictionary.answers[text.toLowerCase()] = LookupResult(
      provider: const ProviderId('fake'),
      senses: [Sense(text: translation)],
    );
  }
}
