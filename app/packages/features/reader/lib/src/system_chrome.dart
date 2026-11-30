import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

final Logger _log = Logger('ReaderBars');

/// The system bars (status and navigation) of the phone.
///
/// A small interface so that tests can fake and check the calls.
abstract interface class SystemChromeGateway {
  /// Switches the system bars to [mode].
  Future<void> setMode(SystemUiMode mode);
}

/// [SystemChromeGateway] over `SystemChrome`.
final class PlatformSystemChrome implements SystemChromeGateway {
  /// Creates the gateway.
  const new();

  @override
  Future<void> setMode(SystemUiMode mode) =>
      SystemChrome.setEnabledSystemUIMode(mode);
}

/// The system bars the reader hides while reading (T-087); override in tests.
final Provider<SystemChromeGateway> systemChromeProvider =
    Provider<SystemChromeGateway>(
      (ref) => const PlatformSystemChrome(),
      name: 'systemChromeProvider',
    );

/// The state of the system bars of the reader (T-087): fullscreen reading
/// happens only on a phone; on a desktop the menu is always shown and
/// `SystemChrome` is not touched.
class ReaderBars {
  /// Creates the state over [_chrome]; the bars start hidden on a phone.
  new(this._chrome)
    : phone =
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;

  final SystemChromeGateway _chrome;

  /// Whether the reader runs on a phone.
  final bool phone;

  /// Whether the menu (the app bar and the system bars) is shown; phone only.
  bool menuVisible = false;

  /// The screen left through a menu button and is not back yet.
  bool away = false;

  /// Puts the system bars in the state of [menuVisible], or of [visible].
  void apply({bool? visible}) {
    if (!phone) return;
    final mode = (visible ?? menuVisible)
        ? SystemUiMode.edgeToEdge
        : SystemUiMode.immersiveSticky;
    unawaited(
      _chrome.setMode(mode).catchError((Object e, StackTrace s) {
        _log.warning('Switching the system bars failed', e, s);
      }),
    );
  }

  /// The screen is left (a menu button, the quiz): the bars are back to
  /// normal until [returned].
  void leave() {
    away = true;
    apply(visible: true);
  }

  /// The screen may be current again: if it was left, the bars go back to
  /// the state of the menu.
  void returned() {
    if (!away) return;
    away = false;
    apply();
  }

  /// The app came back from the background: Android may bring the bars back
  /// while it was away.
  void resumed() {
    if (!menuVisible && !away) apply();
  }
}
