import 'package:admin_drapp/models/admin_test_model.dart';
import 'package:admin_drapp/models/test_folder_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // GP (1) > DHA-GP (2); Specialist (3) > Dermatology (4) > DHA Exam (5);
  // General Mock Tests (6). Sent out of order on purpose.
  final tree = TestFolderTree.fromJson({
    'unfiledCount': 4,
    'folders': [
      {'id': 6, 'name': 'General Mock Tests', 'parentId': null, 'sortOrder': 2},
      {'id': 5, 'name': 'DHA Exam', 'parentId': 4, 'sortOrder': 0, 'testCount': 2},
      {'id': 3, 'name': 'Specialist License Exam', 'parentId': null, 'sortOrder': 1,
        'childCount': 1, 'totalTestCount': 2},
      {'id': 4, 'name': 'Dermatology', 'parentId': 3, 'sortOrder': 0, 'childCount': 1},
      {'id': 1, 'name': 'GP License Exam', 'parentId': null, 'sortOrder': 0, 'childCount': 1},
      {'id': 2, 'name': 'DHA-GP', 'parentId': 1, 'sortOrder': 0},
    ],
  });

  test('children come back in sortOrder', () {
    expect(tree.childrenOf(null).map((f) => f.id), [1, 3, 6]);
    expect(tree.childrenOf(4).map((f) => f.name), ['DHA Exam']);
    expect(tree.childrenOf(5), isEmpty);
    expect(tree.unfiledCount, 4);
  });

  test('path and label walk root to folder; null is Unfiled', () {
    expect(tree.pathTo(5).map((f) => f.id), [3, 4, 5]);
    expect(tree.label(5), 'Specialist License Exam / Dermatology / DHA Exam');
    expect(tree.label(null), 'Unfiled');
    expect(tree.pathTo(99), isEmpty);
  });

  test('flattened is depth-first with depths, for the picker', () {
    final rows = tree.flattened();
    expect(rows.map((r) => r.folder.id), [1, 2, 3, 4, 5, 6]);
    expect(rows.map((r) => r.depth), [0, 1, 0, 1, 2, 0]);
  });

  test('a folder is deletable only when empty; totals fall back to own count', () {
    expect(tree.byId(5)!.isEmpty, isFalse);
    expect(tree.byId(5)!.totalTestCount, 2);
    expect(tree.byId(6)!.isEmpty, isTrue);
    expect(tree.byId(3)!.isEmpty, isFalse);
  });

  test('scopes map to the list query', () {
    expect(const AllTestsScope().queryValue, isNull);
    expect(const UnfiledScope().queryValue, 'none');
    expect(const FolderScope(5).queryValue, '5');
    expect(const FolderScope(5).folderIdForNewTests, 5);
    expect(const UnfiledScope().folderIdForNewTests, isNull);
    expect(const FolderScope(5), const FolderScope(5));
  });

  test('AdminTest reads its folder and sends it on create only when set', () {
    final filed = AdminTest.fromJson({
      'id': 1, 'courseId': 2, 'name': 'Mock', 'totalQuestions': 5,
      'folderId': 5, 'folder': {'id': 5, 'name': 'DHA Exam'},
    });
    expect(filed.folderId, 5);
    expect(filed.folderName, 'DHA Exam');
    expect(filed.toCreatePayload()['folderId'], 5);
    // Editing never moves a paper: folders change through "Move" only.
    expect(filed.toUpdatePayload().containsKey('folderId'), isFalse);

    final unfiled = AdminTest.fromJson({
      'id': 2, 'courseId': 2, 'name': 'Old', 'totalQuestions': 5, 'folderId': null,
    });
    expect(unfiled.folderId, isNull);
    expect(unfiled.toCreatePayload().containsKey('folderId'), isFalse);
  });
}
