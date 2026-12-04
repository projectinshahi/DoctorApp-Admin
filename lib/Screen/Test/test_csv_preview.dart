import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';

/// What a picked Mock Test CSV holds, read in the app so the admin sees the
/// questions BEFORE uploading - the same "check, then save" order as a QBank
/// file (QuizRowsPreview).
///
/// This is a reading, not the check: the backend has no dry-run, so the
/// server's validateRows (DoctorApp-Backend/src/controllers/test.controller.js)
/// still decides on upload and lists every problem by row. The column names
/// read here are the server's: question_order, section, question_text,
/// question_image_url (or _filename), option_a..option_f (+ _image_url or
/// _image_filename), correct_option (a LETTER A-F), explanation, subject,
/// topic. Header names are trimmed and lower-cased, as the server does.

const List<String> kTestOptionLetters = ['A', 'B', 'C', 'D', 'E', 'F'];

// ── Upload wording, matched to the QBank upload (csv_question_upload.dart) ──

/// Said before the file is chosen, like the QBank picker's reminder line.
const String kTestCsvReminder =
    'Before choosing a file, check it follows the Mock Test format: '
    'question_text (or a question picture), option_a to option_d and '
    'correct_option filled on every row, and correct_option is the option '
    'LETTER (A-F), not a number.';

/// "file.csv · 4 questions", or "file.csv · refused", as the QBank picker.
String testPickedFileLine({
  required String fileName,
  required int? questions,
  bool refused = false,
}) {
  if (refused) return '$fileName · refused';
  if (questions == null) return fileName;
  return '$fileName · $questions question${questions == 1 ? '' : 's'}';
}

String testUploadConfirmTitle(int? count, String testTitle) => count == null
    ? 'Upload this file to "$testTitle"?'
    : 'Upload $count question${count == 1 ? '' : 's'} to "$testTitle"?';

/// The confirm's body. [replacing] is the number of questions the test holds
/// now (0 = an empty paper).
String testUploadConfirmBody({
  required String fileName,
  required int replacing,
  required bool allowMissingImages,
}) {
  return [
    'From $fileName.',
    if (replacing > 0)
      'This replaces all $replacing question${replacing == 1 ? '' : 's'} on '
          'this test.',
    'If any row has a problem, nothing is saved and every problem is listed '
        'by row.',
    if (allowMissingImages)
      '"Upload now, add images later" is ticked: rows whose image is not '
          'found are added without it.',
    'Uploading does not publish the test.',
  ].join('\n\n');
}

class TestCsvOption {
  final String letter;
  final String text;

  /// A file name (ecg1.png) or a link, as typed in the CSV. Empty for none.
  final String image;

  const TestCsvOption(
      {required this.letter, required this.text, required this.image});

  bool get isFilled => text.isNotEmpty || image.isNotEmpty;
}

class TestCsvQuestion {
  /// The question number: question_order, or the row's position.
  final int order;

  /// The spreadsheet row (header = row 1), counting data rows only.
  final int row;

  final String section;
  final String questionText;
  final String questionImage;

  /// A to F, blanks included (index 0 = A).
  final List<TestCsvOption> options;

  /// As typed, upper-cased: should be one letter A-F.
  final String correctOption;
  final String explanation;
  final String subject;
  final String topic;

  const TestCsvQuestion({
    required this.order,
    required this.row,
    required this.section,
    required this.questionText,
    required this.questionImage,
    required this.options,
    required this.correctOption,
    required this.explanation,
    required this.subject,
    required this.topic,
  });

  /// The options that hold text or a picture, in letter order.
  List<TestCsvOption> get filledOptions =>
      options.where((o) => o.isFilled).toList();

  /// correct_option names a filled option.
  bool get answerPointsToOption =>
      filledOptions.any((o) => o.letter == correctOption);
}

class TestCsvPreview {
  final List<TestCsvQuestion> questions;

  /// Set when the file could not be read at all (then [questions] is empty).
  final String? readError;

  const TestCsvPreview({this.questions = const [], this.readError});

  bool get isReadable => readError == null;
}

/// Reads [bytes] as a Mock Test CSV. Never throws.
TestCsvPreview readTestCsvPreview(Uint8List bytes) =>
    readTestCsvPreviewText(utf8.decode(bytes, allowMalformed: true));

