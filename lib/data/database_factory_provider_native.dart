import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

bool _ffiInitialized = false;

/// Returns the native SQLite [DatabaseFactory] for mobile or desktop targets.
DatabaseFactory getDefaultDatabaseFactory() {
  if (Platform.isWindows || Platform.isLinux) {
    if (!_ffiInitialized) {
      sqfliteFfiInit();
      _ffiInitialized = true;
    }
    return databaseFactoryFfi;
  }
  return databaseFactory;
}

/// Resolves a writable SQLite database path for [fileName].
Future<String> resolveDefaultDatabasePath(
  DatabaseFactory factory,
  String fileName,
) async {
  if (Platform.isWindows || Platform.isLinux) {
    final supportDir = await getApplicationSupportDirectory();
    final dbDir = Directory(p.join(supportDir.path, 'databases'));
    if (!dbDir.existsSync()) {
      await dbDir.create(recursive: true);
    }
    return p.join(dbDir.path, fileName);
  }
  return p.join(await factory.getDatabasesPath(), fileName);
}
