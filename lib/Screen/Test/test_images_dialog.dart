import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/admin_test_model.dart';
import '../../services/admin_test_service.dart';

/// The plain instruction shown at the top of the Images window.
const String kTestImagesInstruction =
    '1. Upload your images here.\n'
    '2. In the CSV, type the image\'s file name (e.g. ecg1.png) in '
    'question_image_url or an option_x_image_url column. Or paste a full '
    'https:// link.';

/// Opens the Images window for [test]. Returns true when an image was added
/// or removed, so the caller can offer to check the CSV again.
Future<bool> showTestImagesDialog(
  BuildContext context, {
  required AdminTest test,
}) async {
  final changed = await showDialog<bool>(
    context: context,
    builder: (_) => TestImagesDialog(test: test),
  );
  return changed ?? false;
}

/// Upload, list and delete the images a test's CSV can refer to by name.
///
///   GET    /api/admin/tests/:id/images
///   POST   /api/admin/tests/:id/images          (field "images", many)
///   DELETE /api/admin/tests/:id/images/:imageId
class TestImagesDialog extends StatefulWidget {
  final AdminTest test;

  const TestImagesDialog({super.key, required this.test});

  @override
  State<TestImagesDialog> createState() => _TestImagesDialogState();
}

class _TestImagesDialogState extends State<TestImagesDialog> {
  final _service = AdminTestService();

  List<TestImage> _images = const [];
  bool _loading = true;
  String? _loadError;

  bool _uploading = false;
  int _done = 0;
  int _total = 0;

  /// The report of the last upload.
  int? _lastUploaded;
  List<TestImageRejection> _problems = const [];
  String? _stopMessage;

  int? _deletingId;
  String? _deleteError;
  String? _copied;
  bool _changed = false;

