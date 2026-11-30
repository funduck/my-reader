import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Packages whose UI strings all live in `features_common/lib/l10n/app_en.arb`
/// (T-131). `features/cheatsheet` and `features/reader` join the list when
/// they move to `AppLocalizations`.
const _localized = [
  '../packages/features/common/lib',
  '../packages/features/history/lib',
  '../packages/features/library/lib',
  '../packages/features/lookup_sheet/lib',
  '../packages/features/settings/lib',
  'lib',
];

/// Demo dictionary data: Russian translations are data, not interface.
const _data = ['lib/demo/demo_data.dart'];

final RegExp _cyrillic = RegExp('[А-Яа-яЁё]');

void main() {
  test('no Cyrillic in the code of the English interface', () {
    final found = <String>[];
    for (final root in _localized) {
      final directory = Directory(root);
      expect(directory.existsSync(), isTrue, reason: '$root is not found');
      for (final file in directory.listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        if (_data.any(file.path.endsWith)) continue;
        final lines = file.readAsLinesSync();
        for (final (i, line) in lines.indexed) {
          if (_cyrillic.hasMatch(line)) found.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(found, isEmpty);
  });

  test('the template ARB is English only', () {
    final arb = File('../packages/features/common/lib/l10n/app_en.arb');
    expect(_cyrillic.hasMatch(arb.readAsStringSync()), isFalse);
  });
}
