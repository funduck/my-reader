import 'package:core/domain_lookup.dart';
import 'package:material_ui/material_ui.dart';

/// A CEFR level picked from a drop-down list of [levels] ("My level" in the
/// settings, "above level" on the cheat sheet).
///
/// The rule in `DECISIONS.md`: one of three or more choices is a drop-down
/// list. When [level] is not one of [levels] (A1 on the cheat sheet, which
/// offers A2…C1), the list shows it as a hint with nothing selected.
class LevelSelect extends StatelessWidget {
  /// Creates the list; [onChanged] gets a level other than [level].
  const new({
    required this.level,
    required this.levels,
    required this.onChanged,
    super.key,
  });

  /// The current level.
  final CefrLevel level;

  /// The levels offered, in order.
  final List<CefrLevel> levels;

  /// Called with the picked level.
  final ValueChanged<CefrLevel> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButton<CefrLevel>(
      value: levels.contains(level) ? level : null,
      hint: Text(levelName(level)),
      items: [
        for (final level in levels)
          DropdownMenuItem(value: level, child: Text(levelName(level))),
      ],
      onChanged: (picked) {
        if (picked != null && picked != level) onChanged(picked);
      },
    );
  }
}

/// The name of [level] in a list: `B2`.
String levelName(CefrLevel level) => level.name.toUpperCase();
