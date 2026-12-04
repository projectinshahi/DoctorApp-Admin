import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Asks where to save [text] as [fileName] and writes it there. False when
/// the admin cancelled.
Future<bool> saveTextFile({
  required String fileName,
  required String text,
  String mimeType = 'text/csv;charset=utf-8',
}) async {
  final bytes = Uint8List.fromList(utf8.encode(text));
  final path = await FilePicker.platform.saveFile(
    dialogTitle: 'Save $fileName',
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: const ['csv'],
    bytes: bytes, // Android and iOS write the file themselves from these
  );
  if (path == null) return false;
  // Windows and Linux only return the chosen path; the file is written here.
  if (!Platform.isAndroid && !Platform.isIOS) {
    await File(path).writeAsBytes(bytes);
  }
  return true;
}
