/// Browser environments cannot access local filesystem paths synchronously.
bool localFileExistsSync(String path) => false;
