import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.g.dart';
import 'number_input.dart';

/// A number picked in [min]..[max]: an outlined "−" pill, the number (a
/// field without a frame, typing allowed), an outlined "+" pill — the look of
/// the A− / A+ font size control.
///
/// The rule in `DECISIONS.md`: every number of the app (the word limit, the
/// pages, the frequency threshold) is picked this way. The buttons move the
/// value by [step] and are off at the bounds. The field takes digits only and
/// saves on Enter or when it loses focus: a number out of range goes to the
/// nearest bound, anything else gives the old value back.
class NumberStepper extends StatefulWidget {
  /// Creates a stepper that shows [value].
  ///
  /// [onChanged] is called only with a new value in [min]..[max].
  const new({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.label,
    this.step = 1,
    this.decreaseTooltip,
    this.increaseTooltip,
    super.key,
  }) : assert(min <= max, 'min must not be above max'),
       assert(step > 0, 'step must be positive');

  /// The current value.
  final int value;

  /// The smallest value.
  final int min;

  /// The largest value.
  final int max;

  /// How much a button press changes the value.
  final int step;

  /// Called with the new value.
  final ValueChanged<int> onChanged;

  /// What the number is, for a screen reader ("Words", "Pages").
  final String label;

  /// Tooltip and screen reader name of the "−" button; null is "Decrease"
  /// in the language of the app.
  final String? decreaseTooltip;

  /// Tooltip and screen reader name of the "+" button; null is "Increase"
  /// in the language of the app.
  final String? increaseTooltip;

  @override
  State<NumberStepper> createState() => _NumberStepperState();
}

class _NumberStepperState extends State<NumberStepper> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.value}',
  );
  late final FocusNode _focus = FocusNode()..addListener(_onFocus);

  void _onFocus() {
    if (!_focus.hasFocus) _commit();
  }

  /// Shows [value] as the field text, cursor at the end.
  void _show(int value) {
    final text = '$value';
    if (_controller.text == text) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// The value last reported or given by the parent: Enter and the focus
  /// loss after it would otherwise report the same number twice.
  late int _reported = widget.value;

  void _save(int value) {
    _show(value);
    if (value == _reported) return;
    _reported = value;
    widget.onChanged(value);
  }

  void _commit() => _save(
    resolveNumberInput(
      _controller.text,
      current: widget.value,
      min: widget.min,
      max: widget.max,
    ),
  );

  void _step(int delta) => _save(
    stepNumberInput(
      _controller.text,
      delta,
      current: widget.value,
      min: widget.min,
      max: widget.max,
    ),
  );

  @override
  void didUpdateWidget(NumberStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reported = widget.value;
    if (oldWidget.value != widget.value && !_focus.hasFocus) {
      _show(widget.value);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final digits = '${widget.max}'.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          symbol: '−',
          tooltip:
              widget.decreaseTooltip ??
              AppLocalizations.of(context).commonDecrease,
          onPressed: widget.value > widget.min
              ? () => _step(-widget.step)
              : null,
        ),
        Semantics(
          label: widget.label,
          child: SizedBox(
            width: 24.0 + 10 * digits,
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(digits + 1),
              ],
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onSubmitted: (_) => _commit(),
            ),
          ),
        ),
        _StepButton(
          symbol: '+',
          tooltip:
              widget.increaseTooltip ??
              AppLocalizations.of(context).commonIncrease,
          onPressed: widget.value < widget.max
              ? () => _step(widget.step)
              : null,
        ),
      ],
    );
  }
}

/// A "−" or "+" pill, the same outlined button as A− / A+ of the font size.
class _StepButton extends StatelessWidget {
  const new({
    required this.symbol,
    required this.tooltip,
    required this.onPressed,
  });

  final String symbol;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: OutlinedButton(
      onPressed: onPressed,
      child: Text(symbol, semanticsLabel: tooltip),
    ),
  );
}
