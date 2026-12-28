import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:bib_go/ui/app_page_transition.dart';
import 'package:bib_go/ui/reveal_page_route.dart';

void main() {
  testWidgets('RevealPageRoute slides and fades during transition, settles '
      'fully', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigatorKey, home: const Text('home')),
    );

    navigatorKey.currentState!.push<void>(
      RevealPageRoute<void>(builder: (_) => const Text('reader')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('reader'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('reader'),
        matching: find.byType(AppPageTransition),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.text('reader'),
        matching: find.byKey(AppPageTransition.slideKey),
      ),
      findsWidgets,
    );
    expect(
      find.ancestor(
        of: find.text('reader'),
        matching: find.byKey(AppPageTransition.fadeKey),
      ),
      findsWidgets,
    );

    await tester.pumpAndSettle();
    expect(find.text('reader'), findsOneWidget);
    final slide = find.ancestor(
      of: find.text('reader'),
      matching: find.byKey(AppPageTransition.slideKey),
    );
    expect(
      tester.widget<Transform>(slide).transform.entry(1, 3),
      0.0,
    );
    final fade = find.ancestor(
      of: find.text('reader'),
      matching: find.byKey(AppPageTransition.fadeKey),
    );
    expect(tester.widget<Opacity>(fade).opacity, 1.0);
  });
}
