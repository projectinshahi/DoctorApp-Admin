import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theam/theam_dart.dart';
import '../core/utils/save_text_file.dart';
import '../services/sheet_csv_service.dart';

/// "Upload format / rules": what a question CSV must look like, shown where
/// the file is chosen, for the people who fill the spreadsheets (medical
/// staff, not developers).
///
/// Two formats exist and they differ in the one place that matters most - the
/// answer column:
///   - QBank (question bank / MCQ subjects): correct_option is a NUMBER 1-6.
///     Checked in the app by SheetCsvService.parseUpload and
///     questionImportProblem (services/sheet_csv_service.dart).
///   - Mock Test (Tests tab): correct_option is a LETTER A-F. Checked by the
///     server, validateRows / questionProblems in
///     DoctorApp-Backend/src/controllers/test.controller.js.
///
/// All rule text lives in [kQbankCsvFormat] / [kTestCsvFormat] below, beside
/// the constants the checks use, so the help cannot quietly disagree with
/// them. test/csv_format_help_test.dart pins the column lists and templates to
/// the validators and to the backend template files.

enum CsvFormatKind { qbank, test }

/// One column, as explained to a content uploader.
class CsvColumnHelp {
  final String name;
  final String meaning;

  const CsvColumnHelp(this.name, this.meaning);
}

/// Everything the help dialog says about one CSV format.
class CsvFormatSpec {
  final CsvFormatKind kind;
  final String title;

  /// One sentence: where this file goes.
  final String intro;

  /// The rule people get wrong most often, shown highlighted at the top.
  final String answerRule;

  final List<CsvColumnHelp> requiredColumns;
  final List<CsvColumnHelp> optionalColumns;
  final List<String> rules;

  /// Header row plus example rows, exactly as "Download template" saves it.
  final String template;

  final String templateFileName;

  /// Example rows shown in the dialog's table (the template may hold more).
  final int exampleRowsShown;

  const CsvFormatSpec({
    required this.kind,
    required this.title,
    required this.intro,
    required this.answerRule,
    required this.requiredColumns,
    required this.optionalColumns,
    required this.rules,
    required this.template,
    required this.templateFileName,
    this.exampleRowsShown = 2,
  });

  /// The template's first line: every column name, in template order.
  String get headerRow => template.split('\n').first.trim();

  List<String> get columns => headerRow.split(',');

  /// The template's example rows as column -> value, read with the same CSV
  /// reader the QBank upload uses, so a quoting slip shows up in the dialog.
  List<Map<String, String>> get exampleRows {
    final rows = Csv().decodeWithHeaders(template);
    return [
      for (final row in rows)
        {
          for (final column in row.headerMap.keys)
            column: (row[column] ?? '').toString().trim(),
        },
    ];
  }
}

// ── Shared wording ───────────────────────────────────────────────────────

const String _kCommaRule =
    'A cell that contains a comma must be inside double quotes, e.g. '
    '"II, III and aVF". Excel and Google Sheets add the quotes for you when '
    'they save a CSV.';

const String _kSaveRule =
    'Save as CSV: in Excel use File > Save As > "CSV UTF-8"; in Google Sheets '
    'use File > Download > "Comma-separated values (.csv)".';

const String _kHeaderRule =
    'Row 1 is the header: the column names, spelt exactly as listed here. '
    'Column order does not matter, and a column you do not need can be left '
    'out (except the required ones).';

// ── QBank ────────────────────────────────────────────────────────────────

/// The QBank template: header plus one example question. Byte-for-byte the
/// same as DoctorApp-Backend/qbank-questions-template.csv. The header is the
/// parser's own column list, so the two cannot drift.
final String _kQbankTemplate = '${kQuestionCsvColumns.join(',')}\n'
    'Which leads show an inferior wall MI?,,medium,1,0,'
    '"II, III and aVF face the inferior wall.",cardiology,active,'
    '"II, III, aVF",,"V1-V4",,"I, aVL, V5, V6",,V7-V9,,,,,,1,\n';

String _optionRange(int from, int to) => from == to
    ? 'option$from'
    : [for (var n = from; n <= to; n++) 'option$n'].join(', ');

