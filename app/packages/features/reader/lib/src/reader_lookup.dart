import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:reader_api/reader_api.dart';

import 'providers.dart';
import 'reader_highlights_controller.dart';

final Logger _log = Logger('ReaderLookup');

/// Shows the lookup of the [selection] over the [screen]; while it is open,
/// its place is marked in the text so that the reader sees which word the tap
/// hit; after it closes the word stays marked for a while as `recent`.
/// Nothing happens when the screen is gone. The sentence and the passage
/// around it (T-167) go to the presenter.
Future<void> showReaderLookup(
  ConsumerState<ConsumerStatefulWidget> screen,
  ReaderHighlightsController highlights,
  TextSelected selection,
) async {
  if (!screen.mounted) return;
  final TextSelected(:text, :at) = selection;
  final lookup = highlights.lookupStarted(at);
  try {
    await screen.ref.read(lookupPresenterProvider)(
      screen.context,
      text: text,
      at: at,
      sentence: selection.sentence,
      context: selection.context,
    );
  } on Object catch (e, s) {
    _log.severe('Showing the lookup of "$text" failed', e, s);
  } finally {
    if (screen.mounted) unawaited(highlights.lookupClosed(at, lookup));
  }
}
