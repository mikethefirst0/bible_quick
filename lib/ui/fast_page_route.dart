import 'package:material_ui/material_ui.dart';

import 'app_page_transition.dart';
import 'motion.dart';

/// App page route used by most screens. It shares the transition from
/// [AppPageTransitionsBuilder]: the incoming page fades on defaultEffects and
/// slides up 24 dp on defaultSpatial, with predictive back kept on Android.
class FastPageRoute<T> extends PageRouteBuilder<T> {
  /// Creates a [FastPageRoute] building [builder].
  FastPageRoute({required WidgetBuilder builder, super.settings})
    : super(
        transitionDuration: AppMotion.pageTransitionDuration,
        reverseTransitionDuration: AppMotion.pageReverseTransitionDuration,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            child,
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return AppPageTransition(route: this, animation: animation, child: child);
  }
}
