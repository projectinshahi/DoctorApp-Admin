// The Rapid Recall picker asks only what its opener has not already answered:
// from a course page the course and exam type are fixed, so they are stated
// on one read-only line and only Subject / Lesson stay selectable.
import 'package:admin_drapp/Screen/RapidRecall/recall_scope_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester tester, RecallScopePicker picker) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: picker)),
    ));
    await tester.pump();
  }

  const scope = RecallScope(courseId: 1, courseTypeId: 2);

  testWidgets('locked: no course / exam type pickers, a read-only line instead',
      (tester) async {
    await pump(
      tester,
      RecallScopePicker(
        value: scope,
        onChanged: (_) {},
        requireCourse: true,
        lockCourse: true,
        lockExamType: true,
      ),
    );

    expect(find.byKey(const Key('recall-scope-locked')), findsOneWidget);
    expect(find.textContaining('Course: ', findRichText: true), findsOneWidget);
    expect(find.textContaining('Exam type: ', findRichText: true),
        findsOneWidget);
    expect(find.widgetWithText(InputDecorator, 'Course *'), findsNothing);
    expect(find.widgetWithText(InputDecorator, 'Exam type'), findsNothing);
    expect(find.widgetWithText(InputDecorator, 'Subject'), findsOneWidget);
    expect(find.widgetWithText(InputDecorator, 'Lesson'), findsOneWidget);
  });

  testWidgets('not locked: the full picker, no read-only line', (tester) async {
    await pump(
      tester,
      RecallScopePicker(value: scope, onChanged: (_) {}, requireCourse: true),
    );

    expect(find.byKey(const Key('recall-scope-locked')), findsNothing);
    expect(find.widgetWithText(InputDecorator, 'Course *'), findsOneWidget);
    expect(find.widgetWithText(InputDecorator, 'Exam type'), findsOneWidget);
    expect(find.widgetWithText(InputDecorator, 'Subject'), findsOneWidget);
    expect(find.widgetWithText(InputDecorator, 'Lesson'), findsOneWidget);
  });

  testWidgets('a lock with nothing to lock still asks', (tester) async {
    // A new deck from an unscoped screen has no course yet.
    await pump(
      tester,
      RecallScopePicker(
        value: const RecallScope(),
        onChanged: (_) {},
        requireCourse: true,
        lockCourse: true,
        lockExamType: true,
      ),
    );

    expect(find.byKey(const Key('recall-scope-locked')), findsNothing);
    expect(find.widgetWithText(InputDecorator, 'Course *'), findsOneWidget);
    expect(find.widgetWithText(InputDecorator, 'Exam type'), findsOneWidget);
  });
}
