import 'dart:io';

/// Returns whether a local file exists synchronously at [path].
bool localFileExistsSync(String path) => File(path).existsSync();
