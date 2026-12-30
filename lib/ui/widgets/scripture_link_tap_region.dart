import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/input_controller.dart' show ScriptureReference;
import '../../domain/scripture_text_parser.dart';
import 'scripture_link_editing_controller.dart';

/// Detects taps on live scripture links inside a text field without taking
/// part in the editing gesture arena.
///
/// Because the wrapped field keeps every normal behaviour, tapping still
/// places the caret, dragging scrolls or selects and long-pressing selects a
/// word. When a single short tap lands on a recognised reference while live
/// links are on, [onReferenceTap] is called with that reference on pointer up.
class ScriptureLinkTapRegion extends StatefulWidget {
  /// Creates a tap region around a scripture link editing field.
  const ScriptureLinkTapRegion({
    required this.controller,
    required this.focusNode,
    required this.onReferenceTap,
    required this.child,
    super.key,
  });

  /// The field's controller; provides the text, links flag and book list.
  final ScriptureLinkEditingController controller;

  /// The field's focus node, used to locate the rendered editable text.
  final FocusNode focusNode;

  /// Called when a tap lands on a recognised reference while live links are
  /// on.
  final ValueChanged<ScriptureReference> onReferenceTap;

  /// A text field bound to [controller] and [focusNode].
  final Widget child;

  @override
  State<ScriptureLinkTapRegion> createState() => _ScriptureLinkTapRegionState();
}

class _ScriptureLinkTapRegionState extends State<ScriptureLinkTapRegion> {
  /// Vertical touch slop around the painted text box; horizontal stays tight
  /// so punctuation right next to a link is never treated as part of it.
  static const double _verticalSlop = 4;

  int? _pointer;
  Offset? _downPosition;
  Duration? _downTime;
  ScriptureReference? _candidate;

  /// Returns the reference painted under the global pointer [position], or
  /// `null` when the point is not on a live link.
  ScriptureReference? _referenceAt(Offset position) {
    final controller = widget.controller;
    if (!controller.liveLinks || controller.books.isEmpty) return null;
    final text = controller.value.text;
    if (text.isEmpty) return null;
    final editable = widget.focusNode.context
        ?.findAncestorStateOfType<EditableTextState>();
    final render = editable?.renderEditable;
    if (render == null || !render.hasSize) return null;
    final local = render.globalToLocal(position);
    final composing = controller.value.composing;
    for (final match in findScriptureReferences(text, controller.books)) {
      if (composing.isValid &&
          !composing.isCollapsed &&
          composing.start < match.end &&
          composing.end > match.start) {
        // The IME is still composing this reference: not committed yet.
        continue;
      }
      final boxes = render.getBoxesForSelection(
        TextSelection(baseOffset: match.start, extentOffset: match.end),
      );
      for (final box in boxes) {
        final rect = box.toRect();
        if (rect.width <= 0 || rect.height <= 0) continue;
        final hit = Rect.fromLTRB(
          rect.left,
          rect.top - _verticalSlop,
          rect.right,
          rect.bottom + _verticalSlop,
        );
        if (hit.contains(local)) return match.reference;
      }
    }
    return null;
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_pointer != null) return;
    if (event.buttons != kPrimaryButton) return;
    final reference = _referenceAt(event.position);
    if (reference == null) return;
    _pointer = event.pointer;
    _downPosition = event.position;
    _downTime = event.timeStamp;
    _candidate = reference;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final down = _downPosition;
    if (down != null && (event.position - down).distance > kTouchSlop) {
      // A drag, scroll or selection sweep is not a link tap.
      _clear();
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    final candidate = _candidate;
    final downTime = _downTime;
    final isTap =
        candidate != null &&
        downTime != null &&
        event.timeStamp - downTime <= kLongPressTimeout &&
        _referenceAt(event.position) == candidate;
    _clear();
    if (isTap) {
      widget.onReferenceTap(candidate);
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.pointer == _pointer) _clear();
  }

  void _clear() {
    _pointer = null;
    _downPosition = null;
    _downTime = null;
    _candidate = null;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _handlePointerUp,
      onPointerCancel: _handlePointerCancel,
      child: widget.child,
    );
  }
}
