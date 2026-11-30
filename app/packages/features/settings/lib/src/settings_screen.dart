import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'dictionaries_section.dart';
import 'highlights_section.dart';
import 'packs_section.dart';
import 'reading_section.dart';
import 'translation_section.dart';

final Logger _log = Logger('SettingsScreen');

/// Address of the service used when none is configured.
const defaultServiceUrl = 'http://localhost:8080';

/// Profile from storage, updated on every change.
final StreamProvider<UserProfile> profileProvider = StreamProvider<UserProfile>(
  (ref) => ref.watch(profileRepositoryProvider).watch(),
);

/// Whether [text] is an http(s) address with a host.
bool isValidServiceUrl(String text) {
  final uri = Uri.tryParse(text);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// Settings: service address, mode, level, cheat sheet size and packs.
class SettingsScreen extends ConsumerWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(l10n.settingsProfileError('$e'))),
        data: (p) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ReadingSection(display: p.display),
            const SizedBox(height: 24),
            HighlightsSection(highlights: p.highlights),
            const SizedBox(height: 24),
            _ServiceUrlField(initial: p.serviceUrl),
            const SizedBox(height: 24),
            _ModeSetting(profile: p),
            const SizedBox(height: 24),
            _LevelSetting(profile: p),
            const SizedBox(height: 24),
            _ScopeSetting(profile: p),
            const SizedBox(height: 24),
            const TranslationSection(),
            const SizedBox(height: 24),
            const PacksSection(),
            const SizedBox(height: 24),
            const DictionariesSection(),
            const SizedBox(height: 24),
            ProviderOrderSection(order: p.providerOrder),
          ],
        ),
      ),
    );
  }
}

Future<void> _update(
  WidgetRef ref,
  UserProfile Function(UserProfile) change,
) async {
  final repository = ref.read(profileRepositoryProvider);
  await repository.update(change);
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
      await _update(
        ref,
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
            onPressed: () => unawaited(_save()),
            child: Text(l10n.settingsSaveAddress),
          ),
        ),
      ],
    );
  }
}

class _ModeSetting extends ConsumerWidget {
  const new({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return _Labeled(
      label: l10n.settingsDefaultMode,
      child: SegmentedButton<LookupMode>(
        segments: [
          ButtonSegment(
            value: LookupMode.enRu,
            label: Text(l10n.settingsModeEnRu),
          ),
          ButtonSegment(
            value: LookupMode.enEn,
            label: Text(l10n.settingsModeEnEn),
          ),
        ],
        selected: {profile.mode},
        onSelectionChanged: (s) =>
            unawaited(_update(ref, (p) => p.copyWith(mode: s.first))),
      ),
    );
  }
}

class _LevelSetting extends ConsumerWidget {
  const new({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _Labeled(
      label: AppLocalizations.of(context).settingsMyLevel,
      child: LevelSelect(
        key: const Key('level'),
        level: profile.level,
        levels: [
          for (final level in CefrLevel.values)
            if (level.isKnown) level,
        ],
        onChanged: (level) =>
            unawaited(_update(ref, (p) => p.copyWith(level: level))),
      ),
    );
  }
}

class _ScopeSetting extends ConsumerWidget {
  const new({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = profile.scope;
    final pages = scope is CheatSheetPages ? scope.pages : null;
    final l10n = AppLocalizations.of(context);
    return _Labeled(
      label: l10n.settingsCheatSheetPiece,
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text(l10n.settingsScopeChapter),
              ),
              ButtonSegment(value: true, label: Text(l10n.settingsScopePages)),
            ],
            selected: {pages != null},
            onSelectionChanged: (s) => unawaited(
              _update(
                ref,
                (p) => p.copyWith(
                  scope: s.first
                      ? CheatSheetScope.defaultScope
                      : const CheatSheetChapter(),
                ),
              ),
            ),
          ),
          if (pages != null)
            NumberStepper(
              key: const Key('pages'),
              value: pages,
              min: minCheatSheetPages,
              max: maxCheatSheetPages,
              label: l10n.settingsScopePages,
              onChanged: (n) => unawaited(
                _update(ref, (p) => p.copyWith(scope: CheatSheetPages(n))),
              ),
            ),
        ],
      ),
    );
  }
}

class _Labeled extends StatelessWidget {
  const new({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}
