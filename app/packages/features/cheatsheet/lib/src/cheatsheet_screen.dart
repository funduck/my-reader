import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'cheatsheet_controls.dart';
import 'item_tile.dart';
import 'list_jump.dart';
import 'list_parts.dart';
import 'providers.dart';
import 'quiz_before_new.dart';
import 'saved_cheat_sheet.dart';
import 'saved_cheatsheet_view.dart';

/// Warm-up before reading: the hard words of the next piece of [bookId], each
/// with its level, frequency, a short meaning and a quote from the text.
///
/// The piece starts at [from], or at the saved position when it is null.
/// Above the list the user picks the level and how many words to show (both
/// saved in the profile); "Know" hides a word and marks its term known.
/// Tapping a word calls [onWordTap] (the app shows the lookup sheet, which
/// writes the query to the history). The "Read" button ends the list: it
/// saves the shown list to the cheat-sheet log (only this way, B-027), waits
/// for the write, then calls [onRead], which brings the user back to the
/// book.
///
/// When the reader has not yet got to the end of the piece of the last saved
/// list, the screen shows that saved list instead, view only
/// (`SavedCheatSheetView`, T-132); "Finish and start a new one" there builds a
/// new one from the position of the reader. A button at the corner jumps to
/// the end of the list and back to its start, in both modes.
class CheatSheetScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({
    required this.bookId,
    required this.onRead,
    this.from,
    this.onWordTap,
    this.onTakeQuiz,
    super.key,
  });

  /// The book.
  final BookId bookId;

  /// Start of the piece; null for the saved position.
  final Locator? from;

  /// Called by the "Read" button, after the shown list is saved.
  final VoidCallback onRead;

  /// Called when a word is tapped; without it the rows are not tappable.
  final WordTapCallback? onWordTap;

  /// Opens the quiz of the last cheat sheet and completes when the user is
  /// back (T-144). With it, "Finish and start a new one" in the saved sheet
  /// asks about an untaken quiz first; without it nothing is asked.
  final Future<void> Function()? onTakeQuiz;

  @override
  ConsumerState<CheatSheetScreen> createState() => _CheatSheetScreenState();
}

class _CheatSheetScreenState extends ConsumerState<CheatSheetScreen> {
  final ListJump _jump = ListJump();
  late final QuizBeforeNewSheet _quizBefore = buildQuizBeforeNewSheet(
    ref,
    widget.bookId,
  );

  @override
  void dispose() {
    _jump.dispose();
    super.dispose();
  }

