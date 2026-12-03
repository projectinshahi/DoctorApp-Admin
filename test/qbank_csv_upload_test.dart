import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:admin_drapp/models/question_bank_model.dart';
import 'package:admin_drapp/models/sheet_row_model.dart';
import 'package:admin_drapp/services/question_bank_service.dart';
import 'package:admin_drapp/services/sheet_csv_service.dart';
import 'package:admin_drapp/services/sheet_question_sync_service.dart';
import 'package:admin_drapp/widget/csv_question_upload.dart';

/// The QBank CSV upload: the same columns as a Google Sheet tab, checked
/// strictly (row-numbered, all or nothing) before anything is saved.
void main() {
  final service = SheetCsvService();
  final header = kQuestionCsvColumns.join(',');

  /// A row in [kQuestionCsvColumns] order from the fields that matter.
  String row({
    String text = 'Q',
    List<String> options = const ['A', 'B', 'C', 'D'],
    String correct = '1',
    String difficulty = 'easy',
    String status = 'active',
    String marksCorrect = '',
  }) {
    final cells = <String, String>{
      'question_text': text,
      'difficulty': difficulty,
      'marks_correct': marksCorrect,
      'status': status,
      'correct_option': correct,
      for (var i = 0; i < options.length; i++) 'option${i + 1}': options[i],
    };
    return kQuestionCsvColumns
        .map((c) => cells[c] ?? '')
        .map((v) => v.contains(',') ? '"$v"' : v)
        .join(',');
  }

  group('parseUpload', () {
    test('a clean file yields its active rows with spreadsheet row numbers', () {
      final parse = service.parseUpload([
        header,
        row(text: 'First'),
        row(text: 'Retired', status: 'inactive'),
        '',
        row(text: 'Third, with a comma', options: ['a', 'b', 'c', 'd', 'e'], correct: '5'),
      ].join('\n'));

      expect(parse.isValid, isTrue);
      expect(parse.inactiveCount, 1);
      expect(parse.questions.map((q) => q.questionText),
          ['First', 'Third, with a comma']);
      // Header = row 1; the blank line still counts as a row.
      expect(parse.questions.map((q) => q.rowNumber), [2, 5]);
      expect(parse.questions.last.correctIndex, 4);
    });

    test('fewer than 4 options is refused with the row number', () {
      final parse = service.parseUpload(
          [header, row(), row(options: ['Yes', 'No'], correct: '2')].join('\n'));

      expect(parse.isValid, isFalse);
      expect(parse.questions, isEmpty, reason: 'nothing partial');
      expect(parse.issues.single.row, 3);
      expect(parse.issues.single.toString(), startsWith('Row 3: has 2 options'));
    });

    test('every bad row is listed, each with its own row number', () {
      final parse = service.parseUpload([
        header,
        row(text: ''), // row 2: options but no text
        row(correct: '7'), // row 3: out of range
        row(correct: 'B'), // row 4: a letter, not a number
        row(difficulty: 'tricky'), // row 5
        row(marksCorrect: 'two'), // row 6
        row(), // row 7: fine
      ].join('\n'));

      expect(parse.isValid, isFalse);
      expect(parse.issues.map((i) => i.row), [2, 3, 4, 5, 6]);
      expect(parse.issues[0].message, contains('question_text'));
      expect(parse.issues[1].message, contains('from 1 to 4'));
      expect(parse.issues[2].message, contains('not a number'));
      expect(parse.issues[3].message, contains('easy, medium or hard'));
      expect(parse.issues[4].message, contains('marks_correct'));
    });

    test('a gap in the options is refused (it would shift correct_option)', () {
      final cells = row().split(',');
      final o2 = kQuestionCsvColumns.indexOf('option2');
      final o5 = kQuestionCsvColumns.indexOf('option5');
      cells[o2] = '';
      cells[o5] = 'E';
      final parse = service.parseUpload([header, cells.join(',')].join('\n'));
      expect(parse.issues.first.message, contains('option2 is blank'));
    });

    test('a byte-order mark and blank difficulty are tolerated', () {
      final parse = service.parseUploadBytes(
          utf8.encode('﻿$header\n${row(difficulty: '')}\n'));
      expect(parse.isValid, isTrue);
      expect(parse.questions.single.difficulty, '');
    });

    test('a file with only a header is refused', () {
      final parse = service.parseUpload('$header\n');
      expect(parse.isValid, isFalse);
      expect(parse.issues.single.label, 'Header');
    });

    test('a file without question_text is not a question file', () {
      expect(() => service.parseUpload('name,age\nAda,36\n'),
          throwsA(isA<SheetCsvException>()));
    });

    test('the copyable template parses cleanly', () {
      final parse = service.parseUpload(qbankCsvTemplate);
      expect(parse.isValid, isTrue, reason: parse.issues.join('\n'));
      expect(parse.questions.single.options, hasLength(4));
      expect(parse.questions.single.tags, ['cardiology']);
    });

    test('the backend template file matches the in-app one', () {
      // Only in the full workspace; the admin repo alone has no backend.
      final file = File('../DoctorApp-Backend/qbank-questions-template.csv');
      if (!file.existsSync()) return;
      expect(file.readAsStringSync().replaceAll('\r\n', '\n'),
          qbankCsvTemplate);
    });
  });

  group('the shared row check (sheet sync too)', () {
    SheetQuestion q(int options) => SheetQuestion(
          questionText: 'Q',
          options: List.generate(options, (i) => 'o$i'),
          optionImageUrls: List.filled(options, null),
          correctOption: 1,
        );

    test('needs 4 to 6 options, like the backend', () {
      expect(questionImportProblem(q(3)), contains('3 options'));
      expect(questionImportProblem(q(4)), isNull);
      expect(questionImportProblem(q(6)), isNull);
      expect(SheetQuestionSyncService.rejectReason(q(2)), isNotNull);
    });
  });

  group('syncInto', () {
    SheetQuestion q(String text, {int? rowNumber}) => SheetQuestion(
          questionText: text,
          options: const ['a', 'b', 'c', 'd'],
          optionImageUrls: const [null, null, null, null],
          correctOption: 1,
          rowNumber: rowNumber,
        );

    test('skips duplicates across every page and creates in bulk batches',
        () async {
      final bank = _FakeBank(existing: List.generate(150, (i) => 'old $i'));
      final sync = SheetQuestionSyncService(questions: bank);

      final rows = [
        q('Old 149'), // on page 2 of the existing questions
        ...List.generate(120, (i) => q('new $i')),
        q('NEW 0'), // duplicate inside the file
      ];
      final result =
          await sync.syncInto(subjectId: 1, topicId: 2, rows: rows);

      expect(result.isSuccess, isTrue);
      expect(result.alreadyPresent, 2);
      expect(result.created, 120);
      expect(result.createdIds, hasLength(120));
      expect(bank.bulkSizes, [100, 20]);
      expect(bank.singleCreates, 0);
    });

    test('falls back to one at a time on a server without the bulk route',
        () async {
      final bank = _FakeBank(bulkMissing: true);
      final result = await SheetQuestionSyncService(questions: bank)
          .syncInto(subjectId: 1, topicId: 2, rows: [q('a'), q('b')]);

      expect(result.created, 2);
      expect(bank.singleCreates, 2);
    });

    test('a refused batch reports its rows by row number', () async {
      final bank = _FakeBank(refuseIndex: 1);
      final result = await SheetQuestionSyncService(questions: bank).syncInto(
          subjectId: 1,
          topicId: 2,
          rows: [q('a', rowNumber: 2), q('b', rowNumber: 3)]);

      expect(result.created, 0);
      expect(result.skipped.first, startsWith('Row 3 "b" - '));
    });
  });
}

