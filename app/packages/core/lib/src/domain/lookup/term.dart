import 'package:meta/meta.dart';

import 'cefr_level.dart';
import 'ids.dart';
import 'term_origin.dart';
import 'term_status.dart';

/// Aggregate of a word or phrase.
///
/// Mostly rebuildable from the journal (`lookupCount`, `eventIds`), but not
/// [origin]: it is stored and cannot be recovered from the journal.
@immutable
final class Term {
  /// Creates a term.
  const new({
    required this.id,
    required this.normalized,
    required this.language,
    required this.lookupCount,
    required this.eventIds,
    required this.origin,
    this.status = TermStatus.learning,
    this.level = CefrLevel.unknown,
    this.review = false,
  });

  /// Term id.
  final TermId id;

  /// Normalized form (lemma).
  final String normalized;

  /// Language code, for example `en`.
  final String language;

  /// How many times the term was looked up.
  final int lookupCount;

  /// Journal entries that mention the term, oldest first.
  final List<LookupEventId> eventIds;

  /// Where the term came from the first time (B-029, decision 11).
  ///
  /// `lookup` is final: it never goes back to `cheatSheet`.
  final TermOrigin origin;

  /// User's status for the term.
  final TermStatus status;

  /// CEFR level, [CefrLevel.unknown] if not known.
  final CefrLevel level;

  /// Whether the user put the term into the repetition (the quiz after the
  /// cheat sheet, T-139). The schedule of repetitions is a later feature.
  final bool review;

  /// Copy with some fields replaced.
  Term copyWith({
    int? lookupCount,
    List<LookupEventId>? eventIds,
    TermOrigin? origin,
    TermStatus? status,
    CefrLevel? level,
    bool? review,
  }) => Term(
    id: id,
    normalized: normalized,
    language: language,
    lookupCount: lookupCount ?? this.lookupCount,
    eventIds: eventIds ?? this.eventIds,
    origin: origin ?? this.origin,
    status: status ?? this.status,
    level: level ?? this.level,
    review: review ?? this.review,
  );

  @override
  bool operator ==(Object other) {
    if (other is! Term ||
        other.id != id ||
        other.normalized != normalized ||
        other.language != language ||
        other.lookupCount != lookupCount ||
        other.origin != origin ||
        other.status != status ||
        other.level != level ||
        other.review != review ||
        other.eventIds.length != eventIds.length) {
      return false;
    }
    for (var i = 0; i < eventIds.length; i++) {
      if (other.eventIds[i] != eventIds[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    normalized,
    language,
    lookupCount,
    origin,
    status,
    level,
    review,
    Object.hashAll(eventIds),
  );
}
