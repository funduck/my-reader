import 'dart:async';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:core_testing/core_testing.dart';
import 'package:fake_async/fake_async.dart';
import 'package:features_reader/src/difficult_words.dart';
import 'package:features_reader/src/reader_highlights_controller.dart';
import 'package:features_reader/src/word_highlights.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_api/reader_api.dart';

import 'support/fake_engine.dart';

/// A word source that sends only what the test gives it.
class _StubWordSource implements WordHighlightSource {
  new(this.onChanged);

  @override
  final void Function(WordHighlightSets sets) onChanged;

  bool started = false;
  bool disposed = false;

  @override
  BookId get book => const BookId('b1');

  @override
  String get language => 'en';

  @override
  void start() => started = true;

  @override
  Future<void> dispose() async => disposed = true;
}

/// A use case that must not run: the tests keep the `difficult` kind off.
class _NoGenerator implements CheatSheetGenerator {
  @override
  Future<CheatSheet> generate({
    required String text,
    required Locator from,
    required Locator to,
    Set<String> knownTerms = const {},
    CancelToken? cancel,
  }) => throw StateError('not expected');
}

void main() {
  const id = BookId('b1');
  Locator at(int chapter, double progression) => Locator(
    book: id,
    chapter: ChapterRef(href: 'c$chapter.xhtml', index: chapter),
    progression: progression,
  );

  group('composeHighlights', () {
    const words = WordHighlightSets(cheatSheet: {'cargo'}, lookedUp: {'dusk'});
    const difficult = {'ember'};
    const allOn = HighlightPrefs(difficult: true);

    test('nothing to show equals ReaderHighlights.none', () {
      expect(composeHighlights(), ReaderHighlights.none);
      expect(composeHighlights(prefs: allOn), ReaderHighlights.none);
    });

    test('focus holds the marks of the route and the open lookup', () {
      final h = composeHighlights(marks: [at(0, 0)], looking: at(1, 0));
      expect(h.ranges[HighlightKind.focus], [at(0, 0), at(1, 0)]);
      expect(h.ranges.containsKey(HighlightKind.recent), isFalse);
    });

    test('recent is a range of its own', () {
      final h = composeHighlights(recent: at(2, 0));
      expect(h.ranges, {
        HighlightKind.recent: [at(2, 0)],
      });
    });

    test('every word kind follows its switch', () {
      final cases = <HighlightPrefs, Set<HighlightKind>>{
        allOn: {
          HighlightKind.cheatSheet,
          HighlightKind.lookedUp,
          HighlightKind.difficult,
        },
        allOn.copyWith(cheatSheet: false): {
          HighlightKind.lookedUp,
          HighlightKind.difficult,
        },
        allOn.copyWith(lookedUp: false): {
          HighlightKind.cheatSheet,
          HighlightKind.difficult,
        },
        allOn.copyWith(difficult: false): {
          HighlightKind.cheatSheet,
          HighlightKind.lookedUp,
        },
        allOn.copyWith(enabled: false): {},
      };
      for (final MapEntry(key: prefs, value: kinds) in cases.entries) {
        final h = composeHighlights(
          prefs: prefs,
          words: words,
          difficult: difficult,
        );
        expect(h.words.keys.toSet(), kinds, reason: '$prefs');
      }
    });

    test('the master switch leaves the ranges alone', () {
      final h = composeHighlights(
        looking: at(0, 0),
        recent: at(1, 0),
        prefs: const HighlightPrefs(enabled: false),
      );
      expect(h.ranges.keys.toSet(), {
        HighlightKind.focus,
        HighlightKind.recent,
      });
    });

    test('empty word sets are left out', () {
      final h = composeHighlights(
        prefs: allOn,
        words: const WordHighlightSets(cheatSheet: {'cargo'}),
      );
      expect(h.words.keys, [HighlightKind.cheatSheet]);
    });
  });

  group('composeHighlights: the window of the cheat sheet (T-146)', () {
    const allOn = HighlightPrefs(difficult: true);
    final window = LocatorRange(from: at(1, 0.2), to: at(1, 0.6));
    final words = WordHighlightSets(
      cheatSheet: const {'cargo'},
      lookedUp: const {'dusk'},
      cheatSheetWindow: window,
    );

    test('the range of the snapshot limits the cheatSheet words only', () {
      final h = composeHighlights(prefs: allOn, words: words);
      expect(h.wordScopes, {HighlightKind.cheatSheet: window});
      expect(h.words.keys.toSet(), {
        HighlightKind.cheatSheet,
        HighlightKind.lookedUp,
      });
    });

    test('without a window there is no range', () {
      final h = composeHighlights(
        prefs: allOn,
        words: const WordHighlightSets(cheatSheet: {'cargo'}),
      );
      expect(h.wordScopes, isEmpty);
      expect(h.words.keys, [HighlightKind.cheatSheet]);
    });

    test('a window with only one end is passed on', () {
      final open = LocatorRange(from: at(1, 0.2));
      final h = composeHighlights(
        prefs: allOn,
        words: WordHighlightSets(
          cheatSheet: const {'cargo'},
          cheatSheetWindow: open,
        ),
      );
      expect(h.wordScopes, {HighlightKind.cheatSheet: open});
    });

    test('a switched off kind has no range, nor has an empty set', () {
      expect(
        composeHighlights(
          prefs: allOn.copyWith(cheatSheet: false),
          words: words,
        ).wordScopes,
        isEmpty,
      );
      expect(
        composeHighlights(prefs: allOn.copyWith(enabled: false), words: words),
        ReaderHighlights.none,
      );
      expect(
        composeHighlights(
          prefs: allOn,
          words: WordHighlightSets(cheatSheetWindow: window),
        ),
        ReaderHighlights.none,
      );
    });

    test('the window is part of the sets equality', () {
      expect(
        words,
        WordHighlightSets(
          cheatSheet: const {'cargo'},
          lookedUp: const {'dusk'},
          cheatSheetWindow: LocatorRange(from: at(1, 0.2), to: at(1, 0.6)),
        ),
      );
      expect(
        words,
        isNot(
          const WordHighlightSets(cheatSheet: {'cargo'}, lookedUp: {'dusk'}),
        ),
      );
    });
  });

  group('ReaderHighlightsController', () {
    late FakeProfileRepository profiles;
    late FakeEngine engine;
    late List<_StubWordSource> sources;
    late List<void Function(Set<String>)> difficultSinks;

    setUp(() {
      profiles = FakeProfileRepository();
      engine = FakeEngine();
      sources = [];
      difficultSinks = [];
    });

    ReaderHighlightsController controller() => ReaderHighlightsController(
      profiles: profiles,
      wordSource: (onChanged) {
        final source = _StubWordSource(onChanged);
        sources.add(source);
        return source;
      },
      difficultTracker: (book, onChanged) {
        difficultSinks.add(onChanged);
        return DifficultWordsTracker(
          bookId: id,
          book: book,
          useCase: () => ChapterDifficultWords(generator: _NoGenerator()),
          terms: FakeTermRepository.new,
          onChanged: onChanged,
        );
      },
    );

    test('nothing is sent before attach; attach sends the marks and starts '
        'the word source', () {
      final c = controller()..lookupStarted(at(0, 0));
      expect(engine.highlights, isEmpty);
      expect(sources, isEmpty);
      c.attach(engine, marks: [at(1, 0)]);
      expect(engine.highlights.single.ranges[HighlightKind.focus], [
        at(1, 0),
        at(0, 0),
      ]);
      expect(sources.single.started, isTrue);
      c.dispose();
    });

    test('a word source that cannot start leaves the other kinds', () {
      final c = ReaderHighlightsController(
        profiles: profiles,
        wordSource: (_) => throw StateError('not wired'),
        difficultTracker: (_, _) => throw StateError('not wired'),
      )..attach(engine, marks: [at(1, 0)]);
      expect(engine.highlights.single.ranges[HighlightKind.focus], [at(1, 0)]);
      c.dispose();
    });

    test('the same set is not sent twice', () {
      final c = controller()..attach(engine);
      expect(engine.highlights, isEmpty, reason: 'none equals the start');
      sources.single.onChanged(const WordHighlightSets(cheatSheet: {'cargo'}));
      sources.single.onChanged(const WordHighlightSets(cheatSheet: {'cargo'}));
      expect(engine.highlights, hasLength(1));
      c.profileChanged(const UserProfile());
      expect(engine.highlights, hasLength(1));
      c.profileChanged(
        const UserProfile(highlights: HighlightPrefs(cheatSheet: false)),
      );
      expect(engine.highlights.last, ReaderHighlights.none);
      c.dispose();
    });

    test('the difficult words come from the tracker', () async {
      final c = controller()
        ..attach(engine, prefs: const HighlightPrefs(difficult: true));
      final adapter = FakeBookFormatAdapter()
        ..register('/b.epub', const BookMetadata(title: 'B'), chapters: ['A.']);
      final book = await adapter.open('/b.epub');
      await c.startDifficult(book);
      difficultSinks.single({'ember'});
      expect(engine.highlights.last.words[HighlightKind.difficult], {'ember'});
      c.dispose();
    });

    test('a closed lookup is recent for recentDuration', () {
      fakeAsync((async) {
        final c = controller()..attach(engine);
        final lookup = c.lookupStarted(at(0, 0));
        unawaited(c.lookupClosed(at(0, 0), lookup));
        async.flushMicrotasks();
        expect(engine.highlights.last.ranges, {
          HighlightKind.recent: [at(0, 0)],
        });
        async.elapse(recentPulseDuration - const Duration(milliseconds: 1));
        expect(engine.highlights.last.ranges[HighlightKind.recent], isNotNull);
        async.elapse(const Duration(milliseconds: 1));
        expect(engine.highlights.last, ReaderHighlights.none);
        c.dispose();
      });
    });

    test('a new lookup takes the recent word off at once', () {
      fakeAsync((async) {
        final c = controller()..attach(engine);
        unawaited(c.lookupClosed(at(0, 0), c.lookupStarted(at(0, 0))));
        async.flushMicrotasks();
        c.lookupStarted(at(1, 0));
        expect(engine.highlights.last.ranges, {
          HighlightKind.focus: [at(1, 0)],
        });
        c.dispose();
      });
    });

    test('a profile read finished after a newer lookup marks nothing', () {
      fakeAsync((async) {
        final c = controller()..attach(engine);
        final first = c.lookupStarted(at(0, 0));
        final closing = c.lookupClosed(at(0, 0), first);
        c.lookupStarted(at(1, 0));
        unawaited(closing);
        async.flushMicrotasks();
        expect(
          engine.highlights.any(
            (h) => h.ranges.containsKey(HighlightKind.recent),
          ),
          isFalse,
        );
        c.dispose();
      });
    });

    for (final prefs in const [
      HighlightPrefs(recent: false),
      HighlightPrefs(enabled: false),
    ]) {
      test('no recent word with $prefs', () {
        fakeAsync((async) {
          unawaited(profiles.save(UserProfile(highlights: prefs)));
          async.flushMicrotasks();
          final c = controller()..attach(engine);
          unawaited(c.lookupClosed(at(0, 0), c.lookupStarted(at(0, 0))));
          async.flushMicrotasks();
          expect(engine.highlights.last, ReaderHighlights.none);
          c.dispose();
        });
      });
    }

    test('dispose stops the timer and the sources', () {
      fakeAsync((async) {
        final c = controller()..attach(engine);
        unawaited(c.lookupClosed(at(0, 0), c.lookupStarted(at(0, 0))));
        async.flushMicrotasks();
        final sent = engine.highlights.length;
        c.dispose();
        async.elapse(recentPulseDuration * 2);
        expect(engine.highlights, hasLength(sent));
        expect(sources.single.disposed, isTrue);
        expect(async.pendingTimers, isEmpty);
      });
    });
  });
}
