import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theam/theam_dart.dart';
import '../../core/utils/text_case.dart';
import '../../provider/lesson_upload_provider.dart';
import '../../services/lesson_services.dart';
import '../../services/lesson_upload_service.dart';
import '../../models/lesson_detail_model.dart';
import '../../models/quiz_model.dart';
import '../../services/quiz_service.dart';
import '../../services/sheet_question_sync_service.dart';
import '../../models/sheet_row_model.dart';
import '../../widget/csv_question_upload.dart';
import '../../widget/sheet_quiz_picker.dart';
import 'lesson_type_ui.dart';

/// A media slot on the lesson sheet, in one of four states: waiting for a
/// file, uploading, attached, or failed.
///
/// An image ([previewImage]) is shown large and cropped the way the lesson
/// card crops it, so a wrong or badly framed cover is caught here rather than
/// after publishing. Anything else - the video - is a row naming the file.
class _UploadTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool isUploading;
  final bool hasFile;
  final String? fileLabel;

  /// The empty state's heading and the line under it.
  final String title;
  final String subtitle;

  final String? errorMessage;
  final VoidCallback onPick;
  final VoidCallback onRetry;
  final VoidCallback onRemove;
  final Widget? previewImage;

  const _UploadTile({
    required this.icon,
    required this.color,
    required this.isUploading,
    required this.hasFile,
    required this.fileLabel,
    required this.title,
    required this.subtitle,
    required this.errorMessage,
    required this.onPick,
    required this.onRetry,
    required this.onRemove,
    this.previewImage,
  });

  Widget _frame({required Color tint, required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tint.withValues(alpha: 0.28)),
        ),
        child: child,
      );

  Widget _actions() => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(onPressed: onPick, child: const Text('Replace')),
          TextButton(
            onPressed: onRemove,
            style: TextButton.styleFrom(foregroundColor: LmsColors.error),
            child: const Text('Remove'),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    if (errorMessage != null) {
      return _frame(
        tint: LmsColors.error,
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded,
                color: LmsColors.error, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(errorMessage!,
                  style: const TextStyle(
                      color: LmsColors.error, fontSize: 12.5, height: 1.35)),
            ),
            TextButton(
              onPressed: onRetry,
              child: const Text('Try again',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
    }

    if (isUploading) {
      return _frame(
        tint: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _UploadBadge(icon: icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fileLabel ?? 'Uploading',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: LmsColors.textDark),
                      ),
                      const SizedBox(height: 2),
                      const Text('Uploading — keep this sheet open',
                          style: TextStyle(
                              fontSize: 11.5, color: LmsColors.textGrey)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 5,
                color: color,
                backgroundColor: color.withValues(alpha: 0.15),
              ),
            ),
          ],
        ),
      );
    }

    if (hasFile && previewImage != null) {
      return Container(
        decoration: BoxDecoration(
          color: LmsColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: LmsColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 200,
              child: ColoredBox(color: LmsColors.bg, child: previewImage),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      size: 16, color: LmsColors.success),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      fileLabel ?? 'Image attached',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: LmsColors.textDark),
                    ),
                  ),
                  _actions(),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (hasFile) {
      return _frame(
        tint: color,
        child: Row(
          children: [
            _UploadBadge(icon: icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileLabel ?? 'File attached',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: LmsColors.textDark),
                  ),
                  const SizedBox(height: 3),
                  const Row(
                    children: [
                      Icon(Icons.check_circle_rounded,
                          size: 13, color: LmsColors.success),
                      SizedBox(width: 5),
                      Text('Uploaded',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: LmsColors.success)),
                    ],
                  ),
                ],
              ),
            ),
            _actions(),
          ],
        ),
      );
    }

    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35), width: 1.2),
        ),
        child: Row(
          children: [
            _UploadBadge(icon: icon, color: color, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: LmsColors.textDark)),
                  const SizedBox(height: 3),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 12, color: LmsColors.textGrey)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.upload_rounded, size: 16, color: Colors.white),
                  SizedBox(width: 6),
                  Text('Browse',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const _UploadBadge({required this.icon, required this.color, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: size * 0.48, color: color),
      );
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: LmsColors.textGrey));
  }
}

