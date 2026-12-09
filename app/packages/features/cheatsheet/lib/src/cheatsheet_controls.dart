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
///
/// Folded by default into one line with the level and the limit (the piece is
/// in the title); a tap on the line unfolds the controls.
class CheatSheetControls extends StatefulWidget {
  /// Creates the controls over [profile].
  const new({required this.profile, super.key});

  /// The profile the controls show.
  final UserProfile profile;

  @override
  State<CheatSheetControls> createState() => _CheatSheetControlsState();
}

class _CheatSheetControlsState extends State<CheatSheetControls> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final profile = widget.profile;
    final summary =
        '${l10n.cheatsheetAboveLevel} ${levelName(profile.level)} · '
        '${l10n.cheatsheetWords} ${profile.cheatSheetLimit}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: const Key('cheatsheet-controls-toggle'),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Icon(
                  Icons.tune,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    summary,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Icon(_open ? Icons.expand_less : Icons.expand_more),
              ],
            ),
          ),
        ),
        if (_open) _Controls(profile: profile),
      ],
    );
  }
}

/// The unfolded controls.
class _Controls extends ConsumerWidget {
  const new({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
/// chapter, switched by one button (T-149). The same value as "Cheat sheet
/// piece" in the settings; a change builds the sheet again.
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
        CheatSheetScopeButton(
          key: const Key('cheatsheet-scope'),
          scope: scope,
          onChanged: (next) =>
              unawaited(_updateProfile(ref, (p) => p.copyWith(scope: next))),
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
