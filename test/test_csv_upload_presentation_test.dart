import 'package:admin_drapp/Screen/Test/test_csv_preview.dart';
import 'package:admin_drapp/Screen/Test/test_error_table.dart';
import 'package:admin_drapp/models/admin_test_model.dart';
import 'package:admin_drapp/widget/csv_format_help.dart';
import 'package:admin_drapp/widget/csv_question_upload.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Mock Test CSV upload is presented the way the QBank one is: reminder
/// line, the file read and shown before saving, one confirm, and problems as
/// "Row N: message" in the shared CsvIssueList. The columns stay the Mock Test
/// ones (option_a..option_f, correct_option a LETTER).
void main() {
  group('reading a Mock Test CSV for the preview', () {
    test('the template reads as its four questions, letters A-F', () {
      final preview = readTestCsvPreviewText(kTestCsvFormat.template);
      expect(preview.isReadable, isTrue);
      final qs = preview.questions;
      expect(qs.map((q) => q.order), [1, 2, 3, 4]);
      expect(qs.map((q) => q.correctOption), ['A', 'A', 'A', 'B']);
      expect(qs.map((q) => q.section), ['Part A', 'Part B', 'Part B', 'Part B']);
      expect(qs.every((q) => q.answerPointsToOption), isTrue);
      expect(qs.last.filledOptions.map((o) => o.letter),
          ['A', 'B', 'C', 'D', 'E']);
      expect(qs.first.questionText, contains('II, III and aVF'));
      expect(qs.first.subject, 'Cardiology');
    });

    test('BOM, header case, _filename alias and question_order', () {
      const csv = '﻿Question_Order, question_text ,option_a,option_b,'
          'option_c,option_d,option_a_image_filename,correct_option\n'
          '2,Second,a,b,c,d,,b\n'
          '1,First,,b,c,d,ecg1.png,a\n';
      final qs = readTestCsvPreviewText(csv).questions;
      expect(qs.map((q) => q.questionText), ['First', 'Second']);
      expect(qs.first.options.first.image, 'ecg1.png');
      expect(qs.first.answerPointsToOption, isTrue);
      expect(qs.last.correctOption, 'B');
    });

    test('a number in correct_option names no option', () {
      const csv = 'question_text,option_a,option_b,option_c,option_d,'
          'correct_option\nQ,a,b,c,d,1\n';
      final q = readTestCsvPreviewText(csv).questions.single;
      expect(q.order, 1);
      expect(q.answerPointsToOption, isFalse);
    });

    test('an empty file has no preview, and says why', () {
      final preview = readTestCsvPreviewText('  \n');
      expect(preview.isReadable, isFalse);
      expect(preview.readError, isNotEmpty);
    });
  });

  group('wording matches the QBank upload', () {
    test('reminder says LETTER A-F, not a number', () {
      expect(kTestCsvReminder, startsWith('Before choosing a file'));
      expect(kTestCsvReminder, contains('LETTER (A-F)'));
      expect(kTestCsvReminder, contains('option_a to option_d'));
    });

    test('file line, confirm title and body', () {
      expect(testPickedFileLine(fileName: 'p.csv', questions: 4),
          'p.csv · 4 questions');
      expect(testPickedFileLine(fileName: 'p.csv', questions: 1),
          'p.csv · 1 question');
      expect(
          testPickedFileLine(fileName: 'p.csv', questions: 4, refused: true),
          'p.csv · refused');
      expect(testUploadConfirmTitle(4, 'Grand test 1'),
          'Upload 4 questions to "Grand test 1"?');
      final body = testUploadConfirmBody(
          fileName: 'p.csv', replacing: 100, allowMissingImages: true);
      expect(body, contains('This replaces all 100 questions'));
      expect(body, contains('Upload now, add images later'));
      expect(body, contains('nothing is saved'));
      expect(
          testUploadConfirmBody(
              fileName: 'p.csv', replacing: 0, allowMissingImages: false),
          isNot(contains('replaces')));
    });
  });

  group('server problems as QBank-style rows', () {
    test('sorted by row, header is row 1, column named once', () {
      final rows = testIssueRows(const [
        TestUploadIssue(
            row: 5, field: 'correct_option', message: '"1" must be one of A, B'),
        TestUploadIssue(
            row: 1, field: 'header', message: 'Missing column(s): x'),
        TestUploadIssue(
            row: 3,
            field: 'option_a',
            message: 'Option A needs text or an image'),
        TestUploadIssue(
            row: 3,
            field: 'question_order',
            message: 'question_order must be a whole number'),
      ]);
      expect(rows.map((r) => r.toString()), [
        'Header: Missing column(s): x',
        'Row 3: option_a: Option A needs text or an image',
        'Row 3: question_order must be a whole number',
        'Row 5: correct_option: "1" must be one of A, B',
      ]);
    });

    testWidgets('TestErrorTable looks like the QBank problem list',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TestErrorTable(issues: [
              TestUploadIssue(
                  row: 4,
                  field: 'option_b',
                  message: 'Option B needs text or an image'),
              TestUploadIssue(
                  row: 2,
                  field: 'question_text',
                  message: 'Question needs text or an image'),
              TestUploadIssue(
                  row: 1,
                  field: 'header',
                  severity: 'warning',
                  message: 'This test expects 100 questions and the file has '
                      '2.'),
            ]),
          ),
        ),
      ));
      expect(find.byType(CsvIssueList), findsNWidgets(2));
      expect(find.text(csvRefusedHeading(2)), findsOneWidget);
      expect(find.text('Row 2'), findsOneWidget);
      expect(find.text('Row 4'), findsOneWidget);
      expect(find.text('Header'), findsOneWidget);
      expect(find.textContaining('1 warning - these did not stop the upload'),
          findsOneWidget);
      // One "View format", under the problem list, as in QBank.
      expect(find.text('View format'), findsOneWidget);
      // Row 2 is listed before row 4.
      expect(tester.getTopLeft(find.text('Row 2')).dy,
          lessThan(tester.getTopLeft(find.text('Row 4')).dy));
    });
  });

  testWidgets('preview shows every question, correct option marked',
      (tester) async {
    final qs = readTestCsvPreviewText(kTestCsvFormat.template).questions;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: TestCsvRowsPreview(questions: qs)),
      ),
    ));
    expect(find.text('Showing the 4 questions in this file'), findsOneWidget);
    expect(find.text('Part A'), findsOneWidget);
    expect(find.text('Part B'), findsNWidgets(3));
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(4));
    expect(find.text('B. Radial'), findsOneWidget);
  });

  testWidgets('both format dialogs have the same sections in the same order',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const headings = [
      'Required columns',
      'Optional columns',
      'Rules',
      'Example',
      'Header row',
    ];
    for (final kind in CsvFormatKind.values) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: CsvFormatHelpDialog(spec: csvFormatSpec(kind)),
        ),
      ));
      var lastY = -1.0;
      for (final h in headings) {
        final y = tester.getTopLeft(find.text(h)).dy;
        expect(y, greaterThan(lastY), reason: '$kind: $h');
        lastY = y;
      }
      // Required columns start with the question, as in QBank.
      expect(csvFormatSpec(kind).requiredColumns.first.name, 'question_text');
      expect(csvFormatSpec(kind).requiredColumns.last.name, 'correct_option');
      for (final button in [
        'Copy header row',
        'Copy template',
        'Download template',
        'Close',
      ]) {
        expect(find.text(button), findsOneWidget, reason: '$kind: $button');
      }
    }
    // The Mock Test answer is still a letter.
    expect(kTestCsvFormat.answerRule, contains('correct_option is a LETTER'));
  });
}
