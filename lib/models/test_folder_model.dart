/// The Tests folder tree (license type -> specialty -> exam), as the admin
/// sees it.
///
/// Folders are navigation only: a paper's folder decides neither who can see
/// it nor how it is marked - that is still course, exam type and publish
/// state. The whole tree is small (about a hundred rows), so it is loaded in
/// one call and walked client-side.
library;

class TestFolder {
  final int id;
  final String name;

  /// Null = a top-level folder.
  final int? parentId;
  final int sortOrder;

  /// Direct sub-folders.
  final int childCount;

  /// Tests filed directly in this folder.
  final int testCount;

  /// Tests in this folder and every folder below it.
  final int totalTestCount;

  const TestFolder({
    required this.id,
    required this.name,
    this.parentId,
    this.sortOrder = 0,
    this.childCount = 0,
    this.testCount = 0,
    this.totalTestCount = 0,
  });

  factory TestFolder.fromJson(Map<String, dynamic> json) => TestFolder(
        id: (json['id'] as num).toInt(),
        name: (json['name'] ?? '') as String,
        parentId: (json['parentId'] as num?)?.toInt(),
        sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
        childCount: (json['childCount'] as num?)?.toInt() ?? 0,
        testCount: (json['testCount'] as num?)?.toInt() ?? 0,
        totalTestCount: (json['totalTestCount'] as num?)?.toInt() ??
            (json['testCount'] as num?)?.toInt() ??
            0,
      );

  /// The server refuses to delete a folder that still holds anything.
  bool get isEmpty => childCount == 0 && testCount == 0;
}

/// What the Tests screen is currently showing.
///
/// [all] is the pre-folder view (every test), [unfiled] the tests with no
/// folder, [folder] one folder's own tests.
sealed class TestFolderScope {
  const TestFolderScope();

  /// The `folderId` query value for GET /api/admin/tests, or null for "any".
  String? get queryValue;

  /// The folder a new test should be filed in.
  int? get folderIdForNewTests;
}

class AllTestsScope extends TestFolderScope {
  const AllTestsScope();
  @override
  String? get queryValue => null;
  @override
  int? get folderIdForNewTests => null;
  @override
  bool operator ==(Object other) => other is AllTestsScope;
  @override
  int get hashCode => 1;
}

class UnfiledScope extends TestFolderScope {
  const UnfiledScope();
  @override
  String? get queryValue => 'none';
  @override
  int? get folderIdForNewTests => null;
  @override
  bool operator ==(Object other) => other is UnfiledScope;
  @override
  int get hashCode => 2;
}

class FolderScope extends TestFolderScope {
  final int folderId;
  const FolderScope(this.folderId);
  @override
  String? get queryValue => '$folderId';
  @override
  int? get folderIdForNewTests => folderId;
  @override
  bool operator ==(Object other) =>
      other is FolderScope && other.folderId == folderId;
  @override
  int get hashCode => Object.hash(3, folderId);
}

/// The flat folder list, with the tree walks the screens need.
class TestFolderTree {
  final List<TestFolder> folders;

  /// Tests with no folder.
  final int unfiledCount;

  const TestFolderTree({this.folders = const [], this.unfiledCount = 0});

  factory TestFolderTree.fromJson(Map<String, dynamic> json) {
    final raw = json['folders'];
    return TestFolderTree(
      folders: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(TestFolder.fromJson)
              .toList()
          : const [],
      unfiledCount: (json['unfiledCount'] as num?)?.toInt() ?? 0,
    );
  }

  TestFolder? byId(int? id) {
    if (id == null) return null;
    for (final f in folders) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// Children of [parentId] (null = top level) in display order.
  List<TestFolder> childrenOf(int? parentId) {
    final list = folders.where((f) => f.parentId == parentId).toList()
      ..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) return byOrder;
        final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return byName != 0 ? byName : a.id.compareTo(b.id);
      });
    return list;
  }

  /// Root -> [folderId], inclusive. Empty for the root or an unknown id.
  List<TestFolder> pathTo(int? folderId) {
    final path = <TestFolder>[];
    final seen = <int>{};
    var current = byId(folderId);
    while (current != null && seen.add(current.id)) {
      path.insert(0, current);
      current = byId(current.parentId);
    }
    return path;
  }

  /// "Specialist License Exam / Dermatology / DHA Exam".
  String label(int? folderId) {
    final path = pathTo(folderId);
    return path.isEmpty ? 'Unfiled' : path.map((f) => f.name).join(' / ');
  }

  /// Depth-first, in display order, with each folder's depth - for pickers.
  List<({TestFolder folder, int depth})> flattened() {
    final out = <({TestFolder folder, int depth})>[];
    final seen = <int>{};
    void walk(int? parentId, int depth) {
      for (final f in childrenOf(parentId)) {
        if (!seen.add(f.id)) continue;
        out.add((folder: f, depth: depth));
        walk(f.id, depth + 1);
      }
    }

    walk(null, 0);
    return out;
  }
}
