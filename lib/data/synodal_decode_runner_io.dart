import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../domain/models/verse.dart';
import '../domain/synodal_tsv_parser.dart';

/// Decompresses and parses `assets/synodal.tsv.gz` bytes inside [Isolate.run].
Future<List<Verse>> decodeSynodalAssetInBackground(Uint8List gzippedBytes) {
  return Isolate.run(() {
    final raw = GZipDecoder().decodeBytes(gzippedBytes);
    final tsv = utf8.decode(raw);
    return parseSynodalTsv(tsv);
  });
}