final CsvFormatSpec kQbankCsvFormat = CsvFormatSpec(
  kind: CsvFormatKind.qbank,
  title: 'QBank CSV - format and rules',
  intro: 'For question-bank MCQs (Upload CSV on an MCQ subject, or a new '
      'subject built from a CSV file). The question-bank Google Sheet tabs '
      'use these same columns.',
  answerRule: 'correct_option is a NUMBER: 1 for option1, 2 for option2 ... '
      'up to $kMaxQuestionOptions. Not a letter. (Mock Tests use letters - '
      'do not mix them up.)',
  requiredColumns: [
    const CsvColumnHelp('question_text', 'The question.'),
    CsvColumnHelp(_optionRange(1, kMinQuestionOptions),
        'The first $kMinQuestionOptions answer choices. All are needed.'),
    const CsvColumnHelp('correct_option',
        'The number of the right option (1 to $kMaxQuestionOptions). It must '
        'point to an option that is filled in.'),
  ],
  optionalColumns: [
    CsvColumnHelp(_optionRange(kMinQuestionOptions + 1, kMaxQuestionOptions),
        'Extra choices, up to $kMaxQuestionOptions in all. Fill them in '
        'order: no option6 without option5.'),
    CsvColumnHelp('difficulty',
        '${kQuestionDifficulties.join(', ')}. Blank = medium.'),
    const CsvColumnHelp('marks_correct, marks_incorrect',
        'Numbers, e.g. 1 and -0.25. Blank = 1 and 0.'),
    const CsvColumnHelp('explanation', 'Shown after the student answers.'),
    const CsvColumnHelp('tags',
        'Words separated by commas, e.g. "cardiology, ECG".'),
    const CsvColumnHelp('status',
        'active, or leave blank. Any other word (e.g. draft) and the row is '
        'left out.'),
    CsvColumnHelp(
        'question_image_url, option1_image_url ... '
        'option${kMaxQuestionOptions}_image_url',
        'A picture for the question or an option: paste the full link '
        '(https://...).'),
    const CsvColumnHelp('question_id', 'Leave blank. It is ignored.'),
  ],
  rules: const [
    _kHeaderRule,
    'One question per row.',
    'Each question has $kMinQuestionOptions to $kMaxQuestionOptions options, '
        'filled in order with no gaps (option1, option2, option3, option4, '
        'then option5, option6).',
    'correct_option is a number from 1 to $kMaxQuestionOptions and its '
        'option must be filled in.',
    'difficulty is easy, medium or hard (blank = medium); marks are numbers.',
    'status is active or blank - any other value and the row is skipped.',
    'Image columns take a full link (https://...).',
    _kCommaRule,
    _kSaveRule,
    'If ANY row has a problem, the whole file is refused and nothing is '
        'saved. Every problem is listed with its row number (the header is '
        'row 1) - fix them all and choose the file again.',
    'A question whose text is already in the same subject and topic is '
        'skipped, not added twice.',
    'Google Sheet: the sheet tabs follow these same rules, but there a bad '
        'row is skipped (and listed) instead of stopping everything.',
  ],
  template: _kQbankTemplate,
  templateFileName: 'qbank-questions-template.csv',
);

// ── Mock Test ────────────────────────────────────────────────────────────

/// The server's limits for a test upload (DoctorApp-Backend/src/routes/
/// test.routes.js: 5 MB CSV, 2 MB per image).
const int kTestCsvMaxMb = 5;
const int kTestImageMaxMb = 2;