  CheatSheetRequest get _request => (bookId: widget.bookId, from: widget.from);

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final l10n = AppLocalizations.of(context);
    final saved = ref.watch(savedCheatSheetProvider(request));
    if (saved.value case final snapshot?) {
      return _frame(
        title: l10n.cheatsheetTitle,
        body: SavedCheatSheetView(
          request: request,
          snapshot: snapshot,
          controller: _jump.controller,
          onRead: widget.onRead,
          onStartNew: () => unawaited(_startNew(request)),
          onWordTap: widget.onWordTap,
        ),
      );
    }
    if (saved.isLoading) {
      // Which sheet to show is not known yet; "Read" has nothing to save.
      return _frame(
        title: l10n.cheatsheetTitle,
        body: ListWithRead(
          onRead: widget.onRead,
          controller: _jump.controller,
          child: const ListSpinner(),
        ),
      );
    }
    return _newSheet(request, l10n);
  }

  /// "Finish and start a new one": after the question about the quiz, when
  /// there is one (T-144).
  Future<void> _startNew(CheatSheetRequest request) => _quizBefore.run(
    takeQuiz: widget.onTakeQuiz,
    ask: () => mounted ? askQuizBeforeNewSheet(context) : Future.value(),
    startNew: () {
      if (mounted) {
        ref.read(savedCheatSheetProvider(request).notifier).startNew();
      }
    },
  );

  Widget _frame({required String title, required Widget body}) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: NotificationListener<Notification>(
      onNotification: _jump.onNotification,
      child: body,
    ),
    floatingActionButton: ListJumpButton(jump: _jump),
  );

  /// The new sheet: the controls, then the list built from the position.
  Widget _newSheet(CheatSheetRequest request, AppLocalizations l10n) {
    final load = ref.watch(cheatSheetProvider(request));
    // Subscribed with the sheet, not after it, so the list is ready at once.
    final profile = ref.watch(cheatSheetProfileProvider).value;
    // The title follows the profile: a new piece size shows while the sheet
    // is being built again.
    final scope = profile?.scope ?? load.value?.scope;
    void read() => unawaited(_read(request));
    return _frame(
      title: scope == null ? l10n.cheatsheetTitle : _title(l10n, scope),
      body: Column(
        children: [
          // Above the sheet, not inside it: they stay while it is rebuilt.
          if (profile != null) CheatSheetControls(profile: profile),
          Expanded(
            child: load.when(
              loading: () => ListWithRead(
                onRead: read,
                controller: _jump.controller,
                child: const ListSpinner(),
              ),
              error: (_, _) => ListWithRead(
                onRead: read,
                controller: _jump.controller,
                child: ListMessage(l10n.cheatsheetLoadFailed),
              ),
              data: (data) => _Body(
                request: request,
                data: data,
                controller: _jump.controller,
                onWordTap: widget.onWordTap,
                onRead: read,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Remembers the list on screen (for the highlights in the text), then goes
  /// to the reader. The write is awaited so the reader sees the new snapshot.
  Future<void> _read(CheatSheetRequest request) async {
    final container = ProviderScope.containerOf(context);
    await saveShownCheatSheet(container, request);
    if (mounted) widget.onRead();
  }

  static String _title(AppLocalizations l10n, CheatSheetScope scope) =>
      switch (scope) {
        CheatSheetChapter() => l10n.cheatsheetTitleChapter,
        CheatSheetPages(:final pages) => l10n.cheatsheetTitlePages(pages),
      };
}

/// The list of the built sheet.
class _Body extends ConsumerWidget {
  const new({
    required this.request,
    required this.data,
    required this.controller,
    required this.onWordTap,
    required this.onRead,
  });

  final CheatSheetRequest request;
  final CheatSheetLoad data;
  final ScrollController controller;
  final WordTapCallback? onWordTap;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(cheatSheetItemsProvider(request))) {
      AsyncData(:final value) => _Items(
        request: request,
        data: data,
        items: value,
        controller: controller,
        onWordTap: onWordTap,
        onRead: onRead,
      ),
      AsyncError() => ListWithRead(
        onRead: onRead,
        controller: controller,
        child: ListMessage(AppLocalizations.of(context).cheatsheetLoadFailed),
      ),
      AsyncLoading() => ListWithRead(
        onRead: onRead,
        controller: controller,
        child: const ListSpinner(),
      ),
    };
  }
}

class _Items extends ConsumerWidget {
  const new({
    required this.request,
    required this.data,
    required this.items,
    required this.controller,
    required this.onWordTap,
    required this.onRead,
  });

  final CheatSheetRequest request;
  final CheatSheetLoad data;
  final List<CheatSheetItem> items;
  final ScrollController controller;
  final WordTapCallback? onWordTap;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final from = data.sheet?.from;
    final onWordTap = this.onWordTap;
    if (items.isEmpty) {
      return ListWithRead(
        onRead: onRead,
        controller: controller,
        child: ListMessage(AppLocalizations.of(context).cheatsheetEmpty),
      );
    }
    return ListView.builder(
      controller: controller,
      // The last entry is the "Read" button, after the last row.
      itemCount: items.length + 1,
      itemBuilder: (context, i) {
        if (i == items.length) return ReadButton(onRead: onRead);
        final item = items[i];
        return CheatSheetItemTile(
          key: ValueKey(item.text),
          item: item,
          mode: data.mode,
          known: KnownButton(
            () => markKnownWithUndo(context, ref, request, item),
          ),
          onTap: onWordTap == null
              ? null
              : () => onWordTap(
                  context,
                  LookupQuery(
                    text: item.text,
                    mode: data.mode,
                    sentence: item.example,
                    locator: from,
                  ),
                ),
        );
      },
    );
  }
}
