import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'providers.dart';
import 'reader_highlights_controller.dart';

final Logger _log = Logger('ReaderLookup');

/// Shows the lookup of [text] over the [screen]; while it is open, [at] is
/// marked in the text so that the reader sees which word the tap hit; after it
/// closes the word stays marked for a while as `recent`. Nothing happens when
/// the screen is gone.
Future<void> showReaderLookup(
  ConsumerState<ConsumerStatefulWidget> screen,
  ReaderHighlightsController highlights,
  String text,
  Locator at,
  String sentence,
) async {
  if (!screen.mounted) return;
  final lookup = highlights.lookupStarted(at);
  try {
    await screen.ref.read(lookupPresenterProvider)(
      screen.context,
      text: text,
      at: at,
      sentence: sentence,
    );
  } on Object catch (e, s) {
    _log.severe('Showing the lookup of "$text" failed', e, s);
  } finally {
    if (screen.mounted) unawaited(highlights.lookupClosed(at, lookup));
  }
}
