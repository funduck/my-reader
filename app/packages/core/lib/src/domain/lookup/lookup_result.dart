import 'package:meta/meta.dart';

import 'ids.dart';

/// One meaning: a translation or a definition.
@immutable
final class Sense {
  /// Creates a sense.
  const new({
    required this.text,
    this.partOfSpeech,
    this.examples = const [],
    this.note,
  });

  /// Translation or definition text.
  final String text;

  /// Short explanation from the provider (an idiom, a phrasal verb), if any.
  /// Not stored in the journal.
  final String? note;

  /// Part of speech, if the provider gives it.
  final String? partOfSpeech;

  /// Usage examples, possibly empty.
  final List<String> examples;

  @override
  bool operator ==(Object other) =>
      other is Sense &&
      other.text == text &&
      other.partOfSpeech == partOfSpeech &&
      other.note == note &&
      _listEquals(other.examples, examples);

  @override
  int get hashCode =>
      Object.hash(text, partOfSpeech, note, Object.hashAll(examples));
}

/// A provider's answer.
@immutable
final class LookupResult {
  /// Creates a result.
  const new({
    required this.provider,
    required this.senses,
    this.transcription,
    this.headword,
  });

  /// Provider that produced the answer.
  final ProviderId provider;

  /// Meanings in provider order.
  final List<Sense> senses;

  /// IPA transcription, if known.
  final String? transcription;

  /// Key of the entry that answered, when it is not the form from the text:
  /// `go` for the query `went` (B-036). `null` when the form itself was
  /// found. Not stored in the journal.
  final String? headword;

  @override
  bool operator ==(Object other) =>
      other is LookupResult &&
      other.provider == provider &&
      other.transcription == transcription &&
      other.headword == headword &&
      _listEquals(other.senses, senses);

  @override
  int get hashCode =>
      Object.hash(provider, transcription, headword, Object.hashAll(senses));
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
