import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../motion.dart';

/// Shows a magnified preview bubble above the wrapped key while it is held.
///
/// The wrapped button keeps its own tap and long-press handlers: a short tap
/// still commits on release, and holding only reveals the preview. The bubble
/// appears after [AppMotion.keyPreviewDelay] so it shows before the backspace
/// clear-all long press commits. Disabled keys never show a preview.
class KeyPreview extends StatefulWidget {
  /// Creates a [KeyPreview].
  const KeyPreview({
    required this.label,
    required this.child,
    this.enabled = true,
    super.key,
  });

  /// Text shown in the bubble: the key glyph (`А`, `5`, `:`, `-`) or the
  /// action label (`Очистить всё`, `Стереть`, `Открыть`).
  final String label;

  /// Whether holding the key shows the preview; disabled keys stay silent.
  final bool enabled;

  /// Wrapped key widget.
  final Widget child;

  @override
  State<KeyPreview> createState() => _KeyPreviewState();
}

class _KeyPreviewState extends State<KeyPreview> {
  static const double _glyphMinWidth = 56;
  static const double _glyphHeight = 56;
  static const double _pillMinWidth = 144;
  static const double _pillHeight = 48;

  Timer? _timer;
  OverlayEntry? _entry;
  Offset? _downPosition;

  bool get _isGlyph => widget.label.length <= 2;

  @override
  void didUpdateWidget(covariant KeyPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || widget.label != oldWidget.label) {
      _hide();
    }
  }

  @override
  void dispose() {
    _hide();
    super.dispose();
  }

  void _handleDown(PointerDownEvent event) {
    if (!widget.enabled || widget.label.isEmpty) {
      return;
    }
    _downPosition = event.position;
    _timer?.cancel();
    _timer = Timer(AppMotion.keyPreviewDelay, _show);
  }

  void _handleMove(PointerMoveEvent event) {
    final down = _downPosition;
    if (down != null && (event.position - down).distance > kTouchSlop) {
      _hide();
    }
  }

  void _hide() {
    _timer?.cancel();
    _timer = null;
    _downPosition = null;
    final entry = _entry;
    _entry = null;
    if (entry == null) {
      return;
    }
    // Safe during build and dispose: remove() defers the overlay rebuild to
    // the end of the frame when called while the tree is being built.
    entry.remove();
    entry.dispose();
  }

  void _show() {
    _timer = null;
    if (!mounted || !widget.enabled) {
      return;
    }
    final overlay = Overlay.maybeOf(context);
    final box = context.findRenderObject();
    if (overlay == null || box is! RenderBox || !box.hasSize) {
      return;
    }
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final media = MediaQuery.of(context);
    final width = math.max(anchor.width, _isGlyph ? _glyphMinWidth : _pillMinWidth);
    final height = _isGlyph ? _glyphHeight : _pillHeight;
    final minTop = media.padding.top + AppSpacing.sm;
    final maxLeft = math.max(
      AppSpacing.sm,
      media.size.width - width - AppSpacing.sm,
    );
    final left = (anchor.center.dx - width / 2)
        .clamp(AppSpacing.sm, maxLeft)
        .toDouble();
    final top = math.max(minTop, anchor.top - height - AppSpacing.sm);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    // Dark themes keep the bubble on the control tone with an outline instead
    // of the pale M3 inverse surface; light themes keep the dark ink pill.
    final bubbleColor = isDark
        ? scheme.surfaceContainerHigh
        : scheme.inverseSurface;
    final textColor = isDark ? scheme.onSurface : scheme.onInverseSurface;
    final style = (_isGlyph
            ? theme.textTheme.headlineSmall
            : theme.textTheme.titleMedium)
        ?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w700,
        );
    final entry = OverlayEntry(
      builder: (BuildContext context) {
        return Positioned(
          left: left,
          top: top,
          width: width,
          height: height,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Material(
                key: const Key('key_preview_bubble'),
                color: bubbleColor,
                elevation: isDark ? AppElevation.overlay : AppElevation.flat,
                shape: isDark
                    ? RoundedRectangleBorder(
                        borderRadius: AppRadii.largeAll,
                        side: BorderSide(color: scheme.outlineVariant),
                      )
                    : null,
                borderRadius: isDark ? null : AppRadii.largeAll,
                clipBehavior: Clip.antiAlias,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        style: style,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _handleDown,
      onPointerMove: _handleMove,
      onPointerUp: (_) => _hide(),
      onPointerCancel: (_) => _hide(),
      child: widget.child,
    );
  }
}
