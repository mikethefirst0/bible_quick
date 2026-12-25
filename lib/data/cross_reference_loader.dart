import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/cross_references.dart';

/// Loads the bundled cross-reference index (OpenBible.info, CC BY 4.0).
class CrossReferenceLoader {
  /// Creates a [CrossReferenceLoader].
  const CrossReferenceLoader();

  /// Asset produced by `tools/xref/build_xref.js`.
  static const String assetPath = 'assets/cross_refs.tsv.gz';

  /// Decodes and parses the asset off the UI isolate (`compute` uses
  /// `Isolate.run` on native platforms).
  Future<CrossReferenceIndex> load({AssetBundle? bundle}) async {
    final data = await (bundle ?? rootBundle).load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    return compute(decodeCrossReferenceAsset, bytes);
  }
}

/// Gunzips and parses [gzBytes]; top-level for background isolates.
CrossReferenceIndex decodeCrossReferenceAsset(Uint8List gzBytes) {
  final raw = GZipDecoder().decodeBytes(gzBytes);
  return CrossReferenceIndex.parse(utf8.decode(raw));
}
