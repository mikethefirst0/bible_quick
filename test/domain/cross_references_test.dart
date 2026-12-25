import 'dart:io';

import 'package:bib_go/data/cross_reference_loader.dart';
import 'package:bib_go/domain/cross_references.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/versification_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

VerseRef _r(int b, int c, int v) => VerseRef(bookId: b, chapter: c, verse: v);

void main() {
  test('parses rows, ranges and skips malformed input', () {
    final index = CrossReferenceIndex.parse(
      '# header\n1.1.1\t43.1.1-43.1.3;66.3.14;bad\n0.1.1\t1.1.1\n',
    );
    expect(index.length, 1);
    expect(index.lookup(_r(1, 1, 1), BibleTranslation.nwt), const [
      CrossReference(VerseRef(bookId: 43, chapter: 1, verse: 1), endVerse: 3),
      CrossReference(VerseRef(bookId: 66, chapter: 3, verse: 14)),
    ]);
  });

  test('maps Synodal-numbered translations through NWT keys', () {
    final index = CrossReferenceIndex.parse(
      '19.83.18\t2.6.3\n2.6.3\t19.83.18\n',
    );
    // NWT Ps 83:18 is Synodal / ВП Ps 82:19.
    expect(
      index.lookup(_r(19, 82, 19), BibleTranslation.vostochniy).single.start,
      _r(2, 6, 3),
    );
    expect(
      index.lookup(_r(2, 6, 3), BibleTranslation.synodal).single.start,
      _r(19, 82, 19),
    );
  });

  test('bundled asset decodes into a large index', () {
    final index = decodeCrossReferenceAsset(
      File('assets/cross_refs.tsv.gz').readAsBytesSync(),
    );
    expect(index.length, greaterThan(20000));
    expect(index.lookup(_r(43, 3, 16), BibleTranslation.nwt), isNotEmpty);
  });
}
