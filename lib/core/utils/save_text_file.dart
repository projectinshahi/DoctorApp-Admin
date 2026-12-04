// Saves a small text file (a CSV template) to the admin's computer.
//
// Web, where the admin panel is used, triggers a normal browser download.
// Desktop and mobile go through file_picker's save dialog.
export 'save_text_file_io.dart'
    if (dart.library.js_interop) 'save_text_file_web.dart';
