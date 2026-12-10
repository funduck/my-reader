import 'dart:async';
import 'dart:math' as math;

import 'package:core/domain_books.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_api/reader_api.dart';

import 'block_view.dart';
import 'chapter_state.dart';
import 'highlight_pulse.dart';
import 'highlights.dart';
import 'image_size.dart';
import 'pagination.dart';
import 'position.dart';
import 'reader_style.dart';
import 'simple_reader_engine.dart';

/// How long a page turn by a tap or a key takes.
const Duration pageTurnDuration = Duration(milliseconds: 250);

/// Height of the line with the page number under the pages.
const double pageFooterHeight = 28;

/// A chapter cut into pages turned sideways (B-016).
///
/// The chapter is measured as one column of blocks ([ChapterLayout]) and cut
/// at line boundaries; a page is a window `[top, bottom)` into that column,
/// drawn with the same [BlockView]s as the scrolled list and clipped below
/// its last line. A swipe, a tap on a side quarter (`ReaderView`) or a key
/// turns the page.
///
/// The swipe is read from raw pointer events and fed to the [PageView]'s
/// position, whose own drag is off: on a touch screen the text's horizontal
/// drag recognizer (`SelectableText`) wins every horizontal drag that starts
/// on a word. A touch also takes the focus from the text, so that the text
/// does not move its caret or show the magnifier under a swipe.
///
/// A page before the first and after the last stands for the previous and
/// the next chapter: settling on it switches the chapter.
class ChapterPages extends StatefulWidget {
  /// Creates the pages of [chapter] drawn with [style] and [highlights].
  const new({
    required this.engine,
    required this.chapter,
    required this.style,
    required this.highlights,
    required this.recentEpoch,
    required this.recentActive,
    super.key,
  });

  /// The engine that receives taps, selections and position changes.
  final SimpleReaderEngine engine;

  /// The chapter shown.
  final ChapterState chapter;

  /// Colours and sizes.
  final ReaderStyle style;

  /// Highlights and marks of the blocks of [chapter].
  final ChapterHighlights highlights;

  /// Changes whenever the `recent` highlights change (T-124).
  final int recentEpoch;

  /// Whether any `recent` highlight exists, so the pulse runs.
  final bool recentActive;

  @override
  State<ChapterPages> createState() => _ChapterPagesState();
}

/// What the layout depends on; a change re-measures the chapter.
typedef _LayoutKey = ({
  double width,
  double pageHeight,
  String? fontFamily,
  double fontSize,
  double lineHeight,
  double padding,
  double verticalPadding,
  TextEnvironment environment,
});

