import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Downloads [text] as [fileName] through the browser. True once handed to
/// the browser (it cannot report whether the user kept the file).
Future<bool> saveTextFile({
  required String fileName,
  required String text,
  String mimeType = 'text/csv;charset=utf-8',
}) async {
  final blob = web.Blob(
    <JSAny>[text.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
  return true;
}
