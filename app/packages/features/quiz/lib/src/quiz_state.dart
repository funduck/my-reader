import 'package:core/domain_lookup.dart';
import 'package:meta/meta.dart';

/// A change of the "to review" flag the user made, to be written on "Save".
typedef QuizChange = ({QuizItem item, bool review});

/// Where the quiz is: on a card, or at the result.
enum QuizStage {
  /// Nothing was translated after the cheat sheet: there is nothing to ask.
  empty,

  /// A card is shown.
  card,

  /// Every card was answered: the result with the list of all items.
  summary,
}

/// The state of one quiz: the items, the current card, the answers and the
/// "to review" flags (T-140, B-012).
///
/// A value type: every step returns a new state, so the logic runs without
/// widgets. The flags start as the items have them (`QuizItem.review`); answer
/// "Don't remember" switches the flag of the card on unless the user set it by
/// hand on that card.
@immutable
final class QuizState {
  /// Creates a state from the parts; use [QuizState.start] to begin a quiz.
  const new({
    required this.items,
    required this.review,
    this.index = 0,
    this.revealed = false,
    this.remembered = const {},
    this.touched = const {},
    this.saving = false,
    this.saveFailed = false,
  });

  /// A quiz about [items], at the first card, with their current flags.
  factory start(List<QuizItem> items) => QuizState(
    items: List.unmodifiable(items),
    review: List.unmodifiable([for (final item in items) item.review]),
  );

  /// The questions, in the order they were translated.
  final List<QuizItem> items;

  /// The flag "to review" per item, as it would be written.
  final List<bool> review;

  /// The current card; equals `items.length` at the result.
  final int index;

  /// Whether the translation of the current card is shown.
  final bool revealed;

  /// The answers by item index: `true` for "Remember".
  final Map<int, bool> remembered;

  /// Items whose flag the user set by hand; an answer does not touch it.
  final Set<int> touched;

  /// Whether "Save" is writing.
  final bool saving;

  /// Whether the last "Save" failed.
  final bool saveFailed;

  /// Where the quiz is.
  QuizStage get stage {
    if (items.isEmpty) return QuizStage.empty;
    return index < items.length ? QuizStage.card : QuizStage.summary;
  }

  /// The card on the screen; null when there is none.
  QuizItem? get current => index < items.length ? items[index] : null;

  /// How many items were answered "Remember".
  int get rememberedCount => remembered.values.where((v) => v).length;

  /// How many items were answered "Don't remember".
  int get forgottenCount => remembered.values.where((v) => !v).length;

  /// The flags that differ from the ones the items had at the start.
  List<QuizChange> get changes => [
    for (var i = 0; i < items.length; i++)
      if (review[i] != items[i].review) (item: items[i], review: review[i]),
  ];

  /// Shows the translation of the current card.
  QuizState reveal() => copyWith(revealed: true);

  /// Answers the current card and goes to the next one.
  ///
  /// "Don't remember" puts the card on the review list, unless the user
  /// already set the flag of this card by hand.
  QuizState answer({required bool remembered}) {
    if (current == null) return this;
    final flags = [...review];
    if (!remembered && !touched.contains(index)) flags[index] = true;
    return copyWith(
      review: flags,
      remembered: {...this.remembered, index: remembered},
      index: index + 1,
      revealed: false,
    );
  }

  /// Sets the flag of the item [i] by hand.
  QuizState setReview(int i, {required bool review}) {
    if (i < 0 || i >= items.length) return this;
    final flags = [...this.review];
    flags[i] = review;
    return copyWith(review: flags, touched: {...touched, i});
  }

  /// Returns a copy with the given parts replaced.
  QuizState copyWith({
    List<bool>? review,
    int? index,
    bool? revealed,
    Map<int, bool>? remembered,
    Set<int>? touched,
    bool? saving,
    bool? saveFailed,
  }) => QuizState(
    items: items,
    review: review ?? this.review,
    index: index ?? this.index,
    revealed: revealed ?? this.revealed,
    remembered: remembered ?? this.remembered,
    touched: touched ?? this.touched,
    saving: saving ?? this.saving,
    saveFailed: saveFailed ?? this.saveFailed,
  );
}
