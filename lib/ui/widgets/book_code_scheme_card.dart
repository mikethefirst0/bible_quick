import 'package:material_ui/material_ui.dart';

import '../../domain/book_code_search.dart';
import '../app_theme.dart';
import '../haptics.dart';
import '../motion.dart';
import '../../domain/models/book.dart';
import 'expressive_press.dart';

typedef _SchemeBranch = ({String letter, String bookName});

/// Compact visual branching diagram showing how the entered book-code [prefix]
/// continues into concrete book letters for [matchingBooks].
///
/// Only live continuations are rendered: the idle «Схема ввода сокращений»
/// example is not a permanent home row (G6) — its entry is a small text button
/// inside the input card that opens the full abbreviations sheet. The card can
/// be collapsed to its [Key]-addressable header (48 dp) so the home screen
/// keeps room for the input card and the keypad; [onTap] stays on the separate
/// «Все 66» action.
class BookCodeSchemeCard extends StatelessWidget {
  /// Creates a live continuation scheme for [prefix] and [matchingBooks].
  const BookCodeSchemeCard({
    required this.prefix,
    required this.matchingBooks,
    this.collapsed = false,
    this.onToggleCollapsed,
    this.onTap,
    super.key,
  });

  /// Entered book-code prefix.
  final String prefix;

  /// Candidate books matching [prefix].
  final List<Book> matchingBooks;

  /// Whether the branch diagram is hidden, leaving only the header row.
  final bool collapsed;

  /// Toggles [collapsed] when the header is tapped; `null` keeps the card
  /// always expanded and hides the chevron.
  final VoidCallback? onToggleCollapsed;

  /// Optional callback invoked by the «Все 66» action (e.g. to open the full
  /// list of book codes).
  final VoidCallback? onTap;

  List<_SchemeBranch> _continuationBranches(String normalizedPrefix) {
    return <_SchemeBranch>[
      for (final book in matchingBooks)
        () {
          final code = normalizeBookCode(book.code);
          final suffix = code.startsWith(normalizedPrefix)
              ? code.substring(normalizedPrefix.length)
              : code;
          return (letter: suffix.isEmpty ? '✓' : suffix, bookName: book.name);
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (matchingBooks.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final normalizedPrefix = normalizeBookCode(prefix);
    final (rootLetter, branches) = (
      normalizedPrefix,
      _continuationBranches(normalizedPrefix),
    );

    final useTwoColumns = branches.length >= 4;
    final rowCount = useTwoColumns
        ? (branches.length + 1) ~/ 2
        : branches.length;
    final title = 'Продолжения для «$rootLetter» (${branches.length})';
    final semanticsSummary = branches
        .map((b) => '${b.letter} — ${b.bookName}')
        .join(', ');
    final semanticsLabel =
        'Схема продолжений для $rootLetter: $semanticsSummary';
    const cardKey = Key('book_continuation_scheme_card');
    const toggleKey = Key('continuation_scheme_toggle');
    final reduceMotion = AppMotion.reduceMotionOf(context);
    final expandDuration = AppMotion.resolveDuration(
      AppMotion.defaultSpatialDuration,
      reduceMotion: reduceMotion,
    );
    final expandCurve = AppMotion.resolveCurve(
      AppMotion.defaultSpatialCurve,
      reduceMotion: reduceMotion,
    );

    final header = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: <Widget>[
          Expanded(
            child: HapticPress(
              kind: HapticKind.selection,
              enabled: onToggleCollapsed != null,
              child: InkWell(
                key: toggleKey,
                onTap: onToggleCollapsed,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.xs,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (onToggleCollapsed != null)
                        Icon(
                          collapsed ? Icons.expand_more_rounded : Icons.expand_less_rounded,
                          size: 18,
                          color: colorScheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (onTap != null)
            TextButton(
              key: const Key('scheme_all_books_button'),
              onPressed: onTap,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'Все 66',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    final body = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: 36,
                  minHeight: 36,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: AppRadii.mediumAll,
                  border: Border.all(color: colorScheme.primary),
                ),
                child: Text(
                  rootLetter,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: useTwoColumns ? 24 : 32,
              child: CustomPaint(
                painter: _SchemeBranchPainter(
                  branchCount: rowCount,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var r = 0; r < rowCount; r++)
                    Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      child: useTwoColumns
                          ? Row(
                              children: <Widget>[
                                Expanded(
                                  child: _buildBranchItem(
                                    theme: theme,
                                    colorScheme: colorScheme,
                                    branch: branches[r],
                                    compact: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: r + rowCount < branches.length
                                      ? _buildBranchItem(
                                          theme: theme,
                                          colorScheme: colorScheme,
                                          branch: branches[r + rowCount],
                                          compact: true,
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            )
                          : _buildBranchItem(
                              theme: theme,
                              colorScheme: colorScheme,
                              branch: branches[r],
                              compact: false,
                            ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final card = Card(
      key: cardKey,
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          header,
          AnimatedSize(
            duration: expandDuration,
            curve: expandCurve,
            alignment: Alignment.topCenter,
            child: collapsed ? const SizedBox.shrink() : body,
          ),
        ],
      ),
    );

    return Semantics(
      button: onTap != null,
      label: semanticsLabel,
      child: onTap == null
          ? card
          : ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: card,
            ),
    );
  }

  Widget _buildBranchItem({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required _SchemeBranch branch,
    required bool compact,
  }) {
    return Row(
      children: <Widget>[
        Container(
          constraints: BoxConstraints(
            minWidth: compact ? 24 : 28,
            minHeight: 24,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh,
            borderRadius: AppRadii.smallAll,
          ),
          child: Text(
            branch.letter,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
        ),
        SizedBox(width: compact ? 4 : 8),
        if (!compact) ...<Widget>[
          Text(
            '—',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            branch.bookName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

class _SchemeBranchPainter extends CustomPainter {
  const _SchemeBranchPainter({required this.branchCount, required this.color});

  final int branchCount;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (branchCount <= 0 || size.width <= 0 || size.height <= 0) {
      return;
    }

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final midX = size.width * 0.45;
    final midY = size.height / 2;
    final band = size.height / branchCount;
    final firstY = band * 0.5;
    final lastY = size.height - firstY;

    canvas.drawLine(Offset(0, midY), Offset(midX, midY), linePaint);
    canvas.drawLine(Offset(midX, firstY), Offset(midX, lastY), linePaint);

    final endX = size.width - 2.5;
    for (var i = 0; i < branchCount; i++) {
      final y = (i + 0.5) * band;
      canvas.drawLine(Offset(midX, y), Offset(endX, y), linePaint);
      canvas.drawCircle(Offset(endX, y), 2.0, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SchemeBranchPainter oldDelegate) {
    return oldDelegate.branchCount != branchCount || oldDelegate.color != color;
  }
}
