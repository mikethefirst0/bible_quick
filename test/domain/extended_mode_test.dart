import 'package:bib_go/domain/extended_mode.dart';
import 'package:bib_go/domain/jw_media_links.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SecretTapCounter', () {
    test('triggers on the 15th quick tap and then resets', () {
      final counter = SecretTapCounter();
      final t0 = DateTime(2026, 12, 25);
      for (var i = 0; i < 14; i++) {
        expect(
          counter.registerTap(t0.add(Duration(milliseconds: 200 * i))),
          isFalse,
        );
      }
      expect(
        counter.registerTap(t0.add(const Duration(milliseconds: 2800))),
        isTrue,
      );
      expect(counter.count, 0);
    });

    test('a long pause restarts the streak', () {
      final counter = SecretTapCounter();
      final t0 = DateTime(2026, 12, 25);
      for (var i = 0; i < 10; i++) {
        counter.registerTap(t0.add(Duration(milliseconds: 100 * i)));
      }
      counter.registerTap(t0.add(const Duration(seconds: 5)));
      expect(counter.count, 1);
    });
  });

  test('only official translations are visible until unlocked', () {
    expect(visibleTranslationsFor(extendedMode: false), <BibleTranslation>[
      BibleTranslation.synodal,
      BibleTranslation.vostochniy,
      BibleTranslation.srp,
      BibleTranslation.chuvash,
    ]);
    expect(
      visibleTranslationsFor(extendedMode: true),
      containsAll(<BibleTranslation>[
        BibleTranslation.nwt,
        BibleTranslation.nwtEn,
        BibleTranslation.nwtCv,
        BibleTranslation.synodal,
        BibleTranslation.chuvash,
      ]),
    );
    expect(BibleTranslation.chuvash.isOfficial, isTrue);
    expect(BibleTranslation.chuvash.isUserEpubOfficial, isTrue);
    expect(BibleTranslation.chuvash.usesSynodalVersification, isTrue);
    expect(BibleTranslation.chuvash.jwLanguageCode, isNull);
    expect(BibleTranslation.chuvash.requiresEpubImport, isTrue);
  });

  group('jw.org media links', () {
    test('builds the official API query', () {
      final uri = jwNwtEpubLinksUri('CV');
      expect(uri.host, 'b.jw-cdn.org');
      expect(uri.queryParameters['pub'], 'nwt');
      expect(uri.queryParameters['fileformat'], 'EPUB');
      expect(uri.queryParameters['langwritten'], 'CV');
    });

    test('parses EPUB url and rejects foreign hosts', () {
      final json = <String, Object?>{
        'files': <String, Object?>{
          'U': <String, Object?>{
            'EPUB': <Object?>[
              <String, Object?>{
                'filesize': 15258704,
                'file': <String, Object?>{
                  'url': 'https://cfp2.jw-cdn.org/a/x/3/o/nwt_U.epub',
                },
              },
            ],
          },
        },
      };
      final link = parseJwEpubLink(json, 'U');
      expect(link?.url.path, endsWith('nwt_U.epub'));
      expect(link?.fileSize, 15258704);
      expect(parseJwEpubLink(json, 'E'), isNull);

      final evil = <String, Object?>{
        'files': <String, Object?>{
          'U': <String, Object?>{
            'EPUB': <Object?>[
              <String, Object?>{
                'file': <String, Object?>{'url': 'https://evil.example/x.epub'},
              },
            ],
          },
        },
      };
      expect(parseJwEpubLink(evil, 'U'), isNull);
    });

    test('maps translations to jw.org language codes', () {
      expect(BibleTranslation.nwt.jwLanguageCode, 'U');
      expect(BibleTranslation.nwtEn.jwLanguageCode, 'E');
      expect(BibleTranslation.nwtCv.jwLanguageCode, 'CV');
      expect(BibleTranslation.synodal.jwLanguageCode, isNull);
    });
  });

  group('AppSettings defaults', () {
    test('fresh install: gold light theme, hidden mode off', () {
      final s = AppSettings.fromKeyValueMap(const <String, String>{});
      expect(s.themeMode, AppThemeMode.goldLight);
      expect(s.extendedMode, isFalse);
    });

    test('extendedMode round-trips and legacy theme names map', () {
      final s = const AppSettings(extendedMode: true);
      expect(
        AppSettings.fromKeyValueMap(s.toKeyValueMap()).extendedMode,
        isTrue,
      );
      expect(
        AppSettings.fromKeyValueMap(const <String, String>{
          'theme_mode': 'gold',
        }).themeMode,
        AppThemeMode.goldDark,
      );
    });

    test('withDefaultReadingAppearance resets only reading values', () {
      const s = AppSettings(
        fontSize: 28,
        lineHeight: 2.2,
        fontFamily: ReaderFontFamily.serif,
        keepScreenOn: true,
        themeMode: AppThemeMode.silverDark,
      );
      final r = s.withDefaultReadingAppearance();
      expect(r.fontSize, AppSettings.defaultFontSize);
      expect(r.lineHeight, AppSettings.defaultLineHeight);
      expect(r.fontFamily, AppSettings.defaultFontFamily);
      expect(r.keepScreenOn, isTrue);
      expect(r.themeMode, AppThemeMode.silverDark);
    });
  });
}
