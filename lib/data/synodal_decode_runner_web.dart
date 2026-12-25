import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../domain/models/verse.dart';
import '../domain/synodal_tsv_parser.dart';

/// Decompresses and parses `assets/synodal.tsv.gz` bytes in the browser after
/// yielding a frame so UI feedback stays responsive.
Future<List<Verse>> decodeSynodalAssetInBackground(
  Uint8List gzippedBytes,
) async {
  await Future<void>.delayed(const Duration(milliseconds: 16));
  final raw = GZipDecoder().decodeBytes(gzippedBytes);
  final tsv = utf8.decode(raw);
  return parseSynodalTsv(tsv);
}
