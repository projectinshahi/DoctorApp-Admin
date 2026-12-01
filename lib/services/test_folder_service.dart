import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/const/api_constant.dart';
import '../core/const/local_storegae.dart';
import '../models/test_folder_model.dart';

/// Outcome of a folder write. [message] is the server's own sentence on
/// failure (e.g. "DHA Exam still holds 2 tests. Move or delete them first.").
class TestFolderResult {
  final bool isSuccess;
  final TestFolder? folder;
  final String? errorMessage;

  const TestFolderResult._({
    required this.isSuccess,
    this.folder,
    this.errorMessage,
  });

  factory TestFolderResult.success([TestFolder? folder]) =>
      TestFolderResult._(isSuccess: true, folder: folder);

  factory TestFolderResult.failure(String message) =>
      TestFolderResult._(isSuccess: false, errorMessage: message);
}

/// The Tests folder API.
///
/// LIST     GET    /api/admin/test-folders
/// CREATE   POST   /api/admin/test-folders            {name, parentId?}
/// UPDATE   PATCH  /api/admin/test-folders/:id        {name?, sortOrder?, parentId?}
/// REORDER  POST   /api/admin/test-folders/reorder    {parentId, orderedIds}
/// DELETE   DELETE /api/admin/test-folders/:id        (only when empty)
/// MOVE     PATCH  /api/admin/tests/:id               {folderId}
class TestFolderService {
  static const String _baseUrl = ApiConstant.baseUrl;
  static const Duration _timeout = Duration(seconds: 30);

  Future<String?> _token() => AdminLocalStorage.getToken();

  Map<String, String> _headers(String token) => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  dynamic _tryDecode(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  String _messageFrom(dynamic decoded, int status, String verb) {
    if (status == 401) return 'Session expired. Please log in again.';
    if (decoded is Map) {
      final error = decoded['error'];
      if (error is Map && error['message'] != null) return '${error['message']}';
      if (error is String) return error;
      if (decoded['message'] != null) return '${decoded['message']}';
    }
    if (status == 404) {
      return 'Failed to $verb - the server does not have this endpoint (404).';
    }
    return 'Failed to $verb (status $status)';
  }

  Future<({TestFolderTree? tree, String? error})> listFolders() async {
    final token = await _token();
    if (token == null) {
      return (tree: null, error: 'Session expired. Please log in again.');
    }
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/admin/test-folders'),
              headers: _headers(token))
          .timeout(_timeout);
      final decoded = _tryDecode(response.body);
      if (response.statusCode == 200 && decoded is Map<String, dynamic>) {
        return (tree: TestFolderTree.fromJson(decoded), error: null);
      }
      return (
        tree: null,
        error: _messageFrom(decoded, response.statusCode, 'load folders'),
      );
    } catch (e) {
      return (tree: null, error: 'Could not reach the server: $e');
    }
  }

  Future<TestFolderResult> createFolder({
    required String name,
    int? parentId,
  }) =>
      _write('POST', '/admin/test-folders', {'name': name, 'parentId': parentId},
          'create the folder');

  Future<TestFolderResult> renameFolder(int folderId, String name) =>
      _write('PATCH', '/admin/test-folders/$folderId', {'name': name},
          'rename the folder');

  /// [orderedIds] must be every child of [parentId], in the new order.
  Future<TestFolderResult> reorderFolders(
          int? parentId, List<int> orderedIds) =>
      _write('POST', '/admin/test-folders/reorder',
          {'parentId': parentId, 'orderedIds': orderedIds}, 'reorder folders');

  Future<TestFolderResult> deleteFolder(int folderId) =>
      _write('DELETE', '/admin/test-folders/$folderId', null,
          'delete the folder');

  /// Files a test in [folderId] (null = Unfiled). Never unpublishes and works
  /// on a locked paper: the folder changes nothing a student was marked on.
  Future<TestFolderResult> moveTest(int testId, int? folderId) =>
      _write('PATCH', '/admin/tests/$testId', {'folderId': folderId},
          'move the test');

  Future<TestFolderResult> _write(
    String method,
    String path,
    Map<String, dynamic>? body,
    String verb,
  ) async {
    final token = await _token();
    if (token == null) {
      return TestFolderResult.failure('Session expired. Please log in again.');
    }
    try {
      final request = http.Request(method, Uri.parse('$_baseUrl$path'))
        ..headers.addAll(_headers(token));
      if (body != null) request.body = jsonEncode(body);
      final streamed = await request.send().timeout(_timeout);
      final response = await http.Response.fromStream(streamed);
      final decoded = _tryDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final raw = decoded is Map ? decoded['folder'] : null;
        return TestFolderResult.success(
          raw is Map<String, dynamic> ? TestFolder.fromJson(raw) : null,
        );
      }
      return TestFolderResult.failure(
          _messageFrom(decoded, response.statusCode, verb));
    } catch (e) {
      return TestFolderResult.failure('Could not reach the server: $e');
    }
  }
}
