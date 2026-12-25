import 'dart:io';
import 'dart:typed_data';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/synodal_asset_importer.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/main.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const fontsDir = 'C:/src/flutter/bin/cache/artifacts/material_fonts';

Future<void> loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    final bytes = File('$fontsDir/$f').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  }
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  testWidgets('screenshots', (tester) async {
    await tester.runAsync(() async {
      const roboto = ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf', 'roboto-light.ttf'];
      await loadFont('Roboto', roboto);
      await loadFont('serif', roboto);
      await loadFont('MaterialIcons', ['materialicons-regular.otf']);
    });
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final db = (await tester.runAsync(() async {
      final opened = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      final repo = BibleRepository(opened);
      await repo.seedBooks(parseBooksCsv(File('assets/books.csv').readAsStringSync()));
      await SynodalAssetImporter(repo).ensureImported();
      return opened;
    }))!;

    const boundary = Key('shot_boundary');
    await tester.pumpWidget(RepaintBoundary(key: boundary, child: BibleQuickApp(existingDatabase: db)));

    Future<void> settle([int n = 40]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> shot(String name) async {
      await settle();
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
      await tester.runAsync(() async {
        final img = await ro.toImage(pixelRatio: 2.625);
        final data = await img.toByteData(format: ImageByteFormat.png);
        File('docs/screenshots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    await settle(80);
    expect(find.byType(QuickInputScreen), findsOneWidget);
    final messenger = ScaffoldMessenger.maybeOf(tester.element(find.byType(QuickInputScreen)));
    messenger?.removeCurrentSnackBar();
    await shot('01_home');

    for (final k in ['code_key_И', 'code_key_Н', 'num_key_3', 'num_colon_key', 'num_key_1', 'num_key_6']) {
      await tester.tap(find.byKey(Key(k)));
      await tester.pump();
    }

    
    await settle(80);
    await shot('02_reader');

    await tester.longPress(find.byKey(const Key('verse_tile_16')));
    await shot('03_verse_menu');
    await tester.tapAt(const Offset(10, 10));
    await settle();
    Navigator.of(tester.element(find.byKey(const Key('verse_tile_16')))).pop();
    await settle();

    await tester.tap(find.byKey(const Key('app_more_menu')));
    await tester.tap(find.byKey(const Key('menu_item_translation')));
    await shot('04_translation_picker');
    await tester.tapAt(const Offset(10, 10));
    await settle();

    await tester.tap(find.byKey(const Key('app_more_menu')));
    await settle();
    await tester.tap(find.byKey(const Key('menu_item_settings')));
    await shot('05_settings');
    Navigator.of(tester.element(find.byKey(const Key('settings_font_size_slider')))).pop();
    await settle();

    await tester.tap(find.byKey(const Key('open_search_button')));
    await settle();
    await tester.enterText(find.byKey(const Key('search_input_field')), 'любовь');
    await settle(80);
    await shot('06_search');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => db.close());
  }, timeout: const Timeout(Duration(minutes: 5)));
}