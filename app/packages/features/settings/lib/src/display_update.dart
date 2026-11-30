import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

final Logger _log = Logger('ReadingSection');

/// Applies [change] to the display preferences of the saved profile.
///
/// A failed save is logged and swallowed: the screen keeps the old value.
Future<void> updateDisplay(
  WidgetRef ref,
  DisplayPrefs Function(DisplayPrefs) change,
) async {
  final repository = ref.read(profileRepositoryProvider);
  try {
    await repository.update(
      (profile) => profile.copyWith(display: change(profile.display)),
    );
  } on Exception catch (e, s) {
    _log.warning('Cannot save the display settings', e, s);
  }
}
