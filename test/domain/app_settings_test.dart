import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppSettings', () {
    test('provides sensible defaults and clamps out-of-range values', () {
      const defaults = AppSettings();
      expect(defaults.fontSize, 18.0);
      expect(defaults.lineHeight, 1.5);
      expect(defaults.themeMode, AppThemeMode.goldLight);
      expect(defaults.fontFamily, ReaderFontFamily.serif);
      expect(defaults.keepScreenOn, isFalse);
      expect(defaults.autoOpenVerse, isTrue);
      expect(defaults.leftHandedMode, isFalse);
      expect(defaults.translation, BibleTranslation.nwt);
      expect(defaults.hapticsEnabled, isTrue);
      expect(defaults.frequentBooksExpanded, isFalse);

      final clamped = defaults.copyWith(fontSize: 99, lineHeight: 0.2);
      expect(clamped.fontSize, AppSettings.maxFontSize);
      expect(clamped.lineHeight, AppSettings.minLineHeight);

      final fromOutOfRangeMap = AppSettings.fromKeyValueMap(
        const <String, String>{
          'font_size': '2',
          'line_height': '10',
          'theme_mode': 'amoled',
          'font_family': 'serif',
          'keep_screen_on': 'true',
          'auto_open_verse': 'false',
          'left_handed_mode': 'true',
        },
      );
      expect(fromOutOfRangeMap.fontSize, AppSettings.minFontSize);
      expect(fromOutOfRangeMap.lineHeight, AppSettings.maxLineHeight);
      expect(fromOutOfRangeMap.themeMode, AppThemeMode.amoled);
      expect(fromOutOfRangeMap.fontFamily, ReaderFontFamily.serif);
      expect(fromOutOfRangeMap.keepScreenOn, isTrue);
      expect(fromOutOfRangeMap.autoOpenVerse, isFalse);
      expect(fromOutOfRangeMap.leftHandedMode, isTrue);
    });

    test('round-trips through toKeyValueMap and fromKeyValueMap', () {
      const custom = AppSettings(
        fontSize: 22.5,
        lineHeight: 1.85,
        themeMode: AppThemeMode.dark,
        fontFamily: ReaderFontFamily.serif,
        keepScreenOn: true,
        autoOpenVerse: false,
        leftHandedMode: true,
        translation: BibleTranslation.synodal,
        hapticsEnabled: false,
        frequentBooksExpanded: true,
      );

      final decoded = AppSettings.fromKeyValueMap(custom.toKeyValueMap());
      expect(decoded, custom);
      expect(decoded.translation, BibleTranslation.synodal);
      expect(decoded.hapticsEnabled, isFalse);
      expect(decoded.frequentBooksExpanded, isTrue);
    });
  });

  group('RecentPassage', () {
    test('round-trips SQLite map and supports value equality', () {
      const entry = RecentPassage(
        bookId: 40,
        chapter: 5,
        verse: 3,
        openedAt: 1700001234000,
      );
      expect(RecentPassage.fromMap(entry.toMap()), entry);
    });
  });

  group('InputState.livePreview', () {
    test(
      'shows candidate book name during prefix entry and full reference later',
      () {
        final allBooks = parseBooksCsv(
          File('assets/books.csv').readAsStringSync(),
        );
        final controller = InputController(allBooks);

        expect(controller.state.livePreview, isEmpty);

        final afterM = controller.inputCodeChar('М');
        expect(afterM.phase, InputPhase.selectingBook);
        expect(afterM.livePreview, contains('(+'));

        final afterF = controller.inputCodeChar('Ф');
        expect(afterF.phase, InputPhase.enteringChapter);
        expect(afterF.livePreview, 'Матфея');

        controller.inputDigit(5);
        controller.inputColon();
        final afterVerse = controller.inputDigit(3);
        expect(afterVerse.livePreview, 'Матфея 5:3');
      },
    );
  });
}
