import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/panal_model.dart';
import '../../provider/course_details_provider.dart';
import '../../services/admin_plan_services.dart';
import '../../widget/breadcrumb_widget.dart';
import 'course_details/course_content_actions.dart';
import 'course_details/course_details_widgets.dart';
import 'course_details/fallback_course_view.dart';
import 'course_details/full_course_view.dart';
import '../../widget/shimmer_loading.dart';

class CourseDetailsScreen extends StatefulWidget {
  final int courseId;

  /// Opened from the dashboard listing, where the course is there to be read,
  /// not managed. Every add / edit / delete affordance leaves the tree.
  final bool readOnly;

  const CourseDetailsScreen({
    Key? key,
    required this.courseId,
    this.readOnly = false,
  }) : super(key: key);

  @override
  State<CourseDetailsScreen> createState() => _CourseDetailsScreenState();
}

/// The exam type, chapter and lesson actions live in [CourseContentActions],
/// shared with the course pages' QBank / Videos / Settings tabs.
class _CourseDetailsScreenState extends State<CourseDetailsScreen>
    with CourseContentActions<CourseDetailsScreen> {
  /// planId -> plan, so lesson badges can name every plan that unlocks a
  /// lesson and the subscription sheet can show delisted ones.
  Map<int, AdminPlanModel> _plansById = {};
  Map<int, String> get _planTitles => {for (final e in _plansById.entries) e.key: e.value.title};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CourseDetailsProvider>().loadCourseDetails(widget.courseId);
    });
    _loadPlanTitles();
  }

  Future<void> _loadPlanTitles() async {
    try {
      final plans = await AdminPlanService().getPlansForCourse(widget.courseId);
      if (!mounted) return;
      setState(() => _plansById = {for (final p in plans) p.id: p});
    } catch (_) {
      // Badges fall back to "Plan #id" - not worth blocking the screen for.
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'published':
        return LmsColors.success;
      case 'archived':
        return LmsColors.textGrey;
      default:
        return LmsColors.primary;
    }
  }

  Future<void> _refresh() {
    return context.read<CourseDetailsProvider>().loadCourseDetails(widget.courseId);
  }

  // ── CourseContentActions ─────────────────────────────────────────────

  @override
  int get contentCourseId => widget.courseId;

  @override
  Future<void> refreshContent() => _refresh();

  @override
  Future<void> onLessonPlansChanged() => _loadPlanTitles();


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LmsColors.bg,
      body: Consumer<CourseDetailsProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: ShimmerListSkeleton(rowCount: 4),
            );
          }

          if (provider.errorMessage != null) {
            return ErrorState(message: provider.errorMessage!);
          }

          // Full tree unavailable: render what the course-types endpoint can
          // give us rather than an error page.
          if (provider.isDegraded) {
            return FallbackCourseView(
              data: provider.courseTypesOnly!,
              reason: provider.degradedReason!,
              courseId: widget.courseId,
              onRetry: _refresh,
              onAddExamType: widget.readOnly ? null : openAddExamTypeSheet,
            );
          }

          final course = provider.courseDetails;
          if (course == null) {
            return const ErrorState(message: 'No course found.');
          }

          return CustomScrollView(
            slivers: [
              PremiumHeader(course: course),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LmsBreadcrumb(path: ['Courses', course.title]),
                      const SizedBox(height: 12),
                      StatChipsRow(course: course, statusColor: _statusColor),
                      const SizedBox(height: 28),

                      SectionTitle(
                        'Exam Types',
                        count: course.courseTypes.length,
                        onAdd: widget.readOnly ? null : openAddExamTypeSheet,
                      ),
                      const SizedBox(height: 12),

                      if (course.courseTypes.isEmpty)
                        const EmptyRow(text: 'No exam types added yet.')
                      else
                        ...course.courseTypes.map(
                              (courseType) => CourseTypeCard(
                                onRefresh: _refresh,
                            courseType: courseType,
                            courseTitle: course.title,
                            readOnly: widget.readOnly,
                            planTitles: _planTitles,
                            statusColor: _statusColor(courseType.status),
                            onEdit: () => openEditExamTypeSheet(courseType),
                            onDelete: () => confirmDeleteExamType(courseType),
                            onAddChapter: () => openAddChapterSheet(
                              courseTypeId: courseType.id,
                              displayOrder: courseType.chapters.length,
                            ),
                            onEditChapter: (chapter) => openEditChapterSheet(
                              courseTypeId: courseType.id,
                              chapterId: chapter.id,
                              title: chapter.title,
                            ),
                            onDeleteChapter: (chapter) => confirmDeleteChapter(
                              courseTypeId: courseType.id,
                              chapterId: chapter.id,
                              title: chapter.title,
                            ),
                            onAddLesson: (chapter) => openAddLessonSheet(
                              chapterId: chapter.id,
                              displayOrder: chapter.lessons.length,
                            ),
                            onEditLesson: (chapter, lesson) => openEditLessonSheet(
                              chapterId: chapter.id,
                              lessonId: lesson.id,
                            ),
                            onDeleteLesson: (chapter, lesson) => confirmDeleteLesson(
                              chapterId: chapter.id,
                              lessonId: lesson.id,
                              title: lesson.title,
                            ),
                            onEditLessonSubscription: (chapter, lesson) =>
                                openLessonSubscriptionSheet(
                                  chapterId: chapter.id,
                                  lesson: lesson,
                                ),
                          ),
                        ),

                      if (!course.hasCourseTypes) ...[
                        const SizedBox(height: 20),
                        SectionTitle('Syllabus', count: course.chapters.length),
                        const SizedBox(height: 6),
                        LmsBreadcrumb(path: ['Courses', course.title, 'Syllabus']),
                        const SizedBox(height: 12),
                        if (course.chapters.isEmpty)
                          const EmptyRow(text: 'No syllabus added yet.')
                        else
                          ...List.generate(course.chapters.length, (index) {
                            final c = course.chapters[index];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: LmsColors.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: LmsColors.border),
                              ),
                              child: ChapterTile(
                                chapter: c,
                                chapterNumber: index + 1,
                                planTitles: _planTitles,
                                onAddLesson: widget.readOnly
                                    ? null
                                    : () => openAddLessonSheet(
                                          chapterId: c.id,
                                          displayOrder: c.lessons.length,
                                        ),
                                onEditLesson: widget.readOnly
                                    ? null
                                    : (lesson) => openEditLessonSheet(
                                          chapterId: c.id,
                                          lessonId: lesson.id,
                                        ),
                                onDeleteLesson: widget.readOnly
                                    ? null
                                    : (lesson) => confirmDeleteLesson(
                                          chapterId: c.id,
                                          lessonId: lesson.id,
                                          title: lesson.title,
                                        ),
                                onEditLessonSubscription: widget.readOnly
                                    ? null
                                    : (lesson) => openLessonSubscriptionSheet(
                                          chapterId: c.id,
                                          lesson: lesson,
                                        ),
                              ),
                            );
                          }),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