/// The Mock Test template: header plus example questions (one with a fifth
/// option). Same content as DoctorApp-Backend/test-questions-template.csv.
const String _kTestTemplate =
    'question_order,section,question_text,question_image_url,option_a,'
    'option_a_image_url,option_b,option_b_image_url,option_c,'
    'option_c_image_url,option_d,option_d_image_url,option_e,'
    'option_e_image_url,option_f,option_f_image_url,correct_option,'
    'explanation,subject,topic\n'
    '1,Part A,"A 60-year-old man with crushing chest pain and ST elevation in '
    'II, III and aVF has an infarct of which wall?",,Inferior wall,,'
    'Anterior wall,,Lateral wall,,Posterior wall,,,,,,A,'
    '"Leads II, III and aVF face the inferior wall.",Cardiology,MI\n'
    '2,Part B,Which lab finding confirms diabetic ketoacidosis?,,'
    '"Hyperglycemia, ketosis and acidosis",,Hyperglycemia alone,,'
    'Ketosis alone,,Normal glucose with acidosis,,,,,,A,'
    'DKA is defined by all three together.,Endocrinology,DKA\n'
    '3,Part B,Which is the most common cause of secondary amenorrhea?,,'
    'Pregnancy,,Menopause,,Turner syndrome,,PCOS,,,,,,A,'
    'Pregnancy must always be excluded first.,OBGYN,Gynaecology\n'
    '4,Part B,Which nerve is injured in a mid-shaft humerus fracture?,,'
    'Axillary,,Radial,,Median,,Ulnar,,Musculocutaneous,,,,B,'
    'The radial nerve runs in the spiral groove.,Anatomy,Upper limb\n';

const CsvFormatSpec kTestCsvFormat = CsvFormatSpec(
  kind: CsvFormatKind.test,
  title: 'Mock Test CSV - format and rules',
  intro: 'For a Mock Test paper (Upload CSV / Replace questions (CSV) on the '
      'Tests page). The upload replaces all of the test\'s questions.',
  answerRule: 'correct_option is a LETTER: A, B, C or D (E or F when those '
      'options are used). Not a number. (QBank uses numbers - do not mix '
      'them up.)',
  // Same order as the QBank help: question, options, answer.
  requiredColumns: [
    CsvColumnHelp('question_text',
        'The question. Can be left blank only if question_image_url has a '
        'picture.'),
    CsvColumnHelp('option_a, option_b, option_c, option_d',
        'The four answer choices. Each needs text, or a picture in '
        'option_a_image_url ... option_d_image_url.'),
    CsvColumnHelp('correct_option',
        'The letter of the right option, A to F. It must point to an option '
        'that is filled in.'),
  ],
  optionalColumns: [
    CsvColumnHelp('option_e, option_f',
        'A fifth and sixth choice. option_f needs option_e filled.'),
    CsvColumnHelp('question_order',
        'Question number: whole numbers 1, 2, 3 ... with no repeats. Blank = '
        'the order of the rows.'),
    CsvColumnHelp('section',
        'Part of the paper, e.g. Part A. Rows with the same section are '
        'grouped. Blank = no parts.'),
    CsvColumnHelp('explanation, subject, topic', 'Shown with the answer.'),
    CsvColumnHelp(
        'question_image_url, option_a_image_url ... option_f_image_url',
        'A picture: the file name of an image uploaded to this test with the '
        '"Images" button (e.g. ecg1.png), or a full link (https://...). '
        'question_image_filename, option_a_image_filename ... also work as '
        'column names.'),
  ],
  rules: [
    _kHeaderRule,
    'One question per row. The number of rows should match the test\'s '
        'question count - it still uploads, but cannot be published until '
        'they match.',
    'option_a to option_d are needed on every row (text or picture). '
        'option_e and option_f are optional; option_f only if option_e is '
        'filled.',
    'correct_option is a letter A to F (not a number) and its option must be '
        'filled in.',
    'question_order, if used: whole numbers, no number used twice.',
    'Images: upload them FIRST with the "Images" button (on the test row, or '
        'beside Choose CSV file), then type each file name in the CSV. The '
        'name must match the uploaded file, including the ending (.png, .jpg '
        '...); capital letters do not matter (ECG1.PNG = ecg1.png). Two '
        'uploaded images with the same name cannot be used by name.',
    'Or paste the full https:// link of a picture instead of a file name.',
    'Uploading the CSV before the images? Tick "Upload now, add images '
        'later": rows whose image is not found are added without it and '
        'listed as warnings. Then upload the images and upload the CSV again '
        '(or add each picture in the question editor) before publishing.',
    'Images are JPG, PNG, WebP or SVG, up to $kTestImageMaxMb MB each, at '
        'most 200 per upload. They cannot be changed once students have '
        'attempted the test.',
    _kCommaRule,
    _kSaveRule,
    'The CSV file can be up to $kTestCsvMaxMb MB; each image up to '
        '$kTestImageMaxMb MB.',
    'After you choose the file, its questions are shown. Nothing is sent '
        'until you click "Upload N questions" and confirm.',
    'If ANY row has a problem, the whole file is refused and nothing is '
        'saved. Every problem is listed with its row number (the header is '
        'row 1) - fix them all and choose the file again.',
    'Questions can be replaced only while the test is not published '
        '(unpublish first), and never after students have attempted it.',
    'Uploading never publishes. You review the paper, then publish.',
  ],
  template: _kTestTemplate,
  templateFileName: 'test-questions-template.csv',
);

