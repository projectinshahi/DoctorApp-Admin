import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/admin_test_model.dart';
import '../../services/admin_test_service.dart';
import '../../services/sheet_csv_service.dart';
import '../../widget/csv_format_help.dart';
import '../../widget/csv_question_upload.dart';

/// Everything a Mock Test CSV upload said, shown the way a QBank file's
/// problems are: [CsvIssueList], one "Row N: message" line each (the header is
/// row 1), sorted by row, with "View format" under the list.
///
/// Deliberately not truncated: the importer reports every bad line at once
/// precisely so a 200-row file can be fixed in one pass. Showing "and 12 more"
/// would put the admin back to one error per upload.
///
/// Errors and warnings are separate lists because they mean different things -
/// warnings did not block the import and must never block the next step.
class TestErrorTable extends StatelessWidget {
  final List<TestUploadIssue> issues;

  /// Nothing is saved on a blocking error, and an admin who assumes a partial
  /// import will upload a "fixed" file that duplicates nothing and imports
  /// nothing - so the heading says so.
  final bool nothingWasSaved;

  /// Opens the test's Images window. When set, and a file name in the CSV
  /// matched no uploaded image, an "Upload images" button is shown.
  final VoidCallback? onUploadImages;

  const TestErrorTable({
    super.key,
    required this.issues,
    this.nothingWasSaved = true,
    this.onUploadImages,
  });

  static bool _isImageField(TestUploadIssue i) =>
      i.field.toLowerCase().contains('image');

  static const String imageHint =
      'A file name only works for an image uploaded to this test with the '
      'Images button (same name, including .png / .jpg). Upload the missing '
      'images and check the CSV again, or paste the full https://... link '
      'instead, or tick "Upload now, add images later" to add these rows '
      'without their pictures.';

  @override
  Widget build(BuildContext context) {
    final errors = testIssueRows(issues.where((i) => !i.isWarning));
    final warnings = testIssueRows(issues.where((i) => i.isWarning));
    final showUploadImages =
        onUploadImages != null && issues.any(isMissingTestImageIssue);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (errors.isNotEmpty)
          CsvIssueList(
            issues: errors,
            maxShown: errors.length,
            kind: CsvFormatKind.test,
            title: nothingWasSaved
                ? null
                : '${errors.length} problem${errors.length == 1 ? '' : 's'} '
                    'in this file.',
            note: issues.where((i) => !i.isWarning).any(_isImageField)
                ? imageHint
                : null,
            action: showUploadImages ? _uploadImagesButton() : null,
          ),
        if (warnings.isNotEmpty) ...[
          if (errors.isNotEmpty) const SizedBox(height: 12),
          CsvIssueList(
            issues: warnings,
            maxShown: warnings.length,
            kind: CsvFormatKind.test,
            warning: true,
            title: '${warnings.length} warning'
                '${warnings.length == 1 ? '' : 's'} - these did not stop the '
                'upload. You can continue.',
            action: errors.isEmpty && showUploadImages
                ? _uploadImagesButton()
                : null,
            showFormatButton: errors.isEmpty,
          ),
        ],
      ],
    );
  }

  Widget _uploadImagesButton() => FilledButton.icon(
        onPressed: onUploadImages,
        style: FilledButton.styleFrom(
          backgroundColor: LmsColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
        label: const Text('Upload images',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
      );
}

/// The server's issues as QBank-style problem lines: sorted by row (file
/// order kept within a row), and the column named in the message when the
/// message does not already name it.
List<CsvRowIssue> testIssueRows(Iterable<TestUploadIssue> issues) {
  final indexed = issues.toList().asMap().entries.toList()
    ..sort((a, b) {
      final byRow = a.value.row.compareTo(b.value.row);
      return byRow != 0 ? byRow : a.key.compareTo(b.key);
    });
  return [
    for (final entry in indexed) _toRowIssue(entry.value),
  ];
}

CsvRowIssue _toRowIssue(TestUploadIssue issue) {
  final field = issue.field.trim();
  final named = field.isEmpty ||
      field == 'header' ||
      issue.message.toLowerCase().contains(field.toLowerCase());
  return CsvRowIssue(
      issue.row, named ? issue.message : '$field: ${issue.message}');
}
