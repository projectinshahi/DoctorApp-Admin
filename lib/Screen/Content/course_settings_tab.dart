import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/course_details_model.dart';
import '../../models/course_get_model.dart' show CourseListGetModel;
import '../../provider/course_provider.dart';
import '../Dashbord/course_details/course_content_actions.dart';
import '../Dashbord/course_details/full_course_view.dart';
import '../Dashbord/edit_course_dialog.dart';
import '../Dashbord/plans_screen.dart';
import 'content_widgets.dart';

/// Course › Settings: everything about the course that is not one exam
/// type's content - its details and publish state, its exam types with their
/// chapters (syllabus) and lessons, and the plans that sell it.
///
/// Built from screens that already existed: the course edit dialog from the
/// old course list, CourseTypeCard (the course details tree, with drag to
/// reorder lessons), and PlansScreen locked to this course.
class CourseSettingsTab extends StatefulWidget {
  final CourseListGetModel course;

  /// The full course tree; null when it could not be loaded.
  final CourseDetails? details;

  /// Why [details] is null, if it is.
  final String? detailsError;

  /// Reloads the course tree.
  final Future<void> Function() onChanged;

  /// The course itself changed (title, status, exam types) - the sidebar list
  /// is refreshed.
  final VoidCallback onCourseChanged;

  /// The course was deleted - the dashboard leaves the page.
  final VoidCallback onCourseDeleted;

  const CourseSettingsTab({
    super.key,
    required this.course,
    required this.details,
    required this.onChanged,
    required this.onCourseChanged,
    required this.onCourseDeleted,
    this.detailsError,
  });

  @override
  State<CourseSettingsTab> createState() => _CourseSettingsTabState();
}

