import 'package:meta/meta.dart';

import '../../../domain_books.dart';
import '../books/list_equality.dart';
import 'cheat_sheet.dart';

/// What the cheat sheet of a [book] showed the last time: the words of the
/// list, the rows, the piece of the book and the moment it was shown.
///
/// The words of the list are "seen in the cheat sheet" for the highlights in
/// the text. [lemmas] are `CheatSheetItem.text` of the shown rows, in the
/// order of the list; for an expression it is the whole expression.
///
/// [from], [to] and [items] let the screen show the saved list again without
/// building it anew (T-132). A snapshot saved before that has no [from] and
/// [to] (null) and no [items] (empty): it still gives [lemmas].
@immutable
final class CheatSheetSnapshot {
  /// Creates a snapshot. [shownAt] should be in UTC.
  new({
    required this.book,
    required this.shownAt,
    required Iterable<String> lemmas,
    this.from,
    this.to,
    Iterable<CheatSheetItem> items = const [],
    this.quizAt,
  }) : lemmas = List.unmodifiable(lemmas),
       items = List.unmodifiable(items);

  /// Restores a snapshot from [toJson] output; the keys added in T-132
  /// (`from`, `to`, `items`) and `quizAt` may be missing.
  factory fromJson(Map<String, Object?> json) {
    final from = json['from'];
    final to = json['to'];
    final items = json['items'];
    final quizAt = json['quizAt'];
    return CheatSheetSnapshot(
      book: BookId(json['book']! as String),
      shownAt: DateTime.fromMicrosecondsSinceEpoch(
        json['shownAt']! as int,
        isUtc: true,
      ),
      lemmas: (json['lemmas']! as List<Object?>).cast<String>(),
      from: from is Map<String, Object?> ? Locator.fromJson(from) : null,
      to: to is Map<String, Object?> ? Locator.fromJson(to) : null,
      items: items is List<Object?>
          ? [
              for (final item in items)
                CheatSheetItem.fromJson(item! as Map<String, Object?>),
            ]
          : const [],
      quizAt: quizAt is int
          ? DateTime.fromMicrosecondsSinceEpoch(quizAt, isUtc: true)
          : null,
    );
  }

  /// The book the cheat sheet was built for.
  final BookId book;

  /// When the list was shown.
  final DateTime shownAt;

  /// The words of the list, in the order shown; unmodifiable.
  final List<String> lemmas;

  /// Where the piece the list was built for starts (`CheatSheet.from`); null
  /// in a snapshot saved before T-132.
  final Locator? from;

  /// Where that piece ends (`CheatSheet.to`); null in a snapshot saved before
  /// T-132. A reader before this place can still be shown the saved list.
  final Locator? to;

  /// The rows of the list as shown, in the order shown, whole (level,
  /// frequency, example, translation); unmodifiable. Empty in a snapshot
  /// saved before T-132, and in the snapshot of an empty list.
  final List<CheatSheetItem> items;

  /// When the quiz after this cheat sheet was passed or dismissed (UTC); null
  /// while it was not, and in a snapshot saved before T-139.
  final DateTime? quizAt;

  /// Copy with [quizAt] replaced; the rest is the same.
  CheatSheetSnapshot copyWith({DateTime? quizAt}) => CheatSheetSnapshot(
    book: book,
    shownAt: shownAt,
    lemmas: lemmas,
    from: from,
    to: to,
    items: items,
    quizAt: quizAt ?? this.quizAt,
  );

  /// Serializes the snapshot; [shownAt] and [quizAt] are microseconds since
  /// the epoch (UTC). [from], [to], [quizAt] and an empty [items] are omitted.
  Map<String, Object?> toJson() => {
    'book': book.value,
    'shownAt': shownAt.microsecondsSinceEpoch,
    'lemmas': lemmas,
    if (from != null) 'from': from!.toJson(),
    if (to != null) 'to': to!.toJson(),
    if (items.isNotEmpty) 'items': [for (final item in items) item.toJson()],
    if (quizAt != null) 'quizAt': quizAt!.microsecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is CheatSheetSnapshot &&
      other.book == book &&
      other.shownAt == shownAt &&
      listEquals(other.lemmas, lemmas) &&
      other.from == from &&
      other.to == to &&
      listEquals(other.items, items) &&
      other.quizAt == quizAt;

  @override
  int get hashCode => Object.hash(
    book,
    shownAt,
    listHash(lemmas),
    from,
    to,
    listHash(items),
    quizAt,
  );

  @override
  String toString() => 'CheatSheetSnapshot($book, ${lemmas.length} words)';
}
