import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show AsyncNotifierProviderFamily;
import 'package:logging/logging.dart';

import 'providers.dart';

/// Which cheat sheet the screen of a [CheatSheetRequest] shows: the saved one
/// (a `CheatSheetSnapshot`) or a new one built from the reader's position.
///
/// The state is the snapshot to show, or null for a new sheet. It is decided
/// once, when the screen opens (`savedCheatSheetFor`): the last snapshot of the
/// book against the position of the reader, which is `request.from` or, when
/// that is null, the saved reading position. A snapshot written while the
/// screen is open (by "Читать") does not change it.
final AsyncNotifierProviderFamily<
  SavedCheatSheet,
  CheatSheetSnapshot?,
  CheatSheetRequest
>
savedCheatSheetProvider = AsyncNotifierProvider.autoDispose
    .family<SavedCheatSheet, CheatSheetSnapshot?, CheatSheetRequest>(
      SavedCheatSheet.new,
      name: 'savedCheatSheetProvider',
    );

/// The choice between the saved and a new cheat sheet of one screen.
class SavedCheatSheet extends AsyncNotifier<CheatSheetSnapshot?> {
  /// Creates the notifier of [request].
  new(this.request);

  /// The sheet this notifier belongs to.
  final CheatSheetRequest request;

  static final Logger _log = Logger('SavedCheatSheet');

  @override
  Future<CheatSheetSnapshot?> build() async {
    try {
      final snapshot = await ref
          .read(cheatSheetLogProvider)
          .watch(request.bookId)
          .first;
      // No piece end, no need to know where the reader is.
      if (snapshot?.to == null) return null;
      final position =
          request.from ??
          (await ref.read(progressRepositoryProvider).get(request.bookId))
              ?.locator;
      return savedCheatSheetFor(snapshot, position);
    } on Object catch (error, stack) {
      // A broken log must not take the sheet away: build a new one.
      _log.warning('Cannot read the saved cheat sheet', error, stack);
      return null;
    }
  }

  /// Drops the saved sheet: the screen builds a new one from the position of
  /// the reader. Nothing is written; the snapshot changes only on "Читать".
  void startNew() => state = const AsyncData(null);
}
