import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:bib_go/ui/reveal_page_route.dart';

void main() {
  testWidgets('RevealPageRoute clips during transition and settles fully', (
    tester,
  ) async {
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
      find.ancestor(of: find.text('reader'), matching: find.byType(ClipPath)),
      findsWidgets,
    );

    await tester.pumpAndSettle();
    expect(find.text('reader'), findsOneWidget);
    expect(
      find.ancestor(of: find.text('reader'), matching: find.byType(ClipPath)),
      findsNothing,
    );
  });
}
