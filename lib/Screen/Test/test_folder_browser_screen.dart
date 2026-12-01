import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/test_folder_model.dart';
import '../../services/test_folder_service.dart';
import '../../widget/shimmer_loading.dart';
import 'test_list_screen.dart';

/// The Tests sidebar section: a folder browser over the mock-test tree
/// (License type -> [Specialty] -> Exam -> tests, plus "General Mock Tests"),
/// mirroring the client's reference folders.
///
/// Root shows the top-level folders, an "Unfiled" entry (tests with no
/// folder - everything created before folders existed) and "All tests" (the
/// old flat view). Inside a folder: breadcrumb, sub-folders, then that
/// folder's tests through the existing [TestListScreen], so the wizard,
/// questions, attempts and results screens are reused unchanged.
///
/// Folders are navigation only. Who can see a paper is still its course, exam
/// type and publish state.
class TestFolderBrowserScreen extends StatefulWidget {
  const TestFolderBrowserScreen({super.key});

  @override
  State<TestFolderBrowserScreen> createState() =>
      _TestFolderBrowserScreenState();
}

class _TestFolderBrowserScreenState extends State<TestFolderBrowserScreen> {
  final _service = TestFolderService();

  TestFolderTree _tree = const TestFolderTree();
  bool _isLoading = true;
  String? _error;

  /// Null = the root of the tree.
  TestFolderScope? _scope;

  int? get _folderId =>
      _scope is FolderScope ? (_scope as FolderScope).folderId : null;

  @override
  void initState() {
    super.initState();
    _loadFolders();
  }

