import 'dart:io';

import 'package:admin_drapp/services/sheet_csv_service.dart';
import 'package:admin_drapp/widget/csv_format_help.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The "Upload format / rules" help: its text must match what the checks
/// actually enforce, and both variants must say how the answer is written.
void main() {
  group('QBank format', () {
    test('header is the parser\'s own column list', () {
      expect(kQbankCsvFormat.columns, kQuestionCsvColumns);
    });

    test('every parser column is explained', () {
      final explained = [
        ...kQbankCsvFormat.requiredColumns,
        ...kQbankCsvFormat.optionalColumns,
      ].map((c) => c.name).join(' ');
      for (final column in kQuestionCsvColumns) {
        // option2_image_url ... option5_image_url sit inside a "..." range.
        if (RegExp(r'^option\d_image_url$').hasMatch(column)) continue;
        expect(explained, contains(column), reason: column);
      }
    });

    test('template passes the upload check', () {
      final parse = SheetCsvService().parseUpload(kQbankCsvFormat.template);
      expect(parse.isValid, isTrue, reason: parse.issues.join('\n'));
      expect(kQbankCsvFormat.exampleRows.single['correct_option'], '1');
    });
  });

  group('Mock Test format', () {
    test('template matches the backend file', () {
      // Only in the full workspace; the admin repo alone has no backend.
      final file = File('../DoctorApp-Backend/test-questions-template.csv');
      if (!file.existsSync()) return;
      expect(file.readAsStringSync().replaceAll('\r\n', '\n'),
          kTestCsvFormat.template);
    });

    test('examples answer with letters A-F', () {
      for (final row in kTestCsvFormat.exampleRows) {
        expect(row['correct_option'], matches(RegExp(r'^[A-F]$')));
      }
    });
  });

  Future<void> openHelp(WidgetTester tester, CsvFormatKind kind) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: CsvFormatHelpButton(kind: kind))),
    ));
    await tester.tap(find.text('View format / rules'));
    await tester.pumpAndSettle();
  }

  testWidgets('QBank help says the answer is a NUMBER', (tester) async {
    await openHelp(tester, CsvFormatKind.qbank);
    expect(find.text('QBank CSV - format and rules'), findsOneWidget);
    expect(find.textContaining('correct_option is a NUMBER'), findsOneWidget);
    expect(find.text('Required columns'), findsOneWidget);
    expect(find.text('Optional columns'), findsOneWidget);
    expect(find.text('Rules'), findsOneWidget);
    expect(find.text('Copy header row'), findsOneWidget);
    expect(find.text('Download template'), findsOneWidget);
  });

  testWidgets('Mock Test help says the answer is a LETTER', (tester) async {
    await openHelp(tester, CsvFormatKind.test);
    expect(find.text('Mock Test CSV - format and rules'), findsOneWidget);
    expect(find.textContaining('correct_option is a LETTER'), findsOneWidget);
    // Example table shows question_order and section from the template.
    expect(find.text('question_order'), findsWidgets);
    expect(find.text('Part A'), findsOneWidget);
  });
}
