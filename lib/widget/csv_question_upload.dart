import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/theam/theam_dart.dart';
import '../models/quiz_model.dart';
import '../models/sheet_row_model.dart';
import '../services/quiz_service.dart';
import '../services/sheet_csv_service.dart';
import '../services/sheet_question_sync_service.dart';
import 'csv_format_help.dart';
import 'sheet_quiz_picker.dart';

/// QBank questions from a .csv file instead of the Google Sheet.
///
/// The file is read with the sheet's own parser (SheetCsvService), so a sheet
/// tab saved with File > Download > CSV uploads unchanged. Unlike the live
/// sheet, a file is checked strictly before anything is saved: any bad row
/// refuses the whole file, with every problem listed by row number.

/// A .csv the admin picked, already parsed and checked.
class PickedQuestionCsv {
  final String fileName;
  final CsvUploadParse parse;

  const PickedQuestionCsv({required this.fileName, required this.parse});
}

/// Opens the file dialog and parses the file. Null when the admin cancelled.
Future<PickedQuestionCsv?> pickQuestionCsv() async {
  final picked = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['csv'],
    withData: true, // web has no file path to read from
  );
  if (picked == null || picked.files.single.bytes == null) return null;
  final file = picked.files.single;

  CsvUploadParse parse;
  try {
    parse = SheetCsvService().parseUploadBytes(file.bytes!);
  } on SheetCsvException catch (e) {
    parse = CsvUploadParse(
      questions: const [],
      inactiveCount: 0,
      issues: [CsvRowIssue(1, e.message)],
    );
  }
  return PickedQuestionCsv(fileName: file.name, parse: parse);
}

/// The header row plus one example question, for "Copy template".
/// Same content as DoctorApp-Backend/qbank-questions-template.csv; the rules
/// and template live in csv_format_help.dart.
String get qbankCsvTemplate => kQbankCsvFormat.template;

/// The QBank "Upload format / rules" help (csv_format_help.dart).
Future<void> showQuestionCsvFormat(BuildContext context) =>
    showCsvFormatHelp(context, CsvFormatKind.qbank);

/// The amber of a problem list that did not stop the upload.
const Color kCsvWarningColor = Color(0xFFB8860B);

/// The heading of a refused file's problem list, worded the same for QBank and
/// Mock Test files.
String csvRefusedHeading(int count) =>
    '$count problem${count == 1 ? '' : 's'} in this file. Nothing was saved - '
    'fix ${count == 1 ? 'it' : 'them'} and choose the file again.';

/// Every problem in a refused file, by row ("Row N", the header is row 1).
///
/// Shared by both CSV uploads: QBank (checked in the app) and Mock Test
/// (checked by the server, see TestErrorTable), so a problem looks the same
/// whichever file it is in.
class CsvIssueList extends StatelessWidget {
  final List<CsvRowIssue> issues;

  /// How many rows to list before "...and N more".
  final int maxShown;

  /// Which format "View format" opens.
  final CsvFormatKind kind;

  /// Amber "did not stop the upload" list instead of a red refusal.
  final bool warning;

  /// Replaces the default heading ([csvRefusedHeading]).
  final String? title;

  /// A line under the heading (e.g. how image names are matched).
  final String? note;

  /// A button shown under the heading (e.g. "Upload images").
  final Widget? action;

  /// The "View format" link at the bottom.
  final bool showFormatButton;

  const CsvIssueList({
    super.key,
    required this.issues,
    this.maxShown = 40,
    this.kind = CsvFormatKind.qbank,
    this.warning = false,
    this.title,
    this.note,
    this.action,
    this.showFormatButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final shown = issues.take(maxShown).toList();
    final color = warning ? kCsvWarningColor : LmsColors.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warning ? kCsvWarningColor.withValues(alpha: 0.08) : LmsColors.errorBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: warning
                ? kCsvWarningColor.withValues(alpha: 0.35)
                : LmsColors.errorBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                  warning
                      ? Icons.warning_amber_rounded
                      : Icons.error_outline_rounded,
                  size: 18,
                  color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title ?? csvRefusedHeading(issues.length),
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700, color: color),
                ),
              ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 6),
            Text(note!,
                style: TextStyle(fontSize: 12, height: 1.4, color: color)),
          ],
          if (action != null) ...[
            const SizedBox(height: 8),
            action!,
          ],
          const SizedBox(height: 8),
          for (final issue in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 64,
                    child: Text(issue.label,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: color)),
                  ),
                  Expanded(
                    child: Text(issue.message,
                        style: TextStyle(
                            fontSize: 12, height: 1.35, color: color)),
                  ),
                ],
              ),
            ),
          if (issues.length > shown.length)
            Text('...and ${issues.length - shown.length} more',
                style: TextStyle(fontSize: 12, color: color)),
          if (showFormatButton) ...[
            const SizedBox(height: 6),
            // The list says what is wrong; the format says what right looks
            // like. Both are needed to fix a file.
            CsvFormatHelpButton(kind: kind, label: 'View format'),
          ],
        ],
      ),
    );
  }
}

