import 'package:meta/meta.dart';

import '../../domain/books/locator.dart';
import '../../domain/lookup/ids.dart';
import '../../domain/lookup/lookup_mode.dart';
import '../../domain/lookup/lookup_query.dart';
import '../../domain/lookup/phrase_lookup.dart';
import '../../ports/cancel_token.dart';
import '../../ports/clock.dart';
import '../../ports/id_generator.dart';
import '../../ports/lookup_provider.dart';
import '../../ports/phrase_journal.dart';
import '../../ports/text_analyzer.dart';
import 'phrase_failure_kind.dart';

/// What `TranslatePhrase.call` returns.
sealed class PhraseOutcome {
  const new();
}

/// The phrase was translated. Not in the journal until
/// `TranslatePhrase.record`.
@immutable
final class PhraseTranslated extends PhraseOutcome {
  /// Creates the outcome. [at] should be in UTC.
  const new({
    required this.id,
    required this.text,
    required this.translation,
    required this.provider,
    required this.at,
    this.sentence,
    this.locator,
    this.note,
  });

  /// Id the journal entry gets; the same on every `record` of this outcome.
  final PhraseLookupId id;

  /// The trimmed phrase.
  final String text;

  /// The translation.
  final String translation;

  /// Provider that translated.
  final ProviderId provider;

  /// When the translation arrived.
  final DateTime at;

  /// Context sentence, if known.
  final String? sentence;

  /// Place in the book; without it nothing is recorded.
  final Locator? locator;

  /// Short explanation of the phrase (an idiom, a phrasal verb) from the
  /// provider, or `null`. `record` writes it into the journal entry.
  final String? note;

  /// The journal entry, `null` without a [locator].
  PhraseLookup? get entry {
    final place = locator;
    if (place == null) return null;
    return PhraseLookup(
      id: id,
      text: text,
      translation: translation,
      provider: provider,
      at: at,
      locator: place,
      sentence: sentence,
      note: note,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PhraseTranslated &&
      other.id == id &&
      other.text == text &&
      other.translation == translation &&
      other.provider == provider &&
      other.at == at &&
      other.sentence == sentence &&
      other.locator == locator &&
      other.note == note;

  @override
  int get hashCode =>
      Object.hash(id, text, translation, provider, at, sentence, locator, note);
}

/// The phrase could not be translated. Nothing is recorded.
@immutable
final class PhraseFailed extends PhraseOutcome {
  /// Creates the outcome.
  const new({required this.kind, this.message});

  /// What went wrong.
  final PhraseFailureKind kind;

  /// Message of the provider, for logs; never for the user.
  final String? message;

  @override
  bool operator ==(Object other) =>
      other is PhraseFailed && other.kind == kind && other.message == message;

  @override
  int get hashCode => Object.hash(kind, message);
}

/// The scenario "user selected a phrase" (B-009).
///
/// Asks one phrase provider (DeepL) directly, not through `ProviderChain`: the
/// chain's 5 s limit is shorter than the provider's own timeout, which is what
/// this scenario relies on. A selection of more than one sentence (or over
/// [maxLength] characters) is `PhraseFailureKind.tooLong` before any request:
/// DeepL bills by characters. Two steps like `LookupSelection` (T-086): [call]
/// translates and writes nothing; [record] appends the result to the
/// [PhraseJournal] once the caller decides it was seen. Terms and the lookup
/// journal are not touched. Failures are values ([PhraseFailed]); only
/// `CancelledException` is thrown.
class TranslatePhrase {
  /// Creates the scenario over the phrase provider.
  new({
    required this._provider,
    required this._journal,
    required this._clock,
    required this._ids,
    required this._analyzer,
  });

  /// Longest phrase asked from the provider, in characters; the fallback for
  /// text without sentence marks.
  static const int maxLength = 500;

  final LookupProvider _provider;
  final PhraseJournal _journal;
  final Clock _clock;
  final IdGenerator _ids;
  final TextAnalyzer _analyzer;

  /// Translates [text] (trimmed) from English to Russian.
  ///
  /// [sentence] is sent as context and stored; [context] (the passage around
  /// [sentence], T-167) goes to the provider in `LookupQuery.context` and is
  /// not stored; [locator] says where in the book the phrase is.
  Future<PhraseOutcome> call({
    required String text,
    String? sentence,
    String? context,
    Locator? locator,
    CancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    final phrase = text.trim();
    if (phrase.length > maxLength || _analyzer.sentences(phrase).length > 1) {
      return const PhraseFailed(kind: PhraseFailureKind.tooLong);
    }
    final query = LookupQuery(
      text: phrase,
      mode: LookupMode.enRu,
      sentence: sentence,
      locator: locator,
      context: context,
    );
    try {
      final result = await _provider.lookup(query, cancel: cancel);
      cancel?.throwIfCancelled();
      final first = result.senses.isEmpty ? null : result.senses.first;
      final translation = first?.text.trim() ?? '';
      final note = first?.note?.trim();
      if (translation.isEmpty) {
        return const PhraseFailed(kind: PhraseFailureKind.notFound);
      }
      return PhraseTranslated(
        id: PhraseLookupId(_ids.newId()),
        text: phrase,
        translation: translation,
        provider: result.provider,
        at: _clock.now(),
        sentence: sentence,
        locator: locator,
        note: note == null || note.isEmpty ? null : note,
      );
    } on LookupNotFound catch (e) {
      return PhraseFailed(kind: PhraseFailureKind.notFound, message: e.message);
    } on ProviderUnavailable catch (e) {
      return PhraseFailed(
        kind: phraseFailureKindOf(e.message),
        message: e.message,
      );
    }
  }

  /// Writes [outcome] to the journal.
  ///
  /// Returns `false` when there was nothing to write: the outcome has no
  /// locator. Calling it again for the same outcome changes nothing, because
  /// the entry keeps its id.
  Future<bool> record(PhraseTranslated outcome) async {
    final entry = outcome.entry;
    if (entry == null) return false;
    await _journal.record(entry);
    return true;
  }
}