Future<bool?> showAddEditLessonSheet(
    BuildContext context, {
      required int chapterId,
      int? courseId, // NEW - needed to list the course's plans
      int? lessonId,
      String? initialTitle,
      String? initialDescription,
      LessonType? initialType,
      String? initialVideoUrl,
      String? initialVideoPublicId,
      String? initialThumbnailUrl,
      String? initialThumbnailPublicId,
      String? initialNoteUrl,
      String? initialNotePublicId,
      String? initialNoteFileType,
      int? initialQuizId,
      String? initialQuizTitle,
      bool? initialIsFreePreview,
      LessonAccessType? initialAccessType,
      String? initialVideoSource,
      LessonStatus? initialStatus, // NEW
      Set<int> initialPlanIds = const {}, // NEW - multi-plan selection
      List<LessonPlanSummary> initialPlans = const [], // NEW - keeps delisted plans visible
      int? initialDisplayOrder,
      int? initialSubjectId,
      String? chapterTitle,
      bool lockType = false,
      String noun = 'lesson',
    }) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return ChangeNotifierProvider(
        create: (_) => LessonUpdateProvider(),
        child: _AddEditLessonSheet(
          chapterId: chapterId,
          courseId: courseId, // NEW
          lessonId: lessonId,
          initialTitle: initialTitle,
          initialDescription: initialDescription,
          initialType: initialType,
          initialVideoUrl: initialVideoUrl,
          initialVideoPublicId: initialVideoPublicId,
          initialThumbnailUrl: initialThumbnailUrl,
          initialThumbnailPublicId: initialThumbnailPublicId,
          initialNoteUrl: initialNoteUrl,
          initialNotePublicId: initialNotePublicId,
          initialNoteFileType: initialNoteFileType,
          initialQuizId: initialQuizId,
          initialQuizTitle: initialQuizTitle,
          initialIsFreePreview: initialIsFreePreview,
          initialAccessType: initialAccessType,
          initialVideoSource: initialVideoSource,
          initialStatus: initialStatus, // NEW
          initialPlanIds: initialPlanIds, // NEW
          initialPlans: initialPlans, // NEW
          initialDisplayOrder: initialDisplayOrder,
          initialSubjectId: initialSubjectId,
          chapterTitle: chapterTitle,
          lockType: lockType,
          noun: noun,
        ),
      );
    },
  );
}

class _AddEditLessonSheet extends StatefulWidget {
  final int chapterId;
  final int? courseId; // NEW
  final int? lessonId;
  final String? initialTitle;
  final String? initialDescription;
  final LessonType? initialType;
  final String? initialVideoUrl;
  final String? initialVideoPublicId;
  final String? initialThumbnailUrl;
  final String? initialThumbnailPublicId;
  final String? initialNoteUrl;
  final String? initialNotePublicId;
  final String? initialNoteFileType;
  final int? initialQuizId;
  final String? initialQuizTitle;
  final bool? initialIsFreePreview;
  final LessonAccessType? initialAccessType;

  /// 'ai' or 'teacher' - which section of the student app's video tab
  /// ("AI Videos" or "Videos") lists this lesson. Null = 'ai'.
  final String? initialVideoSource;
  final LessonStatus? initialStatus; // NEW
  final Set<int> initialPlanIds; // NEW
  final List<LessonPlanSummary> initialPlans; // NEW
  final int? initialDisplayOrder;

  /// Resent unchanged on save. Never asked for here: the lesson is always
  /// opened from inside its chapter, and the server does not store a lesson
  /// subject anyway (a quiz lesson is filtered by its quiz's subject).
  final int? initialSubjectId;

  /// The chapter's title (a QBank "topic"). A quiz built from a CSV file is
  /// saved in the question bank under subject = this, topic = the lesson
  /// title. Null falls back to the lesson title for both. The Google Sheet
  /// picker also uses it to choose the sheet subject without asking.
  final String? chapterTitle;

  /// The screen that opened the form already decided the type (QBank = quiz,
  /// Videos = video), so the "Primary Type" chips are hidden.
  final bool lockType;

  /// What the opening screen calls this lesson ("MCQ subject" in QBank,
  /// "video" in Videos), used in the heading and the add button.
  final String noun;

  const _AddEditLessonSheet({
    required this.chapterId,
    this.chapterTitle,
    this.lockType = false,
    this.noun = 'lesson',
    this.courseId, // NEW
    this.lessonId,
    this.initialTitle,
    this.initialDescription,
    this.initialType,
    this.initialVideoUrl,
    this.initialVideoPublicId,
    this.initialThumbnailUrl,
    this.initialThumbnailPublicId,
    this.initialNoteUrl,
    this.initialNotePublicId,
    this.initialNoteFileType,
    this.initialQuizId,
    this.initialQuizTitle,
    this.initialIsFreePreview,
    this.initialAccessType,
    this.initialVideoSource,
    this.initialStatus, // NEW
    this.initialPlanIds = const {}, // NEW
    this.initialPlans = const [], // NEW
    this.initialDisplayOrder,
    this.initialSubjectId,
  });