class _FakeBank extends QuestionBankService {
  final List<String> existing;
  final bool bulkMissing;
  final int? refuseIndex;

  final bulkSizes = <int>[];
  var singleCreates = 0;
  var _nextId = 1000;

  _FakeBank({
    this.existing = const [],
    this.bulkMissing = false,
    this.refuseIndex,
  });

  @override
  Future<QuestionListResult> getQuestions({
    int? subjectId,
    int? topicId,
    Difficulty? difficulty,
    QuestionStatus? status,
    String? tag,
    String? search,
    String? sort,
    int page = 1,
    int limit = 20,
  }) async {
    final slice = existing.skip((page - 1) * limit).take(limit);
    return QuestionListResult.success(QuestionPage(
      questions: [
        for (final text in slice)
          Question(
            id: 1,
            subjectId: subjectId ?? 0,
            topicId: topicId ?? 0,
            questionText: text,
            difficulty: Difficulty.easy,
            marksCorrect: 1,
            marksIncorrect: 0,
            status: QuestionStatus.active,
          ),
      ],
      total: existing.length,
      page: page,
      limit: limit,
    ));
  }

  @override
  Future<BulkQuestionResult> bulkCreateQuestions(
    List<Question> questions, {
    bool notify = false,
  }) async {
    if (bulkMissing) {
      return BulkQuestionResult.failure('no route', endpointMissing: true);
    }
    if (refuseIndex != null) {
      return BulkQuestionResult.failure('1 invalid',
          problems: [(index: refuseIndex!, message: 'bad')]);
    }
    bulkSizes.add(questions.length);
    return BulkQuestionResult.success(
        [for (final _ in questions) _nextId++]);
  }

  @override
  Future<QuestionResult> createQuestion(Question question) async {
    singleCreates++;
    return QuestionResult.success(null);
  }
}