TestCsvPreview readTestCsvPreviewText(String body) {
  // Excel writes a byte-order mark; left in, the first header would not match.
  final text = body.startsWith('﻿') ? body.substring(1) : body;
  final List<List<dynamic>> records;
  try {
    records = Csv(autoDetect: false).decode(text);
  } on FormatException catch (e) {
    return TestCsvPreview(readError: 'That file is not valid CSV: ${e.message}');
  }
  final rows = records
      .where((r) => r.any((v) => '${v ?? ''}'.trim().isNotEmpty))
      .toList();
  if (rows.isEmpty) {
    return const TestCsvPreview(readError: 'The file is empty.');
  }

  final header = [for (final h in rows.first) '${h ?? ''}'.trim().toLowerCase()];
  String cell(List<dynamic> row, String column) {
    final i = header.indexOf(column);
    if (i < 0 || i >= row.length) return '';
    return '${row[i] ?? ''}'.trim();
  }

  String image(List<dynamic> row, String base) {
    final url = cell(row, '${base}_url');
    return url.isNotEmpty ? url : cell(row, '${base}_filename');
  }

  final questions = <TestCsvQuestion>[];
  for (var i = 1; i < rows.length; i++) {
    final row = rows[i];
    final order = int.tryParse(cell(row, 'question_order'));
    questions.add(TestCsvQuestion(
      order: order != null && order > 0 ? order : i,
      row: i + 1,
      section: cell(row, 'section'),
      questionText: cell(row, 'question_text'),
      questionImage: image(row, 'question_image'),
      options: [
        for (final letter in kTestOptionLetters)
          TestCsvOption(
            letter: letter,
            text: cell(row, 'option_${letter.toLowerCase()}'),
            image: image(row, 'option_${letter.toLowerCase()}_image'),
          ),
      ],
      correctOption: cell(row, 'correct_option').toUpperCase(),
      explanation: cell(row, 'explanation'),
      subject: cell(row, 'subject'),
      topic: cell(row, 'topic'),
    ));
  }

  // In paper order, as the server stores them (file order within a tie).
  final indexed = questions.asMap().entries.toList()
    ..sort((a, b) {
      final byOrder = a.value.order.compareTo(b.value.order);
      return byOrder != 0 ? byOrder : a.key.compareTo(b.key);
    });
  return TestCsvPreview(questions: [for (final e in indexed) e.value]);
}

/// The questions of a picked Mock Test CSV, in the style of the QBank
/// preview (QuizRowsPreview / SheetQuestionCard): number, question, tags,
/// every option with the correct one marked, and the explanation.
///
/// No count picker: a Mock Test uploads the whole file.
class TestCsvRowsPreview extends StatelessWidget {
  final List<TestCsvQuestion> questions;

  const TestCsvRowsPreview({super.key, required this.questions});

  @override
  Widget build(BuildContext context) {
    final n = questions.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Showing the $n question${n == 1 ? '' : 's'} in this file',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: LmsColors.textGrey,
          ),
        ),
        const SizedBox(height: 8),
        for (final q in questions) ...[
          TestCsvQuestionCard(question: q),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class TestCsvQuestionCard extends StatelessWidget {
  final TestCsvQuestion question;

  const TestCsvQuestionCard({super.key, required this.question});

  @override
  Widget build(BuildContext context) {
    final q = question;
    final filled = q.filledOptions;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: LmsColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LmsColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 22),
                height: 22,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: LmsColors.primarySoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('${q.order}',
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: LmsColors.primary)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                    q.questionText.isEmpty ? '(picture only)' : q.questionText,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                        color: q.questionText.isEmpty
                            ? LmsColors.textGrey
                            : LmsColors.textDark)),
              ),
            ],
          ),
          if (q.section.isNotEmpty ||
              q.subject.isNotEmpty ||
              q.topic.isNotEmpty ||
              q.questionImage.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (q.section.isNotEmpty) _Tag(q.section, LmsColors.primary),
                if (q.subject.isNotEmpty) _Tag(q.subject, LmsColors.textGrey),
                if (q.topic.isNotEmpty) _Tag(q.topic, LmsColors.textGrey),
                if (q.questionImage.isNotEmpty)
                  _Tag('Picture: ${q.questionImage}', LmsColors.textGrey),
              ],
            ),
          ],
          const SizedBox(height: 10),
          for (final o in filled)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: _OptionLine(
                  option: o, correct: o.letter == q.correctOption),
            ),
          // An answer that names no filled option is the commonest slip (a
          // number instead of a letter, or E/F left empty) - say so here
          // rather than silently marking nothing. The server refuses it.
          if (!q.answerPointsToOption) ...[
            const SizedBox(height: 6),
            Text(
              q.correctOption.isEmpty
                  ? 'correct_option is empty - no answer key.'
                  : 'correct_option is "${q.correctOption}", which is not the '
                      'letter of a filled option (A-F) - no answer key.',
              style: const TextStyle(fontSize: 11.5, color: LmsColors.error),
            ),
          ],
          if (q.explanation.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: LmsColors.bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                q.explanation,
                style: const TextStyle(
                    fontSize: 12, height: 1.4, color: LmsColors.textGrey),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OptionLine extends StatelessWidget {
  final TestCsvOption option;
  final bool correct;

  const _OptionLine({required this.option, required this.correct});

  @override
  Widget build(BuildContext context) {
    final parts = [
      if (option.text.isNotEmpty) option.text,
      if (option.image.isNotEmpty) '[picture: ${option.image}]',
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          correct ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          size: 15,
          color: correct ? LmsColors.success : LmsColors.textGrey,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${option.letter}. ${parts.join(' ')}',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.3,
              fontWeight: correct ? FontWeight.w700 : FontWeight.w400,
              color: correct ? LmsColors.success : LmsColors.textDark,
            ),
          ),
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;

  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 10.5, fontWeight: FontWeight.w700, color: color)),
    );
  }
}