  @override
  State<_AddEditLessonSheet> createState() => _AddEditLessonSheetState();
}

class _AddEditLessonSheetState extends State<_AddEditLessonSheet> {
  final _formKey = GlobalKey<FormState>();
  final _uploadService = LessonUploadService();

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _videoUrlController;
  LessonType _type = LessonType.video;
  /// No longer editable here - see the build method. Kept so a save resends
  /// what the lesson already had rather than quietly closing a free preview
  /// that students were relying on.
  late bool _isFreePreview;
  /// No longer editable here - access is decided once, on the course. Kept so
  /// a save resends what the lesson already had, along with [_planIds], rather
  /// than silently resetting an existing premium lesson to free.
  late LessonAccessType _accessType;
  late LessonStatus _status; // NEW

  /// 'ai' or 'teacher'. Asked on every non-quiz lesson: the student app
  /// splits its video tab into "AI Videos" and "Videos" (teacher's) on it.
  late String _videoSource;

  /// No longer asked for - see [_AddEditLessonSheet.initialSubjectId]. Kept so
  /// a save sends exactly what it did before.
  int? _subjectId;

  // Premium plan picker - a lesson can require any number of plans; empty
  // means "any active subscription".
  late Set<int> _planIds;

  String? _videoUrl;
  String? _videoPublicId;
  bool _videoRemoved = false;

  String? _thumbnailUrl;
  String? _thumbnailPublicId;
  String? _pickedThumbnailName;
  bool _isUploadingThumbnail = false;
  String? _thumbnailUploadError;
  bool _thumbnailRemoved = false;

  String? _noteUrl;
  String? _notePublicId;
  String? _noteFileType;
  bool _isUploadingNote = false;
  bool _noteRemoved = false;

  // ── Quiz ─────────────────────────────────────────────────────────
  // Three separate records, in this order:
  //   question -> lives in the bank (subject + topic)
  //   quiz     -> a filter that matches questions   POST /api/quizzes
  //   lesson   -> what a student opens              PUT  /api/lessons/:id
  // Skipping the third leaves a quiz no student can reach, which is why the
  // save always links as well as creates.
  final _quizService = QuizService();

  final _syncService = SheetQuestionSyncService();

  /// What the picker currently has, read live from the spreadsheet. Null on an
  /// edit that left the existing link alone, which is why [_linkedQuizId] is
  /// tracked separately.
  SheetQuizSelection? _quizDraft;

  /// Where a new quiz's questions come from: the Google Sheet (default) or
  /// an uploaded .csv file.
  bool _quizFromCsv = false;

  /// What the CSV picker currently has. Only used while [_quizFromCsv].
  CsvQuizDraft? _csvDraft;

  /// Question-bank subject and topic for CSV rows: the QBank topic (chapter)
  /// and the MCQ subject (this lesson's title). No extra fields to fill, and
  /// the names read the same way as the sheet's "Subject - Topic" tabs.
  String get _csvSubjectName {
    final chapter = widget.chapterTitle?.trim() ?? '';
    return chapter.isNotEmpty ? chapter : _csvTopicName;
  }

  String get _csvTopicName {
    final title = _titleController.text.trim();
    return title.isNotEmpty ? title : 'Untitled';
  }

  /// Progress line while the selected rows are pushed into the bank.
  String? _syncStatus;

  /// The quiz already on this lesson. Kept when the admin doesn't re-pick.
  int? _linkedQuizId;

  bool _isCreatingQuiz = false;
  String? _quizValidationError;

  bool get _isQuiz => _type == LessonType.quiz;

  late final bool _startedAsQuiz;

  String? _freshThumbnailPublicId;
  String? _freshNotePublicId;

  bool get _isEditMode => widget.lessonId != null;

  bool get _hadInitialVideo =>
      widget.initialVideoUrl != null || widget.initialVideoPublicId != null;

  bool get _hadInitialThumbnail =>
      widget.initialThumbnailUrl != null || widget.initialThumbnailPublicId != null;


