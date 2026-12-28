import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/epub_importer.dart';
import 'package:bib_go/domain/epub_translation_detector.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/ui/epub_import_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _epub({
  String opfPath = 'OEBPS/content.opf',
  String title = '',
  String language = 'ru',
  String creator = '',
  String publisher = '',
  List<String> extra = const <String>[],
}) {
  final archive = Archive();
  void add(String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add(
    'META-INF/container.xml',
    '<container><rootfiles><rootfile full-path="$opfPath"/></rootfiles>'
        '</container>',
  );
  add(
    opfPath,
    '<package><metadata>'
    '<dc:title>$title</dc:title><dc:language>$language</dc:language>'
    '${creator.isEmpty ? '' : '<dc:creator>$creator</dc:creator>'}'
    '${publisher.isEmpty ? '' : '<dc:publisher>$publisher</dc:publisher>'}'
    '</metadata></package>',
  );
  for (final name in extra) {
    add(name, '<html/>');
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('detectEpubTranslation', () {
    test('recognizes observed signatures', () {
      expect(
        detectEpubTranslation(
          _epub(
            title: 'Перевод «Новый мир» (2021) (nwt-U)',
            creator: 'WATCHTOWER',
          ),
        ),
        BibleTranslation.nwt,
      );
      expect(
        detectEpubTranslation(
          _epub(
            title: 'New World Translation (nwt-E)',
            language: 'en',
            creator: 'WATCHTOWER',
          ),
        ),
        BibleTranslation.nwtEn,
      );
      expect(
        detectEpubTranslation(
          _epub(
            title: '«Ҫӗнӗ тӗнче» куҫару (nwt-CU)',
            language: 'cv',
            creator: 'WATCHTOWER',
          ),
        ),
        BibleTranslation.nwtCv,
      );
      expect(
        detectEpubTranslation(
          _epub(
            opfPath: 'content.opf',
            title: 'Священное писание. Современный перевод (CARS)',
          ),
        ),
        BibleTranslation.vostochniy,
      );
      expect(
        detectEpubTranslation(
          _epub(
            opfPath: 'OPS/content.opf',
            title: 'Библия. Современный русский перевод (РБО)',
            publisher: 'Российское Библейское Общество',
          ),
        ),
        BibleTranslation.srp,
      );
      expect(
        detectEpubTranslation(
          _epub(
            title: 'БИБЛИ',
            language: 'cv',
            extra: <String>['OEBPS/Text/MAT.xhtml'],
          ),
        ),
        BibleTranslation.chuvash,
      );
    });

    test('rejects unknown files, Cebuano nwt-CV and broken archives', () {
      expect(
        detectEpubTranslation(
          _epub(
            title: 'Bag-ong Kalibotang Hubad (nwt-CV)',
            language: 'ceb',
            creator: 'WATCHTOWER',
          ),
        ),
        isNull,
      );
      expect(detectEpubTranslation(_epub(title: 'Какая-то книга')), isNull);
      expect(
        detectEpubTranslation(_epub(title: 'БИБЛИ', language: 'cv')),
        isNull,
      );
      expect(detectEpubTranslation(Uint8List.fromList(<int>[1, 2, 3])), isNull);
    });

    test('recognizes real local files when present (not in git)', () {
      final expected = <String, BibleTranslation?>{
        'tool/jw/nwt_U.epub': BibleTranslation.nwt,
        'tool/jw/nwt_E.epub': BibleTranslation.nwtEn,
        'tool/jw/nwt_CV.epub': null,
        'tool/jw/nwt_CU.epub': BibleTranslation.nwtCv,
        'tools/vostochniy.epub': BibleTranslation.vostochniy,
        'tools/sovremennyy.epub': BibleTranslation.srp,
        'tool/Чув.Библия.epub': BibleTranslation.chuvash,
      };
      for (final entry in expected.entries) {
        final file = File(entry.key);
        if (!file.existsSync()) continue;
        expect(
          detectEpubTranslation(file.readAsBytesSync()),
          entry.value,
          reason: entry.key,
        );
      }
    });
  });

  group('EpubImportNotifier.pickAndImportBatch', () {
    setUpAll(sqfliteFfiInit);

    test('skips already imported and unrecognized files', () async {
      final db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      addTearDown(db.close);
      final notifier = EpubImportNotifier(importer: EpubImporter(db));
      addTearDown(notifier.dispose);

      final nwt = _epub(
        title: 'Перевод «Новый мир» (2021) (nwt-U)',
        creator: 'WATCHTOWER',
      );
      final results = await notifier.pickAndImportBatch(
        alreadyImported: <BibleTranslation>{BibleTranslation.nwt},
        picker: () async => <PickedEpubFile>[
          PickedEpubFile(name: 'nwt_U.epub', bytes: nwt),
          PickedEpubFile(
            name: 'other.epub',
            bytes: _epub(title: 'X'),
          ),
        ],
      );

      expect(results, hasLength(2));
      expect(results[0].status, EpubBatchItemStatus.alreadyImported);
      expect(results[0].translation, BibleTranslation.nwt);
      expect(results[1].status, EpubBatchItemStatus.unrecognized);
      expect(notifier.value.isImporting, isFalse);
    });

    test('canceled picker returns no results', () async {
      final db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      addTearDown(db.close);
      final notifier = EpubImportNotifier(importer: EpubImporter(db));
      addTearDown(notifier.dispose);
      final results = await notifier.pickAndImportBatch(
        alreadyImported: const <BibleTranslation>{},
        picker: () async => const <PickedEpubFile>[],
      );
      expect(results, isEmpty);
    });
  });
}
