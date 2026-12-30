import 'package:material_ui/material_ui.dart';

/// Keyboard focus traversal policy used across the key screens.
///
/// Flutter's default [ReadingOrderTraversalPolicy] sorts focusable widgets by
/// their on-screen geometry. Inside a scrolling page that order shifts while
/// the view scrolls to reveal the focused widget, so Tab can jump between the
/// app bar, a verse and back to an off-screen tile. The widget-order policy
/// keeps Tab deterministic: it always follows the widget tree (app bar, then
/// body top to bottom), exactly the order TalkBack reads.
final FocusTraversalPolicy appFocusTraversalPolicy =
    WidgetOrderTraversalPolicy();

/// Wraps [child] in the app-wide widget-order focus traversal group.
class AppFocusTraversalGroup extends StatelessWidget {
  /// Creates a widget-order focus traversal group around [child].
  const AppFocusTraversalGroup({required this.child, super.key});

  /// Subtree whose Tab order follows the widget tree.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FocusTraversalGroup(policy: appFocusTraversalPolicy, child: child);
  }
}
