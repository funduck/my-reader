import 'package:logging/logging.dart';

import '../../domain/lookup/cheat_sheet.dart';
import '../../domain/lookup/ids.dart';
import '../../domain/lookup/term.dart';
import '../../domain/lookup/term_origin.dart';
import '../../ports/id_generator.dart';
import '../../ports/level_dictionary.dart';
import '../../ports/repositories.dart';
import '../../ports/text_analyzer.dart';
import 'lookup_selection.dart';

/// The scenario "the user read a cheat sheet" for the terms (B-029, decision
/// 13): every row of the list (words and phrases) gets a term of its own, so
/// the app remembers the word came from the cheat sheet.
///
/// Works on the term key (`termKey`), like `LookupSelection.record`. A row
/// without a term gets one with `origin: cheatSheet`, no lookups, no events,
/// status `learning` and the level of the row (the `LevelDictionary` when the
/// row has none). Existing terms stay as they are, whatever their origin or
/// status.
class RecordCheatSheetTerms {
  /// Creates the scenario.
  new({
    required this._terms,
    required this._levels,
    required this._ids,
    required this._analyzer,
  });

  final TermRepository _terms;
  final LevelDictionary _levels;
  final IdGenerator _ids;
  final TextAnalyzer _analyzer;

  static final Logger _log = Logger('RecordCheatSheetTerms');

  /// Creates the missing terms of [items].
  ///
  /// A row that fails is logged as a warning and skipped; the rest go on.
  Future<void> call(Iterable<CheatSheetItem> items) async {
    for (final item in items) {
      try {
        final key = termKey(_analyzer, item.text);
        if (await _terms.find(key, lookupLanguage) != null) continue;
        await _terms.save(
          Term(
            id: TermId(_ids.newId()),
            normalized: key,
            language: lookupLanguage,
            lookupCount: 0,
            eventIds: const [],
            origin: TermOrigin.cheatSheet,
            level: item.level.isKnown ? item.level : _levels.levelOf(key).level,
          ),
        );
      } on Object catch (error, stack) {
        _log.warning('Cannot record the term of "${item.text}"', error, stack);
      }
    }
  }
}
