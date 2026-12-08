import '../domain/lookup/context_gloss.dart';
import '../domain/lookup/lookup_mode.dart';
import 'cancel_token.dart';

/// Tells what a word means in the sentence it stands in (B-025).
///
/// Implemented by an adapter over the service (`POST /api/v1/word`). Failures
/// are the same as for a `LookupProvider`: `ProviderUnavailable` with a code at
/// the start of the message (`network`, `timeout`, `bad_token`,
/// `service_disabled`, `rate_limit`, `server_error`, ...), or `LookupNotFound`.
/// A cancelled call throws `CancelledException`.
abstract interface class ContextTranslator {
  /// Asks for the meaning of [word] in [sentence].
  ///
  /// [lemma] is the base form, if known. [senses] are the dictionary senses
  /// of the entry on screen as plain text; the answer's `senseIndex` points
  /// into them. [mode] is `enRu` or `enEn`. [context] is the passage around
  /// [sentence] (whole sentences, possibly neighbouring paragraphs, T-167),
  /// if known; [sentence] still tells which occurrence of [word] is meant.
  Future<ContextGloss> translate({
    required String word,
    required String sentence,
    required LookupMode mode,
    String? lemma,
    String? context,
    List<String> senses = const [],
    CancelToken? cancel,
  });
}
