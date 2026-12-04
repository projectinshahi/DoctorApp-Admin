import 'package:admin_drapp/widget/sheet_quiz_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Google Sheet picker asks only what the chapter it was opened from does
/// not already answer.
void main() {
  Future<void> pump(WidgetTester tester, {String? contextSubject}) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SheetQuizPicker(
            onChanged: (_) {},
            contextSubject: contextSubject,
          ),
        ),
      ));

  testWidgets('a chapter named after a sheet subject asks only for the topic',
      (tester) async {
    await pump(tester, contextSubject: ' internal  med ');

    expect(find.text('Topic'), findsOneWidget);
    expect(find.text('Sheet tab'), findsNothing);
    expect(find.text('Select subject'), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
  });

  testWidgets('no matching chapter shows one "Sheet tab" list', (tester) async {
    await pump(tester, contextSubject: 'Something else');

    expect(find.text('Sheet tab'), findsOneWidget);
    expect(find.text('Topic'), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
  });

  testWidgets('helper text is plain', (tester) async {
    await pump(tester);

    expect(
      find.text('Questions come from the Google Sheet. Edit the sheet to '
          'change them.'),
      findsOneWidget,
    );
  });
}
