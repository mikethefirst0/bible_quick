import 'dart:async';

import 'package:bib_go/ui/extended_mode_notifier.dart';
import 'package:bib_go/ui/widgets/metallic_shimmer.dart';

/// Global test setup: freeze the endless metal glint so `pumpAndSettle`
/// terminates in widget tests.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  MetallicShimmer.animationsEnabled = false;
  // Legacy suites exercise New World Translation flows; hidden-mode tests
  // switch this off explicitly.
  debugForceExtendedMode = true;
  extendedModeNotifier.value = true;
  await testMain();
}
