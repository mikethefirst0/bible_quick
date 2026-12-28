import 'dart:io';

/// Returns whether a local file exists synchronously at [path].
bool localFileExistsSync(String path) => File(path).existsSync();

/// Reads the whole local file at [path].
Future<List<int>> readLocalFileBytes(String path) => File(path).readAsBytes();
