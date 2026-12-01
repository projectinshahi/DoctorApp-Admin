import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/test_folder_model.dart';

/// Picks a Tests folder (or "Unfiled") from the whole tree.
///
/// Returns null when cancelled, otherwise a record whose `folderId` is the
/// chosen folder, or null for Unfiled - a record so "Unfiled" and "Cancel"
/// cannot be confused.
Future<({int? folderId})?> showTestFolderPicker(
  BuildContext context, {
  required TestFolderTree tree,
  int? currentFolderId,
  String title = 'Move to folder',
}) {
  return showDialog<({int? folderId})>(
    context: context,
    builder: (_) => _TestFolderPickerDialog(
      tree: tree,
      currentFolderId: currentFolderId,
      title: title,
    ),
  );
}

class _TestFolderPickerDialog extends StatefulWidget {
  final TestFolderTree tree;
  final int? currentFolderId;
  final String title;

  const _TestFolderPickerDialog({
    required this.tree,
    required this.currentFolderId,
    required this.title,
  });

  @override
  State<_TestFolderPickerDialog> createState() =>
      _TestFolderPickerDialogState();
}

class _TestFolderPickerDialogState extends State<_TestFolderPickerDialog> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final rows = widget.tree.flattened().where((row) {
      if (query.isEmpty) return true;
      // Match on the full path, so "derm dha" style searches still find
      // "Specialist License Exam / Dermatology / DHA Exam".
      return widget.tree.label(row.folder.id).toLowerCase().contains(query);
    }).toList();

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        height: 460,
        child: Column(
          children: [
            TextField(
              controller: _search,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search folders',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: LmsColors.border),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                children: [
                  if (query.isEmpty)
                    _row(
                      icon: Icons.inbox_outlined,
                      label: 'Unfiled',
                      depth: 0,
                      selected: widget.currentFolderId == null,
                      onTap: () => Navigator.pop(context, (folderId: null)),
                    ),
                  for (final row in rows)
                    _row(
                      icon: Icons.folder_outlined,
                      label: query.isEmpty
                          ? row.folder.name
                          : widget.tree.label(row.folder.id),
                      depth: query.isEmpty ? row.depth : 0,
                      selected: widget.currentFolderId == row.folder.id,
                      onTap: () =>
                          Navigator.pop(context, (folderId: row.folder.id)),
                    ),
                  if (rows.isEmpty && query.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No folder matches.',
                          style: TextStyle(color: LmsColors.textGrey)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _row({
    required IconData icon,
    required String label,
    required int depth,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: EdgeInsets.only(
            left: 8.0 + depth * 18, right: 8, top: 9, bottom: 9),
        decoration: BoxDecoration(
          color: selected ? LmsColors.primary.withValues(alpha: 0.08) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon,
                size: 17,
                color: selected ? LmsColors.primary : LmsColors.textGrey),
            const SizedBox(width: 9),
            Expanded(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? LmsColors.primary : LmsColors.textDark,
                  )),
            ),
            if (selected)
              const Icon(Icons.check_rounded,
                  size: 16, color: LmsColors.primary),
          ],
        ),
      ),
    );
  }
}