/// The CSV side of "Add MCQ subject": what the admin picked from a file.
class CsvQuizDraft {
  final String fileName;
  final List<SheetQuestion> questions;

  const CsvQuizDraft({required this.fileName, required this.questions});
}

/// "Upload CSV file" in the lesson sheet: choose a file, see its problems or
/// its questions, and pick how many the quiz uses - the same preview and
/// count picker as the Google Sheet source.
class CsvQuizPicker extends StatefulWidget {
  /// Fires with null whenever there is nothing usable (no file, or a file
  /// with problems).
  final ValueChanged<CsvQuizDraft?> onChanged;

  /// Where the questions will be saved, shown so the admin knows.
  final String destination;

  /// Set by the parent when Save was pressed with nothing selected.
  final String? validationError;

  const CsvQuizPicker({
    super.key,
    required this.onChanged,
    required this.destination,
    this.validationError,
  });

  @override
  State<CsvQuizPicker> createState() => _CsvQuizPickerState();
}

class _CsvQuizPickerState extends State<CsvQuizPicker> {
  PickedQuestionCsv? _file;
  int _count = 0;
  bool _picking = false;

  List<SheetQuestion> get _pool => _file?.parse.questions ?? const [];

  void _emit() {
    final file = _file;
    widget.onChanged(file != null && file.parse.isValid && _count > 0
        ? CsvQuizDraft(
            fileName: file.fileName,
            questions: _pool.take(_count).toList(),
          )
        : null);
  }

  Future<void> _pick() async {
    setState(() => _picking = true);
    final picked = await pickQuestionCsv();
    if (!mounted) return;
    setState(() {
      _picking = false;
      if (picked != null) {
        _file = picked;
        // Default to the whole file, as the sheet source does.
        _count = picked.parse.questions.length;
      }
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Quiz from a CSV file',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: LmsColors.textDark)),
        const SizedBox(height: 4),
        Text(
          'The questions are saved in the question bank under '
          '${widget.destination}, then the quiz is built from them. '
          'Questions already there are not duplicated.',
          style: const TextStyle(fontSize: 12, color: LmsColors.textGrey),
        ),
        const SizedBox(height: 8),
        // Said before the file is chosen, not only after it is refused.
        const Text(
          'Before choosing a file, check it follows the QBank format: '
          'question_text, option1 to option4 and correct_option filled on '
          'every row, and correct_option is the option NUMBER (1-6), not a '
          'letter.',
          style: TextStyle(fontSize: 12, color: LmsColors.textDark, height: 1.4),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _picking ? null : _pick,
              style: FilledButton.styleFrom(
                backgroundColor: LmsColors.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11)),
              ),
              icon: const Icon(Icons.upload_file_rounded, size: 17),
              label: Text(file == null ? 'Choose CSV file' : 'Choose another file',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            const CsvFormatHelpButton(kind: CsvFormatKind.qbank),
          ],
        ),
        if (file != null) ...[
          const SizedBox(height: 10),
          Text(
            '${file.fileName} · ${file.parse.isValid ? '${_pool.length} question${_pool.length == 1 ? '' : 's'}' : 'refused'}',
            style: const TextStyle(fontSize: 12.5, color: LmsColors.textGrey),
          ),
          const SizedBox(height: 12),
          if (!file.parse.isValid)
            CsvIssueList(issues: file.parse.issues)
          else
            QuizRowsPreview(
              pool: _pool,
              count: _count,
              inactiveCount: file.parse.inactiveCount,
              onCountChanged: (value) {
                setState(() => _count = value);
                _emit();
              },
            ),
        ],
        if (widget.validationError != null) ...[
          const SizedBox(height: 8),
          Text(widget.validationError!,
              style: const TextStyle(fontSize: 12, color: LmsColors.error)),
        ],
      ],
    );
  }
}

