import 'package:meta/meta.dart';

import 'context_gloss.dart';
import 'ids.dart';
import 'lookup_query.dart';
import 'lookup_result.dart';

/// Journal entry: one fact of a lookup. The source of truth for history.
@immutable
final class LookupEvent {
  /// Creates an event.
  const new({
    required this.id,
    required this.query,
    required this.result,
    required this.at,
    this.contextGloss,
  });

  /// Event id.
  final LookupEventId id;

  /// What was asked.
  final LookupQuery query;

  /// What was answered.
  final LookupResult result;

  /// When the lookup happened.
  final DateTime at;

  /// The meaning of the word in its sentence (B-025), if it was asked for and
  /// answered; it can arrive after the event was recorded (`setContextGloss`).
  final ContextGloss? contextGloss;

  /// Copy with [contextGloss] replaced.
  LookupEvent copyWith({ContextGloss? contextGloss}) => LookupEvent(
    id: id,
    query: query,
    result: result,
    at: at,
    contextGloss: contextGloss ?? this.contextGloss,
  );

  @override
  bool operator ==(Object other) =>
      other is LookupEvent &&
      other.id == id &&
      other.query == query &&
      other.result == result &&
      other.at == at &&
      other.contextGloss == contextGloss;

  @override
  int get hashCode => Object.hash(id, query, result, at, contextGloss);
}
