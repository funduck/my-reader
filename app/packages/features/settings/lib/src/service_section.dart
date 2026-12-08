import 'dart:async';

import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'secret_field.dart';

export 'secret_field.dart' show maskedKey;

final Logger _log = Logger('ServiceSection');

/// Address of the service used when none is configured.
const defaultServiceUrl = 'http://localhost:8080';

/// Page where a free DeepL API key is issued.
const deeplKeyHelpUrl = 'https://www.deepl.com/pro-api';

/// Whether [text] is an http(s) address with a host.
bool isValidServiceUrl(String text) {
  final uri = Uri.tryParse(text);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// The DeepL API key from the secret store, `null` if none is saved.
final FutureProvider<String?> deeplKeyProvider =
    FutureProvider.autoDispose<String?>(
      (ref) => ref.watch(secretStoreProvider).read(deeplApiKey),
    );

/// The service token from the secret store, `null` if none is saved.
final FutureProvider<String?> serviceTokenProvider =
    FutureProvider.autoDispose<String?>(
      (ref) => ref.watch(secretStoreProvider).read(serviceToken),
    );

/// The "Service" section: the service address and token, then the DeepL key
/// as the fallback for phrases.
///
/// The address lives in the profile. The token and the key live only in the
/// `SecretStore`; they are never logged and never put in the profile. Once
/// saved, the screen shows only their last four characters.
class ServiceSection extends StatelessWidget {
  /// Creates the section with the saved [serviceUrl].
  const new({required this.serviceUrl, super.key});

  /// Address from the profile, `null` for [defaultServiceUrl].
  final String? serviceUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.settingsService, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          l10n.settingsServiceHint(defaultServiceUrl),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        _ServiceUrlField(initial: serviceUrl),
        const SizedBox(height: 16),
        SecretField(
          secretKey: serviceToken,
          provider: serviceTokenProvider,
          keyPrefix: 'service-token',
          texts: SecretFieldTexts(
            label: l10n.settingsServiceTokenLabel,
            readFailed: l10n.settingsTokenReadFailed,
            saved: l10n.settingsTokenSaved,
            none: l10n.settingsNoTokenSaved,
            enter: l10n.settingsEnterToken,
            saveFailed: l10n.settingsTokenSaveFailed,
            removeFailed: l10n.settingsTokenRemoveFailed,
          ),
        ),
        const SizedBox(height: 24),
        Text(l10n.settingsDeepl, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Text(l10n.settingsDeeplHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        SecretField(
          secretKey: deeplApiKey,
          provider: deeplKeyProvider,
          keyPrefix: 'deepl-key',
          actionPrefix: 'deepl',
          texts: SecretFieldTexts(
            label: l10n.settingsDeeplKeyLabel,
            readFailed: l10n.settingsKeyReadFailed,
            saved: l10n.settingsKeySaved,
            none: l10n.settingsNoKeySaved,
            enter: l10n.settingsEnterKey,
            saveFailed: l10n.settingsKeySaveFailed,
            removeFailed: l10n.settingsKeyRemoveFailed,
          ),
        ),
        const SizedBox(height: 8),
        SelectableText(
          l10n.settingsGetFreeKey(deeplKeyHelpUrl),
          key: const Key('deepl-key-help'),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _ServiceUrlField extends ConsumerStatefulWidget {
  const new({required this.initial});

  final String? initial;

  @override
  ConsumerState<_ServiceUrlField> createState() => _ServiceUrlFieldState();
}

class _ServiceUrlFieldState extends ConsumerState<_ServiceUrlField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final text = _controller.text.trim();
    if (text.isNotEmpty && !isValidServiceUrl(text)) {
      setState(() => _error = l10n.settingsServiceUrlInvalid);
      return;
    }
    setState(() => _error = null);
    try {
      await ref
          .read(profileRepositoryProvider)
          .update(
            (p) => p.copyWith(serviceUrl: () => text.isEmpty ? null : text),
          );
    } on Exception catch (e, s) {
      _log.warning('Cannot save the service address', e, s);
      if (mounted) {
        setState(() => _error = l10n.settingsServiceUrlSaveFailed('$e'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            key: const Key('service-url'),
            controller: _controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => unawaited(_save()),
            decoration: InputDecoration(
              labelText: l10n.settingsServiceAddress,
              hintText: defaultServiceUrl,
              errorText: _error,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton(
            key: const Key('service-url-save'),
            onPressed: () => unawaited(_save()),
            child: Text(l10n.commonSave),
          ),
        ),
      ],
    );
  }
}