/// "Upload CSV" on an existing MCQ subject: adds the file's questions to the
/// pool of [quiz] (its subject + topic) and makes the quiz serve them.
///
///   - a pinned (manual) quiz gets the new questions appended to its pins;
///   - a filter quiz with a fixed questionCount serves that many more;
///   - a filter quiz with no count already serves every match.
///
/// Returns true when anything was added, so the caller can reload counts.
Future<bool> uploadCsvToQuiz(BuildContext context, Quiz quiz) async {
  final picked = await pickQuestionCsv();
  if (picked == null || !context.mounted) return false;

  final parse = picked.parse;
  if (!parse.isValid) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('${picked.fileName} was not uploaded'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(child: CsvIssueList(issues: parse.issues)),
        ),
        // "View format" is inside the issue list itself.
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
    return false;
  }

  final n = parse.questions.length;
  final where = [quiz.subjectName, quiz.topicName]
      .whereType<String>()
      .where((s) => s.trim().isNotEmpty)
      .join(' › ');
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Add $n question${n == 1 ? '' : 's'}?'),
      content: Text(
        'From ${picked.fileName} to "${quiz.title}"'
        '${where.isEmpty ? '' : ' ($where)'}.\n\n'
        'Questions whose text is already in this subject and topic are '
        'skipped, not duplicated.'
        '${parse.inactiveCount > 0 ? ' ${parse.inactiveCount} inactive row${parse.inactiveCount == 1 ? ' is' : 's are'} left out.' : ''}',
        style: const TextStyle(fontSize: 13.5, height: 1.45),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add questions')),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  // Blocking: the upload must not be started twice, and the backend may be
  // cold-starting.
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  final sync = await SheetQuestionSyncService().syncInto(
    subjectId: quiz.subjectId,
    topicId: quiz.topicId,
    rows: parse.questions,
  );

  String? quizNote;
  if (sync.isSuccess && sync.createdIds.isNotEmpty) {
    quizNote = await _serveNewQuestions(quiz, sync);
  }

  if (!context.mounted) return sync.created > 0;
  Navigator.of(context, rootNavigator: true).pop(); // the spinner

  final lines = <String>[
    if (!sync.isSuccess)
      sync.errorMessage ?? 'The upload failed.'
    else ...[
      '${sync.created} added, ${sync.alreadyPresent} already there.',
      ?quizNote,
      if (sync.skipped.isNotEmpty) ...[
        '',
        '${sync.skipped.length} not saved:',
        ...sync.skipped.take(10),
        if (sync.skipped.length > 10) '...and ${sync.skipped.length - 10} more',
      ],
    ],
  ];

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(sync.isSuccess ? 'Upload finished' : 'Upload failed'),
      content: SingleChildScrollView(
        child: Text(lines.join('\n'),
            style: const TextStyle(fontSize: 13, height: 1.45)),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
      ],
    ),
  );
  return sync.created > 0;
}

/// Makes [quiz] serve what the sync just created. Returns a line for the
/// result dialog, or null when nothing needed saying.
Future<String?> _serveNewQuestions(Quiz quiz, SyncResult sync) async {
  final service = QuizService();
  final set = await service.getQuestionSet(quiz.id);
  if (!set.isSuccess || set.set == null) {
    return 'The questions are in the bank, but the quiz could not be checked '
        '(${set.errorMessage}). Open its questions to confirm they are served.';
  }

  if (set.set!.isManual) {
    final added = await service.addToQuestionSet(
        quizId: quiz.id, questionIds: sync.createdIds);
    return added.isSuccess
        ? 'This quiz uses a fixed question list; the new questions were added '
            'to the end of it.'
        : 'The questions are in the bank, but adding them to this quiz\'s '
            'fixed list failed: ${added.errorMessage}';
  }

  // Read fresh: a list row may be stale, or may not carry the count at all.
  final fresh = await service.get(quiz.id);
  final count = fresh.quiz?.questionCount ?? quiz.questionCount;
  if (count == null) return null; // serves every match already

  final next = count + sync.created;
  final updated = await service.setQuestionCount(quiz.id, next);
  return updated.isSuccess
      ? 'The quiz now serves $next questions (was $count).'
      : 'The questions are in the bank, but the quiz still serves $count: '
          '${updated.errorMessage}';
}
