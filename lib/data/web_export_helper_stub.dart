/// Non-web stub returning `false` so native Android SAF handles saving.
Future<bool> downloadTextFileOnWeb({
  required String fileName,
  required String mimeType,
  required String content,
}) async {
  return false;
}
