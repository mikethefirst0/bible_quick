import 'dart:typed_data';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/epub_importer.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/ui/epub_import_notifier.dart';
import 'package:bib_go/ui/import_epub_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('batch import shows a per-file summary', (tester) async {
    final db = await tester.runAsync(
      () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
    );
    addTearDown(() => tester.runAsync(db!.close));
    var completed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: ImportEpubScreen(
          importer: EpubImporter(db!),
          onImportCompleted: (_) => completed = true,
          loadImportedTranslations: () async => <BibleTranslation>{},
          batchFilePicker: () async => <PickedEpubFile>[
            PickedEpubFile(
              name: 'broken.epub',
              bytes: Uint8List.fromList(<int>[1, 2, 3]),
            ),
          ],
        ),
      ),
    );

    final button = find.byKey(const Key('pick_epub_batch_button'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('batch_import_summary_dialog')),
      findsOneWidget,
    );
    expect(
      find.text('broken.epub — перевод не распознан, пропущен'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('batch_import_done_button')));
    await tester.pumpAndSettle();
    expect(completed, isFalse);
  });
}
