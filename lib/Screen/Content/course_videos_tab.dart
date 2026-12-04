import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/course_details_model.dart';
import '../../services/lesson_services.dart';
import '../Dashbord/LessonDetailScreen.dart';
import '../Dashbord/course_details/course_content_actions.dart';
import 'content_widgets.dart';

/// Course › Exam type › Videos.
///
/// Mirrors the student app's Videos screen: the exam type's subjects
/// (chapters) as chips across the top, the chosen subject's video lessons as
/// cards underneath, and a lesson opens its detail page (LessonDetailScreen,
/// where the video is played, replaced or removed).
///
/// The data is the course tree the course page already holds - nothing is
/// fetched here. Every change goes through [CourseContentActions] and then
/// [onChanged], which reloads that tree.
class CourseVideosTab extends StatefulWidget {
  final int courseId;
  final int courseTypeId;

  /// The exam type's chapters, lessons nested, from the course tree.
  final List<Chapter> chapters;

  /// Reloads the course tree after a change.
  final Future<void> Function() onChanged;

  /// Reports the levels below "Videos" for the breadcrumb.
  final ContentPathChanged? onPath;

  const CourseVideosTab({
    super.key,
    required this.courseId,
    required this.courseTypeId,
    required this.chapters,
    required this.onChanged,
    this.onPath,
  });

  /// What the Videos list shows of a chapter: every lesson but the MCQs, which
  /// students find under QBank instead.
  static List<Lesson> videoLessonsOf(Chapter chapter) =>
      chapter.lessons.where((l) => l.type != 'quiz').toList();

  @override
  State<CourseVideosTab> createState() => _CourseVideosTabState();
}