  Future<void> _loadFolders() async {
    setState(() {
      _error = null;
      if (_tree.folders.isEmpty) _isLoading = true;
    });
    final result = await _service.listFolders();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (result.tree != null) {
        _tree = result.tree!;
        // The folder we were in was deleted elsewhere: back to the root.
        if (_scope is FolderScope && _tree.byId(_folderId) == null) {
          _scope = null;
        }
      } else {
        _error = result.error;
      }
    });
  }

  void _open(TestFolderScope? scope) => setState(() => _scope = scope);

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? LmsColors.error : null,
    ));
  }

  // ── folder actions ──────────────────────────────────────────────

  Future<String?> _askName({
    required String title,
    String initial = '',
    required String action,
  }) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title),
        content: SizedBox(
          width: 380,
          child: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 120,
            decoration: const InputDecoration(hintText: 'Folder name'),
            onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: LmsColors.primary),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Future<void> _createFolder(int? parentId) async {
    final name = await _askName(
      title: parentId == null
          ? 'New folder'
          : 'New folder in "${_tree.byId(parentId)?.name ?? ''}"',
      action: 'Create',
    );
    if (name == null || name.isEmpty || !mounted) return;
    final result = await _service.createFolder(name: name, parentId: parentId);
    if (!mounted) return;
    if (result.isSuccess) {
      await _loadFolders();
    } else {
      _snack(result.errorMessage ?? 'Could not create the folder', error: true);
    }
  }

  Future<void> _renameFolder(TestFolder folder) async {
    final name = await _askName(
        title: 'Rename folder', initial: folder.name, action: 'Rename');
    if (name == null || name.isEmpty || name == folder.name || !mounted) {
      return;
    }
    final result = await _service.renameFolder(folder.id, name);
    if (!mounted) return;
    if (result.isSuccess) {
      await _loadFolders();
    } else {
      _snack(result.errorMessage ?? 'Could not rename the folder', error: true);
    }
  }

  /// Only an empty folder can go; the server says what is still inside
  /// otherwise, and that sentence is shown as-is.
  Future<void> _deleteFolder(TestFolder folder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Delete "${folder.name}"?'),
        content: Text(
          folder.isEmpty
              ? 'The folder is empty. This cannot be undone.'
              : 'This folder still holds '
                  '${folder.childCount} folder${folder.childCount == 1 ? '' : 's'} and '
                  '${folder.testCount} test${folder.testCount == 1 ? '' : 's'}. '
                  'Move or delete them first - only an empty folder can be deleted.',
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: folder.isEmpty ? () => Navigator.pop(ctx, true) : null,
            style: TextButton.styleFrom(foregroundColor: LmsColors.error),
            child: const Text('Delete folder'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final result = await _service.deleteFolder(folder.id);
    if (!mounted) return;
    if (result.isSuccess) {
      if (_folderId == folder.id) {
        final parent = folder.parentId;
        _scope = parent == null ? null : FolderScope(parent);
      }
      await _loadFolders();
    } else {
      _snack(result.errorMessage ?? 'Could not delete the folder', error: true);
      await _loadFolders();
    }
  }

  /// Moves [folder] one place up (-1) or down (+1) among its siblings.
  Future<void> _shift(TestFolder folder, int delta) async {
    final siblings = _tree.childrenOf(folder.parentId);
    final index = siblings.indexWhere((f) => f.id == folder.id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= siblings.length) return;
    final ids = siblings.map((f) => f.id).toList();
    ids
      ..removeAt(index)
      ..insert(target, folder.id);
    final result = await _service.reorderFolders(folder.parentId, ids);
    if (!mounted) return;
    if (result.isSuccess) {
      await _loadFolders();
    } else {
      _snack(result.errorMessage ?? 'Could not reorder', error: true);
    }
  }

  // ── UI ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const ShimmerListSkeleton(rowCount: 4, padding: EdgeInsets.zero);
    }

    final scope = _scope;
    if (scope == null) return _root();

    final folder = _tree.byId(_folderId);
    return TestListScreen(
      key: ValueKey(scope),
      scope: scope,
      folderTree: _tree,
      onTestsChanged: _loadFolders,
      title: switch (scope) {
        UnfiledScope() => 'Unfiled tests',
        AllTestsScope() => 'All tests',
        FolderScope() => 'Tests in "${folder?.name ?? ''}"',
      },
      header: _folderHeader(scope, folder),
    );
  }

  Widget _root() {
    final folders = _tree.childrenOf(null);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tests',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                    SizedBox(height: 4),
                    Text(
                      'Mock tests filed by license, specialty and exam. Open a '
                      'folder to see and add its tests.',
                      style:
                          TextStyle(fontSize: 12.5, color: LmsColors.textGrey),
                    ),
                  ],
                ),
              ),
              _newFolderButton(null),
            ],
          ),
          const SizedBox(height: 18),
          if (_error != null) ...[
            _ErrorNotice(text: _error!, onRetry: _loadFolders),
            const SizedBox(height: 14),
          ],
          if (folders.isEmpty && _error == null) ...[
            const _InfoNotice(
              'No folders yet. Create one, or run '
              'scripts/seedTestFolders.js on the backend to add the '
              'GP / Specialist / General Mock Tests tree.',
            ),
            const SizedBox(height: 14),
          ],
          _tiles([
            for (final f in folders) _folderTile(f, siblings: folders),
            _FolderTile(
              icon: Icons.inbox_outlined,
              name: 'Unfiled',
              subtitle: '${_tree.unfiledCount} test'
                  '${_tree.unfiledCount == 1 ? '' : 's'} not in any folder',
              onTap: () => _open(const UnfiledScope()),
            ),
            _FolderTile(
              icon: Icons.list_alt_rounded,
              name: 'All tests',
              subtitle: 'Every test, whatever its folder',
              onTap: () => _open(const AllTestsScope()),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _folderHeader(TestFolderScope scope, TestFolder? folder) {
    final children =
        folder == null ? const <TestFolder>[] : _tree.childrenOf(folder.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _breadcrumb(scope),
        const SizedBox(height: 14),
        if (folder != null) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _newFolderButton(folder.id, label: 'New sub-folder'),
              OutlinedButton.icon(
                onPressed: () => _renameFolder(folder),
                icon: const Icon(Icons.drive_file_rename_outline, size: 16),
                label: const Text('Rename'),
              ),
              Tooltip(
                message: folder.isEmpty
                    ? 'Delete this empty folder'
                    : 'Only an empty folder can be deleted',
                child: OutlinedButton.icon(
                  onPressed: () => _deleteFolder(folder),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: LmsColors.error),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Delete folder'),
                ),
              ),
            ],
          ),
          if (children.isNotEmpty) ...[
            const SizedBox(height: 16),
            _tiles([for (final f in children) _folderTile(f, siblings: children)]),
          ],
        ],
      ],
    );
  }

  Widget _breadcrumb(TestFolderScope scope) {
    final crumbs = <Widget>[
      _Crumb(label: 'Tests', onTap: () => _open(null)),
    ];
    void add(String label, VoidCallback? onTap) {
      crumbs
        ..add(const Icon(Icons.chevron_right_rounded,
            size: 18, color: LmsColors.textGrey))
        ..add(_Crumb(label: label, onTap: onTap));
    }

    switch (scope) {
      case UnfiledScope():
        add('Unfiled', null);
      case AllTestsScope():
        add('All tests', null);
      case FolderScope(:final folderId):
        final path = _tree.pathTo(folderId);
        for (var i = 0; i < path.length; i++) {
          final f = path[i];
          add(f.name,
              i == path.length - 1 ? null : () => _open(FolderScope(f.id)));
        }
    }

    return Row(
      children: [
        IconButton(
          tooltip: 'Back',
          onPressed: () {
            final parent = _tree.byId(_folderId)?.parentId;
            _open(_scope is FolderScope && parent != null
                ? FolderScope(parent)
                : null);
          },
          icon: const Icon(Icons.arrow_back_rounded, size: 20),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: crumbs,
          ),
        ),
      ],
    );
  }

  Widget _newFolderButton(int? parentId, {String label = 'New folder'}) {
    return FilledButton.icon(
      onPressed: () => _createFolder(parentId),
      style: FilledButton.styleFrom(
        backgroundColor: LmsColors.primary,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      icon: const Icon(Icons.create_new_folder_outlined, size: 17),
      label: Text(label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
    );
  }

  Widget _tiles(List<Widget> tiles) => LayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.maxWidth / 300).floor().clamp(1, 4);
          final width =
              (constraints.maxWidth - (columns - 1) * 12) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final t in tiles) SizedBox(width: width, child: t),
            ],
          );
        },
      );

  Widget _folderTile(TestFolder f, {required List<TestFolder> siblings}) {
    final index = siblings.indexWhere((s) => s.id == f.id);
    final parts = <String>[
      if (f.childCount > 0)
        '${f.childCount} folder${f.childCount == 1 ? '' : 's'}',
      '${f.totalTestCount} test${f.totalTestCount == 1 ? '' : 's'}',
    ];
    return _FolderTile(
      icon: Icons.folder_rounded,
      name: f.name,
      subtitle: parts.join(' · '),
      onTap: () => _open(FolderScope(f.id)),
      menu: PopupMenuButton<String>(
        tooltip: 'Folder actions',
        icon: const Icon(Icons.more_vert_rounded,
            size: 18, color: LmsColors.textGrey),
        onSelected: (value) => switch (value) {
          'rename' => _renameFolder(f),
          'up' => _shift(f, -1),
          'down' => _shift(f, 1),
          'delete' => _deleteFolder(f),
          _ => null,
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'rename', child: Text('Rename')),
          PopupMenuItem(
              value: 'up', enabled: index > 0, child: const Text('Move up')),
          PopupMenuItem(
              value: 'down',
              enabled: index >= 0 && index < siblings.length - 1,
              child: const Text('Move down')),
          PopupMenuItem(
            value: 'delete',
            child: Text('Delete',
                style: TextStyle(
                    color: f.isEmpty ? LmsColors.error : LmsColors.textGrey)),
          ),
        ],
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  final IconData icon;
  final String name;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? menu;

  const _FolderTile({
    required this.icon,
    required this.name,
    required this.subtitle,
    required this.onTap,
    this.menu,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: LmsColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: LmsColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: LmsColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: LmsColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 11.5, color: LmsColors.textGrey)),
                  ],
                ),
              ),
              menu ?? const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _Crumb extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _Crumb({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13,
      fontWeight: onTap == null ? FontWeight.w800 : FontWeight.w600,
      color: onTap == null ? LmsColors.textDark : LmsColors.primary,
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Text(label, style: style),
      ),
    );
  }
}

class _InfoNotice extends StatelessWidget {
  final String text;
  const _InfoNotice(this.text);

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: LmsColors.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: LmsColors.primary.withValues(alpha: 0.26)),
        ),
        child: Text(text,
            style: const TextStyle(fontSize: 12.5, color: LmsColors.primary)),
      );
}

class _ErrorNotice extends StatelessWidget {
  final String text;
  final VoidCallback onRetry;
  const _ErrorNotice({required this.text, required this.onRetry});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: LmsColors.error.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: LmsColors.error.withValues(alpha: 0.26)),
        ),
        child: Row(
          children: [
            Expanded(
                child: Text(text,
                    style: const TextStyle(
                        fontSize: 12.5, color: LmsColors.error))),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      );
}