  bool get _locked => widget.test.isLocked;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final result = await _service.listImages(widget.test.id);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess) {
        _images = result.images;
      } else {
        _loadError = result.errorMessage;
      }
    });
  }

  Future<void> _pickAndUpload() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: kTestImageExtensions,
      allowMultiple: true,
      withData: true, // web has no file path to read from
    );
    if (picked == null || picked.files.isEmpty) return;

    final plan = planTestImageUpload(
      [
        for (final f in picked.files)
          TestImagePick(name: f.name, size: f.bytes?.length ?? f.size, bytes: f.bytes),
      ],
      existingNames: _images.map((i) => i.originalFilename),
    );

    setState(() {
      _stopMessage = plan.stopMessage;
      _problems = plan.rejected;
      _lastUploaded = null;
      _deleteError = null;
    });
    if (plan.stopMessage != null || plan.accepted.isEmpty) return;

    setState(() {
      _uploading = true;
      _done = 0;
      _total = plan.accepted.length;
    });

    final outcome = await _service.uploadImages(
      widget.test.id,
      plan.accepted,
      onProgress: (done, total) {
        if (mounted) setState(() => _done = done);
      },
    );
    if (!mounted) return;

    setState(() {
      _uploading = false;
      _lastUploaded = outcome.uploaded.length;
      _problems = [...plan.rejected, ...outcome.failed];
      if (outcome.uploaded.isNotEmpty) _changed = true;
    });
    await _load();
  }

  Future<void> _copy(String name) async {
    await Clipboard.setData(ClipboardData(text: name));
    if (!mounted) return;
    setState(() => _copied = name);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (mounted && _copied == name) setState(() => _copied = null);
  }

  Future<void> _delete(TestImage image) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete this image?'),
        content: Text(
          '"${image.originalFilename}" will be removed from this test. A CSV '
          'that uses this name will stop finding it.',
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: LmsColors.error),
            child: const Text('Delete image'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _deletingId = image.id;
      _deleteError = null;
    });
    final result = await _service.deleteImage(widget.test.id, image.id);
    if (!mounted) return;
    setState(() {
      _deletingId = null;
      if (result.isSuccess) {
        _images = _images.where((i) => i.id != image.id).toList();
        _changed = true;
      } else {
        _deleteError = '${image.originalFilename}: ${result.errorMessage}';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.image_outlined, color: LmsColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Images for this test',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(widget.test.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12.5, color: LmsColors.textGrey)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Note(
                color: LmsColors.primary,
                icon: Icons.info_outline_rounded,
                text: '$kTestImagesInstruction\n'
                    'Capital letters do not matter, but the name must include '
                    'the ending (.png, .jpg ...). JPG, PNG, WebP or SVG, up to '
                    '2 MB each, $kTestImageMaxPerUpload at a time.',
              ),
              const SizedBox(height: 14),
              if (_locked)
                const _Note(
                  color: LmsColors.textGrey,
                  icon: Icons.lock_outline_rounded,
                  text: 'This test is locked - students have already attempted '
                      'it, so its images can no longer be changed.',
                )
              else
                FilledButton.icon(
                  onPressed: _uploading ? null : _pickAndUpload,
                  style: FilledButton.styleFrom(
                    backgroundColor: LmsColors.primary,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11)),
                  ),
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                  label: const Text('Choose images',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              if (_uploading) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: _total == 0 ? null : _done / _total,
                  color: LmsColors.primary,
                  backgroundColor: LmsColors.border,
                ),
                const SizedBox(height: 6),
                Text('Uploading $_done of $_total ...',
                    style: const TextStyle(
                        fontSize: 12.5, color: LmsColors.textGrey)),
              ],
              if (_stopMessage != null) ...[
                const SizedBox(height: 12),
                _Note(
                    color: LmsColors.error,
                    icon: Icons.error_outline_rounded,
                    text: _stopMessage!),
              ],
              if (_lastUploaded != null && _lastUploaded! > 0) ...[
                const SizedBox(height: 12),
                _Note(
                  color: LmsColors.success,
                  icon: Icons.check_circle_outline_rounded,
                  text: 'Uploaded $_lastUploaded image'
                      '${_lastUploaded == 1 ? '' : 's'}.',
                ),
              ],
              if (_problems.isNotEmpty) ...[
                const SizedBox(height: 12),
                _ProblemList(problems: _problems),
              ],
              if (_deleteError != null) ...[
                const SizedBox(height: 12),
                _Note(
                    color: LmsColors.error,
                    icon: Icons.error_outline_rounded,
                    text: _deleteError!),
              ],
              const SizedBox(height: 16),
              Text(
                _loading
                    ? 'Images on this test'
                    : 'Images on this test (${_images.length})',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Flexible(child: _list()),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _uploading
                      ? null
                      : () => Navigator.pop(context, _changed),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_loadError != null) {
      return Row(
        children: [
          Expanded(
            child: Text(_loadError!,
                style: const TextStyle(fontSize: 12.5, color: LmsColors.error)),
          ),
          TextButton(onPressed: _load, child: const Text('Try again')),
        ],
      );
    }
    if (_images.isEmpty) {
      return const Text('No images yet.',
          style: TextStyle(fontSize: 12.5, color: LmsColors.textGrey));
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LmsColors.border),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: _images.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, color: LmsColors.border),
        itemBuilder: (_, index) {
          final image = _images[index];
          final copied = _copied == image.originalFilename;
          return ListTile(
            dense: true,
            leading: const Icon(Icons.image_outlined,
                size: 20, color: LmsColors.textGrey),
            title: SelectableText(image.originalFilename,
                style: const TextStyle(
                    fontSize: 13, fontFamily: 'monospace')),
            subtitle: image.bytes == null
                ? null
                : Text('${(image.bytes! / 1024).round()} KB',
                    style: const TextStyle(fontSize: 11.5)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton.icon(
                  onPressed: () => _copy(image.originalFilename),
                  icon: Icon(copied ? Icons.check_rounded : Icons.copy_rounded,
                      size: 15),
                  label: Text(copied ? 'Copied' : 'Copy name',
                      style: const TextStyle(fontSize: 12)),
                ),
                // The question editor takes a link, not a file name.
                IconButton(
                  tooltip: _copied == image.url
                      ? 'Copied'
                      : 'Copy link (for the question editor)',
                  onPressed: () => _copy(image.url),
                  icon: Icon(
                      _copied == image.url
                          ? Icons.check_rounded
                          : Icons.link_rounded,
                      size: 18,
                      color: LmsColors.primary),
                ),
                if (!_locked)
                  _deletingId == image.id
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                              width: 16,
                              height: 16,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : IconButton(
                          tooltip: 'Delete image',
                          onPressed: _uploading || _deletingId != null
                              ? null
                              : () => _delete(image),
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 19, color: LmsColors.error),
                        ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProblemList extends StatelessWidget {
  final List<TestImageRejection> problems;

  const _ProblemList({required this.problems});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: LmsColors.error.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LmsColors.error.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${problems.length} file${problems.length == 1 ? '' : 's'} not '
            'uploaded',
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: LmsColors.error),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 140),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final p in problems)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                              text: p.name,
                              style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700)),
                          TextSpan(text: ' - ${p.reason}'),
                        ]),
                        style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: LmsColors.textDark),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String text;

  const _Note({required this.color, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 12.5, height: 1.45, color: LmsColors.textDark)),
          ),
        ],
      ),
    );
  }
}
