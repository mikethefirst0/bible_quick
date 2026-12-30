import 'package:material_ui/material_ui.dart';

import '../../domain/input_controller.dart';
import '../../domain/models/book.dart';
import '../../domain/scripture_text_parser.dart';
import '../../domain/search_snippet.dart';
import '../../domain/text_normalizer.dart';
import '../app_theme.dart';
import '../tabular_figures.dart';
import 'search_match_text.dart';

/// Renders personal record text with light block/inline markup:
/// `# ` headings, `- ` bullet lists, `1. ` numbered lists, `**bold**` and
/// `*italic*`. Scripture references stay normalized and tappable.
class RecordFormattedText extends StatelessWidget {
  /// Creates a [RecordFormattedText].
  const RecordFormattedText({
    required this.text,
    required this.books,
    required this.onOpenReference,
    this.style,
    this.linkStyle,
    this.referenceKeyPrefix = 'scripture_reference',
    this.interactiveLinks = true,
    this.highlightQuery = '',
    super.key,
  });

  /// Source text with markup, newlines, and optional scripture references.
  final String text;

  /// Canonical book catalogue used to resolve abbreviations.
  final List<Book> books;

  /// Called when the user taps a normalized scripture link.
  final ValueChanged<ScriptureReference> onOpenReference;

  /// Base text style for plain fragments.
  final TextStyle? style;

  /// Optional style override for interactive links.
  final TextStyle? linkStyle;

  /// Prefix for keys assigned to interactive links.
  final String referenceKeyPrefix;

  /// When `false`, scripture references are rendered as plain inline text
  /// (no accent, no underline, no separate tap targets). Used for read-only
  /// previews and when the «Ссылки на стихи в записях» setting is off.
  final bool interactiveLinks;

  /// Active record search query whose matching words are highlighted.
  final String highlightQuery;

