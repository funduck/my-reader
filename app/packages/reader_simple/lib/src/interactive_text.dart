import 'dart:async';

import 'package:core/domain_books.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'highlight_plates.dart';
import 'highlights.dart';
import 'inline_span.dart';
import 'interactions.dart';
import 'keep_scroll.dart';
import 'reader_style.dart';

/// Label of the selection toolbar button that translates the selection.
const String translateLabel = 'Translate';

/// Label of the selection toolbar button that copies the selection.
const String copyLabel = 'Copy';

/// A selectable text that reports a ready selection (T-088).
///
/// Selecting is the standard behaviour of [SelectableText]: a hold selects the
/// word and shows the handles, the handles are dragged, a mouse drags or
/// double-clicks. A tap draws nothing. The selection is ready when the pointer
/// goes up after it changed; the intermediate changes are not reported. Then,
/// with `ReaderSettings.translateOnSelect`, the selection is reported at once
/// and collapsed; otherwise the toolbar shows "Translate" and "Copy".
///
/// A double tap with a finger selects nothing (taps will turn pages): for
/// [kDoubleTapTimeout] after a finger tap the text takes no touches, so the
/// second tap never reaches the recognizer of [SelectableText]. A mouse is not
/// affected.
class InteractiveText extends StatefulWidget {
  /// Creates the text of [target] with [inlines] drawn in [style].
  const new({
    required this.target,
    required this.inlines,
    required this.readerStyle,
    required this.highlights,
    required this.pulse,
    required this.style,
    required this.align,
    required this.interactions,
    super.key,
  });

  /// The text block (or part of it) and its place in the chapter.
  final TextTarget target;

  /// The content of [target].
  final List<Inline> inlines;

  /// Colours and settings of the reader.
  final ReaderStyle readerStyle;

  /// Highlight ranges in `target.text`.
  final List<BlockHighlight> highlights;

  /// The opacity of the `recent` plates; `null` — full.
  final Animation<double>? pulse;

  /// Text style of the paragraph.
  final TextStyle style;

  /// Alignment of the lines.
  final TextAlign align;

  /// Receiver of taps and selections.
  final TextInteractions interactions;

  @override
  State<InteractiveText> createState() => _InteractiveTextState();
}

bool _isFinger(PointerDeviceKind kind) =>
    kind == PointerDeviceKind.touch || kind == PointerDeviceKind.stylus;

class _InteractiveTextState extends State<InteractiveText> {
  final FocusNode _focus = FocusNode(debugLabel: 'ReaderText');
  bool _selected = false;
  bool _armed = false;

  // Finger tap tracking for the double tap gate.
  final Set<int> _fingers = {};
  Offset? _tapDown;
  bool _tapLong = false;
  Timer? _tapHold;
  Timer? _gate;
  bool _gated = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  // A tap elsewhere takes the focus away and hides the selection, without a
  // selection-changed callback; the selection no longer counts.
  void _onFocus() {
    if (_focus.hasFocus) return;
    _disarm();
    _setSelected(false);
  }

  @override
  void dispose() {
    _disarm();
    _tapHold?.cancel();
    _gate?.cancel();
    _focus
      ..removeListener(_onFocus)
      ..dispose();
    if (_selected) {
      widget.interactions.selectionChanged(widget.target, active: false);
    }
    super.dispose();
  }

