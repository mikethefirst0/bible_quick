import 'dart:async';

import 'package:bib_go/ui/extended_mode_notifier.dart';
import 'package:bib_go/ui/widgets/metallic_shimmer.dart';
import 'package:sqflite/utils/utils.dart' as sqflite_utils;

/// Global test setup: freeze the endless metal glint so `pumpAndSettle`
/// terminates in widget tests.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  MetallicShimmer.animationsEnabled = false;
  // sqflite arms a 10 s «database locked» warning timer for every call. In
  // widget tests it lives on the fake clock, so a background query that is
  // still running when a test ends (e.g. the reader prefetching the next
  // chapter on a busy machine) fails the test with «A Timer is still
  // pending». The warning is diagnostic only; the public setter cannot
  // switch it off, hence the internal one.
  // ignore: deprecated_member_use
  sqflite_utils.lockWarningDuration = null;
  // Legacy suites exercise New World Translation flows; hidden-mode tests
  // switch this off explicitly.
  debugForceExtendedMode = true;
  extendedModeNotifier.value = true;
  await testMain();
}
