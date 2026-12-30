import 'package:material_ui/material_ui.dart';

import '../../domain/models/book.dart';
import '../../domain/scripture_text_parser.dart';

/// A [TextEditingController] that paints recognised scripture references as
/// live links while the text is being edited.
///
/// References such as `MF 6 33`, `Матфея 6:33` or a range `MF 1 2-4` get the
/// accent colour and an underline as soon as they are typed. Only colour and
/// underline are added, so glyph advances stay the same and the text never
/// reflows while the caret moves through a reference. The controller never
/// rewrites the value: raw text, selection and the IME composing range keep
/// working exactly as with a plain controller. When [liveLinks] is off (or
/// there are no books), the default spans are built.
///
/// The spans deliberately carry no gesture recognizers: Flutter's editable
/// text only supports recognizers in read-only fields. Taps on links are
/// detected from pointer positions by `ScriptureLinkTapRegion`.
class ScriptureLinkEditingController extends TextEditingController {
  /// Creates a controller with live scripture links.
  ScriptureLinkEditingController({
    super.text,
    required this.books,
    this.liveLinks = true,
  });

  /// Canonical book catalogue used to resolve abbreviations. Call
  /// [refreshLinks] after replacing it.
  List<Book> books;

  /// Whether recognised references are painted as accent links. Call
  /// [refreshLinks] after changing it.
  bool liveLinks;

  /// Rebuilds the styled spans after [books] or [liveLinks] changed. Safe to
  /// call when nothing changed.
  void refreshLinks() => notifyListeners();

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final text = value.text;
    if (!liveLinks || books.isEmpty || text.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final matches = findScriptureReferences(text, books);
    if (matches.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    // The composing range is the word the IME is still editing: keep the
    // platform underline there and do not paint it as a link until it is
    // committed, exactly like the default controller does.
    final composing =
        withComposing &&
            value.isComposingRangeValid &&
            !value.composing.isCollapsed
        ? value.composing
        : null;
    final primary = Theme.of(context).colorScheme.primary;
    // Only colour and underline: glyph advances stay the same, so text does
    // not reflow and the cursor does not jump while a reference is typed.
    final linkStyle = TextStyle(
      color: primary,
      decoration: TextDecoration.underline,
      decorationColor: primary,
    );
    final composingStyle =
        style?.merge(const TextStyle(decoration: TextDecoration.underline)) ??
        const TextStyle(decoration: TextDecoration.underline);

    final spans = <InlineSpan>[];

    void addPlain(int start, int end) {
      if (end <= start) return;
      if (composing == null ||
          composing.end <= start ||
          composing.start >= end) {
        spans.add(TextSpan(text: text.substring(start, end)));
        return;
      }
      final composeStart = composing.start.clamp(start, end);
      final composeEnd = composing.end.clamp(start, end);
      if (composeStart > start) {
        spans.add(TextSpan(text: text.substring(start, composeStart)));
      }
      if (composeEnd > composeStart) {
        spans.add(
          TextSpan(
            text: text.substring(composeStart, composeEnd),
            style: composingStyle,
          ),
        );
      }
      if (end > composeEnd) {
        spans.add(TextSpan(text: text.substring(composeEnd, end)));
      }
    }

    var cursor = 0;
    for (final match in matches) {
      if (match.start > cursor) {
        addPlain(cursor, match.start);
      }
      final insideComposing =
          composing != null &&
          composing.start < match.end &&
          composing.end > match.start;
      if (insideComposing) {
        addPlain(match.start, match.end);
      } else {
        spans.add(
          TextSpan(
            text: text.substring(match.start, match.end),
            style: linkStyle,
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      addPlain(cursor, text.length);
    }

    return TextSpan(style: style, children: spans);
  }
}
