import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'models/bible_translation.dart';

/// Package metadata read from an EPUB `content.opf`, plus archive entry names.
class EpubPackageInfo {
  /// Creates an [EpubPackageInfo].
  const EpubPackageInfo({
    this.title = '',
    this.language = '',
    this.creator = '',
    this.publisher = '',
    this.entryNames = const <String>{},
  });

  /// `dc:title`.
  final String title;

  /// `dc:language`.
  final String language;

  /// `dc:creator` values joined with a space.
  final String creator;

  /// `dc:publisher`.
  final String publisher;

  /// Names of all archive entries.
  final Set<String> entryNames;
}

/// Detects the translation of an EPUB from its [info].
///
/// Only signatures observed in real files are used (see docs/EPUB_SPEC.md,
/// section 9). Returns `null` when the file is not recognized.
BibleTranslation? detectTranslationFromPackage(EpubPackageInfo info) {
  final title = info.title;
  if (info.creator.toUpperCase().contains('WATCHTOWER')) {
    if (title.contains('(nwt-U)')) return BibleTranslation.nwt;
    if (title.contains('(nwt-E)')) return BibleTranslation.nwtEn;
    if (title.contains('(nwt-CU)')) return BibleTranslation.nwtCv;
    return null;
  }
  if (title.contains('(CARS)')) return BibleTranslation.vostochniy;
  if (title.contains('(РБО)') ||
      info.publisher.trim() == 'Российское Библейское Общество') {
    return BibleTranslation.srp;
  }
  if (info.language.trim().toLowerCase() == 'cv' &&
      info.entryNames.contains('OEBPS/Text/MAT.xhtml')) {
    return BibleTranslation.chuvash;
  }
  return null;
}

/// Reads [EpubPackageInfo] from raw EPUB [bytes]; returns `null` when the
/// archive or its package document cannot be read.
EpubPackageInfo? readEpubPackageInfo(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    return null;
  }
  String? read(String name) {
    final file = archive.findFile(name);
    if (file == null) return null;
    final content = file.readBytes();
    if (content == null) return null;
    return utf8.decode(content, allowMalformed: true);
  }

  final container = read('META-INF/container.xml');
  if (container == null) return null;
  final opfPath = RegExp(r'full-path="([^"]+)"').firstMatch(container)?[1];
  if (opfPath == null) return null;
  final opf = read(opfPath);
  if (opf == null) return null;

  List<String> values(String tag) =>
      RegExp('<dc:$tag[^>]*>([^<]*)</dc:$tag>')
          .allMatches(opf)
          .map((m) => m[1]!.trim())
          .toList();

  String first(String tag) {
    final all = values(tag);
    return all.isEmpty ? '' : all.first;
  }

  return EpubPackageInfo(
    title: first('title'),
    language: first('language'),
    creator: values('creator').join(' '),
    publisher: first('publisher'),
    entryNames: <String>{for (final f in archive.files) f.name},
  );
}

/// Detects the translation of raw EPUB [bytes], or `null`.
BibleTranslation? detectEpubTranslation(Uint8List bytes) {
  final info = readEpubPackageInfo(bytes);
  return info == null ? null : detectTranslationFromPackage(info);
}
