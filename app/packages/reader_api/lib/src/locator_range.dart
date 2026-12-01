import 'package:core/domain_books.dart';
import 'package:meta/meta.dart';

/// A piece of the book between two places, both ends included (T-146).
///
/// A missing [from] means "from the start of the book", a missing [to] "to
/// the end of the book"; with neither the range is the whole book. The
/// engine compares places by chapter and position in the chapter; the quote
/// and the engine hint of a [Locator] are only used to find the place.
@immutable
final class LocatorRange {
  /// Creates a range; both ends are optional.
  const new({this.from, this.to});

  /// Where the range starts; `null` — at the start of the book.
  final Locator? from;

  /// Where the range ends; `null` — at the end of the book.
  final Locator? to;

  /// Whether the range has no ends, so it covers the whole book.
  bool get isUnbounded => from == null && to == null;

  @override
  bool operator ==(Object other) =>
      other is LocatorRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(LocatorRange, from, to);

  @override
  String toString() => 'LocatorRange($from..$to)';
}
