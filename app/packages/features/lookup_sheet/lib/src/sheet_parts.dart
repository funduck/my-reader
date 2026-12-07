import 'dart:async';

import 'package:features_common/features_common.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import 'lookup_sheet.dart' show minLookupViewDuration;

/// Safe area, height limit and scrolling shared by both kinds of sheet.
class SheetFrame extends StatelessWidget {
  /// Creates the frame around [child].
  const new({required this.controller, required this.child, super.key});

  /// Controller of the enclosing draggable sheet, or `null`.
  final ScrollController? controller;

  /// The content of the sheet.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scroll = SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 24),
      child: child,
    );
    // In a draggable sheet its size is the sheet's, not the content's.
    if (controller != null) return SafeArea(top: false, child: scroll);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: scroll,
      ),
    );
  }
}

/// Calls `record` after the result has been shown for
/// [minLookupViewDuration].
///
/// Built only for a finished result, so the timer never runs during loading.
/// Keyed by the event id: a new result (another provider or mode) gets a new
/// timer, and leaving the tree cancels it. Used by words and phrases alike.
class RecordAfterView extends StatefulWidget {
  /// Creates the wrapper; [record] runs once the time is up.
  const new({required this.record, required this.child, super.key});

  /// Writes the lookup to the history.
  final Future<void> Function() record;

  /// The result shown.
  final Widget child;

  @override
  State<RecordAfterView> createState() => _RecordAfterViewState();
}

class _RecordAfterViewState extends State<RecordAfterView> {
  static final Logger _log = Logger('LookupSheet');

  Timer? _timer;
  Animation<double>? _routeAnimation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Closing the sheet starts an exit animation during which the content is
    // still mounted; the result is no longer "on screen" from its start.
    final animation = ModalRoute.of(context)?.animation;
    if (animation != _routeAnimation) {
      _routeAnimation?.removeStatusListener(_onRouteStatus);
      animation?.addStatusListener(_onRouteStatus);
      _routeAnimation = animation;
    }
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed) {
      _timer?.cancel();
    }
  }

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    _timer = Timer(minLookupViewDuration, () {
      unawaited(
        record().then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            _log.warning('Recording the lookup failed', error, stack);
          },
        ),
      );
    });
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Grey bars in place of the result while it loads.
class Skeleton extends StatelessWidget {
  /// Creates the skeleton; [widths] are the bars, [barsKey] the key of the
  /// column of bars.
  const new({
    this.widths = const [120, 260, 220, 180],
    this.barsKey = const Key('lookup-skeleton'),
    super.key,
  });

  /// Width of each bar.
  final List<double> widths;

  /// Key of the column of bars.
  final Key barsKey;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar(double width) => Container(
      width: width,
      height: 14,
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    return Semantics(
      label: AppLocalizations.of(context).lookupLoading,
      child: Column(
        key: barsKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final width in widths) bar(width)],
      ),
    );
  }
}

/// A line of text in place of a result, with an optional [action] below.
class Message extends StatelessWidget {
  /// Creates the message.
  const new({required this.text, this.action, super.key});

  /// What is said.
  final String text;

  /// A button under the text, if any.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    );
  }
}
