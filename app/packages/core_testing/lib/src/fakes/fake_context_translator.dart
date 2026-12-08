import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';

/// One call of [FakeContextTranslator.translate].
class ContextCall {
  /// Creates a record of a call.
  const new({
    required this.word,
    required this.sentence,
    required this.mode,
    this.lemma,
    this.senses = const [],
    this.context,
  });

  /// The word as passed.
  final String word;

  /// The sentence as passed.
  final String sentence;

  /// The mode as passed.
  final LookupMode mode;

  /// The lemma as passed.
  final String? lemma;

  /// The senses as passed.
  final List<String> senses;

  /// The passage around the sentence as passed (T-167).
  final String? context;
}

/// A [ContextTranslator] with a scripted answer, delay and failure.
///
/// By default every call returns [gloss]. When [failure] is set every call
/// throws it. Calls are recorded in [calls], including failed and cancelled
/// ones.
class FakeContextTranslator implements ContextTranslator {
  /// Creates a translator answering [gloss].
  new({ContextGloss? gloss, this.delay = Duration.zero, this.failure})
    : gloss =
          gloss ??
          ContextGloss(
            translation: 'берег',
            provider: const ProviderId('service.fake'),
            mode: LookupMode.enRu,
            at: DateTime.utc(2024),
          );

  /// Returned by every call without [failure]; tests may replace it.
  ContextGloss gloss;

  /// Time each call takes before answering or failing.
  Duration delay;

  /// If not null, every call throws this.
  LookupFailure? failure;

  final List<ContextCall> _calls = [];

  /// Calls received so far, in order.
  List<ContextCall> get calls => List.unmodifiable(_calls);

  @override
  Future<ContextGloss> translate({
    required String word,
    required String sentence,
    required LookupMode mode,
    String? lemma,
    String? context,
    List<String> senses = const [],
    CancelToken? cancel,
  }) async {
    _calls.add(
      ContextCall(
        word: word,
        sentence: sentence,
        mode: mode,
        lemma: lemma,
        senses: List.unmodifiable(senses),
        context: context,
      ),
    );
    cancel?.throwIfCancelled();
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    cancel?.throwIfCancelled();
    final failure = this.failure;
    if (failure != null) throw failure;
    return gloss;
  }
}
