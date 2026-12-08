import 'package:core/application.dart';
import 'package:core/domain_lookup.dart';
import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:material_ui/material_ui.dart';

import 'simple_html.dart';

/// Most senses of the shown article that are sent with a request.
const int maxContextSenses = 30;

/// A question "what does this word mean in this sentence" (B-025).
///
/// Equal requests are one question: the provider of the answer is keyed by
/// it, so asking again in the same mode and for the same article repeats
/// nothing.
@immutable
final class ContextRequest {
  /// Creates a request.
  const new({
    required this.word,
    required this.sentence,
    required this.mode,
    this.lemma,
    this.senses = const [],
    this.context,
  });

  /// The word as selected.
  final String word;

  /// Base form of the word from the dictionary entry, or `null`.
  final String? lemma;

  /// The sentence the word stands in.
  final String sentence;

  /// The passage around [sentence] (T-167), or `null`; sent with the
  /// question, not stored.
  final String? context;

  /// Mode the sheet shows; the answer comes in its language.
  final LookupMode mode;

  /// Senses of the shown article as plain text, at most [maxContextSenses].
  /// `ContextGloss.senseIndex` points into this list.
  final List<String> senses;

  @override
  bool operator ==(Object other) =>
      other is ContextRequest &&
      other.word == word &&
      other.lemma == lemma &&
      other.sentence == sentence &&
      other.context == context &&
      other.mode == mode &&
      listEquals(other.senses, senses);

  @override
  int get hashCode =>
      Object.hash(word, lemma, sentence, context, mode, Object.hashAll(senses));
}

/// Plain text of a sense: HTML tags are removed through [SimpleHtml]'s parser.
String plainSenseText(String text) {
  if (!looksLikeHtml(text)) return text.trim();
  return TextSpan(children: parseSimpleHtml(text)).toPlainText().trim();
}

/// The request for the word of [query] that [outcome] explains, or `null`
/// when the question makes no sense: no sentence, an empty word.
///
/// [query] is the query of the mode the sheet shows. The senses are those of
/// the article on screen, so the request changes with the article.
ContextRequest? contextRequestFor({
  required LookupQuery query,
  required LookupAnswered outcome,
}) {
  final sentence = query.sentence?.trim() ?? '';
  final word = query.text.trim();
  if (sentence.isEmpty || word.isEmpty) return null;
  final headword = outcome.result.headword?.trim();
  final context = query.context?.trim();
  return ContextRequest(
    word: word,
    lemma: headword == null || headword.isEmpty ? null : headword,
    sentence: sentence,
    context: context == null || context.isEmpty ? null : context,
    mode: query.mode,
    senses: [
      for (final sense in outcome.result.senses.take(maxContextSenses))
        plainSenseText(sense.text),
    ],
  );
}

/// The sense of the article to highlight for [gloss]: its index when it
/// points into [senseCount] senses, else `null`.
int? highlightedSense(ContextGloss? gloss, int senseCount) {
  final index = gloss?.senseIndex;
  if (index == null || index < 0 || index >= senseCount) return null;
  return index;
}

/// Writes [outcome] to the history once it was on screen long enough, with
/// the context answer [currentGloss] gives (T-161, T-162).
///
/// The answer can come before or after this call:
/// - before: when the event is already in the journal the answer is added to
///   it (`ExplainInContext.record`), else it goes with the event;
/// - during the write: it is checked again afterwards and stored;
/// - after: the sheet stores it itself when it arrives.
///
/// [explain] is asked for only when there is an answer, so a sheet that never
/// asked needs no context translator.
Future<void> recordLookupWithGloss({
  required LookupSelection selection,
  required LookupOutcome outcome,
  required ContextGloss? Function() currentGloss,
  required ExplainInContext Function() explain,
}) async {
  final gloss = currentGloss();
  if (gloss == null) {
    await selection.record(outcome);
  } else {
    final stored = await explain().record(outcome.event.id, gloss);
    await selection.record(outcome, contextGloss: stored ? null : gloss);
  }
  final later = currentGloss();
  if (later != null && later != gloss) {
    await explain().record(outcome.event.id, later);
  }
}
