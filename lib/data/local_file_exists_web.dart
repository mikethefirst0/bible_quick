/// Browser environments cannot access local filesystem paths synchronously.
bool localFileExistsSync(String path) => false;

/// Browser environments cannot read local filesystem paths.
Future<List<int>> readLocalFileBytes(String path) =>
    Future<List<int>>.error(UnsupportedError('No local files on web'));
