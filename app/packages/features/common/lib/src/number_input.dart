/// The number a typed [text] stands for, for a field that holds [current]
/// and accepts [min]..[max].
///
/// A value out of range is moved to the nearest bound; text that is not a
/// number (empty, letters) gives [current] back.
int resolveNumberInput(
  String text, {
  required int current,
  required int min,
  required int max,
}) {
  final entered = int.tryParse(text.trim());
  if (entered == null) return current;
  return entered.clamp(min, max);
}

/// The number after a "−" or "+" press: the value of [text] (see
/// [resolveNumberInput]) moved by [delta] and kept in [min]..[max].
///
/// The field text is the base, so a typed but not yet saved number counts.
int stepNumberInput(
  String text,
  int delta, {
  required int current,
  required int min,
  required int max,
}) {
  final base = resolveNumberInput(text, current: current, min: min, max: max);
  return (base + delta).clamp(min, max);
}
