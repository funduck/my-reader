import 'package:meta/meta.dart';

import '../../domain/lookup/context_gloss.dart';
import '../../domain/lookup/ids.dart';
import '../../domain/lookup/lookup_mode.dart';
import '../../ports/cancel_token.dart';
import '../../ports/clock.dart';
import '../../ports/context_translator.dart';
import '../../ports/lookup_provider.dart';
import '../../ports/repositories.dart';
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
/// `CancelledException` is thrown. [call] writes nothing; [record] adds the
/// answer to the journal event (T-162). An empty word or sentence is
/// `ContextFailed(other)` without a request. The gloss's `at` is replaced with
/// the scenario's clock, so translators need no clock of their own.
class ExplainInContext {
  /// Creates the scenario over the context translator.
  ///
  /// The journal is needed only for [record]; without it [record] returns
  /// `false`.
  new({required this._translator, required this._clock, this._journal});

  final ContextTranslator _translator;
  final Clock _clock;

  /// Where [record] writes; `null` means nowhere.
  final LookupJournal? _journal;

  /// Adds [gloss] to the journal event [eventId].
  ///
  /// Returns `false` when the event is not recorded yet (the answer came
  /// before the sheet's 2-second record): the caller then passes the gloss to
  /// `LookupSelection.record(contextGloss:)`. Calling it again replaces the
  /// stored gloss.
  Future<bool> record(LookupEventId eventId, ContextGloss gloss) async {
    final journal = _journal;
    if (journal == null) return false;
    return await journal.setContextGloss(eventId, gloss);
  }

  /// Explains [word] (trimmed) in [sentence] (trimmed).
  ///
  /// [senses] are the dictionary senses on screen as plain text, [lemma] the
  /// base form, if known. [context] is the passage around [sentence]
  /// (T-167); blank means none. It goes to the translator only and is not
  /// stored.
  Future<ContextOutcome> call({
    required String word,
    required String sentence,
    required LookupMode mode,
    String? lemma,
    String? context,
    List<String> senses = const [],
    CancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    final text = word.trim();
    final inSentence = sentence.trim();
    final passage = context?.trim();
    if (text.isEmpty || inSentence.isEmpty) {
      return const ContextFailed(kind: PhraseFailureKind.other);
    }
    try {
      final gloss = await _translator.translate(
        word: text,
        lemma: lemma,
        sentence: inSentence,
        context: passage == null || passage.isEmpty ? null : passage,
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
