import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:core_testing/core_testing.dart';
import 'package:fake_async/fake_async.dart';
import 'package:features_reader/src/display_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_engine.dart';

/// Counts the writes of the profile.
class _CountingProfiles extends FakeProfileRepository {
  int updates = 0;

  @override
  Future<UserProfile> update(UserProfile Function(UserProfile) change) {
    updates++;
    return super.update(change);
  }
}

void main() {
  late _CountingProfiles profiles;
  late FakeEngine engine;
  late List<FontChoice> fontsLoaded;
  late Completer<bool>? fontGate;

  setUp(() {
    profiles = _CountingProfiles();
    engine = FakeEngine();
    fontsLoaded = [];
    fontGate = null;
  });

  DisplaySync sync() => DisplaySync(
    profiles: profiles,
    loadFont: (font) async {
      fontsLoaded.add(font);
      return await fontGate?.future ?? true;
    },
  );

  test('attach takes the profile, loads its font and applies', () async {
    const font = FontChoice(path: '/f.ttf', family: 'F');
    final s = sync();
    expect(s.loaded, isFalse);
    await s.attach(
      engine,
      profile: const UserProfile(
        display: DisplayPrefs(fontSize: 22, font: font),
      ),
    );
    expect(s.loaded, isTrue);
    expect(s.display.value.fontSize, 22);
    expect(fontsLoaded, [font]);
    expect(engine.settings.single.fontSize, 22);
    s.dispose();
  });

  test('a change goes to the engine at once and to the profile once, '
      'displaySaveDebounce after the last one', () {
    fakeAsync((async) {
      final s = sync();
      unawaited(s.attach(engine));
      async.flushMicrotasks();
      s
        ..change(const DisplayPrefs(fontSize: 20))
        ..change(const DisplayPrefs(fontSize: 21));
      expect(engine.settings.last.fontSize, 21);
      async.elapse(displaySaveDebounce - const Duration(milliseconds: 1));
      expect(profiles.updates, 0);
      async
        ..elapse(const Duration(milliseconds: 1))
        ..flushMicrotasks();
      expect(profiles.updates, 1);
      s.dispose();
    });
  });

  test('the profile stream is ignored while a save waits', () {
    fakeAsync((async) {
      final s = sync();
      unawaited(s.attach(engine));
      async.flushMicrotasks();
      s
        ..change(const DisplayPrefs(fontSize: 20))
        ..profileChanged(
          const UserProfile(display: DisplayPrefs(fontSize: 30)),
        );
      expect(s.display.value.fontSize, 20);
      async
        ..elapse(displaySaveDebounce)
        ..flushMicrotasks();
      s.profileChanged(const UserProfile(display: DisplayPrefs(fontSize: 30)));
      expect(s.display.value.fontSize, 30);
      expect(engine.settings.last.fontSize, 30);
      s.dispose();
    });
  });

  test('toggles save at once', () async {
    final s = sync();
    await s.attach(engine);
    s.toggleMode();
    await pumpEventQueue();
    expect((await profiles.get()).display.mode, DisplayMode.night);
    s.toggleTranslate();
    await pumpEventQueue();
    expect(profiles.updates, 2);
    expect(
      (await profiles.get()).display.translateOnSelect,
      !const DisplayPrefs().translateOnSelect,
    );
    s.dispose();
  });

  test('pinning and unpinning save at once', () async {
    final s = sync();
    await s.attach(engine);
    s.togglePinned('history');
    await pumpEventQueue();
    expect((await profiles.get()).display.pinnedActions, [
      ...DisplayPrefs.defaultPinnedActions,
      'history',
    ]);
    s.togglePinned('dayNight');
    await pumpEventQueue();
    expect(profiles.updates, 2);
    expect((await profiles.get()).display.pinnedActions, [
      'translate',
      'text',
      'cheatSheet',
      'history',
    ]);
    s.dispose();
  });

  test('a new font in the profile is applied after it is loaded', () async {
    const font = FontChoice(path: '/g.ttf', family: 'G');
    final s = sync();
    await s.attach(engine);
    final applied = engine.settings.length;
    fontGate = Completer();
    s.profileChanged(const UserProfile(display: DisplayPrefs(font: font)));
    await pumpEventQueue();
    expect(engine.settings, hasLength(applied));
    fontGate!.complete(true);
    await pumpEventQueue();
    expect(engine.settings, hasLength(applied + 1));
    expect(fontsLoaded, [font]);
    s.dispose();
  });

  test('dispose saves a change that still waits', () async {
    final s = sync();
    await s.attach(engine);
    s
      ..change(const DisplayPrefs(fontSize: 25))
      ..dispose();
    await pumpEventQueue();
    expect((await profiles.get()).display.fontSize, 25);
  });
}
