import 'dart:math' as math;

/// Smallest contrast ratio that is not warned about (WCAG AA, body text).
const double minContrast = 4.5;

/// Ready text/background pairs of the day mode, as `(text, background)`.
const List<(int, int)> dayPresets = [
  (0xFF212121, 0xFFFFFFFF),
  (0xFF212121, 0xFFFFFBF5),
  (0xFF3B2F2F, 0xFFF4ECD8),
  (0xFF212121, 0xFFE8E8E8),
  (0xFF212121, 0xFFE6F0E6),
  (0xFF212121, 0xFFE4ECF4),
];

/// Ready text/background pairs of the night mode, as `(text, background)`.
const List<(int, int)> nightPresets = [
  (0xFFE0E0E0, 0xFF000000),
  (0xFFE0E0E0, 0xFF121212),
  (0xFFE0E0E0, 0xFF1E1E1E),
  (0xFFC8B89A, 0xFF2B2419),
  (0xFFE0E0E0, 0xFF14181F),
  (0xFFE0E0E0, 0xFF16201A),
];

/// Relative luminance of an ARGB colour by WCAG 2.x; alpha is ignored.
double relativeLuminance(int argb) {
  double channel(int shift) {
    final c = ((argb >> shift) & 0xFF) / 255;
    return c <= 0.03928
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4) as double;
  }

  return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0);
}

/// WCAG contrast ratio of two colours, from 1 to 21.
double contrastRatio(int a, int b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Parses `RRGGBB` (a leading `#` is allowed) to an opaque ARGB colour, or
/// returns `null` if [text] is not exactly six hex digits.
int? parseHexColor(String text) {
  final match = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(text.trim());
  if (match == null) return null;
  return 0xFF000000 | int.parse(match.group(1)!, radix: 16);
}

/// The colour as six upper-case hex digits.
String formatHexColor(int argb) =>
    (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
