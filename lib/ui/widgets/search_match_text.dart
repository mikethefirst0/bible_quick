import 'package:material_ui/material_ui.dart';

import '../../domain/search_snippet.dart';

/// Tonal highlight style used for matched words in search results.
TextStyle searchMatchHighlightStyle(ColorScheme colorScheme) {
  return TextStyle(
    backgroundColor: colorScheme.primaryContainer,
    color: colorScheme.onPrimaryContainer,
    fontWeight: FontWeight.w700,
  );
}

/// Splits [text] into spans, highlighting words that match [queryTokens].
List<InlineSpan> buildSearchMatchSpans(
  String text,
  List<String> queryTokens,
  TextStyle highlightStyle, {
  TextStyle? baseStyle,
}) {
  final ranges = findHighlightRanges(text, queryTokens);
  if (ranges.isEmpty) {
    return <InlineSpan>[TextSpan(text: text, style: baseStyle)];
  }

  final highlightedStyle = baseStyle == null
      ? highlightStyle
      : baseStyle.merge(highlightStyle);
  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final range in ranges) {
    if (range.start > cursor) {
      spans.add(
        TextSpan(
          text: text.substring(cursor, range.start),
          style: baseStyle,
        ),
      );
    }
    spans.add(
      TextSpan(
        text: text.substring(range.start, range.end),
        style: highlightedStyle,
      ),
    );
    cursor = range.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }
  return spans;
}

/// Builds a [Text] that highlights words matching [queryTokens] while keeping
/// the plain [Text] widget when no search is active.
Text buildSearchHighlightedText({
  required String text,
  required List<String> queryTokens,
  required TextStyle highlightStyle,
  Key? key,
  TextStyle? style,
  TextAlign? textAlign,
  int? maxLines,
  TextOverflow? overflow,
}) {
  if (queryTokens.isEmpty) {
    return Text(
      text,
      key: key,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
  return Text.rich(
    TextSpan(
      children: buildSearchMatchSpans(text, queryTokens, highlightStyle),
    ),
    key: key,
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
  );
}
