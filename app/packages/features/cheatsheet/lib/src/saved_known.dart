import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

/// The terms marked `known`, by `Term.normalized` (the `termKey` of a word).
///
/// The marks of the saved cheat sheet follow it, so a word marked in an
/// earlier visit, or in the lookup sheet, shows as marked, and a mark set here
/// shows as soon as the status is written.
final StreamProvider<Set<String>> knownTermKeysProvider =
    StreamProvider.autoDispose<Set<String>>(
      (ref) => ref
          .watch(termRepositoryProvider)
          .watchAll(status: TermStatus.known)
          .map((terms) => {for (final term in terms) term.normalized}),
      name: 'knownTermKeysProvider',
    );

final Logger _log = Logger('SavedKnown');

/// Whether [item] shows as marked among the [known] term keys.
bool isKnownMark(WidgetRef ref, Set<String> known, CheatSheetItem item) =>
    known.contains(termKey(ref.read(textAnalyzerProvider), item.text));

/// Writes the status the mark of [item] asks for: `known` for [marked],
/// `learning` for taking the mark off. The mark itself follows the status
/// (`knownTermKeysProvider`); a failed write is logged and leaves it as it is.
Future<void> setKnownMark(
  WidgetRef ref,
  CheatSheetItem item, {
  required bool marked,
}) async {
  final key = termKey(ref.read(textAnalyzerProvider), item.text);
  try {
    await ref.read(setTermStatusProvider)(
      key,
      marked ? TermStatus.known : TermStatus.learning,
    );
  } on Object catch (error, stack) {
    _log.warning('Marking "$key" failed', error, stack);
  }
}
