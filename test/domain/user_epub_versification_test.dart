import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/versification_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

VerseRef _r(int b, int c, int v) => VerseRef(bookId: b, chapter: c, verse: v);

void main() {
  const vp = BibleTranslation.vostochniy;
  const srp = BibleTranslation.srp;
  const nwt = BibleTranslation.nwt;
  const syn = BibleTranslation.synodal;

  test('ВП and СРП use Synodal psalm numbering against NWT', () {
    // NWT Ps 83:18 == Synodal Ps 82:19.
    expect(
      convertVerseReference(_r(19, 83, 18), from: nwt, to: vp),
      _r(19, 82, 19),
    );
    expect(
      convertVerseReference(_r(19, 82, 19), from: srp, to: nwt),
      _r(19, 83, 18),
    );
  });

  test('ВП, СРП and Synodal share numbering outside Romans doxology', () {
    expect(
      convertVerseReference(_r(19, 50, 3), from: syn, to: vp),
      _r(19, 50, 3),
    );
    expect(convertVerseReference(_r(1, 1, 1), from: vp, to: srp), _r(1, 1, 1));
  });

  test(
    'Romans doxology sits at 16:25-27 in ВП/СРП/NWT and 14:24-26 in Synodal',
    () {
      expect(
        convertVerseReference(_r(45, 16, 25), from: nwt, to: vp),
        _r(45, 16, 25),
      );
      expect(
        convertVerseReference(_r(45, 16, 27), from: srp, to: nwt),
        _r(45, 16, 27),
      );
      expect(
        convertVerseReference(_r(45, 16, 26), from: vp, to: syn),
        _r(45, 14, 25),
      );
      expect(
        convertVerseReference(_r(45, 14, 24), from: syn, to: srp),
        _r(45, 16, 25),
      );
      expect(
        convertVerseReference(_r(45, 16, 25), from: nwt, to: syn),
        _r(45, 14, 24),
      );
    },
  );
}
