import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:http/http.dart' as http;

import '../models/sheet_row_model.dart';

/// Thrown when the sheet responds but its contents can't be used. The message
/// is written for the admin reading the screen, not for a log.
class SheetCsvException implements Exception {
  final String message;
  const SheetCsvException(this.message);

  @override
  String toString() => message;
}

/// The question bank's own limits (questionBank.controller.js: MIN_OPTIONS,
/// MAX_OPTIONS, VALID_DIFFICULTIES). A row outside them is refused by the API,
/// so it is caught here first, with the row number attached.
const int kMinQuestionOptions = 4;
const int kMaxQuestionOptions = 6;
const List<String> kQuestionDifficulties = ['easy', 'medium', 'hard'];

/// The header row of a question-bank CSV: the same columns as a tab of the
/// question-bank Google Sheet, so a tab downloaded as CSV uploads unchanged.
/// Columns are read by name, so their order does not matter.
///
/// The same header is in DoctorApp-Backend/qbank-questions-template.csv.
const List<String> kQuestionCsvColumns = [
  'question_text',
  'question_image_url',
  'difficulty',
  'marks_correct',
  'marks_incorrect',
  'explanation',
  'tags',
  'status',
  'option1',
  'option1_image_url',
  'option2',
  'option2_image_url',
  'option3',
  'option3_image_url',
  'option4',
  'option4_image_url',
  'option5',
  'option5_image_url',
  'option6',
  'option6_image_url',
  'correct_option',
  'question_id',
];

/// Why the question bank would refuse [row], or null when it would accept it.
///
/// Shared by the CSV upload (which refuses the whole file on any of these)
/// and the sheet sync (which skips and reports the row).
String? questionImportProblem(SheetQuestion row) {
  if (row.questionText.trim().isEmpty) return 'question_text is empty';
  final n = row.options.length;
  if (n < kMinQuestionOptions) {
    return 'has $n option${n == 1 ? '' : 's'}; a question needs '
        '$kMinQuestionOptions to $kMaxQuestionOptions (option1 to option$n '
        'filled, at least up to option$kMinQuestionOptions)';
  }
  if (n > kMaxQuestionOptions) {
    return 'has $n options; at most $kMaxQuestionOptions are allowed';
  }
  if (row.correctIndex == null) {
    return 'correct_option is ${row.correctOption == 0 ? 'missing or not a number' : row.correctOption}; '
        'it must be a number from 1 to $n';
  }
  final difficulty = row.difficulty.trim().toLowerCase();
  if (difficulty.isNotEmpty && !kQuestionDifficulties.contains(difficulty)) {
    return 'difficulty is "${row.difficulty}"; use easy, medium or hard '
        '(or leave it blank for medium)';
  }
  return null;
}

/// One problem in an uploaded CSV, by spreadsheet row (the header is row 1).
class CsvRowIssue {
  final int row;
  final String message;

  const CsvRowIssue(this.row, this.message);

  String get label => row <= 1 ? 'Header' : 'Row $row';

  @override
  String toString() => '$label: $message';
}

/// What an uploaded CSV holds, checked before anything is saved.
class CsvUploadParse {
  /// Active rows that passed every check, in file order.
  final List<SheetQuestion> questions;

  /// Rows whose status is not "active" - left out, as the sheet path does.
  final int inactiveCount;

  /// Every problem found. Non-empty means the file is refused as a whole.
  final List<CsvRowIssue> issues;

  const CsvUploadParse({
    required this.questions,
    required this.inactiveCount,
    required this.issues,
  });

  bool get isValid => issues.isEmpty;
}

/// Reads a published Google Sheet CSV directly - no backend involved.
///
/// This is the "what does the spreadsheet actually say" view, deliberately
/// bypassing the API so it can be compared against what the import produced.
///
/// The same parser reads an uploaded .csv file ([parseUpload]), so a sheet tab
/// downloaded as CSV gives exactly the rows the sheet itself would.
class SheetCsvService {
  final http.Client _client;

  SheetCsvService({http.Client? client}) : _client = client ?? http.Client();

  static const Duration _timeout = Duration(seconds: 20);

  Future<List<SheetQuestion>> fetchQuestions(String csvUrl) async {
    final http.Response response;
    try {
      response = await _client.get(Uri.parse(csvUrl)).timeout(_timeout);
    } on http.ClientException {
      throw const SheetCsvException('Network error. Check your connection and try again.');
    } catch (e) {
      throw SheetCsvException('Could not reach the sheet: $e');
    }

    if (response.statusCode != 200) {
      throw SheetCsvException('The sheet returned ${response.statusCode}. '
          'Check the link is published to the web.');
    }

    final body = utf8.decode(response.bodyBytes);

    // An unpublished sheet redirects to a sign-in page, which arrives as a 200
    // full of HTML. Trusting the status alone would feed that to the parser.
    if (body.trimLeft().startsWith('<')) {
      throw const SheetCsvException(
        'That link returned a web page, not CSV. In the Sheet use '
        'File > Share > Publish to web and pick "Comma-separated values".',
      );
    }

    return parseCsv(body);
  }

  /// Rows addressable by column name: the sheet carries columns whose order
  /// has changed before, so position-based parsing would silently misread.
  ///
  /// Empty lines are kept (not skipped) so a row's index still gives its
  /// spreadsheet row number.
  static List<CsvRow> _decode(String body) {
    // Excel writes a byte-order mark; left in, the first header would be
    // "﻿question_text" and the column would not be found.
    final text = body.startsWith('﻿') ? body.substring(1) : body;
    try {
      return Csv(skipEmptyLines: false).decodeWithHeaders(text);
    } on FormatException catch (e) {
      throw SheetCsvException('That file is not valid CSV: ${e.message}');
    }
  }

