import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

final Logger _log = Logger('CheatSheetControls');

/// The levels offered for "above": a word of the top level has nothing above.
const List<CefrLevel> _pickableLevels = [
  CefrLevel.a2,
  CefrLevel.b1,
  CefrLevel.b2,
  CefrLevel.c1,
];

/// Saves the change of the profile; the level, the limit and the piece are
/// the same values as in the settings.
Future<void> _updateProfile(
  WidgetRef ref,
  UserProfile Function(UserProfile) change,
) async {
  try {
    final repository = ref.read(profileRepositoryProvider);
    await repository.update(change);
  } on Object catch (error, stack) {
    _log.warning('Cannot save the profile', error, stack);
  }
}

/// The controls above the cheat sheet: the level, how many words to show and
/// the piece of text. Every change is saved in the profile, and the list
/// follows the profile.
class CheatSheetControls extends ConsumerWidget {
  /// Creates the controls over [profile].
  const new({required this.profile, super.key});

  /// The profile the controls show.
  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.cheatsheetAboveLevel),
              const SizedBox(width: 8),
              LevelSelect(
                key: const Key('cheatsheet-level'),
                level: profile.level,
                levels: _pickableLevels,
                onChanged: (level) => unawaited(
                  _updateProfile(ref, (p) => p.copyWith(level: level)),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.cheatsheetWords),
              const SizedBox(width: 8),
              NumberStepper(
                key: const Key('cheatsheet-limit'),
                value: profile.cheatSheetLimit,
                min: minCheatSheetLimit,
                max: maxCheatSheetLimit,
                label: l10n.cheatsheetWords,
                decreaseTooltip: l10n.cheatsheetFewer,
                increaseTooltip: l10n.cheatsheetMore,
                onChanged: (n) => unawaited(
                  _updateProfile(ref, (p) => p.copyWith(cheatSheetLimit: n)),
                ),
              ),
            ],
          ),
          _ScopeControl(scope: profile.scope),
        ],
      ),
    );
  }
}

/// The piece of text the sheet covers: a number of pages or the rest of the
/// chapter. The same value as "Cheat sheet piece" in the settings; a change
/// builds the sheet again.
class _ScopeControl extends ConsumerWidget {
  const new({required this.scope});

  final CheatSheetScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final pages = switch (scope) {
      CheatSheetPages(:final pages) => pages,
      CheatSheetChapter() => null,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<bool>(
          key: const Key('cheatsheet-scope'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: false,
              label: Text(l10n.cheatsheetTitleChapter),
            ),
            ButtonSegment(value: true, label: Text(l10n.cheatsheetPages)),
          ],
          selected: {pages != null},
          onSelectionChanged: (s) => unawaited(
            _updateProfile(
              ref,
              (p) => p.copyWith(
                scope: s.first
                    ? CheatSheetScope.defaultScope
                    : const CheatSheetChapter(),
              ),
            ),
          ),
        ),
        if (pages != null) ...[
          const SizedBox(width: 8),
          NumberStepper(
            key: const Key('cheatsheet-pages'),
            value: pages,
            min: minCheatSheetPages,
            max: maxCheatSheetPages,
            label: l10n.cheatsheetPages,
            decreaseTooltip: l10n.cheatsheetFewer,
            increaseTooltip: l10n.cheatsheetMore,
            onChanged: (n) => unawaited(
              _updateProfile(ref, (p) => p.copyWith(scope: CheatSheetPages(n))),
            ),
          ),
        ],
      ],
    );
  }
}
