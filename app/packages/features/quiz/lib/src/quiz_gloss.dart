import 'package:meta/meta.dart';

/// The translation of a quiz card, as it is known now (T-143).
///
/// A row of the cheat sheet may come with a translation; when it does not, the
/// quiz asks the dictionaries when the user taps "Show translation".
sealed class QuizGloss {
  const new();
}

/// The dictionaries are being asked.
final class GlossLoading extends QuizGloss {
  /// Creates the "loading" state.
  const new();
}

/// The translation is known: from the row or from a dictionary.
@immutable
final class GlossFound extends QuizGloss {
  /// Creates the state with the translation [text].
  const new(this.text);

  /// The translation to show.
  final String text;

  @override
  bool operator ==(Object other) => other is GlossFound && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

/// No dictionary has the word: the card says "No translation".
@immutable
final class GlossMissing extends QuizGloss {
  /// Creates the "not found" state.
  const new();

  @override
  bool operator ==(Object other) => other is GlossMissing;

  @override
  int get hashCode => (GlossMissing).hashCode;
}
