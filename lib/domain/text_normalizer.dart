final RegExp _nonWordPattern = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Normalizes [text] for search indexing and querying:
/// strips combining acute stress marks (`U+0301`), converts to lowercase,
/// maps `ё` to `е`, replaces punctuation/symbols with single spaces, and trims
/// leading/trailing whitespace.
///
/// Used identically during EPUB verse indexing and during search queries.
String normalizeSearchText(String text) {
  if (text.isEmpty) {
    return '';
  }
  final lowered = text
      .replaceAll('\u0301', '')
      .toLowerCase()
      .replaceAll('ё', 'е');
  return lowered.replaceAll(_nonWordPattern, ' ').trim();
}

/// Splits normalized [text] into non-empty lowercase search tokens.
List<String> tokenizeSearchQuery(String text) {
  final normalized = normalizeSearchText(text);
  if (normalized.isEmpty) {
    return const <String>[];
  }
  return List<String>.unmodifiable(normalized.split(' '));
}
