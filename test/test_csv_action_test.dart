import 'package:flutter_test/flutter_test.dart';

import 'package:admin_drapp/models/admin_test_model.dart';
import 'package:admin_drapp/Screen/Test/test_list_screen.dart';

/// Which CSV action a test row offers. It has to match the server's refusals
/// on POST /tests/:id/questions/upload, or the row offers a button that only
/// ever answers 409.
void main() {
  AdminTest paper({
    int questions = 0,
    bool published = false,
    bool locked = false,
  }) =>
      AdminTest.fromJson({
        'id': 1,
        'name': 'Grand Test 1',
        'courseId': 22,
        'courseTypeId': 20,
        'totalQuestions': 200,
        'questionCount': questions,
        'marksCorrect': 1,
        'marksIncorrect': 0,
        'isPublished': published,
        'isLocked': locked,
      });

  test('an empty paper offers a plain upload', () {
    final t = paper();
    expect(t.csvAction, TestCsvAction.upload);
    expect(csvActionLabel(t.csvAction), 'Upload CSV');
  });

  test('a draft with questions offers a replace', () {
    final t = paper(questions: 120);
    expect(t.csvAction, TestCsvAction.replace);
    expect(csvActionLabel(t.csvAction), 'Replace questions (CSV)');
  });

  test('a published paper with questions must be unpublished first', () {
    final t = paper(questions: 200, published: true);
    expect(t.csvAction, TestCsvAction.unpublishFirst);
    // Still shown, so the option is where the admin looks.
    expect(csvActionLabel(t.csvAction), 'Replace questions (CSV)');
  });

  test('a published paper with no questions can still be uploaded to', () {
    expect(paper(published: true).csvAction, TestCsvAction.upload);
  });

  test('a locked paper offers no upload at all', () {
    final t = paper(questions: 200, published: true, locked: true);
    expect(t.csvAction, TestCsvAction.locked);
    expect(csvActionLabel(t.csvAction), isNull);
    // Locked wins even before anything else is checked.
    expect(paper(locked: true).csvAction, TestCsvAction.locked);
  });
}
