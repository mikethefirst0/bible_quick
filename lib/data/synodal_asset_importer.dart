import 'package:flutter/services.dart';

import '../domain/models/bible_translation.dart';
import 'bible_repository.dart';
import 'synodal_decode_runner.dart';

/// Lazily loads the built-in Public Domain Russian Synodal translation from
/// `assets/synodal.tsv.gz` into SQLite under `translation = 'synodal'`.
class SynodalAssetImporter {
  /// Creates a [SynodalAssetImporter] backed by [repository].
  const SynodalAssetImporter(this.repository);

  /// Bundled gzip-compressed TSV asset path.
  static const String assetPath = 'assets/synodal.tsv.gz';

  /// Target repository where Synodal verses are stored.
  final BibleRepository repository;

  /// Ensures Synodal verses exist in SQLite, importing them once on first use.
  ///
  /// Returns the number of verses stored under [BibleTranslation.synodal].
  Future<int> ensureImported({AssetBundle? bundle}) async {
    final alreadyImported = await repository.hasImportedVerses(
      translation: BibleTranslation.synodal,
    );
    if (alreadyImported) {
      return repository.getVersesCount(translation: BibleTranslation.synodal);
    }

    final assetBundle = bundle ?? rootBundle;
    final data = await assetBundle.load(assetPath);
    final gzippedBytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final verses = await decodeSynodalAssetInBackground(gzippedBytes);
    await repository.replaceTranslationVerses(BibleTranslation.synodal, verses);
    return verses.length;
  }
}
