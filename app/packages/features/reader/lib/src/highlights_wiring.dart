import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'difficult_words.dart';
import 'reader_highlights_controller.dart';
import 'word_highlights.dart';

/// Creates the highlights controller of the reader of [bookId] with its
/// sources of words (T-119) and of difficult words (T-117) wired to the ports
/// of [ref]; the ports are read when a source starts.
ReaderHighlightsController buildHighlightsController(
  WidgetRef ref, {
  required BookId bookId,
  required ProfileRepository profiles,
}) => ReaderHighlightsController(
  profiles: profiles,
  wordSource: (onChanged) => WordHighlightSource(
    book: bookId,
    cheatSheets: ref.read(cheatSheetLogProvider),
    journal: ref.read(lookupJournalProvider),
    terms: ref.read(termRepositoryProvider),
    analyzer: ref.read(textAnalyzerProvider),
    onChanged: onChanged,
  ),
  difficultTracker: (book, onChanged) => DifficultWordsTracker(
    bookId: bookId,
    book: book,
    useCase: () =>
        ChapterDifficultWords(generator: ref.read(cheatSheetGeneratorProvider)),
    terms: () => ref.read(termRepositoryProvider),
    onChanged: onChanged,
  ),
);
