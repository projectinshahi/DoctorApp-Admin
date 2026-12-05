import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:admin_drapp/Screen/Test/question_form_sheet.dart';
import 'package:admin_drapp/models/question_bank_model.dart';
import 'package:admin_drapp/services/question_bank_service.dart';

/// The QBank "Edit question" form: the Mock Test form in QBank mode. Opens
/// pre-filled from the bank question and sends the PUT /api/questions/:id
/// body the backend's readOptions accepts (text required, one correct).
void main() {
  late List<Map<String, dynamic>> sent;

  Future<QuestionResult> capture(Map<String, dynamic> payload) async {
    sent.add(payload);
    return QuestionResult.success(null);
  }

  setUp(() => sent = []);

  Question bankQuestion({int options = 4, int correct = 1}) =>
      Question.fromJson({
        'id': 42,
        'subjectId': 3,
        'topicId': 9,
        'questionText': 'Most common cause of stroke?',
        'questionImageUrl': null,
        'difficulty': 'hard',
        'marksCorrect': 1,
        'marksIncorrect': -0.25,
        'explanation': 'Ischaemic, by far.',
        'status': 'active',
        'options': [
          for (var i = 0; i < options; i++)
            {
              'id': 100 + i,
              'optionText': 'opt $i',
              'optionImageUrl': null,
              'isCorrect': i == correct,
              'displayOrder': i,
            },
        ],
      });

  Future<void> pumpForm(WidgetTester tester, Question question) async {
    tester.view.physicalSize = const Size(1200, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: QuestionFormSheet.qbank(question: question, onSubmit: capture),
      ),
    ));
  }

  Finder field(int i) => find.byType(TextFormField).at(i);
  // 0 question, 1 question image, then text/image per option.
  Finder optionText(int i) => field(2 + 2 * i);

  Future<void> save(WidgetTester tester) async {
    final f = find.widgetWithText(FilledButton, 'Save changes');
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('opens pre-filled and saves the full PUT body', (tester) async {
    await pumpForm(tester, bankQuestion(correct: 1));

    expect(find.text('Edit question'), findsOneWidget);
    expect(find.text('Most common cause of stroke?'), findsOneWidget);
    expect(find.text('Ischaemic, by far.'), findsOneWidget);
    expect(find.text('-0.25'), findsOneWidget);
    // Paper-only fields are not offered.
    expect(find.text('Position in the paper'), findsNothing);
    expect(find.text('Section'), findsNothing);

    // Chip first: a focused text field keeps scrolling itself back on screen.
    final chipC = find.widgetWithText(ChoiceChip, 'C');
    await tester.ensureVisible(chipC);
    await tester.pumpAndSettle();
    await tester.tap(chipC);
    await tester.pump();
    await tester.enterText(optionText(2), 'changed');
    await tester.pump();
    await save(tester);

    final p = sent.single;
    expect(p['questionText'], 'Most common cause of stroke?');
    expect(p['difficulty'], 'hard');
    expect(p['marksCorrect'], 1);
    expect(p['marksIncorrect'], -0.25);
    expect(p['explanation'], 'Ischaemic, by far.');
    expect(p['questionImageUrl'], isNull);
    // Subject/topic/tags are left alone, so the question stays in its quiz.
    expect(p.containsKey('subjectId'), isFalse);
    expect(p.containsKey('topicId'), isFalse);
    expect(p.containsKey('tags'), isFalse);

    final options = (p['options'] as List).cast<Map<String, dynamic>>();
    expect(options, hasLength(4));
    expect(options[2]['optionText'], 'changed');
    expect(options.where((o) => o['isCorrect'] == true), hasLength(1));
    expect(options[2]['isCorrect'], isTrue);
    expect(options.map((o) => o['displayOrder']), [0, 1, 2, 3]);
  });

  testWidgets('an option needs text, an image alone is not enough',
      (tester) async {
    await pumpForm(tester, bankQuestion());

    await tester.enterText(optionText(3), '');
    await tester.enterText(field(2 + 2 * 3 + 1), 'https://cdn/x.png');
    await tester.pump();
    await save(tester);

    expect(sent, isEmpty);
    expect(find.text('Option D needs text'), findsOneWidget);
  });

  testWidgets('a five-option question keeps E and can drop it',
      (tester) async {
    await pumpForm(tester, bankQuestion(options: 5, correct: 0));

    expect(find.text('Option E'), findsOneWidget);
    final remove = find.byKey(const ValueKey('remove-option-E'));
    await tester.ensureVisible(remove);
    await tester.pumpAndSettle();
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();
    await save(tester);

    expect((sent.single['options'] as List), hasLength(4));
  });
}
