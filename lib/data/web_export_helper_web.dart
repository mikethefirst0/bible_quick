import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Triggers a UTF-8 browser download of [content] named [fileName].
Future<bool> downloadTextFileOnWeb({
  required String fileName,
  required String mimeType,
  required String content,
}) async {
  final body = web.document.body;
  if (body == null) {
    return false;
  }

  final blob = web.Blob(
    <JSAny>[content.toJS].toJS,
    web.BlobPropertyBag(type: '$mimeType;charset=utf-8'),
  );
  final objectUrl = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = objectUrl
    ..download = fileName
    ..style.display = 'none';

  body.append(anchor);
  try {
    anchor.click();
  } finally {
    anchor.remove();
    web.URL.revokeObjectURL(objectUrl);
  }
  return true;
}
