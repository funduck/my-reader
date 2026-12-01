/// Where a term came from the first time (B-029, decision 11).
enum TermOrigin {
  /// The user translated the word or phrase.
  lookup,

  /// The word or phrase came from a cheat sheet the user read, or was marked
  /// there ("Know", "Repeat") before any translation.
  cheatSheet;

  /// Parses [name]; returns [fallback] for null or unknown.
  static TermOrigin fromJson(
    Object? name, {
    TermOrigin fallback = TermOrigin.lookup,
  }) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return fallback;
  }

  /// JSON form: the enum name.
  String toJson() => name;
}