class _ChapterPagesState extends State<ChapterPages>
    with SingleTickerProviderStateMixin
    implements ViewportBridge {
  late final VoidCallback _detach;
  final FocusNode _focus = FocusNode(debugLabel: 'ReaderPages');
  int? _swipePointer;
  Offset? _swipeStart;
  VelocityTracker? _tracker;
  Drag? _drag;
  Map<String, Size?>? _natural;
  ChapterLayout? _layout;
  _LayoutKey? _layoutKey;
  PageController? _controller;
  int _generation = 0;

  /// The page of the chapter on screen.
  int _page = 0;

  /// The line the reader is at: the top of the page they turned to, or the
  /// place the chapter opened at. A new layout shows the page with this
  /// line; only a page turn moves it. Taking the top of the page on screen
  /// instead would move the place back at every new layout: a shorter page
  /// for a few frames (the system bars when the app comes back on Android)
  /// starts at an earlier line, and the page with that line in the old
  /// layout is the previous one.
  BlockPosition? _anchor;

  late final AnimationController _pulseClock = AnimationController(
    vsync: this,
    duration: recentPulseDuration,
    animationBehavior: AnimationBehavior.preserve,
  );
  late final RecentPulse _pulse = RecentPulse(_pulseClock);

  bool get _hasPrevious => (widget.chapter.ref?.index ?? 0) > 0;

  bool get _hasNext => widget.chapter.ref != null && !widget.chapter.isLast;

  int get _lead => _hasPrevious ? 1 : 0;

  @override
  void initState() {
    super.initState();
    if (widget.recentActive) _pulseClock.forward(from: 0);
    _detach = widget.engine.attachView(this);
    unawaited(_loadImages());
  }

  @override
  void didUpdateWidget(ChapterPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recentEpoch == widget.recentEpoch) return;
    if (widget.recentActive) {
      _pulseClock.forward(from: 0);
    } else {
      _pulseClock.value = 1;
    }
  }

  @override
  void dispose() {
    _drag?.cancel();
    _focus.dispose();
    _detach();
    _controller?.dispose();
    _pulseClock.dispose();
    super.dispose();
  }

  /// Reads the natural size of every image of the chapter: a page needs the
  /// height of an image before the image is drawn.
  Future<void> _loadImages() async {
    final sources = <String>{};
    void collect(Block block) {
      switch (block) {
        case ImageBlock(:final src):
          sources.add(src);
        case QuoteBlock(:final blocks):
          blocks.forEach(collect);
        default:
      }
    }

    widget.chapter.document.blocks.forEach(collect);
    if (sources.isEmpty) {
      _natural = const {};
      return;
    }
    final natural = <String, Size?>{};
    for (final src in sources) {
      try {
        natural[src] = imageSizeOf(await widget.engine.loadResource(src));
      } on Exception {
        natural[src] = null;
      }
    }
    if (mounted) setState(() => _natural = natural);
  }

  @override
  ({BlockPosition position, int? lineEnd})? visibleAt(double fraction) {
    final layout = _layout;
    if (layout == null) return null;
    final range = layout.page(_page.clamp(0, layout.pageCount - 1));
    var y = range.top + fraction * layout.pageHeight;
    // The reader's line, when it is lower on this page (a layout made for
    // a moment), is the top: the place saved now is the one to come back to.
    final anchor = _anchor;
    if (anchor != null) {
      final at = layout.yOf(anchor);
      if (at > y && at < range.bottom) y = at;
    }
    // Under the last line of the page: that line.
    if (y >= range.bottom) y = math.max(range.top, range.bottom - 0.5);
    return layout.positionAt(y);
  }

  @override
  bool turnPage(int delta) {
    final controller = _controller;
    final layout = _layout;
    if (controller == null || layout == null || !controller.hasClients) {
      return false;
    }
    final count = layout.pageCount + _lead + (_hasNext ? 1 : 0);
    final from = controller.page?.round() ?? _page + _lead;
    final to = (from + delta).clamp(0, count - 1);
    if (to == from) return false;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpToPage(to);
    } else {
      controller.animateToPage(
        to,
        duration: pageTurnDuration,
        curve: Curves.easeOut,
      );
    }
    return true;
  }

  /// Measures the chapter again when the page size, the font or the system
  /// text settings changed, keeping the reader's line ([_anchor]) in view.
  ChapterLayout _ensureLayout(_LayoutKey key, Map<String, Size?> natural) {
    final known = _layout;
    if (known != null && key == _layoutKey) return known;
    final anchor = _anchor ??= BlockPosition(
      widget.chapter.startBlock,
      widget.chapter.startOffset,
    );
    final layout = ChapterLayout.measure(
      document: widget.chapter.document,
      style: widget.style,
      environment: key.environment,
      width: key.width,
      pageHeight: key.pageHeight,
      images: natural,
    );
    _layout = layout;
    _layoutKey = key;
    _page = layout.pageAt(layout.yOf(anchor));
    final old = _controller;
    _controller = PageController(initialPage: _page + _lead);
    _generation++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old?.dispose();
      if (mounted) widget.engine.positionTouched();
    });
    return layout;
  }

  void _onPageChanged(int index) {
    final layout = _layout;
    if (layout == null) return;
    final page = index - _lead;
    if (page < 0 || page >= layout.pageCount || page == _page) return;
    setState(() {
      _page = page;
      _anchor = layout.positionAt(layout.page(page).top)?.position ?? _anchor;
    });
    widget.engine.positionTouched();
  }

  /// Settling on the page of the previous or the next chapter opens it.
  bool _onScrollEnd(ScrollEndNotification notification) {
    final layout = _layout;
    final page = _controller?.page;
    if (layout == null || page == null || notification.depth != 0) {
      return false;
    }
    final index = page.round();
    if ((page - index).abs() > 0.01) return false;
    if (index - _lead < 0) {
      unawaited(widget.engine.openPrevious());
    } else if (index - _lead >= layout.pageCount) {
      unawaited(widget.engine.openNext());
    }
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus) {
      return;
    }
    if (_swipePointer != null) {
      // A second finger: no swipe.
      _endSwipe(cancel: true);
      return;
    }
    _swipePointer = event.pointer;
    _swipeStart = event.position;
    _tracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
    if (!widget.engine.hasSelection) _focus.requestFocus();
  }

  void _onPointerMove(PointerMoveEvent event) {
    final start = _swipeStart;
    if (event.pointer != _swipePointer || start == null) return;
    _tracker?.addPosition(event.timeStamp, event.position);
    final drag = _drag;
    if (drag != null) {
      drag.update(
        DragUpdateDetails(
          sourceTimeStamp: event.timeStamp,
          globalPosition: event.position,
          delta: Offset(event.delta.dx, 0),
          primaryDelta: event.delta.dx,
        ),
      );
      return;
    }
    final moved = event.position - start;
    if (moved.distance <= kTouchSlop) return;
    final controller = _controller;
    // Mostly vertical, or a hold that selected text: not a swipe.
    if (moved.dx.abs() <= moved.dy.abs() ||
        widget.engine.hasSelection ||
        controller == null ||
        !controller.hasClients) {
      _endSwipe(cancel: true);
      return;
    }
    _drag =
        controller.position.drag(
          DragStartDetails(
            sourceTimeStamp: event.timeStamp,
            globalPosition: event.position,
          ),
          () => _drag = null,
        )..update(
          // The page follows the finger from where it went down.
          DragUpdateDetails(
            sourceTimeStamp: event.timeStamp,
            globalPosition: event.position,
            delta: Offset(moved.dx, 0),
            primaryDelta: moved.dx,
          ),
        );
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _swipePointer) return;
    _tracker?.addPosition(event.timeStamp, event.position);
    _endSwipe(cancel: false);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer == _swipePointer) _endSwipe(cancel: true);
  }

  void _endSwipe({required bool cancel}) {
    final drag = _drag;
    final velocity = _tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
    _swipePointer = null;
    _swipeStart = null;
    _tracker = null;
    _drag = null;
    if (drag == null) return;
    if (cancel) {
      drag.cancel();
    } else {
      drag.end(
        DragEndDetails(
          velocity: Velocity(pixelsPerSecond: Offset(velocity, 0)),
          primaryVelocity: velocity,
        ),
      );
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final int? delta;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.pageDown) {
      delta = 1;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.pageUp) {
      delta = -1;
    } else if (key == LogicalKeyboardKey.space) {
      delta = HardwareKeyboard.instance.isShiftPressed ? -1 : 1;
    } else {
      delta = null;
    }
    if (delta == null) return KeyEventResult.ignored;
    turnPage(delta);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    _pulse.reduceMotion = MediaQuery.disableAnimationsOf(context);
    final style = widget.style;
    final settings = style.settings;
    final padding = MediaQuery.paddingOf(context);
    final margin = settings.verticalPadding;
    final environment = TextEnvironment.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final natural = _natural;
        if (natural == null) return const SizedBox.expand();
        final width = math.min(constraints.maxWidth, style.maxColumnWidth);
        final pageHeight = math.max<double>(
          1,
          constraints.maxHeight -
              padding.top -
              padding.bottom -
              2 * margin -
              pageFooterHeight,
        );
        final layout = _ensureLayout((
          width: width,
          pageHeight: pageHeight,
          fontFamily: settings.fontFamily,
          fontSize: settings.fontSize,
          lineHeight: settings.lineHeight,
          padding: settings.horizontalPadding,
          verticalPadding: margin,
          environment: environment,
        ), natural);
        final images = PagedImages(natural: natural, pageHeight: pageHeight);
        final count = layout.pageCount + _lead + (_hasNext ? 1 : 0);
        return Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Column(
            children: [
              SizedBox(height: padding.top + margin),
              Expanded(
                child: Listener(
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: _onPointerCancel,
                  child: NotificationListener<ScrollEndNotification>(
                    onNotification: _onScrollEnd,
                    child: PageView.builder(
                      key: ValueKey(_generation),
                      controller: _controller,
                      // Swipes come from the listener above.
                      physics: const NeverScrollableScrollPhysics(),
                      allowImplicitScrolling: true,
                      itemCount: count,
                      onPageChanged: _onPageChanged,
                      itemBuilder: (context, i) {
                        final page = i - _lead;
                        if (page < 0) {
                          return _EdgePage(
                            label: 'Previous chapter',
                            style: style,
                            engine: widget.engine,
                          );
                        }
                        if (page >= layout.pageCount) {
                          return _EdgePage(
                            label: 'Next chapter',
                            style: style,
                            engine: widget.engine,
                          );
                        }
                        return _pageView(layout, page, images);
                      },
                    ),
                  ),
                ),
              ),
              SizedBox(height: margin),
              SizedBox(
                height: pageFooterHeight,
                child: Center(
                  child: Text(
                    '${_page + 1} / ${layout.pageCount}',
                    key: const Key('page-number'),
                    style: TextStyle(color: style.muted, fontSize: 12),
                  ),
                ),
              ),
              SizedBox(height: padding.bottom),
            ],
          ),
        );
      },
    );
  }

  /// Page [page]: the blocks it touches, shifted so that its top is at the
  /// top, clipped under its last line.
  Widget _pageView(ChapterLayout layout, int page, PagedImages images) {
    final range = layout.page(page);
    final engine = widget.engine;
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: layout.width,
        height: range.bottom - range.top,
        child: ClipRect(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (range.last >= range.first)
                Positioned(
                  top: layout.tops[range.first] - range.top,
                  left: 0,
                  right: 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var b = range.first; b <= range.last; b++)
                        BlockView(
                          block: widget.chapter.document.blocks[b],
                          index: b,
                          style: widget.style,
                          loadResource: engine.loadResource,
                          interactions: engine,
                          highlights: widget.highlights.forBlock(b),
                          marks: widget.highlights.marksForBlock(b),
                          onMarkTap: engine.markTapped,
                          pulse: _pulse,
                          pagedImages: images,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The page that stands for the previous or the next chapter.
class _EdgePage extends StatelessWidget {
  const new({required this.label, required this.style, required this.engine});

  final String label;
  final ReaderStyle style;
  final SimpleReaderEngine engine;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(color: style.muted)),
        ValueListenableBuilder<bool>(
          valueListenable: engine.switchFailed,
          builder: (context, failed, _) => failed
              ? Text(
                  'Could not open the chapter',
                  style: TextStyle(color: style.muted),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );
}
