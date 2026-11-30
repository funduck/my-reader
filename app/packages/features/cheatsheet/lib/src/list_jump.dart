import 'dart:async';

import 'package:features_common/features_common.dart';
import 'package:material_ui/material_ui.dart';

/// Where the jump button of a long list takes the reader.
enum JumpTarget {
  /// To the first row.
  start,

  /// To the end of the list, the "Read" button.
  end,
}

/// The button's target for a list scrolled to [pixels] whose extent is
/// [maxScrollExtent]; null when the list fits the screen (no button).
///
/// At the very top the button leads to the end, anywhere else to the start.
JumpTarget? jumpTargetFor({
  required double pixels,
  required double maxScrollExtent,
}) {
  if (maxScrollExtent <= 0) return null;
  return pixels <= 0.5 ? JumpTarget.end : JumpTarget.start;
}

/// The scroll controller of the list and the target of the jump button.
///
/// The screen owns it (one per screen) and disposes it. [target] follows the
/// scroll metrics of the list, which the screen forwards from a
/// `NotificationListener` through [onNotification].
class ListJump {
  /// Controller of the list the button belongs to.
  final ScrollController controller = ScrollController();

  /// Where the button leads now; null hides it.
  final ValueNotifier<JumpTarget?> target = ValueNotifier(null);

  /// Updates [target] from a scroll or metrics notification; never stops the
  /// notification.
  bool onNotification(Notification notification) {
    final metrics = switch (notification) {
      ScrollMetricsNotification(:final metrics) => metrics,
      ScrollNotification(:final metrics) => metrics,
      _ => null,
    };
    if (metrics != null && metrics.axis == Axis.vertical) {
      target.value = jumpTargetFor(
        pixels: metrics.pixels,
        maxScrollExtent: metrics.maxScrollExtent,
      );
    }
    return false;
  }

  /// Scrolls to where [target] points.
  ///
  /// The list builds its rows lazily, so the extent to the end is an
  /// estimate: after the animation the list is pushed on until it is really
  /// at the end.
  Future<void> jump() async {
    final to = target.value;
    if (to == null || !controller.hasClients) return;
    const duration = Duration(milliseconds: 300);
    switch (to) {
      case JumpTarget.start:
        await controller.animateTo(
          0,
          duration: duration,
          curve: Curves.easeOut,
        );
      case JumpTarget.end:
        await controller.animateTo(
          controller.position.maxScrollExtent,
          duration: duration,
          curve: Curves.easeOut,
        );
        await _settleAtEnd();
    }
  }

  Future<void> _settleAtEnd() async {
    for (var i = 0; i < 10 && controller.hasClients; i++) {
      final position = controller.position;
      if (position.pixels >= position.maxScrollExtent - 0.5) return;
      position.jumpTo(position.maxScrollExtent);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  /// Releases the controller and the notifier.
  void dispose() {
    controller.dispose();
    target.dispose();
  }
}

/// The floating button of the list: "to the end" at the top of the list,
/// "to the start" elsewhere; absent while the list fits the screen.
class ListJumpButton extends StatelessWidget {
  /// Creates the button over [jump].
  const new({required this.jump, super.key});

  /// The list controller the button drives.
  final ListJump jump;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<JumpTarget?>(
      valueListenable: jump.target,
      builder: (context, target, _) {
        if (target == null) return const SizedBox.shrink();
        final toEnd = target == JumpTarget.end;
        final l10n = AppLocalizations.of(context);
        return FloatingActionButton.small(
          key: const Key('cheatsheet-jump'),
          tooltip: toEnd
              ? l10n.cheatsheetJumpToEnd
              : l10n.cheatsheetJumpToStart,
          onPressed: () => unawaited(jump.jump()),
          child: Icon(toEnd ? Icons.arrow_downward : Icons.arrow_upward),
        );
      },
    );
  }
}
