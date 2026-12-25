import 'models/verse.dart';
import 'text_normalizer.dart';

/// Parses decompressed `assets/synodal.tsv.gz` UTF-8 text into [Verse] rows
/// with precomputed [Verse.textNorm].
List<Verse> parseSynodalTsv(String tsvContent) {
  final verses = <Verse>[];
  var start = 0;
  final len = tsvContent.length;

  while (start < len) {
    var end = tsvContent.indexOf('\n', start);
    if (end == -1) {
      end = len;
    }
    var line = tsvContent.substring(start, end);
    start = end + 1;

    if (line.endsWith('\r')) {
      line = line.substring(0, line.length - 1);
    }
    if (line.isEmpty) {
      continue;
    }

    final t1 = line.indexOf('\t');
    final t2 = t1 < 0 ? -1 : line.indexOf('\t', t1 + 1);
    final t3 = t2 < 0 ? -1 : line.indexOf('\t', t2 + 1);
    if (t1 < 0 || t2 < 0 || t3 < 0) {
      throw FormatException('Malformed Synodal TSV line: $line');
    }

    final bookId = int.parse(line.substring(0, t1));
    final chapter = int.parse(line.substring(t1 + 1, t2));
    final verse = int.parse(line.substring(t2 + 1, t3));
    final text = line.substring(t3 + 1);

    verses.add(
      Verse(
        bookId: bookId,
        chapter: chapter,
        verse: verse,
        text: text,
        textNorm: normalizeSearchText(text),
      ),
    );
  }

  return verses;
}
