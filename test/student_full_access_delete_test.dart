import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:admin_drapp/models/admin_student_model.dart';
import 'package:admin_drapp/models/student_progress_model.dart';
import 'package:admin_drapp/widget/student_actions.dart';

void main() {
  group('fullAccess on the list model', () {
    test('is read from the list row', () {
      final s = AdminStudentModel.fromJson(
          {'id': 1, 'email': 'a@b.c', 'status': 'verified', 'fullAccess': true});
      expect(s.fullAccess, isTrue);
    });

    test('defaults to false when absent (the PATCH .../status reply)', () {
      final s = AdminStudentModel.fromJson(
          {'id': 1, 'email': 'a@b.c', 'status': 'blocked'});
      expect(s.fullAccess, isFalse);
    });

    test('copyWith keeps it unless told otherwise', () {
      final s = AdminStudentModel.fromJson(
          {'id': 1, 'email': 'a@b.c', 'status': 'verified', 'fullAccess': true});
      expect(s.copyWith(status: 'blocked').fullAccess, isTrue);
      expect(s.copyWith(fullAccess: false).fullAccess, isFalse);
    });
  });

  group('fullAccess on the detail payload', () {
    test('is read from student.fullAccess', () {
      final d = StudentDetail.fromJson({
        'student': {'id': 1, 'fullAccess': true},
        'progress': <String, dynamic>{},
      });
      expect(d.fullAccess, isTrue);
    });

    test('is null when the payload does not carry it', () {
      final d = StudentDetail.fromJson({'student': {'id': 1}});
      expect(d.fullAccess, isNull);
    });
  });

  testWidgets('full-access dialog names the student and offers both buttons',
      (tester) async {
    final student = AdminStudentModel.fromJson({
      'id': 7,
      'name': 'Owner Person',
      'email': 'owner@clinic.com',
      'status': 'verified',
    });

    // A phone-sized window: the dialog must fit with margins, not overflow.
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                confirmSetFullAccess(context, student, fullAccess: true),
            child: const Text('open'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Grant full access'), findsOneWidget);
    expect(find.text('owner@clinic.com'), findsOneWidget);
    expect(find.text('Owner Person'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Cancel'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Give full access'),
        findsOneWidget);

    // Cancel: nothing is sent and the dialog closes.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Grant full access'), findsNothing);
  });

  testWidgets('delete stays disabled until the email is typed', (tester) async {
    final student = AdminStudentModel.fromJson(
        {'id': 9, 'name': 'Del Me', 'email': 'del@me.com', 'status': 'verified'});

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => confirmDeleteStudent(context, student),
            child: const Text('open'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    FilledButton deleteButton() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Delete permanently'));

    expect(find.textContaining('cannot be undone'), findsOneWidget);
    expect(deleteButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'del@me.co');
    await tester.pump();
    expect(deleteButton().onPressed, isNull, reason: 'a near miss is refused');

    await tester.enterText(find.byType(TextField), ' DEL@me.com ');
    await tester.pump();
    expect(deleteButton().onPressed, isNotNull);

    // Cancel: nothing is sent.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Delete permanently'), findsNothing);
  });
}
