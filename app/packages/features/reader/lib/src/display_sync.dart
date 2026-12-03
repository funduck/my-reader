import 'dart:async';

import 'package:core/domain_lookup.dart';
import 'package:core/ports.dart';
import 'package:features_common/features_common.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:reader_api/reader_api.dart';

import 'display_settings.dart';

final Logger _log = Logger('DisplaySync');

/// How long display settings must stay unchanged before they are saved.
const Duration displaySaveDebounce = Duration(milliseconds: 300);

/// Keeps the reader's [DisplayPrefs] in step between the profile and the
/// engine.
///
/// A change made in the reader ([change]) goes to the engine at once and to
/// the profile [saveDelay] later (or at once when `immediate`); while that
/// save waits, profile changes from elsewhere are ignored, since the stored
/// value is older. A new font is loaded before the settings that use it.
final class DisplaySync {
  /// Creates the sync; `loadFont` registers a user font (`loadUserFont`).
  new({
    required this._profiles,
    this.saveDelay = displaySaveDebounce,
    this._loadFont = loadUserFont,
  });

  /// How long display settings must stay unchanged before they are saved.
  final Duration saveDelay;

  final ProfileRepository _profiles;
  final Future<bool> Function(FontChoice font) _loadFont;

  ReaderEngine? _engine;
  Timer? _debounce;
  StreamSubscription<UserProfile>? _profileSub;
  bool _loaded = false;
  bool _disposed = false;

  /// The settings now in use.
  ValueListenable<DisplayPrefs> get display => _display;
  final ValueNotifier<DisplayPrefs> _display = ValueNotifier(
    const DisplayPrefs(),
  );

  /// Whether the settings came from the profile already.
  bool get loaded => _loaded;

  /// Starts applying the settings to [engine]: takes those of [profile] if
  /// given, loads their font and applies them.
  Future<void> attach(ReaderEngine engine, {UserProfile? profile}) async {
    if (profile != null) {
      _display.value = profile.display;
      _loaded = true;
    }
    final font = _display.value.font;
    if (font != null) {
      await _loadFont(font);
      if (_disposed) return;
    }
    _engine = engine;
    engine.applySettings(readerSettingsFrom(_display.value));
  }

  /// Follows [profiles] (`ProfileRepository.watch`) until [dispose].
  void watchProfile(Stream<UserProfile> profiles) {
    unawaited(_profileSub?.cancel());
    _profileSub = profiles.listen(
      profileChanged,
      onError: (Object e, StackTrace s) =>
          _log.warning('Watching the profile failed', e, s),
    );
  }

  /// The profile changed elsewhere.
  void profileChanged(UserProfile profile) {
    if (_disposed || _debounce != null) return;
    _loaded = true;
    if (profile.display == _display.value) return;
    final fontChanged = profile.display.font != _display.value.font;
    _display.value = profile.display;
    final font = profile.display.font;
    if (fontChanged && font != null) {
      unawaited(_applyAfterFontLoad(font, profile.display));
    } else {
      _engine?.applySettings(readerSettingsFrom(profile.display));
    }
  }

  /// Applies [prefs] at once and saves them after [saveDelay], or right away
  /// when [immediate].
  void change(DisplayPrefs prefs, {bool immediate = false}) {
    if (_disposed) return;
    _display.value = prefs;
    _engine?.applySettings(readerSettingsFrom(prefs));
    _debounce?.cancel();
    if (immediate) {
      _debounce = null;
      unawaited(_save(prefs));
    } else {
      _debounce = Timer(saveDelay, flush);
    }
  }

  /// Switches between day and night, saved at once.
  void toggleMode() {
    final prefs = _display.value;
    change(
      prefs.copyWith(
        mode: prefs.mode == DisplayMode.day
            ? DisplayMode.night
            : DisplayMode.day,
      ),
      immediate: true,
    );
  }

  /// Switches translation on selection, saved at once.
  void toggleTranslate() {
    final prefs = _display.value;
    change(
      prefs.copyWith(translateOnSelect: !prefs.translateOnSelect),
      immediate: true,
    );
  }

  /// Pins the menu item [id] to the top bar or unpins it, saved at once.
  void togglePinned(String id) {
    final prefs = _display.value;
    final pinned = prefs.pinnedActions;
    change(
      prefs.copyWith(
        pinnedActions: pinned.contains(id)
            ? [
                for (final p in pinned)
                  if (p != id) p,
              ]
            : [...pinned, id],
      ),
      immediate: true,
    );
  }

  /// Saves a change that is still waiting.
  void flush() {
    if (_debounce == null) return;
    _debounce?.cancel();
    _debounce = null;
    unawaited(_save(_display.value));
  }

  /// Saves what is waiting and stops; nothing is applied afterwards.
  void dispose() {
    flush();
    _disposed = true;
    unawaited(_profileSub?.cancel());
    _display.dispose();
  }

  Future<void> _applyAfterFontLoad(FontChoice font, DisplayPrefs prefs) async {
    await _loadFont(font);
    if (_disposed || _display.value != prefs) return;
    _engine?.applySettings(readerSettingsFrom(prefs));
  }

  Future<void> _save(DisplayPrefs prefs) async {
    try {
      await _profiles.update((profile) => profile.copyWith(display: prefs));
    } on Object catch (e, s) {
      _log.severe('Saving the display settings failed', e, s);
    }
  }
}