  EditableTextState? _editableState() {
    EditableTextState? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is EditableTextState) {
        found = e.state as EditableTextState;
        return;
      }
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    return found;
  }

  void _onDown(PointerDownEvent event) {
    if (!_isFinger(event.kind)) return;
    _fingers.add(event.pointer);
    _tapDown = event.position;
    // A second finger is never a tap.
    _tapLong = _fingers.length > 1;
    _tapHold?.cancel();
    _tapHold = Timer(kLongPressTimeout, () => _tapLong = true);
  }

  void _onMove(PointerMoveEvent event) {
    final down = _tapDown;
    if (down == null || !_fingers.contains(event.pointer)) return;
    if ((event.position - down).distance > kTouchSlop) _tapLong = true;
  }

  void _onUp(PointerUpEvent event) {
    if (!_fingers.remove(event.pointer)) return;
    final wasTap = !_tapLong && _fingers.isEmpty;
    _tapHold?.cancel();
    _tapHold = null;
    if (!wasTap) return;
    // A finger tap: the next touch within the double tap time is not for us.
    setState(() => _gated = true);
    _gate?.cancel();
    _gate = Timer(kDoubleTapTimeout, () {
      _gate = null;
      if (mounted) setState(() => _gated = false);
    });
  }

  void _onCancel(PointerCancelEvent event) {
    if (_fingers.remove(event.pointer)) _tapLong = true;
  }

  void _setSelected(bool value) {
    if (_selected == value) return;
    _selected = value;
    widget.interactions.selectionChanged(widget.target, active: value);
  }

  void _onSelectionChanged(
    TextSelection selection,
    SelectionChangedCause? cause,
  ) {
    _setSelected(!selection.isCollapsed);
    if (selection.isCollapsed) {
      _disarm();
    } else {
      _arm();
    }
  }

  // The selection is ready when a pointer goes up after it changed. The handles
  // live in the overlay, outside this widget, so the pointer is watched
  // globally while a selection is waiting.
  void _arm() {
    if (_armed) return;
    _armed = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  void _disarm() {
    if (!_armed) return;
    _armed = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
  }

  void _onPointer(PointerEvent event) {
    if (event is! PointerUpEvent && event is! PointerCancelEvent) return;
    _disarm();
    final mouse = !_isFinger(event.kind);
    // After the gesture recognizers of the same event have finished.
    scheduleMicrotask(() => _ready(mouse: mouse));
  }

  void _ready({required bool mouse}) {
    if (!mounted) return;
    final state = _editableState();
    if (state == null) return;
    final selection = state.textEditingValue.selection;
    if (selection.isCollapsed) return;
    if (widget.readerStyle.settings.translateOnSelect) {
      _translate(state, selection);
    } else if (mouse) {
      // A finger gets the toolbar from the framework.
      state.showToolbar();
    }
  }

  void _translate(EditableTextState state, TextSelection selection) {
    widget.interactions.textSelected(
      widget.target,
      selection.start,
      selection.end,
    );
    state
      ..userUpdateTextEditingValue(
        state.textEditingValue.copyWith(
          selection: const TextSelection.collapsed(offset: 0),
        ),
        SelectionChangedCause.toolbar,
      )
      ..hideToolbar();
  }

  Widget _menu(BuildContext context, EditableTextState state) {
    final selection = state.textEditingValue.selection;
    if (selection.isCollapsed ||
        widget.readerStyle.settings.translateOnSelect) {
      return const SizedBox.shrink();
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        ContextMenuButtonItem(
          label: translateLabel,
          onPressed: () => _translate(state, selection),
        ),
        ContextMenuButtonItem(
          label: copyLabel,
          onPressed: () => state.copySelection(SelectionChangedCause.toolbar),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    onPointerUp: _onUp,
    onPointerCancel: _onCancel,
    child: IgnorePointer(
      ignoring: _gated,
      child: KeepScroll(
        child: HighlightPlates(
          ranges: plateRanges(widget.highlights, widget.readerStyle),
          pulse: widget.pulse,
          // The pulse repaints the plates only: the text keeps its layer.
          child: RepaintBoundary(
            child: SelectableText.rich(
              inlineSpan(
                widget.inlines,
                widget.readerStyle,
                highlights: widget.highlights,
              ),
              style: widget.style,
              textAlign: widget.align,
              focusNode: _focus,
              onSelectionChanged: _onSelectionChanged,
              contextMenuBuilder: _menu,
            ),
          ),
        ),
      ),
    ),
  );
}