  static final RegExp _headingPattern = RegExp(r'^(#{1,3})\s+(.*)$');
  static final RegExp _bulletPattern = RegExp(r'^[-*•]\s+(.*)$');
  static final RegExp _numberedPattern = RegExp(r'^(\d{1,2})[.)]\s+(.*)$');
  static final RegExp _inlinePattern = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = style ?? theme.textTheme.bodyMedium!;
    final highlightTokens = tokenizeSearchQuery(highlightQuery);
    final highlightStyle = searchMatchHighlightStyle(theme.colorScheme);
    // Reference links always use tabular digits: they carry chapter:verse
    // numbers and must not jitter while the note is edited.
    final effectiveLinkStyle =
        (linkStyle ??
                baseStyle.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: theme.colorScheme.primary,
                ))
            .withTabularFigures!;
    final ordinal = _OrdinalCounter();
    final lines = text.split('\n');
    final blocks = <Widget>[];

    for (final rawLine in lines) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) {
        blocks.add(const SizedBox(height: 8));
        continue;
      }

      final heading = _headingPattern.firstMatch(line);
      if (heading != null) {
        final level = heading.group(1)!.length;
        final headingStyle = switch (level) {
          1 => theme.textTheme.titleLarge!,
          2 => theme.textTheme.titleMedium!,
          _ => theme.textTheme.titleSmall!,
        };
        final lineStyle = baseStyle.merge(
          headingStyle.copyWith(fontWeight: FontWeight.w700),
        );
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.xs,
              bottom: AppSpacing.xs,
            ),
            child: Text.rich(
              TextSpan(
                style: lineStyle,
                children: _inlineSpans(
                  lineStyle,
                  heading.group(2)!,
                  effectiveLinkStyle,
                  ordinal,
                  highlightTokens,
                  highlightStyle,
                ),
              ),
            ),
          ),
        );
        continue;
      }

      final bullet = _bulletPattern.firstMatch(line);
      if (bullet != null) {
        blocks.add(
          _listRow(
            marker: '•',
            markerWidth: 20,
            lineStyle: baseStyle,
            content: bullet.group(1)!,
            effectiveLinkStyle: effectiveLinkStyle,
            ordinal: ordinal,
            highlightTokens: highlightTokens,
            highlightStyle: highlightStyle,
          ),
        );
        continue;
      }

      final numbered = _numberedPattern.firstMatch(line);
      if (numbered != null) {
        blocks.add(
          _listRow(
            marker: '${numbered.group(1)}.',
            markerWidth: 28,
            lineStyle: baseStyle,
            content: numbered.group(2)!,
            effectiveLinkStyle: effectiveLinkStyle,
            ordinal: ordinal,
            highlightTokens: highlightTokens,
            highlightStyle: highlightStyle,
          ),
        );
        continue;
      }

      blocks.add(
        Text.rich(
          TextSpan(
            style: baseStyle,
            children: _inlineSpans(
              baseStyle,
              line,
              effectiveLinkStyle,
              ordinal,
              highlightTokens,
              highlightStyle,
            ),
          ),
        ),
      );
    }

    if (blocks.isEmpty) {
      blocks.add(Text.rich(TextSpan(style: baseStyle, text: '')));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: blocks,
    );
  }

  Widget _listRow({
    required String marker,
    required double markerWidth,
    required TextStyle lineStyle,
    required String content,
    required TextStyle effectiveLinkStyle,
    required _OrdinalCounter ordinal,
    required List<String> highlightTokens,
    required TextStyle highlightStyle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: markerWidth,
          child: Text(marker, style: lineStyle),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: lineStyle,
              children: _inlineSpans(
                lineStyle,
                content,
                effectiveLinkStyle,
                ordinal,
                highlightTokens,
                highlightStyle,
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<InlineSpan> _inlineSpans(
    TextStyle baseStyle,
    String content,
    TextStyle effectiveLinkStyle,
    _OrdinalCounter ordinal,
    List<String> highlightTokens,
    TextStyle highlightStyle,
  ) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _inlinePattern.allMatches(content)) {
      if (match.start > cursor) {
        spans.addAll(
          _plainSpans(
            content.substring(cursor, match.start),
            const TextStyle(),
            effectiveLinkStyle,
            ordinal,
            highlightTokens,
            highlightStyle,
          ),
        );
      }
      final bold = match.group(1);
      final italic = match.group(2);
      final runText = bold ?? italic ?? '';
      final runStyle = bold != null
          ? const TextStyle(fontWeight: FontWeight.w700)
          : const TextStyle(fontStyle: FontStyle.italic);
      if (runText.isNotEmpty) {
        spans.addAll(
          _plainSpans(
            runText,
            runStyle,
            effectiveLinkStyle,
            ordinal,
            highlightTokens,
            highlightStyle,
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < content.length) {
      spans.addAll(
        _plainSpans(
          content.substring(cursor),
          const TextStyle(),
          effectiveLinkStyle,
          ordinal,
          highlightTokens,
          highlightStyle,
        ),
      );
    }
    if (spans.isEmpty) {
      spans.add(const TextSpan(text: ''));
    }
    return spans;
  }

  List<InlineSpan> _plainSpans(
    String fragment,
    TextStyle runStyle,
    TextStyle effectiveLinkStyle,
    _OrdinalCounter ordinal,
    List<String> highlightTokens,
    TextStyle highlightStyle,
  ) {
    final spans = <InlineSpan>[];
    final parsed = parseScriptureText(fragment, books);
    for (final token in parsed.tokens) {
      final reference = token.reference;
      if (reference == null) {
        if (token.text.isNotEmpty) {
          spans.addAll(
            buildSearchMatchSpans(
              token.text,
              highlightTokens,
              highlightStyle,
              baseStyle: runStyle,
            ),
          );
        }
        continue;
      }
      if (!interactiveLinks) {
        spans.addAll(
          buildSearchMatchSpans(
            token.text,
            highlightTokens,
            highlightStyle,
            baseStyle: runStyle,
          ),
        );
        continue;
      }
      final isMatchedReference =
          highlightTokens.isNotEmpty &&
          findHighlightRanges(token.text, highlightTokens).isNotEmpty;
      final linkStyleForRun = isMatchedReference
          ? effectiveLinkStyle.merge(runStyle).merge(highlightStyle)
          : effectiveLinkStyle.merge(runStyle);
      final key = Key(
        '${referenceKeyPrefix}_${reference.book.id}_'
        '${reference.chapter}_${reference.verse ?? 0}_${ordinal.value}',
      );
      ordinal.value++;
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Semantics(
            link: true,
            label: '${token.text}. Открыть стих',
            onTap: () => onOpenReference(reference),
            excludeSemantics: true,
            child: InkWell(
              key: key,
              borderRadius: BorderRadius.circular(8),
              onTap: () => onOpenReference(reference),
              child: Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Text(token.text, style: linkStyleForRun),
              ),
            ),
          ),
        ),
      );
    }
    return spans;
  }
}

class _OrdinalCounter {
  int value = 0;
}
