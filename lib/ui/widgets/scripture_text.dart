import 'package:material_ui/material_ui.dart';

import '../../domain/input_controller.dart';
import '../../domain/models/book.dart';
import '../../domain/scripture_text_parser.dart';
import '../app_theme.dart';

/// Renders free-form text where recognized scripture references are normalized
/// and displayed as tappable links with a 48dp touch target.
class ScriptureText extends StatelessWidget {
  /// Creates a [ScriptureText].
  const ScriptureText({
    required this.text,
    required this.books,
    required this.onOpenReference,
    this.style,
    this.linkStyle,
    this.referenceKeyPrefix = 'scripture_reference',
    super.key,
  });

  /// Source text containing plain words and optional scripture references.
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = style ?? theme.textTheme.bodyMedium!;
    final effectiveLinkStyle =
        linkStyle ??
        baseStyle.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.underline,
          decorationColor: theme.colorScheme.primary,
        );
    final parsed = parseScriptureText(text, books);
    final spans = <InlineSpan>[];
    var referenceOrdinal = 0;

    for (final token in parsed.tokens) {
      final reference = token.reference;
      if (reference == null) {
        if (token.text.isNotEmpty) {
          spans.add(TextSpan(text: token.text));
        }
        continue;
      }

      final key = Key(
        '${referenceKeyPrefix}_${reference.book.id}_'
        '${reference.chapter}_${reference.verse ?? 0}_$referenceOrdinal',
      );
      referenceOrdinal++;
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
                child: Text(token.text, style: effectiveLinkStyle),
              ),
            ),
          ),
        ),
      );
    }

    if (spans.isEmpty) {
      spans.add(const TextSpan(text: ''));
    }

    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}