CsvFormatSpec csvFormatSpec(CsvFormatKind kind) => switch (kind) {
      CsvFormatKind.qbank => kQbankCsvFormat,
      CsvFormatKind.test => kTestCsvFormat,
    };

// ── UI ───────────────────────────────────────────────────────────────────

/// Opens the "Upload format / rules" dialog for [kind].
Future<void> showCsvFormatHelp(BuildContext context, CsvFormatKind kind) {
  return showDialog<void>(
    context: context,
    builder: (_) => CsvFormatHelpDialog(spec: csvFormatSpec(kind)),
  );
}

/// The "View format / rules" link placed beside every CSV upload action.
class CsvFormatHelpButton extends StatelessWidget {
  final CsvFormatKind kind;

  /// Icon only (with a tooltip), for tight rows of actions.
  final bool compact;

  final String label;

  const CsvFormatHelpButton({
    super.key,
    required this.kind,
    this.compact = false,
    this.label = 'View format / rules',
  });

  @override
  Widget build(BuildContext context) {
    void open() => showCsvFormatHelp(context, kind);
    if (compact) {
      return IconButton(
        onPressed: open,
        tooltip: kind == CsvFormatKind.qbank
            ? 'QBank CSV format / rules'
            : 'Mock Test CSV format / rules',
        visualDensity: VisualDensity.compact,
        iconSize: 17,
        color: LmsColors.primary,
        icon: const Icon(Icons.help_outline_rounded),
      );
    }
    return TextButton.icon(
      onPressed: open,
      icon: const Icon(Icons.rule_rounded, size: 17),
      label: Text(label),
    );
  }
}

/// A one-line pointer for the QBank Google Sheet source: the sheet tabs follow
/// the same columns and rules as a QBank CSV file.
class QbankSheetRulesNote extends StatelessWidget {
  const QbankSheetRulesNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          'Sheet tabs follow the QBank CSV rules (correct_option is a number).',
          style: TextStyle(fontSize: 11.5, color: LmsColors.textGrey),
        ),
        TextButton(
          onPressed: () => showCsvFormatHelp(context, CsvFormatKind.qbank),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(0, 28),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('View format / rules',
              style: TextStyle(fontSize: 11.5)),
        ),
      ],
    );
  }
}

class CsvFormatHelpDialog extends StatelessWidget {
  final CsvFormatSpec spec;

  const CsvFormatHelpDialog({super.key, required this.spec});

