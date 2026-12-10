import 'dart:async';
import 'dart:typed_data';

import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_api/reader_api.dart';

const _chapter = ChapterRef(href: 'c1.xhtml', index: 0);

String describe(ReaderEvent event) => switch (event) {
  PositionChanged() => 'position',
  TextSelected(:final text) => 'selected $text',
  ViewTapped(:final position) => 'view tapped ${position.dx}',
  ChapterFinished(:final chapter) => 'finished ${chapter.index}',
  MarkTapped(:final mark) => 'mark ${mark.kind.name}',
};

class _FakeEngine implements ReaderEngine {
  final _controller = StreamController<ReaderEvent>.broadcast();

  @override
  Widget buildView(BuildContext context) => const SizedBox();

  @override
  Future<void> load(
    OpenedBook book, {
    required BookId bookId,
    Locator? at,
  }) async {}

  @override
  Future<void> goTo(Locator locator) async {}

  @override
  void applySettings(ReaderSettings settings) {}

  @override
  void highlight(ReaderHighlights highlights) {}

  @override
  Stream<ReaderEvent> get events => _controller.stream;

  @override
  Future<void> dispose() => _controller.close();
}

void main() {
  test('ReaderEvent switch is exhaustive and distinguishes variants', () {
    expect(describe(const ChapterFinished(_chapter)), 'finished 0');
    expect(describe(const ChapterFinished(_chapter)), isNot('position'));
  });

  test('ViewTapped has value equality and carries point and size', () {
    const tap = ViewTapped(position: Offset(3, 4), size: Size(100, 200));
    expect(tap, const ViewTapped(position: Offset(3, 4), size: Size(100, 200)));
    expect(tap.hashCode, tap.hashCode);
    expect(
      tap,
      isNot(const ViewTapped(position: Offset(3, 5), size: Size(100, 200))),
    );
    expect(describe(tap), 'view tapped 3.0');
  });

  test('PositionChanged has value equality over locator and middle', () {
    const top = Locator(book: BookId('b'), chapter: _chapter, progression: 0.2);
    const mid = Locator(book: BookId('b'), chapter: _chapter, progression: 0.3);
    expect(
      const PositionChanged(top, middle: mid),
      const PositionChanged(top, middle: mid),
    );
    expect(
      const PositionChanged(top, middle: mid).hashCode,
      const PositionChanged(top, middle: mid).hashCode,
    );
    expect(
      const PositionChanged(top),
      isNot(const PositionChanged(top, middle: mid)),
    );
    expect(const PositionChanged(top).middle, isNull);
  });

  test('TextSelected.context defaults to the sentence (T-167)', () {
    const at = Locator(book: BookId('b'), chapter: _chapter, progression: 0.2);
    const plain = TextSelected(text: 'bank', at: at, sentence: 'The bank.');
    const wide = TextSelected(
      text: 'bank',
      at: at,
      sentence: 'The bank.',
      context: 'It was warm.\nThe bank.',
    );
    expect(plain.context, 'The bank.');
    expect(wide.context, 'It was warm.\nThe bank.');
    expect(plain, isNot(wide));
    expect(
      plain,
      const TextSelected(
        text: 'bank',
        at: at,
        sentence: 'The bank.',
        context: 'The bank.',
      ),
    );
    expect(
      wide.hashCode,
      const TextSelected(
        text: 'bank',
        at: at,
        sentence: 'The bank.',
        context: 'It was warm.\nThe bank.',
      ).hashCode,
    );
  });

  test('ChapterFinished has value equality', () {
    expect(
      const ChapterFinished(_chapter),
      const ChapterFinished(ChapterRef(href: 'c1.xhtml', index: 0)),
    );
    expect(
      const ChapterFinished(_chapter),
      isNot(const ChapterFinished(ChapterRef(href: 'c2.xhtml', index: 1))),
    );
  });

  test('ReaderSettings has value equality and copyWith', () {
    const a = ReaderSettings();
    expect(a, const ReaderSettings());
    expect(a.hashCode, const ReaderSettings().hashCode);
    final b = a.copyWith(fontSize: 22, theme: ReaderTheme.dark);
    expect(b, isNot(a));
    expect(b.fontSize, 22);
    expect(b.theme, ReaderTheme.dark);
    expect(b.horizontalPadding, a.horizontalPadding);
  });

  test('ReaderSettings.translateOnSelect is off by default and copyable', () {
    expect(const ReaderSettings().translateOnSelect, isFalse);
    final on = const ReaderSettings().copyWith(translateOnSelect: true);
    expect(on.translateOnSelect, isTrue);
    expect(on, isNot(const ReaderSettings()));
    expect(on.copyWith(fontSize: 20).translateOnSelect, isTrue);
  });

  test('ReaderSettings.pages is off by default and copyable', () {
    expect(const ReaderSettings().pages, isFalse);
    final on = const ReaderSettings().copyWith(pages: true);
    expect(on.pages, isTrue);
    expect(on, isNot(const ReaderSettings()));
    expect(on.hashCode, isNot(const ReaderSettings().hashCode));
    expect(on.copyWith(fontSize: 20).pages, isTrue);
  });

  test('ReaderSettings top and bottom padding are 0 and copyable apart', () {
    expect(const ReaderSettings().topPadding, 0);
    expect(const ReaderSettings().bottomPadding, 0);
    final top = const ReaderSettings().copyWith(topPadding: 24);
    expect(top.topPadding, 24);
    expect(top.bottomPadding, 0);
    expect(top, isNot(const ReaderSettings()));
    expect(top.hashCode, isNot(const ReaderSettings().hashCode));
    final bottom = const ReaderSettings().copyWith(bottomPadding: 24);
    expect(bottom.bottomPadding, 24);
    expect(bottom.topPadding, 0);
    expect(bottom, isNot(top));
    final both = top.copyWith(bottomPadding: 8).copyWith(fontSize: 20);
    expect((both.topPadding, both.bottomPadding), (24, 8));
  });

  test('ReaderSettings copyWith sets and clears the texture', () {
    final image = MemoryImage(Uint8List(0));
    final a = const ReaderSettings().copyWith(
      texture: () => image,
      lineHeight: 2,
      dim: 0.3,
    );
    expect(a.texture, same(image));
    expect(a.lineHeight, 2);
    expect(a.dim, 0.3);
    expect(a.copyWith(fontSize: 20).texture, same(image));
    expect(a.copyWith(texture: () => null).texture, isNull);
    expect(a, isNot(const ReaderSettings()));
  });

  test('HighlightKind order is the priority', () {
    expect(HighlightKind.values, [
      HighlightKind.focus,
      HighlightKind.recent,
      HighlightKind.lookedUp,
      HighlightKind.cheatSheet,
      HighlightKind.difficult,
    ]);
  });

  test('ReaderHighlights has value equality over ranges and words', () {
    const locator = Locator(
      book: BookId('b'),
      chapter: _chapter,
      progression: 0.5,
    );
    ReaderHighlights make(String word, [Locator? at]) => ReaderHighlights(
      ranges: {
        HighlightKind.focus: [?at],
      },
      words: {
        HighlightKind.difficult: {word, 'b'},
      },
    );
    final a = make('a', locator);
    expect(a, make('a', locator));
    expect(a.hashCode, make('a', locator).hashCode);
    expect(a, isNot(make('c', locator)));
    expect(a, isNot(make('a')));
    expect(
      const ReaderHighlights(ranges: {HighlightKind.recent: []}),
      isNot(const ReaderHighlights(ranges: {HighlightKind.focus: []})),
    );
  });

  test('ReaderHighlights.none and kinds without entries are empty', () {
    expect(ReaderHighlights.none.isEmpty, isTrue);
    expect(ReaderHighlights.none, ReaderHighlights.none);
    expect(
      const ReaderHighlights(
        ranges: {HighlightKind.focus: []},
        words: {HighlightKind.recent: {}},
      ).isEmpty,
      isTrue,
    );
    expect(
      const ReaderHighlights(
        words: {
          HighlightKind.recent: {'run'},
        },
      ).isEmpty,
      isFalse,
    );
  });

  group('LocatorRange (T-146)', () {
    const a = Locator(book: BookId('b'), chapter: _chapter, progression: 0.2);
    const b = Locator(book: BookId('b'), chapter: _chapter, progression: 0.6);

    test('has value equality over both ends; no ends is unbounded', () {
      expect(
        const LocatorRange(from: a, to: b),
        const LocatorRange(from: a, to: b),
      );
      expect(
        const LocatorRange(from: a, to: b).hashCode,
        const LocatorRange(from: a, to: b).hashCode,
      );
      expect(const LocatorRange(from: a), isNot(const LocatorRange(to: a)));
      expect(const LocatorRange(from: a), isNot(const LocatorRange(from: b)));
      expect(
        const LocatorRange(from: a, to: b),
        isNot(const LocatorRange(from: a)),
      );
      expect(const LocatorRange().isUnbounded, isTrue);
      expect(const LocatorRange(from: a).isUnbounded, isFalse);
      expect(const LocatorRange(to: b).isUnbounded, isFalse);
    });

    test(
      'word scopes are part of the highlights equality, not of emptiness',
      () {
        const words = {
          HighlightKind.cheatSheet: {'sand'},
        };
        const scoped = ReaderHighlights(
          words: words,
          wordScopes: {HighlightKind.cheatSheet: LocatorRange(from: a, to: b)},
        );
        const same = ReaderHighlights(
          words: words,
          wordScopes: {HighlightKind.cheatSheet: LocatorRange(from: a, to: b)},
        );
        expect(scoped, same);
        expect(scoped.hashCode, same.hashCode);
        expect(scoped, isNot(const ReaderHighlights(words: words)));
        expect(
          scoped,
          isNot(
            const ReaderHighlights(
              words: words,
              wordScopes: {HighlightKind.cheatSheet: LocatorRange(from: a)},
            ),
          ),
        );
        expect(
          scoped,
          isNot(
            const ReaderHighlights(
              words: words,
              wordScopes: {
                HighlightKind.lookedUp: LocatorRange(from: a, to: b),
              },
            ),
          ),
        );
        expect(ReaderHighlights.none.wordScopes, isEmpty);
        // A scope without words marks nothing.
        expect(
          const ReaderHighlights(
            wordScopes: {HighlightKind.cheatSheet: LocatorRange(from: a)},
          ).isEmpty,
          isTrue,
        );
      },
    );
  });

  group('ReaderMark (T-133)', () {
    const at = Locator(book: BookId('b'), chapter: _chapter, progression: 0.5);
    const start = ReaderMark(kind: ReaderMarkKind.cheatSheetStart, at: at);
    const end = ReaderMark(kind: ReaderMarkKind.cheatSheetEnd, at: at);

    test('has value equality over kind and place', () {
      expect(
        start,
        const ReaderMark(kind: ReaderMarkKind.cheatSheetStart, at: at),
      );
      expect(
        start.hashCode,
        const ReaderMark(kind: ReaderMarkKind.cheatSheetStart, at: at).hashCode,
      );
      expect(start, isNot(end));
    });

    test('marks are part of the highlights: equality, emptiness', () {
      const marked = ReaderHighlights(marks: [start]);
      expect(marked.isEmpty, isFalse);
      expect(marked, const ReaderHighlights(marks: [start]));
      expect(marked.hashCode, const ReaderHighlights(marks: [start]).hashCode);
      expect(marked, isNot(ReaderHighlights.none));
      expect(marked, isNot(const ReaderHighlights(marks: [end])));
      expect(ReaderHighlights.none.marks, isEmpty);
    });

    test('MarkTapped has value equality and is not a ViewTapped', () {
      const event = MarkTapped(mark: start, position: Offset(3, 4));
      expect(event, const MarkTapped(mark: start, position: Offset(3, 4)));
      expect(
        event,
        isNot(const MarkTapped(mark: start, position: Offset.zero)),
      );
      expect(describe(event), 'mark cheatSheetStart');
      expect(event, isNot(isA<ViewTapped>()));
    });
  });

  test('ReaderEngineFactory produces an engine whose events can be listened '
      'to and closed', () async {
    const ReaderEngineFactory factory = _FakeEngine.new;
    final engine = factory();
    final received = <ReaderEvent>[];
    final sub = engine.events.listen(received.add);
    await engine.dispose();
    await sub.cancel();
    expect(received, isEmpty);
  });
}