  bool get _hadInitialDescription =>
      widget.initialDescription != null && widget.initialDescription!.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle ?? '');
    _descriptionController = TextEditingController(text: widget.initialDescription ?? '');
    _type = widget.initialType ?? LessonType.video;
    _isFreePreview = widget.initialIsFreePreview ?? false;
    _accessType = widget.initialAccessType ?? LessonAccessType.free;
    _status = widget.initialStatus ?? LessonStatus.draft; // NEW
    _videoSource = widget.initialVideoSource == 'teacher' ? 'teacher' : 'ai';
    _subjectId = widget.initialSubjectId;
    _planIds = {...widget.initialPlanIds}; // NEW

    _videoUrl = widget.initialVideoUrl;
    _videoPublicId = widget.initialVideoPublicId;
    _videoUrlController = TextEditingController(text: widget.initialVideoUrl ?? '');

    _thumbnailUrl = widget.initialThumbnailUrl;
    _thumbnailPublicId = widget.initialThumbnailPublicId;

    _noteUrl = widget.initialNoteUrl;
    _notePublicId = widget.initialNotePublicId;
    _noteFileType = widget.initialNoteFileType;

    _linkedQuizId = widget.initialQuizId;
    _startedAsQuiz = _isEditMode && widget.initialType == LessonType.quiz;

  }

  @override
  void dispose() {
    // Sheet dismissed without a successful save - every upload made here is
    // unreferenced. Fire-and-forget through the service, not the provider:
    // ChangeNotifierProvider is tearing the provider down right now and its
    // notifyListeners() would throw.
    _discardOrphan(_freshThumbnailPublicId, _uploadService.deleteThumbnail);
    _discardOrphan(_freshNotePublicId, _uploadService.deleteNote);

    _titleController.dispose();
    _descriptionController.dispose();
    _videoUrlController.dispose();
    super.dispose();
  }

  void _discardOrphan(String? publicId, Future<DeleteResult> Function(String) delete) {
    if (publicId != null && publicId.isNotEmpty) delete(publicId);
  }

  /// Deletes an unsaved upload through the provider, so the sheet's error
  /// state reflects a failed cleanup. Safe to call while mounted only.
  Future<void> _deleteFreshAsset(
    String? publicId,
    Future<bool> Function({required String publicId}) delete,
  ) async {
    if (publicId == null || publicId.isEmpty) return;
    await delete(publicId: publicId);
  }

  void _onVideoUrlChanged(String value) {
    final trimmed = value.trim();
    setState(() {
      _videoUrl = trimmed.isEmpty ? null : trimmed;
      _videoPublicId = null;
      _videoRemoved = trimmed.isEmpty && _isEditMode && _hadInitialVideo;
    });
  }

  Future<void> _pickThumbnail() async {
    final provider = context.read<LessonUpdateProvider>();

    // The server takes JPG, PNG or WebP only (thumbnailUpload in the
    // backend's lessonUpload middleware), so GIF/HEIC are not offered.
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (result == null || result.files.single.bytes == null) return;

    final Uint8List bytes = result.files.single.bytes!;
    final String name = result.files.single.name;

    final String? replaced = _freshThumbnailPublicId;

    setState(() {
      _pickedThumbnailName = name;
      _isUploadingThumbnail = true;
      _thumbnailUploadError = null;
      _thumbnailRemoved = false;
      _freshThumbnailPublicId = null;
    });

    await _deleteFreshAsset(replaced, provider.deleteThumbnailAsset);

    final uploadResult = await _uploadService.uploadThumbnail(bytes, name);

    if (!mounted) return;
    setState(() {
      _isUploadingThumbnail = false;
      if (uploadResult.isSuccess) {
        _thumbnailUrl = uploadResult.url;
        _thumbnailPublicId = uploadResult.publicId;
        _freshThumbnailPublicId = uploadResult.publicId;
      } else {
        _thumbnailUploadError = uploadResult.errorMessage;
      }
    });
  }

  Future<void> _removeThumbnail() async {
    final provider = context.read<LessonUpdateProvider>();
    final String? orphan = _freshThumbnailPublicId;

    setState(() {
      _thumbnailUrl = null;
      _thumbnailPublicId = null;
      _pickedThumbnailName = null;
      _thumbnailUploadError = null;
      _freshThumbnailPublicId = null;
      _thumbnailRemoved = _isEditMode && _hadInitialThumbnail;
    });

    await _deleteFreshAsset(orphan, provider.deleteThumbnailAsset);
  }

  /// Switching the primary type. The media tiles are hidden on a quiz
  /// lesson, so this only has to rebuild.
  void _onTypeChanged(LessonType type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _quizValidationError = null;
    });
  }

  void _onQuizDraftChanged(SheetQuizSelection? draft) {
    setState(() {
      _quizDraft = draft;
      if (draft != null) _quizValidationError = null;
    });
  }

  /// Carries the picked spreadsheet rows into the API, then builds the quiz
  /// that serves them.
  ///
  /// Three writes, in an order the later ones depend on:
  ///   1. the sheet's subject/topic names resolve to database ids
  ///      (POST /api/subjects, POST /api/subjects/:id/topics when missing)
  ///   2. each picked row becomes a question    POST /api/questions
  ///   3. a quiz filters that subject + topic   POST /api/quizzes
  /// The lesson then links the quiz, which is what makes it reachable to a
  /// student. Returns null when any step failed, so the save aborts instead of
  /// writing a quiz lesson that serves nothing.
  ///
  /// The CSV-file source goes through here too, with [subjectName] /
  /// [topicName] derived from the chapter and lesson titles instead of a tab.
  Future<int?> _syncAndCreateQuiz({
    required String subjectName,
    required String topicName,
    required List<SheetQuestion> rows,
    required String sourceLabel,
    required String lessonTitle,
  }) async {
    setState(() {
      _isCreatingQuiz = true;
      _syncStatus = 'Reading $sourceLabel and saving its questions...';
      _quizValidationError = null;
    });

    final sync = await _syncService.sync(
      subjectName: subjectName,
      topicName: topicName,
      rows: rows,
    );

    if (!mounted) return null;

    if (!sync.isSuccess) {
      setState(() {
        _isCreatingQuiz = false;
        _syncStatus = null;
        _quizValidationError = sync.errorMessage;
      });
      return null;
    }

    // Every row was rejected, so the quiz would filter over nothing.
    if (sync.total == 0) {
      setState(() {
        _isCreatingQuiz = false;
        _syncStatus = null;
        _quizValidationError = sync.skipped.isEmpty
            ? 'No questions were saved, so this quiz would serve nothing.'
            : 'None of the selected rows could be saved:\n'
                '${sync.skipped.take(3).join('\n')}';
      });
      return null;
    }

    setState(() => _syncStatus =
        '${sync.created} saved, ${sync.alreadyPresent} already there. '
        'Creating the quiz...');

    final result = await _quizService.create(Quiz(
      id: 0, // server-assigned; toPayload() never sends it
      title: lessonTitle.isEmpty ? '$subjectName - $topicName' : lessonTitle,
      subjectId: sync.subjectId!,
      topicId: sync.topicId!,
      questionCount: sync.total,
    ));

    if (!mounted) return null;
    setState(() {
      _isCreatingQuiz = false;
      _syncStatus = null;
    });

    if (result.isSuccess && result.quiz != null) {
      if (sync.skipped.isNotEmpty) {
        _showSkipped(sync.skipped);
      }
      return result.quiz!.id;
    }

    setState(() => _quizValidationError =
        result.errorMessage ?? 'Failed to create the quiz');
    return null;
  }

  /// Rows the API refused. The lesson still saved, so this is a notice rather
  /// than an error - but a silently missing question is invisible.
  void _showSkipped(List<String> skipped) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        backgroundColor: LmsColors.error,
        content: Text(
          '${skipped.length} row${skipped.length == 1 ? '' : 's'} '
          'could not be saved:\n${skipped.take(3).join('\n')}'
          '${skipped.length > 3 ? '\n...and ${skipped.length - 3} more' : ''}',
          style: const TextStyle(fontSize: 12.5),
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isUploadingThumbnail || _isUploadingNote) return;

    if (_isCreatingQuiz) return;

    final provider = context.read<LessonUpdateProvider>();
    final title = _titleController.text.trim();

    // A quiz lesson has to point at a quiz. Either the picker built one now,
    // or the lesson already carried one and the admin left it alone.
    if (_isQuiz) {
      if (_quizFromCsv) {
        final csv = _csvDraft;
        if (csv == null && _linkedQuizId == null) {
          setState(() => _quizValidationError =
              'Choose a CSV file with at least one valid question.');
          return;
        }
        if (csv != null) {
          final quizId = await _syncAndCreateQuiz(
            subjectName: _csvSubjectName,
            topicName: _csvTopicName,
            rows: csv.questions,
            sourceLabel: csv.fileName,
            lessonTitle: title,
          );
          if (quizId == null) return; // message already on screen
          _linkedQuizId = quizId;
        }
      } else {
        if (_quizDraft == null && _linkedQuizId == null) {
          setState(() => _quizValidationError =
              'Choose a sheet tab that has questions.');
          return;
        }
        final draft = _quizDraft;
        if (draft != null) {
          final quizId = await _syncAndCreateQuiz(
            subjectName: draft.subject,
            topicName: draft.topic,
            rows: draft.questions,
            sourceLabel: '"${draft.tab}"',
            lessonTitle: title,
          );
          if (quizId == null) return; // message already on screen
          _linkedQuizId = quizId;
        }
      }
    }
    final description = _descriptionController.text.trim();

    final bool removeDescription =
        _isEditMode && _hadInitialDescription && description.isEmpty;

    // Media and the quiz link are mutually exclusive. On a quiz lesson every
    // media field is omitted (null = "key absent" in the service), and on the
    // way out of quiz type the link is explicitly nulled to unlink it.
    final bool removeQuiz = _startedAsQuiz && !_isQuiz;

    final bool success = _isEditMode
        ? await provider.updateLesson(
      chapterId: widget.chapterId,
      lessonId: widget.lessonId!,
      title: title,
      description: description.isEmpty ? null : description,
      removeDescription: removeDescription,
      type: _type,
      videoUrl: _isQuiz ? null : _videoUrl,
      videoPublicId: _isQuiz ? null : _videoPublicId,
      removeVideo: _isQuiz ? false : _videoRemoved,
      thumbnailUrl: _isQuiz ? null : _thumbnailUrl,
      thumbnailPublicId: _isQuiz ? null : _thumbnailPublicId,
      removeThumbnail: _isQuiz ? false : _thumbnailRemoved,
      noteUrl: _isQuiz ? null : _noteUrl,
      notePublicId: _isQuiz ? null : _notePublicId,
      noteFileType: _isQuiz ? null : _noteFileType,
      removeNote: _isQuiz ? false : _noteRemoved,
      isFreePreview: _isFreePreview,
      accessType: _accessType,
      videoSource: _isQuiz ? null : _videoSource,
      status: _status,
      planIds: _planIds.toList(),
      quizId: _isQuiz ? _linkedQuizId : null,
      removeQuiz: removeQuiz,
      subjectId: _subjectId,
      // Cleared rather than omitted: an absent key leaves the old subject.
      removeSubject: _subjectId == null && widget.initialSubjectId != null,
    )
        : await provider.createLesson(
      chapterId: widget.chapterId,
      title: title,
      description: description.isEmpty ? null : description,
      type: _type,
      videoUrl: _isQuiz ? null : _videoUrl,
      videoPublicId: _isQuiz ? null : _videoPublicId,
      thumbnailUrl: _isQuiz ? null : _thumbnailUrl,
      thumbnailPublicId: _isQuiz ? null : _thumbnailPublicId,
      noteUrl: _isQuiz ? null : _noteUrl,
      notePublicId: _isQuiz ? null : _notePublicId,
      noteFileType: _isQuiz ? null : _noteFileType,
      displayOrder: widget.initialDisplayOrder,
      isFreePreview: _isFreePreview,
      accessType: _accessType,
      videoSource: _isQuiz ? null : _videoSource,
      status: _status,
      planIds: _planIds.toList(),
      quizId: _isQuiz ? _linkedQuizId : null,
      subjectId: _subjectId,
    );

    if (!mounted) return;
    if (success) {
      if (!_isQuiz) {
        // Persisted onto the lesson - dispose() must not delete them.
        _freshThumbnailPublicId = null;
        _freshNotePublicId = null;
      }
      // On a quiz lesson the media fields were omitted, so any upload made
      // in this session is unreferenced. Leaving the ids tracked lets
      // dispose() clean them off Cloudinary.
      Navigator.pop(context, true);
    }
  }

  InputDecoration _inputDecoration(String hint, {IconData? icon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: LmsColors.textGrey, fontSize: 13.5),
      prefixIcon: icon != null ? Icon(icon, size: 18, color: LmsColors.textGrey) : null,
      filled: true,
      fillColor: LmsColors.bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: LmsColors.border)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: LmsColors.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LessonUpdateProvider>();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bool canSave = !provider.isUpdating &&
        !_isUploadingThumbnail &&
        !_isUploadingNote;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        decoration: const BoxDecoration(
          color: LmsColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: LmsColors.border, borderRadius: BorderRadius.circular(4)),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  _isEditMode ? 'Edit ${widget.noun}' : 'Add ${widget.noun}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: LmsColors.textDark),
                ),
                const SizedBox(height: 20),

                const _FieldLabel('Title'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _titleController,
                  autofocus: true,
                  decoration: _inputDecoration('e.g. Introduction to Anatomy'),
                  validator: (value) => (value == null || value.trim().isEmpty) ? 'Title is required' : null,
                ),
                const SizedBox(height: 18),

                const _FieldLabel('Description (optional)'),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 3,
                  minLines: 2,
                  decoration: _inputDecoration('Briefly describe what this lesson covers'),
                ),
                const SizedBox(height: 18),

                // ── Status (NEW) ──
                const _FieldLabel('Status'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: LessonStatus.values.map((s) {
                    final isSelected = s == _status;
                    return ChoiceChip(
                      label: Text(capitalizeFirst(s.apiValue)),
                      selected: isSelected,
                      onSelected: (_) => setState(() => _status = s),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : LmsColors.textDark,
                      ),
                      selectedColor: s == LessonStatus.published ? LmsColors.success : (s == LessonStatus.draft ? LmsColors.primary : LmsColors.textGrey),
                      backgroundColor: LmsColors.bg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: isSelected ? Colors.transparent : LmsColors.border),
                      ),
                    );
                  }).toList(),
                ),
                // Hidden when the screen that opened this already decided
                // the type (QBank = quiz, Videos = video).
                if (!widget.lockType) ...[
                const SizedBox(height: 18),

                const _FieldLabel('Lesson type'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  // Notes lessons can no longer be created here. A lesson that
                  // already is one keeps its chip, so editing it shows what it
                  // is instead of quietly turning it into a video lesson.
                  children: LessonType.values
                      .where((t) =>
                          t != LessonType.text ||
                          widget.initialType == LessonType.text)
                      .map((t) {
                    final isSelected = t == _type;
                    return ChoiceChip(
                      label: Text(LessonTypeUI.of(t).label),
                      selected: isSelected,
                      onSelected: (_) => _onTypeChanged(t),
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : LmsColors.textDark,
                      ),
                      selectedColor: LmsColors.primary,
                      backgroundColor: LmsColors.bg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: isSelected ? LmsColors.primary : LmsColors.border),
                      ),
                    );
                  }).toList(),
                ),
                ],

                // Which section of the student app's video tab lists this
                // lesson. Quizzes live in QBank, so they are never asked.
                if (!_isQuiz) ...[
                  const SizedBox(height: 18),
                  const _FieldLabel('Show in the app under'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final source in const ['ai', 'teacher'])
                        ChoiceChip(
                          label: Text(source == 'ai'
                              ? 'AI Videos'
                              : 'Videos'),
                          selected: _videoSource == source,
                          onSelected: (_) =>
                              setState(() => _videoSource = source),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _videoSource == source
                                ? Colors.white
                                : LmsColors.textDark,
                          ),
                          selectedColor: LmsColors.primary,
                          backgroundColor: LmsColors.bg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                                color: _videoSource == source
                                    ? LmsColors.primary
                                    : LmsColors.border),
                          ),
                        ),
                    ],
                  ),
                ],

                // No "Subject" question: the form is always opened from inside
                // a chapter, and the server ignores a lesson subject anyway.
                // _subjectId is resent unchanged.

                if (_isQuiz) ...[
                  const SizedBox(height: 18),
                  const _FieldLabel('Questions from'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final csv in const [false, true])
                        ChoiceChip(
                          avatar: Icon(
                            csv
                                ? Icons.upload_file_rounded
                                : Icons.table_chart_outlined,
                            size: 16,
                            color: _quizFromCsv == csv
                                ? Colors.white
                                : LmsColors.textGrey,
                          ),
                          label: Text(csv ? 'Upload CSV file' : 'Google Sheet'),
                          selected: _quizFromCsv == csv,
                          onSelected: _isCreatingQuiz
                              ? null
                              : (_) => setState(() {
                                    _quizFromCsv = csv;
                                    _quizValidationError = null;
                                  }),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _quizFromCsv == csv
                                ? Colors.white
                                : LmsColors.textDark,
                          ),
                          selectedColor: LmsColors.primary,
                          backgroundColor: LmsColors.bg,
                          showCheckmark: false,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                                color: _quizFromCsv == csv
                                    ? LmsColors.primary
                                    : LmsColors.border),
                          ),
                        ),
                    ],
                  ),
                  if (_isEditMode && _linkedQuizId != null) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'To keep the current questions, change nothing here. '
                      'Picking questions below replaces them with a new set. '
                      'To add more questions instead, use "Upload CSV" on the '
                      'subject row.',
                      style:
                          TextStyle(fontSize: 11.5, color: LmsColors.textGrey),
                    ),
                  ],
                  const SizedBox(height: 14),
                  // Both stay in the tree (Offstage) so switching source and
                  // back keeps what was already picked in each.
                  Offstage(
                    offstage: _quizFromCsv,
                    child: SheetQuizPicker(
                      onChanged: _onQuizDraftChanged,
                      // The chapter picks the sheet subject, so it is not
                      // asked again.
                      contextSubject: widget.chapterTitle,
                      autoPickOnlyTopic: widget.initialQuizId == null,
                      validationError:
                          _quizFromCsv ? null : _quizValidationError,
                    ),
                  ),
                  Offstage(
                    offstage: !_quizFromCsv,
                    child: ValueListenableBuilder<TextEditingValue>(
                      // The destination names follow the title as it is typed.
                      valueListenable: _titleController,
                      builder: (_, _, _) => CsvQuizPicker(
                        destination:
                            'subject "$_csvSubjectName" › topic "$_csvTopicName"',
                        onChanged: (draft) => setState(() {
                          _csvDraft = draft;
                          if (draft != null) _quizValidationError = null;
                        }),
                        validationError:
                            _quizFromCsv ? _quizValidationError : null,
                      ),
                    ),
                  ),
                  if (_syncStatus != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _syncStatus!,
                            style: const TextStyle(
                                fontSize: 12, color: LmsColors.textGrey),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                ],

                // Media and the quiz picker are mutually exclusive - on a quiz
                // lesson the upload tiles come out of the tree rather than
                // being disabled, so there's nothing to half-fill.
                if (!_isQuiz) ...[
                // The chips above end flush; without this the next label sat
                // right against them.
                const SizedBox(height: 18),
                const _FieldLabel('Cover image (optional)'),
                const SizedBox(height: 2),
                const Text(
                  'Shown on the lesson card students tap. A wide 16:9 image '
                  'looks best.',
                  style: TextStyle(fontSize: 11.5, color: LmsColors.textGrey),
                ),
                const SizedBox(height: 8),
                _UploadTile(
                  icon: Icons.add_photo_alternate_outlined,
                  color: const Color(0xFF14A38B),
                  isUploading: _isUploadingThumbnail,
                  hasFile: _thumbnailUrl != null,
                  fileLabel: _pickedThumbnailName ??
                      (_thumbnailUrl != null ? 'Current cover image' : null),
                  title: 'Add a cover image',
                  subtitle: 'JPG, PNG or WebP, up to 10 MB',
                  errorMessage: _thumbnailUploadError,
                  onPick: _pickThumbnail,
                  onRetry: _pickThumbnail,
                  onRemove: _removeThumbnail,
                  previewImage: _thumbnailUrl != null
                      ? Image.network(
                          _thumbnailUrl!,
                          fit: BoxFit.cover,
                          // Rendered through an <img> element, so a host without
                          // CORS headers still shows the picture.
                          webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(Icons.broken_image_outlined,
                                size: 28, color: LmsColors.textGrey),
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 18),

                // Videos are added by link only - there is no file upload.
                // A lesson whose video was uploaded before keeps it: the field
                // opens filled with that video's address, and its publicId is
                // resent until the link is changed (_onVideoUrlChanged).
                const _FieldLabel('Lesson video link (optional)'),
                const SizedBox(height: 2),
                const Text(
                  'Paste a YouTube link or a direct link to the video file.',
                  style: TextStyle(fontSize: 11.5, color: LmsColors.textGrey),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _videoUrlController,
                  onChanged: _onVideoUrlChanged,
                  keyboardType: TextInputType.url,
                  decoration: _inputDecoration(
                    'https://youtube.com/watch?v=... or https://.../video.mp4',
                    icon: Icons.link_rounded,
                  ),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) return null;
                    final uri = Uri.tryParse(v);
                    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
                      return 'Enter a valid link, starting with https://';
                    }
                    return null;
                  },
                ),
                // No notes upload here any more. A lesson that already has a
                // note keeps it: _noteUrl is resent unchanged on save.
                const SizedBox(height: 16),
                ],

                // Everything about who can see this lesson - access type, the
                // required plans and the free-preview exception - is decided
                // once, on the course. None of it is per video, per quiz or
                // per note any more.

                if (provider.errorMessage != null) ...[
                  const SizedBox(height: 14),
                  Text(provider.errorMessage!, style: const TextStyle(color: LmsColors.error, fontSize: 13)),
                ],

                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: canSave ? _handleSave : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: LmsColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: provider.isUpdating
                        ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                    )
                        : Text(
                      _isEditMode ? 'Save changes' : 'Add ${widget.noun}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

