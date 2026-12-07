import 'dart:async';

import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final Logger _log = Logger('SecretField');

/// What the screen shows of [key]: dots and at most the last four characters.
///
/// A key of four characters or fewer is hidden entirely.
String maskedKey(String key) {
  const dots = '••••';
  return key.length > 4 ? '$dots${key.substring(key.length - 4)}' : dots;
}

/// Texts of a [SecretField].
class SecretFieldTexts {
  /// Creates the texts.
  const new({
    required this.label,
    required this.readFailed,
    required this.saved,
    required this.none,
    required this.enter,
    required this.saveFailed,
    required this.removeFailed,
  });

  /// Label of the input.
  final String label;

  /// Shown when the store cannot be read.
  final String readFailed;

  /// Status of a saved secret from its masked form.
  final String Function(String masked) saved;

  /// Status when nothing is saved.
  final String none;

  /// Error for an empty input.
  final String enter;

  /// Error of a failed save from the text of the failure.
  final String Function(String error) saveFailed;

  /// Error of a failed removal from the text of the failure.
  final String Function(String error) removeFailed;
}

/// One secret in the settings: hidden input, "Save", "Remove" and a status
/// with the last four characters.
///
/// The value lives only in the `SecretStore` under [secretKey]; it is never
/// logged and never put in the profile. Widget keys are `<keyPrefix>`,
/// `<keyPrefix>-saved`, `<keyPrefix>-none`, `<actionPrefix>-save` and
/// `<actionPrefix>-remove`.
class SecretField extends ConsumerStatefulWidget {
  /// Creates the field.
  const new({
    required this.secretKey,
    required this.provider,
    required this.keyPrefix,
    required this.texts,
    this.actionPrefix,
    super.key,
  });

  /// Key in the `SecretStore`.
  final String secretKey;

  /// The saved value; invalidated after every write.
  final FutureProvider<String?> provider;

  /// Prefix of the keys of the input and of the status.
  final String keyPrefix;

  /// Prefix of the keys of the buttons; [keyPrefix] if null.
  final String? actionPrefix;

  /// Texts of the field.
  final SecretFieldTexts texts;

  @override
  ConsumerState<SecretField> createState() => _SecretFieldState();
}

class _SecretFieldState extends ConsumerState<SecretField> {
  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = widget.texts.enter);
      return;
    }
    await _write(value, failure: widget.texts.saveFailed);
  }

  Future<void> _remove() => _write(null, failure: widget.texts.removeFailed);

  /// Saves [value] (removes the saved one for null); [failure] makes the
  /// message of an error from its text.
  Future<void> _write(
    String? value, {
    required String Function(String error) failure,
  }) async {
    final store = ref.read(secretStoreProvider);
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await store.write(widget.secretKey, value);
      _controller.clear();
      ref.invalidate(widget.provider);
    } on Exception catch (e, s) {
      // Only the failure is logged, never the value.
      _log.warning('Cannot write the secret ${widget.secretKey}', e, s);
      if (mounted) setState(() => _error = failure('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final prefix = widget.keyPrefix;
    final actionPrefix = widget.actionPrefix ?? prefix;
    final texts = widget.texts;
    final saved = ref.watch(widget.provider);
    final savedValue = saved.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (saved.hasError)
          Text(
            texts.readFailed,
            style: TextStyle(color: theme.colorScheme.error),
          )
        else if (savedValue != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: InfoLabel(
              child: Text(
                texts.saved(maskedKey(savedValue)),
                key: Key('$prefix-saved'),
              ),
            ),
          )
        else if (saved.hasValue)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: InfoLabel(child: Text(texts.none, key: Key('$prefix-none'))),
          ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: Key(prefix),
                controller: _controller,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => unawaited(_save()),
                decoration: InputDecoration(
                  labelText: texts.label,
                  errorText: _error,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton(
                key: Key('$actionPrefix-save'),
                onPressed: _busy ? null : () => unawaited(_save()),
                child: Text(l10n.commonSave),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                key: Key('$actionPrefix-remove'),
                onPressed: _busy || savedValue == null
                    ? null
                    : () => unawaited(_remove()),
                child: Text(l10n.commonRemove),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