class _CourseVideosTabState extends State<CourseVideosTab>
    with CourseContentActions<CourseVideosTab> {
  final _lessonService = LessonService();

  /// The chosen subject. Null = the first one, as in the student app.
  int? _chapterId;
  bool _isReordering = false;

  @override
  void didUpdateWidget(CourseVideosTab old) {
    super.didUpdateWidget(old);
    // The chosen subject was deleted: fall back to the first one, and take
    // its name out of the breadcrumb once this frame is built.
    final id = _chapterId;
    if (id != null && !widget.chapters.any((c) => c.id == id)) {
      _chapterId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onPath?.call(const []);
      });
    }
  }

  @override
  int get contentCourseId => widget.courseId;

  @override
  Future<void> refreshContent() => widget.onChanged();

  Chapter? get _current {
    final chapters = widget.chapters;
    if (chapters.isEmpty) return null;
    for (final c in chapters) {
      if (c.id == _chapterId) return c;
    }
    return chapters.first;
  }

  void _pick(Chapter chapter) {
    setState(() => _chapterId = chapter.id);
    widget.onPath?.call([ContentCrumb(chapter.title)]);
  }

  Future<void> _openLesson(Lesson lesson) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LessonDetailScreen(lessonId: lesson.id)),
    );
    // The detail page edits, uploads and deletes on its own.
    if (mounted) await widget.onChanged();
  }

  /// Moves [lesson] one place among the video lessons.
  ///
  /// The reorder endpoint needs every lesson in the chapter (MCQs included) or
  /// it renumbers the ones left out, so the swap is made in the full order.
  Future<void> _move(Chapter chapter, Lesson lesson, int delta) async {
    final visible = CourseVideosTab.videoLessonsOf(chapter);
    final from = visible.indexWhere((l) => l.id == lesson.id);
    final to = from + delta;
    if (from < 0 || to < 0 || to >= visible.length) return;

    final ids = chapter.lessons.map((l) => l.id).toList();
    final a = ids.indexOf(lesson.id);
    final b = ids.indexOf(visible[to].id);
    ids[a] = visible[to].id;
    ids[b] = lesson.id;

    setState(() => _isReordering = true);
    final result =
        await _lessonService.reorderLessons(chapterId: chapter.id, lessonIds: ids);
    if (!mounted) return;
    setState(() => _isReordering = false);
    if (!result.isSuccess) {
      showContentSnack(result.errorMessage ?? 'Could not save the new order');
      return;
    }
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final chapters = widget.chapters;
    final chapter = _current;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ContentLevelHeader(
          title: 'Videos',
          subtitle: 'Learn anytime, at your own pace - what students see in '
              'their Videos tab, one subject at a time.',
          action: ContentAddButton(
            label: 'Add subject',
            onPressed: () => openAddChapterSheet(noun: 'subject',
              courseTypeId: widget.courseTypeId,
              displayOrder: chapters.length,
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (chapter == null)
          ContentNotice(
            icon: Icons.video_library_outlined,
            text: 'No subjects yet. Add a subject, then add video '
                'lessons to it.',
            action: TextButton(
              onPressed: () => openAddChapterSheet(noun: 'subject',
                  courseTypeId: widget.courseTypeId, displayOrder: 0),
              child: const Text('Add subject'),
            ),
          )
        else ...[
          const Text('Subjects',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: LmsColors.textDark)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in chapters)
                _SubjectChip(
                  title: c.title,
                  count: CourseVideosTab.videoLessonsOf(c).length,
                  selected: c.id == chapter.id,
                  onTap: () => _pick(c),
                ),
            ],
          ),
          const SizedBox(height: 20),
          _subjectPanel(chapter),
        ],
      ],
    );
  }

  Widget _subjectPanel(Chapter chapter) {
    final lessons = CourseVideosTab.videoLessonsOf(chapter);
    final count = lessons.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${chapter.title} · $count ${count == 1 ? 'Video' : 'Videos'}',
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            if (_isReordering)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            OutlinedButton.icon(
              onPressed: () => openAddLessonSheet(noun: 'video',
                chapterId: chapter.id,
                displayOrder: chapter.lessons.length,
                initialType: LessonType.video,
                chapterTitle: chapter.title,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: LmsColors.primary,
                side: const BorderSide(color: LmsColors.primary),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9)),
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add video',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            PopupMenuButton<String>(
              tooltip: 'Subject actions',
              icon: const Icon(Icons.more_vert_rounded,
                  size: 20, color: LmsColors.textGrey),
              onSelected: (value) {
                if (value == 'edit') {
                  openEditChapterSheet(noun: 'subject',
                    courseTypeId: widget.courseTypeId,
                    chapterId: chapter.id,
                    title: chapter.title,
                  );
                } else if (value == 'delete') {
                  confirmDeleteChapter(noun: 'subject',
                    courseTypeId: widget.courseTypeId,
                    chapterId: chapter.id,
                    title: chapter.title,
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Rename subject')),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete subject',
                      style: TextStyle(color: LmsColors.error)),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (lessons.isEmpty)
          const ContentNotice(
            icon: Icons.videocam_off_outlined,
            text: 'No videos in this subject yet. Use "Add video" to add one.',
          )
        else
          for (var i = 0; i < lessons.length; i++)
            _lessonRow(chapter, lessons[i], index: i, total: lessons.length),
      ],
    );
  }

  Widget _lessonRow(Chapter chapter, Lesson lesson,
      {required int index, required int total}) {
    final hasVideo = lesson.videoUrl != null && lesson.videoUrl!.trim().isNotEmpty;
    final isPremium = lesson.accessType.toLowerCase() == 'premium';
    final statusTag = ContentTag.forStatus(lesson.status);

    return ContentRowTile(
      icon: hasVideo ? Icons.play_circle_outline_rounded : Icons.description_outlined,
      title: lesson.title,
      subtitle: [
        if (lesson.isFreePreview) 'Free preview' else if (isPremium) 'Premium' else 'Free',
        if (!hasVideo && lesson.videoKnown) 'no video uploaded',
      ].join(' · '),
      muted: !hasVideo && lesson.videoKnown,
      tags: [
        ?statusTag,
        if (!hasVideo && lesson.videoKnown)
          const ContentTag('NOT IN STUDENT VIDEOS', color: Color(0xFFB8860B)),
      ],
      onTap: () => _openLesson(lesson),
      trailing: PopupMenuButton<String>(
        tooltip: 'Lesson actions',
        icon: const Icon(Icons.more_vert_rounded,
            size: 20, color: LmsColors.textGrey),
        onSelected: (value) {
          switch (value) {
            case 'open':
              _openLesson(lesson);
            case 'edit':
              openEditLessonSheet(
                chapterId: chapter.id,
                lessonId: lesson.id,
                chapterTitle: chapter.title,
              );
            case 'access':
              openLessonSubscriptionSheet(chapterId: chapter.id, lesson: lesson);
            case 'up':
              _move(chapter, lesson, -1);
            case 'down':
              _move(chapter, lesson, 1);
            case 'delete':
              confirmDeleteLesson(
                chapterId: chapter.id,
                lessonId: lesson.id,
                title: lesson.title,
              );
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'open', child: Text('Open lesson')),
          const PopupMenuItem(
              value: 'edit', child: Text('Edit / upload video')),
          const PopupMenuItem(
              value: 'access', child: Text('Access & plans')),
          if (index > 0 && !_isReordering)
            const PopupMenuItem(value: 'up', child: Text('Move up')),
          if (index < total - 1 && !_isReordering)
            const PopupMenuItem(value: 'down', child: Text('Move down')),
          const PopupMenuItem(
            value: 'delete',
            child: Text('Delete lesson',
                style: TextStyle(color: LmsColors.error)),
          ),
        ],
      ),
    );
  }
}

class _SubjectChip extends StatelessWidget {
  final String title;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _SubjectChip({
    required this.title,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? LmsColors.primary : LmsColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: selected ? LmsColors.primary : LmsColors.border),
          ),
          child: Text('$title · $count',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : LmsColors.textDark,
              )),
        ),
      );
}
