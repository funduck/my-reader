import 'dart:async';

import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

import 'color_picker.dart';
import 'palette_colors.dart';

/// A round chip of [value]; a tap opens the colour wheel.
class ColorButton extends StatelessWidget {
  /// Creates the chip; [onPicked] gets a colour different from [value].
  const new({
    required this.title,
    required this.value,
    required this.onPicked,
    super.key,
  });

  /// Title of the colour wheel dialog and of the semantics label.
  final String title;

  /// Current opaque ARGB colour.
  final int value;

  /// Called with the colour the user chose.
  final ValueChanged<int> onPicked;

  Future<void> _pick(BuildContext context) async {
    final color = await showColorPicker(context, title: title, initial: value);
    if (color != null && color != value) onPicked(color);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: AppLocalizations.of(context)
          .settingsColorButtonSemantics(title, formatHexColor(value)),
      child: ExcludeSemantics(
        child: InkResponse(
          onTap: () => unawaited(_pick(context)),
          radius: 28,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color(value),
              border: Border.all(color: Colors.grey),
            ),
            child: Icon(
              Icons.colorize,
              size: 20,
              color: relativeLuminance(value) > 0.4
                  ? const Color(0xFF000000)
                  : const Color(0xFFFFFFFF),
            ),
          ),
        ),
      ),
    );
  }
}

/// A HEX text field that reports [onValid] for every six-digit input.
class HexField extends StatefulWidget {
  /// Creates the field showing [value].
  const new({
    required this.label,
    required this.value,
    required this.onValid,
    super.key,
  });

  /// Label of the field.
  final String label;

  /// Current opaque ARGB colour.
  final int value;

  /// Called with a parsed colour different from [value].
  final ValueChanged<int> onValid;

  @override
  State<HexField> createState() => _HexFieldState();
}

class _HexFieldState extends State<HexField> {
  late final TextEditingController _controller = TextEditingController(
    text: formatHexColor(widget.value),
  );
  String? _error;

  @override
  void didUpdateWidget(HexField old) {
    super.didUpdateWidget(old);
    // A preset or another change replaced the colour: show it.
    if (old.value != widget.value &&
        parseHexColor(_controller.text) != widget.value) {
      _controller.text = formatHexColor(widget.value);
      _error = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed(String text) {
    final color = parseHexColor(text);
    if (color == null) {
      setState(() => _error = AppLocalizations.of(context).settingsHexInvalid);
      return;
    }
    setState(() => _error = null);
    if (color != widget.value) widget.onValid(color);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      autocorrect: false,
      maxLength: 7,
      textInputAction: TextInputAction.done,
      onChanged: _changed,
      decoration: InputDecoration(
        labelText: widget.label,
        errorText: _error,
        counterText: '',
      ),
    );
  }
}