class _CourseSettingsTabState extends State<CourseSettingsTab>
    with CourseContentActions<CourseSettingsTab> {
  bool _isSavingStatus = false;

  CourseListGetModel get course => widget.course;

  @override
  int get contentCourseId => course.id;

  @override
  Future<void> refreshContent() async {
    await widget.onChanged();
    // Exam type titles and counts show in the sidebar and on the cards.
    widget.onCourseChanged();
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'published':
        return LmsColors.success;
      case 'archived':
        return LmsColors.textGrey;
      default:
        return const Color(0xFFB8860B);
    }
  }

  Future<void> _editCourse() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditCourseDialog(course: course),
    );
    if (saved == true && mounted) {
      showContentSnack('Course saved');
      await refreshContent();
    }
  }

  Future<void> _setPublished(bool published) async {
    final provider = context.read<CourseProvider>();
    setState(() => _isSavingStatus = true);
    final ok = await provider.updateCourse(
      courseId: course.id,
      status: published ? 'published' : 'draft',
    );
    if (!mounted) return;
    setState(() => _isSavingStatus = false);
    if (!ok) {
      showContentSnack(provider.updateErrorMessage ?? 'Could not change the status');
      return;
    }
    showContentSnack(published
        ? '"${course.title}" is published'
        : '"${course.title}" is back to draft and hidden from students');
    await refreshContent();
  }

  Future<void> _deleteCourse() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Delete course?',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          'This will permanently delete "${course.title}" and all of its '
          'chapters, lessons, and exam types. This cannot be undone.',
          style: const TextStyle(color: LmsColors.textGrey, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: LmsColors.textDark)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: LmsColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final provider = context.read<CourseProvider>();
    final ok = await provider.deleteCourse(courseId: course.id);
    if (!mounted) return;
    if (ok) {
      showContentSnack('"${course.title}" was deleted');
      widget.onCourseDeleted();
    } else {
      showContentSnack(provider.deleteErrorMessage ?? 'Failed to delete course');
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.details;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _courseCard(),
        const SizedBox(height: 28),

        // ── Exam types, chapters, lessons ─────────────────────────────
        ContentLevelHeader(
          title: 'Exam types & syllabus',
          subtitle: 'Students pick an exam type first. Only published ones '
              'are offered; each holds the chapters and lessons behind '
              'QBank and Videos.',
          action: ContentAddButton(
              label: 'Add exam type', onPressed: openAddExamTypeSheet),
        ),
        const SizedBox(height: 14),
        if (details == null)
          ContentNotice(
            icon: Icons.error_outline_rounded,
            color: LmsColors.error,
            text: widget.detailsError ?? 'The course could not be loaded.',
            action: TextButton(
                onPressed: widget.onChanged, child: const Text('Retry')),
          )
        else if (details.courseTypes.isEmpty)
          const ContentNotice(
            icon: Icons.category_outlined,
            text: 'No exam types yet. Add one - students cannot open this '
                'course until it has a published exam type.',
          )
        else
          for (final type in details.courseTypes)
            CourseTypeCard(
              courseType: type,
              courseTitle: course.title,
              statusColor: _statusColor(type.status),
              onRefresh: refreshContent,
              onEdit: () => openEditExamTypeSheet(type),
              onDelete: () => confirmDeleteExamType(type),
              onAddChapter: () => openAddChapterSheet(
                courseTypeId: type.id,
                displayOrder: type.chapters.length,
              ),
              onEditChapter: (chapter) => openEditChapterSheet(
                courseTypeId: type.id,
                chapterId: chapter.id,
                title: chapter.title,
              ),
              onDeleteChapter: (chapter) => confirmDeleteChapter(
                courseTypeId: type.id,
                chapterId: chapter.id,
                title: chapter.title,
              ),
              onAddLesson: (chapter) => openAddLessonSheet(
                chapterId: chapter.id,
                displayOrder: chapter.lessons.length,
                chapterTitle: chapter.title,
              ),
              onEditLesson: (chapter, lesson) => openEditLessonSheet(
                chapterId: chapter.id,
                lessonId: lesson.id,
                chapterTitle: chapter.title,
              ),
              onDeleteLesson: (chapter, lesson) => confirmDeleteLesson(
                chapterId: chapter.id,
                lessonId: lesson.id,
                title: lesson.title,
              ),
              onEditLessonSubscription: (chapter, lesson) =>
                  openLessonSubscriptionSheet(
                      chapterId: chapter.id, lesson: lesson),
            ),
        const SizedBox(height: 28),

        // ── Plans ─────────────────────────────────────────────────────
        PlansScreen(key: ValueKey('plans-${course.id}'), course: course),
      ],
    );
  }

  Widget _courseCard() {
    final published = course.status == 'published';
    final isPremium = course.accessType == 'premium';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: LmsColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LmsColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(course.title,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    if ((course.description ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(course.description!,
                          style: const TextStyle(
                              fontSize: 12.5, color: LmsColors.textGrey)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ContentTag(course.status.toUpperCase(),
                  color: _statusColor(course.status)),
              ContentTag(isPremium ? 'PREMIUM' : 'FREE',
                  color: isPremium ? LmsColors.primary : LmsColors.textGrey),
              // The course list (GET /api/courses) carries no lesson or
              // enrolment counts, so these read 0 from it. The lesson count
              // comes from the loaded course tree; there is no enrolment
              // count anywhere, so none is shown.
              if (widget.details != null)
                ContentTag('${widget.details!.lessonCount} LESSONS'),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: _editCourse,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit details'),
              ),
              FilledButton.icon(
                onPressed:
                    _isSavingStatus ? null : () => _setPublished(!published),
                style: FilledButton.styleFrom(
                  backgroundColor:
                      published ? LmsColors.textGrey : LmsColors.success,
                ),
                icon: Icon(
                    published
                        ? Icons.visibility_off_outlined
                        : Icons.publish_rounded,
                    size: 16),
                label: Text(published ? 'Unpublish' : 'Publish'),
              ),
              TextButton.icon(
                onPressed: _deleteCourse,
                style: TextButton.styleFrom(foregroundColor: LmsColors.error),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: const Text('Delete course'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