  static void _requireQuestionText(List<CsvRow> rows) {
    if (!rows.first.headerMap.containsKey('question_text')) {
      throw const SheetCsvException(
        'No "question_text" column found. Is this the right tab?',
      );
    }
  }

  static String _cell(CsvRow row, String column) =>
      (row[column] ?? '').toString().trim();

  static bool _isBlank(CsvRow row) => row.headerMap.keys
      .every((column) => _cell(row, column).isEmpty);

  /// One row -> [SheetQuestion]. [rowNumber] is the spreadsheet row.
  static SheetQuestion _toQuestion(CsvRow row, int rowNumber) {
    String cell(String column) => _cell(row, column);

    final options = <String>[];
    final optionImages = <String?>[];

    for (var n = 1; n <= kMaxQuestionOptions; n++) {
      final optionText = cell('option$n');
      if (optionText.isEmpty) continue;
      options.add(optionText);
      final image = cell('option${n}_image_url');
      optionImages.add(image.isEmpty ? null : image);
    }

    final questionImage = cell('question_image_url');
    final tagsRaw = cell('tags');

    return SheetQuestion(
      rowNumber: rowNumber,
      questionText: cell('question_text'),
      questionImageUrl: questionImage.isEmpty ? null : questionImage,
      difficulty: cell('difficulty'),
      marksCorrect: cell('marks_correct'),
      marksIncorrect: cell('marks_incorrect'),
      explanation: cell('explanation'),
      status: cell('status').isEmpty ? 'active' : cell('status'),
      tags: tagsRaw.isEmpty
          ? const []
          : tagsRaw.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList(),
      options: options,
      optionImageUrls: optionImages,
      correctOption: int.tryParse(cell('correct_option')) ?? 0,
    );
  }

  /// Split out from the fetch so it can be tested without a network call.
  ///
  /// Lenient, as the sheet view always was: a row with no question text is
  /// skipped (trailing blank rows are normal in a sheet), and a bad row is
  /// returned as-is for the preview to flag.
  List<SheetQuestion> parseCsv(String body) {
    final rows = _decode(body);
    if (rows.isEmpty) return const [];
    _requireQuestionText(rows);

    final questions = <SheetQuestion>[];
    for (var i = 0; i < rows.length; i++) {
      final question = _toQuestion(rows[i], i + 2);
      if (question.questionText.isEmpty) continue;
      questions.add(question);
    }
    return questions;
  }

  /// An uploaded .csv file, as raw bytes from the file picker.
  CsvUploadParse parseUploadBytes(List<int> bytes) =>
      parseUpload(utf8.decode(bytes, allowMalformed: true));

  /// An uploaded .csv file, checked strictly: every problem in every row is
  /// listed with its row number, and any problem refuses the whole file, so
  /// nothing is saved from a half-good upload.
  ///
  /// Same columns and same reading as [parseCsv]. Blank rows are ignored;
  /// rows whose status is not "active" are left out (counted, not checked).
  CsvUploadParse parseUpload(String body) {
    final rows = _decode(body);
    if (rows.isEmpty) {
      // A header alone decodes to no rows at all.
      if (body.split(RegExp(r'\r?\n')).first.contains('question_text')) {
        return const CsvUploadParse(
          questions: [],
          inactiveCount: 0,
          issues: [CsvRowIssue(1, 'the file has a header but no question rows')],
        );
      }
      throw const SheetCsvException('The file is empty.');
    }
    _requireQuestionText(rows);

    final issues = <CsvRowIssue>[];
    final header = rows.first.headerMap;
    for (final column in const ['correct_option', 'option1']) {
      if (!header.containsKey(column)) {
        issues.add(CsvRowIssue(1, 'no "$column" column'));
      }
    }
    if (issues.isNotEmpty) {
      return CsvUploadParse(questions: const [], inactiveCount: 0, issues: issues);
    }

    final questions = <SheetQuestion>[];
    var inactive = 0;

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final rowNumber = i + 2;
      if (_isBlank(row)) continue;

      final question = _toQuestion(row, rowNumber);
      if (!question.isActive) {
        inactive++;
        continue;
      }

      // Options are compacted (a blank option is dropped), so a gap would
      // shift every later option - and correct_option with it.
      var gap = 0;
      for (var n = 1; n <= kMaxQuestionOptions; n++) {
        final filled = _cell(row, 'option$n').isNotEmpty;
        if (!filled && gap == 0) gap = n;
        if (filled && gap != 0) {
          issues.add(CsvRowIssue(rowNumber,
              'option$gap is blank but option$n is filled; fill the options in order'));
          break;
        }
      }

      final problem = questionImportProblem(question);
      if (problem != null) issues.add(CsvRowIssue(rowNumber, problem));

      for (final column in const ['marks_correct', 'marks_incorrect']) {
        final raw = _cell(row, column);
        if (raw.isNotEmpty && num.tryParse(raw) == null) {
          issues.add(CsvRowIssue(rowNumber, '$column "$raw" is not a number'));
        }
      }

      questions.add(question);
    }

    if (issues.isEmpty && questions.isEmpty) {
      issues.add(CsvRowIssue(1, inactive > 0
          ? 'every row is inactive (status column), so there is nothing to add'
          : 'the file has a header but no question rows'));
    }

    return CsvUploadParse(
      questions: issues.isEmpty ? questions : const [],
      inactiveCount: inactive,
      issues: issues,
    );
  }
}
