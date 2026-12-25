import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Returns the IndexedDB-backed WebAssembly SQLite [DatabaseFactory] on Web.
DatabaseFactory getDefaultDatabaseFactory() => databaseFactoryFfiWeb;

/// Returns [fileName] directly as the persistent database key on Web.
Future<String> resolveDefaultDatabasePath(
  DatabaseFactory factory,
  String fileName,
) async {
  return fileName;
}
