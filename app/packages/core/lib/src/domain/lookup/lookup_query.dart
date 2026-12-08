import 'package:meta/meta.dart';

import '../../../domain_books.dart';
import 'lookup_mode.dart';

/// What the user asked for.
@immutable
final class LookupQuery {
  /// Creates a query.
  const new({
    required this.text,
    required this.mode,
    this.sentence,
    this.locator,
    this.context,
  });

  /// Selected word or phrase.
  final String text;

  /// Lookup direction.
  final LookupMode mode;

  /// Context sentence, if known.
  final String? sentence;

  /// Place in the book, if the query came from reading.
  final Locator? locator;

  /// The passage around [sentence] (T-167): whole sentences before and after
  /// it, possibly from neighbouring paragraphs, joined by `\n`. Sent to
  /// online providers as context; never stored (the journal keeps
  /// [sentence]).
  final String? context;

  @override
  bool operator ==(Object other) =>
      other is LookupQuery &&
      other.text == text &&
      other.mode == mode &&
      other.sentence == sentence &&
      other.locator == locator &&
      other.context == context;

  @override
  int get hashCode => Object.hash(text, mode, sentence, locator, context);
}
