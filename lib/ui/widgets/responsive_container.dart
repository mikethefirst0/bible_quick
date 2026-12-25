import 'package:material_ui/material_ui.dart';

/// Viewport width threshold for tablet-sized centered content layouts.
const double kTabletBreakpoint = 700.0;

/// Viewport width threshold where [QuickInputScreen] switches to a side-by-side
/// desktop workspace with a persistent [NavigationRail].
const double kDesktopWorkspaceBreakpoint = 860.0;

/// Viewport width threshold where the desktop [NavigationRail] expands labels.
const double kDesktopExpandedRailBreakpoint = 1160.0;

/// Centers [child] horizontally on wide viewports and constrains it to [maxWidth].
class ResponsiveContainer extends StatelessWidget {
  /// Creates a [ResponsiveContainer].
  const ResponsiveContainer({
    required this.child,
    this.maxWidth = 840,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  /// Inner content widget.
  final Widget child;

  /// Maximum horizontal extent on large screens.
  final double maxWidth;

  /// Optional outer padding applied inside the width constraint.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
