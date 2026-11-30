import 'package:material_ui/material_ui.dart';

/// Slider that follows the finger and reports the value when released.
class PrefSlider extends StatefulWidget {
  /// Creates a slider of [min]..[max] showing [value]; [onSave] gets the value
  /// once, when the finger is lifted.
  const new({
    required this.min,
    required this.max,
    required this.divisions,
    required this.value,
    required this.onSave,
    super.key,
  });

  /// Smallest value.
  final double min;

  /// Largest value.
  final double max;

  /// Number of steps between [min] and [max].
  final int divisions;

  /// Saved value shown while the finger is up.
  final double value;

  /// Called with the chosen value on release.
  final ValueChanged<double> onSave;

  @override
  State<PrefSlider> createState() => _PrefSliderState();
}

class _PrefSliderState extends State<PrefSlider> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final value = (_dragging ?? widget.value).clamp(widget.min, widget.max);
    return Slider(
      min: widget.min,
      max: widget.max,
      divisions: widget.divisions,
      value: value,
      label: value.toStringAsFixed(2),
      onChanged: (v) => setState(() => _dragging = v),
      onChangeEnd: (v) {
        setState(() => _dragging = null);
        widget.onSave(v);
      },
    );
  }
}
