import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/admin_test_model.dart';
import '../../services/admin_test_service.dart';
import '../../widget/csv_format_help.dart';

/// Everything a rejected CSV upload said, in one table.
///
/// Deliberately not truncated and not collapsed: the importer reports every
/// bad line at once precisely so a 200-row file can be fixed in one pass.
/// Showing "and 12 more" would put the admin back to one error per upload.
///
/// Errors and warnings are separated because they mean different things -
/// warnings did not block the import and must never block the next step.
class TestErrorTable extends StatelessWidget {
  final List<TestUploadIssue> issues;

  /// Shown above the blocking table. Nothing is saved on a blocking error, and
  /// an admin who assumes a partial import will upload a "fixed" file that
  /// duplicates nothing and imports nothing.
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

  @override
  Widget build(BuildContext context) {
    final errors = issues.where((i) => !i.isWarning).toList();
    final warnings = issues.where((i) => i.isWarning).toList();
    final imageHint = errors.any(_isImageField)
        ? '\n\nA file name only works for an image uploaded to this test with '
            'the Images button (same name, including .png / .jpg). Upload the '
            'missing images and check the CSV again, or paste the full '
            'https://... link instead, or tick "Upload now, add images later" '
            'to add these rows without their pictures.'
        : '';
    final showUploadImages =
        onUploadImages != null && issues.any(isMissingTestImageIssue);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showUploadImages) ...[
          FilledButton.icon(
            onPressed: onUploadImages,
            style: FilledButton.styleFrom(
              backgroundColor: LmsColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
            label: const Text('Upload images',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 12),
        ],
        if (errors.isNotEmpty) ...[
          _Banner(
            color: LmsColors.error,
            icon: Icons.error_outline_rounded,
            title: '${errors.length} line${errors.length == 1 ? '' : 's'} '
                'with problems',
            body: nothingWasSaved
                ? 'Nothing was saved — fix these lines and re-upload the file.'
                    '$imageHint'
                : (imageHint.isEmpty ? null : imageHint.trimLeft()),
          ),
          const SizedBox(height: 12),
          _Table(issues: errors, color: LmsColors.error),
          const SizedBox(height: 6),
          // The table says what is wrong; the format says what right looks
          // like.
          const CsvFormatHelpButton(
              kind: CsvFormatKind.test, label: 'View format'),
        ],

        if (warnings.isNotEmpty) ...[
          if (errors.isNotEmpty) const SizedBox(height: 20),
          const _Banner(
            color: Color(0xFFB8860B),
            icon: Icons.warning_amber_rounded,
            title: 'Warnings',
            body: 'These did not stop the upload. You can continue.',
          ),
          const SizedBox(height: 12),
          _Table(issues: warnings, color: const Color(0xFFB8860B)),
        ],
      ],
    );
  }
}

class _Table extends StatelessWidget {
  final List<TestUploadIssue> issues;
  final Color color;

  const _Table({required this.issues, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: LmsColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: color.withValues(alpha: 0.07),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: const [
                SizedBox(
                  width: 84,
                  child: Text('LINE', style: _headStyle),
                ),
                SizedBox(
                  width: 130,
                  child: Text('FIELD', style: _headStyle),
                ),
                Expanded(child: Text('MESSAGE', style: _headStyle)),
              ],
            ),
          ),
          // Capped in height, not in row count: every issue stays reachable by
          // scrolling, which truncation would not allow.
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: Scrollbar(
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: issues.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: LmsColors.border),
                itemBuilder: (_, index) {
                  final issue = issues[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 84,
                          // "Line 147" is the number the admin will search for
                          // in their spreadsheet - not "Row" and not "#".
                          child: Text(
                            'Line ${issue.row}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            issue.field,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontFamily: 'monospace',
                              color: LmsColors.textDark,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            issue.message,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: LmsColors.textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _headStyle = TextStyle(
  fontSize: 10,
  fontWeight: FontWeight.w800,
  letterSpacing: 0.8,
  color: LmsColors.textGrey,
);

class _Banner extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String? body;

  const _Banner({
    required this.color,
    required this.icon,
    required this.title,
    this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                if (body != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    body!,
                    style: TextStyle(fontSize: 12.5, height: 1.35, color: color),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
