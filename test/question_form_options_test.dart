import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:admin_drapp/Screen/Test/question_form_sheet.dart';
import 'package:admin_drapp/models/admin_test_model.dart';
import 'package:admin_drapp/services/admin_test_service.dart';

/// Options E and F in the Mock Test question form: optional, hidden until
/// added, F only after E, the answer only a filled option, and always sent so
/// an edit never loses them.
void main() {
  late List<Map<String, dynamic>> sent;

  Future<TestResult> capture(Map<String, dynamic> payload) async {
    sent.add(payload);
    return TestResult.success(null);
  }

  setUp(() => sent = []);

  TestPreviewQuestion sixOptions({String correct = 'F'}) =>
      TestPreviewQuestion.fromJson({
        'id': 7,
        'questionText': 'Pick one',
        'correctOption': correct,
        'optionA': 'a',
        'optionB': 'b',
        'optionC': 'c',
        'optionD': 'd',
        'optionE': 'e',
        'optionF': 'f',
        'optionFImageUrl': 'https://cdn/f.png',
        'questionOrder': 1,
      });

  Future<void> pumpForm(WidgetTester tester,
      {TestPreviewQuestion? existing}) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: QuestionFormSheet(
          testId: 1,
          existing: existing,
          nextOrder: 1,
          submit: capture,
        ),
      ),
    ));
  }

  Finder field(int i) => find.byType(TextFormField).at(i);
  // 0 question, 1 question image, then text/image per option.
  Finder optionText(int i) => field(2 + 2 * i);
  Finder optionImage(int i) => field(3 + 2 * i);
  Finder chip(String letter) => find.widgetWithText(ChoiceChip, letter);

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> fillAtoD(WidgetTester tester) async {
    await tester.enterText(field(0), 'Question');
    for (var i = 0; i < 4; i++) {
      await tester.enterText(optionText(i), 'opt $i');
    }
    await tester.pump();
  }

  Future<void> save(WidgetTester tester, String label) =>
      tapVisible(tester, find.widgetWithText(FilledButton, label));

  testWidgets('E and F are hidden by default', (tester) async {
    await pumpForm(tester);

    expect(find.text('Option D'), findsOneWidget);
    expect(find.text('Option E'), findsNothing);
    expect(find.text('Option F'), findsNothing);
    expect(find.text('Add option E'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    expect(chip('E'), findsNothing);

    await tapVisible(tester, find.text('Add option E'));
    expect(find.text('Option E'), findsOneWidget);
    expect(find.text('(optional)'), findsOneWidget);
    expect(find.text('Add option F'), findsOneWidget);
  });

  testWidgets('editing a six-option question shows E and F filled',
      (tester) async {
    await pumpForm(tester, existing: sixOptions());

    expect(find.text('Option E'), findsOneWidget);
    expect(find.text('Option F'), findsOneWidget);
    expect(find.textContaining('Add option'), findsNothing);
    expect(
        tester.widget<TextFormField>(optionText(4)).controller!.text, 'e');
    expect(tester.widget<TextFormField>(optionImage(5)).controller!.text,
        'https://cdn/f.png');
    expect(tester.widget<ChoiceChip>(chip('F')).selected, isTrue);
    // Only the last optional option can be removed.
    expect(find.byKey(const ValueKey('remove-option-E')), findsNothing);
    expect(find.byKey(const ValueKey('remove-option-F')), findsOneWidget);
  });

  testWidgets('saving an untouched six-option question sends E and F',
      (tester) async {
    await pumpForm(tester, existing: sixOptions());
    await save(tester, 'Save changes');

    expect(sent, hasLength(1));
    expect(sent.single['optionE'], 'e');
    expect(sent.single['optionF'], 'f');
    expect(sent.single['optionFImageUrl'], 'https://cdn/f.png');
    expect(sent.single['correctOption'], 'F');
  });

  testWidgets('F without E is rejected before the request', (tester) async {
    await pumpForm(tester);
    await fillAtoD(tester);
    await tapVisible(tester, find.text('Add option E'));
    await tapVisible(tester, find.text('Add option F'));
    await tester.enterText(optionText(5), 'only F');
    await tester.pump();

    await save(tester, 'Add question');
    expect(find.text('Fill option E before option F'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('the correct answer is limited to filled options',
      (tester) async {
    await pumpForm(tester);
    await fillAtoD(tester);
    await tapVisible(tester, find.text('Add option E'));
    expect(chip('E'), findsNothing, reason: 'E is still empty');

    await tester.enterText(optionText(4), 'Fifth');
    await tester.pump();
    expect(chip('E'), findsOneWidget);
    await tapVisible(tester, chip('E'));

    await save(tester, 'Add question');
    expect(sent.single['optionE'], 'Fifth');
    expect(sent.single['correctOption'], 'E');
    expect(sent.single['optionF'], '');
  });

  testWidgets('removing the chosen answer asks for a new one',
      (tester) async {
    await pumpForm(tester, existing: sixOptions());
    await tapVisible(tester, find.byKey(const ValueKey('remove-option-F')));
    // F has content, so removal is confirmed first.
    expect(find.text('Remove option F?'), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Remove'));

    expect(find.text('Option F'), findsNothing);
    expect(chip('F'), findsNothing);
    await save(tester, 'Save changes');
    expect(find.text('The correct answer must be a filled option'),
        findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('removed E and F are sent as cleared', (tester) async {
    await pumpForm(tester, existing: sixOptions(correct: 'B'));
    await tapVisible(tester, find.byKey(const ValueKey('remove-option-F')));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Remove'));
    await tapVisible(tester, find.byKey(const ValueKey('remove-option-E')));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Remove'));

    expect(find.text('Add option E'), findsOneWidget);
    await save(tester, 'Save changes');

    final p = sent.single;
    for (final key in [
      'optionE',
      'optionEImageUrl',
      'optionF',
      'optionFImageUrl',
    ]) {
      expect(p[key], '', reason: key);
    }
    expect(p['optionA'], 'a');
    expect(p['correctOption'], 'B');
  });

  test('the model parses E and F from the API columns', () {
    final q = sixOptions();
    expect(q.options, hasLength(6));
    expect(q.options[4].text, 'e');
    expect(q.options[5].imageUrl, 'https://cdn/f.png');
    expect(q.correctIndex, 5);
  });
}
