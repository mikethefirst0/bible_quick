import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Decorative watercolour wave sheet drawn behind the idle home page.
///
/// Purely decorative: it ignores pointers and semantics, caps its opacity with
/// [AppBackgroundPattern.opacity] and dissolves through
/// [AppBackgroundPattern.fadeMask], so the texture only lives in the empty
/// top of the page and never competes with the content block below.
class PaperPatternBackground extends StatelessWidget {
  const PaperPatternBackground({super.key, required this.assetPath});

  /// Asset path of the wave texture.
  final String assetPath;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (Rect bounds) =>
            AppBackgroundPattern.fadeMask.createShader(bounds),
        child: Opacity(
          opacity: AppBackgroundPattern.opacity,
          child: Image.asset(
            assetPath,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}