  void _toast(BuildContext context, String text) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _copyHeader(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: spec.headerRow));
    if (context.mounted) {
      _toast(context, 'Header row copied. Paste it into row 1 of your sheet.');
    }
  }

  Future<void> _copyTemplate(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: spec.template));
    if (context.mounted) {
      _toast(context,
          'Template copied. Paste it into a spreadsheet or a .csv file.');
    }
  }

  Future<void> _download(BuildContext context) async {
    var saved = false;
    try {
      saved = await saveTextFile(
          fileName: spec.templateFileName, text: spec.template);
    } catch (_) {
      // No save dialog on this platform: copying is the fallback.
      if (context.mounted) await _copyTemplate(context);
      return;
    }
    if (saved && context.mounted) {
      _toast(context, '${spec.templateFileName} saved.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isQbank = spec.kind == CsvFormatKind.qbank;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(spec.title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(spec.intro, style: _body),
              const SizedBox(height: 12),
              _Callout(
                icon: isQbank ? Icons.pin_outlined : Icons.abc_rounded,
                text: spec.answerRule,
              ),
              const SizedBox(height: 16),
              const _Heading('Required columns'),
              for (final c in spec.requiredColumns) _ColumnLine(c),
              const SizedBox(height: 12),
              const _Heading('Optional columns'),
              for (final c in spec.optionalColumns) _ColumnLine(c),
              const SizedBox(height: 12),
              const _Heading('Rules'),
              for (final rule in spec.rules) _RuleLine(rule),
              const SizedBox(height: 12),
              const _Heading('Example'),
              const SizedBox(height: 4),
              _ExampleTable(spec: spec),
              const SizedBox(height: 12),
              const _Heading('Header row'),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: LmsColors.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: LmsColors.border),
                ),
                child: SelectableText(
                  spec.headerRow,
                  style: const TextStyle(
                      fontSize: 11.5, height: 1.4, fontFamily: 'monospace'),
                ),
              ),
            ],
          ),
        ),
      ),
      actionsOverflowButtonSpacing: 4,
      actions: [
        TextButton.icon(
          onPressed: () => _copyHeader(context),
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copy header row'),
        ),
        TextButton.icon(
          onPressed: () => _copyTemplate(context),
          icon: const Icon(Icons.content_paste_rounded, size: 16),
          label: const Text('Copy template'),
        ),
        TextButton.icon(
          onPressed: () => _download(context),
          icon: const Icon(Icons.download_rounded, size: 16),
          label: const Text('Download template'),
        ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}

const _body = TextStyle(fontSize: 12.5, height: 1.45, color: LmsColors.textDark);

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: LmsColors.textDark)),
      );
}

class _Callout extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Callout({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: LmsColors.primarySoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LmsColors.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: LmsColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    fontWeight: FontWeight.w700,
                    color: LmsColors.textDark)),
          ),
        ],
      ),
    );
  }
}

class _ColumnLine extends StatelessWidget {
  final CsvColumnHelp column;
  const _ColumnLine(this.column);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text.rich(
        TextSpan(children: [
          const TextSpan(text: '•  '),
          TextSpan(
              text: column.name,
              style: const TextStyle(
                  fontFamily: 'monospace', fontWeight: FontWeight.w700)),
          TextSpan(text: ' - ${column.meaning}'),
        ]),
        style: _body,
      ),
    );
  }
}

class _RuleLine extends StatelessWidget {
  final String rule;
  const _RuleLine(this.rule);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.check_box_outlined,
                size: 15, color: LmsColors.success),
          ),
          const SizedBox(width: 7),
          Expanded(child: Text(rule, style: _body)),
        ],
      ),
    );
  }
}

/// The first example rows, with only the columns they actually fill (a blank
/// image column in every row adds width and nothing else).
class _ExampleTable extends StatelessWidget {
  final CsvFormatSpec spec;
  const _ExampleTable({required this.spec});

  @override
  Widget build(BuildContext context) {
    final rows = spec.exampleRows.take(spec.exampleRowsShown).toList();
    final columns = [
      for (final c in spec.columns)
        if (rows.any((r) => (r[c] ?? '').isNotEmpty)) c,
    ];
    const cellPad = EdgeInsets.symmetric(horizontal: 8, vertical: 6);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: LmsColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: const TableBorder(
            horizontalInside: BorderSide(color: LmsColors.border),
            verticalInside: BorderSide(color: LmsColors.border),
          ),
          children: [
            TableRow(
              decoration: const BoxDecoration(color: LmsColors.bg),
              children: [
                for (final c in columns)
                  Padding(
                    padding: cellPad,
                    child: Text(c,
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'monospace',
                            color: LmsColors.textDark)),
                  ),
              ],
            ),
            for (final r in rows)
              TableRow(children: [
                for (final c in columns)
                  Padding(
                    padding: cellPad,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(r[c] ?? '',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: c == 'correct_option'
                                  ? FontWeight.w800
                                  : FontWeight.w400,
                              color: c == 'correct_option'
                                  ? LmsColors.primary
                                  : LmsColors.textDark)),
                    ),
                  ),
              ]),
          ],
        ),
      ),
    );
  }
}
