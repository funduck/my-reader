import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'secret_field.dart';

export 'secret_field.dart' show maskedKey;

/// Page where a free DeepL API key is issued.
const deeplKeyHelpUrl = 'https://www.deepl.com/pro-api';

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

/// The "Translation" section: the service token and the DeepL API key.
///
/// Both live only in the `SecretStore`; they are never logged and never put
/// in the profile. Once saved, the screen shows only the last four characters.
class TranslationSection extends StatelessWidget {
  /// Creates the section.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.settingsTranslation, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(l10n.settingsTranslationHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        Text(l10n.settingsServiceTokenHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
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
        const SizedBox(height: 16),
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
        ),
      ],
    );
  }
}
