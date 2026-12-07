import 'package:meta/meta.dart';

import '../../domain/lookup/context_gloss.dart';
import '../../domain/lookup/lookup_mode.dart';
import '../../ports/cancel_token.dart';
import '../../ports/clock.dart';
import '../../ports/context_translator.dart';
import '../../ports/lookup_provider.dart';
import 'phrase_failure_kind.dart';

/// What `ExplainInContext.call` returns.
sealed class ContextOutcome {
  const new();
}

/// The word was explained.
@immutable
final class ContextExplained extends ContextOutcome {
  /// Creates the outcome.
  const new(this.gloss);

  /// The meaning in the sentence.
  final ContextGloss gloss;

  @override
  bool operator ==(Object other) =>
      other is ContextExplained && other.gloss == gloss;

  @override
  int get hashCode => gloss.hashCode;
}

/// The word could not be explained.
@immutable
final class ContextFailed extends ContextOutcome {
  /// Creates the outcome.
  const new({required this.kind, this.message});

  /// What went wrong.
  final PhraseFailureKind kind;

  /// Message of the translator, for logs; never for the user.
  final String? message;

  @override
  bool operator ==(Object other) =>
      other is ContextFailed && other.kind == kind && other.message == message;

  @override
  int get hashCode => Object.hash(kind, message);
}

/// The scenario "what does this word mean here" (B-025).
///
/// Asks the [ContextTranslator]; failures are values ([ContextFailed]), only
/// `CancelledException` is thrown. It writes nothing: the journal entry is
/// T-162's job. An empty word or sentence is `ContextFailed(other)` without a
/// request. The gloss's `at` is replaced with the scenario's clock, so
/// translators need no clock of their own.
class ExplainInContext {
  /// Creates the scenario over the context translator.
  new({required this._translator, required this._clock});

  final ContextTranslator _translator;
  final Clock _clock;

  /// Explains [word] (trimmed) in [sentence] (trimmed).
  ///
  /// [senses] are the dictionary senses on screen as plain text, [lemma] the
  /// base form, if known.
  Future<ContextOutcome> call({
    required String word,
    required String sentence,
    required LookupMode mode,
    String? lemma,
    List<String> senses = const [],
    CancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    final text = word.trim();
    final context = sentence.trim();
    if (text.isEmpty || context.isEmpty) {
      return const ContextFailed(kind: PhraseFailureKind.other);
    }
    try {
      final gloss = await _translator.translate(
        word: text,
        lemma: lemma,
        sentence: context,
        senses: senses,
        mode: mode,
        cancel: cancel,
      );
      cancel?.throwIfCancelled();
      if (gloss.translation.trim().isEmpty) {
        return const ContextFailed(kind: PhraseFailureKind.notFound);
      }
      return ContextExplained(gloss.copyWith(at: _clock.now()));
    } on LookupNotFound catch (e) {
      return ContextFailed(
        kind: PhraseFailureKind.notFound,
        message: e.message,
      );
    } on ProviderUnavailable catch (e) {
      return ContextFailed(
        kind: phraseFailureKindOf(e.message),
        message: e.message,
      );
    }
  }
}
