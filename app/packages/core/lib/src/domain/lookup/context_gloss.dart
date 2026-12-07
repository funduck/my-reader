import 'package:meta/meta.dart';

import 'ids.dart';
import 'lookup_mode.dart';

/// The meaning of a word in the sentence it stands in (B-025).
///
/// Comes from a context translator (an LLM on the service). It does not
/// replace the dictionary entry: the sheet shows it above the senses.
@immutable
final class ContextGloss {
  /// Creates a gloss. [at] should be in UTC.
  const new({
    required this.translation,
    required this.provider,
    required this.mode,
    required this.at,
    this.note,
    this.senseIndex,
  });

  /// Restores a gloss from [toJson] output.
  factory fromJson(Map<String, Object?> json) => ContextGloss(
    translation: json['translation']! as String,
    provider: ProviderId(json['provider']! as String),
    mode: LookupMode.fromJson(json['mode']),
    at: DateTime.fromMicrosecondsSinceEpoch(json['at']! as int, isUtc: true),
    note: json['note'] as String?,
    senseIndex: json['senseIndex'] as int?,
  );

  /// The meaning in this sentence: 1-5 words, Russian in `en-ru`, a short
  /// English definition in `en-en`.
  final String translation;

  /// Short explanation in the same language, or `null`.
  final String? note;

  /// Index (from 0) of the dictionary sense that fits, among the senses sent
  /// with the request; `null` when none fits.
  final int? senseIndex;

  /// Provider that answered (`service.ollama`, ...).
  final ProviderId provider;

  /// Mode the question was asked in.
  final LookupMode mode;

  /// When the answer arrived.
  final DateTime at;

  /// Copy with [at] replaced.
  ContextGloss copyWith({DateTime? at}) => ContextGloss(
    translation: translation,
    provider: provider,
    mode: mode,
    at: at ?? this.at,
    note: note,
    senseIndex: senseIndex,
  );

  /// Serializes the gloss; [at] is microseconds since the epoch (UTC), [note]
  /// and [senseIndex] are written only when set.
  Map<String, Object?> toJson() => {
    'translation': translation,
    'provider': provider.value,
    'mode': mode.toJson(),
    'at': at.microsecondsSinceEpoch,
    if (note != null) 'note': note,
    if (senseIndex != null) 'senseIndex': senseIndex,
  };

  @override
  bool operator ==(Object other) =>
      other is ContextGloss &&
      other.translation == translation &&
      other.note == note &&
      other.senseIndex == senseIndex &&
      other.provider == provider &&
      other.mode == mode &&
      other.at == at;

  @override
  int get hashCode =>
      Object.hash(translation, note, senseIndex, provider, mode, at);

  @override
  String toString() => 'ContextGloss($translation)';
}
