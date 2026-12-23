import 'package:flutter/material.dart';

import '../../../core/theam/theam_dart.dart';
import '../../../core/utils/text_case.dart';
import '../../../models/course_details_model.dart';
import '../../../models/lesson_detail_model.dart';
import '../../../provider/chapter_provider.dart';
import '../../../provider/course_type_provider.dart';
import '../../../provider/lesson_upload_provider.dart';
import '../../../services/lesson_detail_service.dart' as detail;
import '../../../services/lesson_services.dart';
import '../add_edit_chapter_sheet.dart';
import '../add_edit_lesson_sheet.dart';
import '../edit_course_type_sheet.dart';
import '../lesson_subscription_sheet.dart';

/// The add / edit / delete actions on a course's exam types, chapters and
/// lessons, shared by every screen that manages them.
///
/// They started life as private methods on CourseDetailsScreen. The course
/// pages (QBank, Videos, Settings) offer the same actions at their own level,
/// so the methods moved here rather than being copied: one confirm dialog per
/// delete, one prefill for the edit sheet, whichever screen opened it.
///
/// A host supplies the course and how to reload after a change.
mixin CourseContentActions<T extends StatefulWidget> on State<T> {
  /// The course every action belongs to (lesson sheets list its plans).
  int get contentCourseId;

  /// Reloads whatever the host shows after a successful change.
  Future<void> refreshContent();

  /// Called after a lesson's plans change, for hosts that cache plan titles.
  Future<void> onLessonPlansChanged() async {}

  void showContentSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: LmsColors.textDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(message),
      ),
    );
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    String action = 'Delete',
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: LmsColors.error),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  // ── Exam type (CourseType) ───────────────────────────────────────────

  Future<void> openAddExamTypeSheet() async {
    final created = await showEditCourseTypeSheet(
      context,
      courseId: contentCourseId,
    );
    if (created == true) {
      showContentSnack('Exam type added');
      await refreshContent();
    }
  }

  Future<void> openEditExamTypeSheet(CourseType courseType) async {
    final updated = await showEditCourseTypeSheet(
      context,
      courseId: contentCourseId,
      courseTypeId: courseType.id,
      initialTitle: courseType.title,
      initialDescription: courseType.description,
      initialStatus: courseType.status,
      initialAccessType:
          courseType.accessType.isNotEmpty ? courseType.accessType : 'free',
    );
    if (updated == true) {
      showContentSnack('Exam type updated');
      await refreshContent();
    }
  }

  Future<void> confirmDeleteExamType(CourseType courseType) async {
    final ok = await _confirm(
      title: 'Delete exam type?',
      body: 'This will permanently delete "${courseType.title}" along with its '
          'syllabus and lessons. This cannot be undone.',
    );
    if (!ok) return;

    final deleteProvider = CourseTypeUpdateProvider();
    final success = await deleteProvider.deleteCourseType(
      courseId: contentCourseId,
      courseTypeId: courseType.id,
    );

    if (!mounted) return;
    if (success) {
      showContentSnack('Exam type deleted');
      await refreshContent();
    } else {
      showContentSnack(deleteProvider.errorMessage ?? 'Failed to delete exam type');
    }
  }

  // ── Chapter ("syllabus" / "subject" / "topic") ──────────────────────
  //
  // [noun] is what the calling screen calls a chapter (QBank "topic",
  // Videos "subject", Settings "syllabus"), so the sheet, the confirm and
  // the snack use the word on the button the admin pressed.

  Future<void> openAddChapterSheet({
    required int courseTypeId,
    required int displayOrder,
    String noun = 'syllabus',
  }) async {
    final created = await showAddEditChapterSheet(
      context,
      courseTypeId: courseTypeId,
      initialDisplayOrder: displayOrder,
      noun: noun,
    );
    if (created == true) {
      showContentSnack('${capitalizeFirst(noun)} added');
      await refreshContent();
    }
  }

  Future<void> openEditChapterSheet({
    required int courseTypeId,
    required int chapterId,
    required String title,
    String noun = 'syllabus',
  }) async {
    final updated = await showAddEditChapterSheet(
      context,
      courseTypeId: courseTypeId,
      chapterId: chapterId,
      initialTitle: title,
      noun: noun,
    );
    if (updated == true) {
      showContentSnack('${capitalizeFirst(noun)} updated');
      await refreshContent();
    }
  }

  Future<void> confirmDeleteChapter({
    required int courseTypeId,
    required int chapterId,
    required String title,
    String noun = 'syllabus',
  }) async {
    final ok = await _confirm(
      title: 'Delete $noun?',
      body: 'This will permanently delete "$title" and all its lessons. '
          'This cannot be undone.',
    );
    if (!ok) return;

    final deleteProvider = ChapterUpdateProvider();
    final success = await deleteProvider.deleteChapter(
      courseTypeId: courseTypeId,
      chapterId: chapterId,
    );

    if (!mounted) return;
    if (success) {
      showContentSnack('${capitalizeFirst(noun)} deleted');
      await refreshContent();
    } else {
      showContentSnack(deleteProvider.errorMessage ?? 'Failed to delete $noun');
    }
  }

  // ── Lesson ───────────────────────────────────────────────────────────

  /// [initialType] sets the lesson type - a quiz from QBank, a video from
  /// Videos - and hides the type chips, so the admin is not asked a question
  /// the tab answered. Without it the admin chooses.
  Future<void> openAddLessonSheet({
    required int chapterId,
    required int displayOrder,
    LessonType? initialType,
    String? chapterTitle,
    String noun = 'lesson',
  }) async {
    final created = await showAddEditLessonSheet(
      context,
      chapterId: chapterId,
      courseId: contentCourseId,
      initialType: initialType,
      initialDisplayOrder: displayOrder,
      chapterTitle: chapterTitle,
      lockType: initialType != null,
      noun: noun,
    );
    if (created == true) {
      showContentSnack('${capitalizeFirst(noun)} added');
      await refreshContent();
    }
  }

  /// The course payload only carries a lesson's summary fields - no
  /// description, thumbnail or note - so editing from a list fetches the
  /// full lesson first. That's the same source LessonDetailScreen edits
  /// from, which is what keeps every entry point prefilling identically.
  ///
  /// [lockType] hides the type chips, for a screen that only lists one type
  /// (QBank's MCQ subjects are always quizzes).
  Future<void> openEditLessonSheet({
    required int chapterId,
    required int lessonId,
    String? chapterTitle,
    bool lockType = false,
    String noun = 'lesson',
  }) async {
    final full = await fetchFullLesson(lessonId);
    if (full == null || !mounted) return;

    final updated = await showAddEditLessonSheet(
      context,
      chapterId: chapterId,
      courseId: contentCourseId,
      lessonId: full.id,
      initialTitle: full.title,
      initialDescription: full.description,
      initialType: full.typeEnum,
      initialVideoUrl: full.videoUrl,
      initialVideoPublicId: full.videoPublicId,
      initialThumbnailUrl: full.thumbnailUrl,
      initialThumbnailPublicId: full.thumbnailPublicId,
      initialNoteUrl: full.noteUrl,
      initialNotePublicId: full.notePublicId,
      initialNoteFileType: full.noteFileType,
      initialQuizId: full.quizId,
      initialQuizTitle: full.quiz?.title,
      initialIsFreePreview: full.isFreePreview,
      initialAccessType: full.accessTypeEnum,
      initialVideoSource: full.videoSource,
      initialStatus: full.statusEnum,
      initialPlanIds: full.planIds,
      initialPlans: full.plans,
      initialDisplayOrder: full.displayOrder,
      initialSubjectId: full.subjectId,
      chapterTitle: chapterTitle,
      lockType: lockType,
      noun: noun,
    );
    if (updated == true) {
      showContentSnack('${capitalizeFirst(noun)} updated');
      await refreshContent();
    }
  }

  /// Blocking fetch with a barrier spinner - the backend cold-starts, and a
  /// sheet that opens several seconds after the tap reads as a dead button.
  /// Returns null (and snacks) if the fetch fails.
  Future<LessonDetail?> fetchFullLesson(int lessonId) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: LmsColors.primary),
      ),
    );

    final result =
        await detail.LessonDetailsService().getLesson(lessonId: lessonId);

    if (!mounted) return null;
    Navigator.pop(context); // dismiss the barrier

    if (result.isSuccess && result.lesson != null) return result.lesson;
    showContentSnack(result.errorMessage ?? 'Failed to load lesson');
    return null;
  }

  /// Access + plans straight from a list row - the same sheet the lesson
  /// detail screen opens, so there's one place these rules live.
  Future<void> openLessonSubscriptionSheet({
    required int chapterId,
    required Lesson lesson,
  }) async {
    final saved = await showLessonSubscriptionSheet(
      context,
      courseId: contentCourseId,
      chapterId: chapterId,
      lessonId: lesson.id,
      lessonTitle: lesson.title,
      accessType: LessonAccessTypeX.fromApiValue(lesson.accessType),
      planIds: lesson.planIds,
      isFreePreview: lesson.isFreePreview,
      attachedPlans: lesson.plans,
    );
    if (saved != true || !mounted) return;
    showContentSnack('Subscription updated');
    await onLessonPlansChanged();
    await refreshContent();
  }

  Future<void> confirmDeleteLesson({
    required int chapterId,
    required int lessonId,
    required String title,
    String noun = 'lesson',
  }) async {
    final ok = await _confirm(
      title: 'Delete $noun?',
      body: 'This will permanently delete "$title". This cannot be undone.',
    );
    if (!ok) return;

    final deleteProvider = LessonUpdateProvider();
    final success =
        await deleteProvider.deleteLesson(chapterId: chapterId, lessonId: lessonId);

    if (!mounted) return;
    if (success) {
      showContentSnack('${capitalizeFirst(noun)} deleted');
      await refreshContent();
    } else {
      showContentSnack(deleteProvider.errorMessage ?? 'Failed to delete $noun');
    }
  }
}
