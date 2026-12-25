/// Helpers for the public jw.org publication-media API
/// (`b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS`).
library;

/// Query URL returning download links of the New World Translation EPUB in
/// jw.org language [languageCode] (`U` Russian, `E` English, `CV` Chuvash).
Uri jwNwtEpubLinksUri(String languageCode) => Uri.https(
  'b.jw-cdn.org',
  '/apis/pub-media/GETPUBMEDIALINKS',
  <String, String>{
    'output': 'json',
    'pub': 'nwt',
    'fileformat': 'EPUB',
    'alllangs': '0',
    'langwritten': languageCode,
  },
);

/// A downloadable EPUB file described by the API.
class JwEpubLink {
  /// Creates a [JwEpubLink].
  const JwEpubLink({required this.url, this.fileSize});

  /// Direct HTTPS download URL.
  final Uri url;

  /// Size in bytes when reported.
  final int? fileSize;
}

/// Extracts the EPUB link for [languageCode] from a decoded API [json]
/// response (`files.<lang>.EPUB[0].file.url`). Returns `null` when absent or
/// not an HTTPS jw-cdn URL.
JwEpubLink? parseJwEpubLink(Object? json, String languageCode) {
  if (json is! Map) return null;
  final files = json['files'];
  if (files is! Map) return null;
  final lang = files[languageCode];
  if (lang is! Map) return null;
  final epubs = lang['EPUB'];
  if (epubs is! List || epubs.isEmpty) return null;
  final first = epubs.first;
  if (first is! Map) return null;
  final file = first['file'];
  if (file is! Map) return null;
  final raw = file['url'];
  if (raw is! String) return null;
  final url = Uri.tryParse(raw);
  if (url == null ||
      url.scheme != 'https' ||
      !url.host.endsWith('jw-cdn.org')) {
    return null;
  }
  final size = first['filesize'];
  return JwEpubLink(url: url, fileSize: size is int ? size : null);
}
