import 'package:flutter/foundation.dart';

import '../domain/cross_references.dart';

/// App-wide cross-reference index; empty until the asset finishes loading.
final ValueNotifier<CrossReferenceIndex> crossReferenceIndexNotifier =
    ValueNotifier<CrossReferenceIndex>(CrossReferenceIndex.empty);
