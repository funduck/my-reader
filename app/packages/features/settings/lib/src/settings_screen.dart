import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'dictionaries_section.dart';
import 'highlights_section.dart';
import 'packs_section.dart';
import 'reading_section.dart';
import 'service_section.dart';

/// Profile from storage, updated on every change.
final StreamProvider<UserProfile> profileProvider = StreamProvider<UserProfile>(
  (ref) => ref.watch(profileRepositoryProvider).watch(),
);

/// Settings: reading, highlights, learning, service, packs and dictionaries.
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
            _LearningSection(profile: p),
            const SizedBox(height: 24),
            ServiceSection(
              serviceUrl: p.serviceUrl,
              serviceEnabled: p.serviceEnabled,
              deeplEnabled: p.deeplEnabled,
            ),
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

/// The "Learning" section: lookup mode, level and the cheat sheet piece.
class _LearningSection extends StatelessWidget {
  const new({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context).settingsLearning,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        _ModeSetting(profile: profile),
        const SizedBox(height: 16),
        _LevelSetting(profile: profile),
        const SizedBox(height: 16),
        _ScopeSetting(profile: profile),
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
          CheatSheetScopeButton(
            key: const Key('scope'),
            scope: scope,
            onChanged: (next) =>
                unawaited(_update(ref, (p) => p.copyWith(scope: next))),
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
