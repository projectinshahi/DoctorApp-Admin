import 'package:flutter/material.dart';

import '../../core/const/responsive_const.dart';
import '../../core/theam/theam_dart.dart';
import '../../models/course_details_model.dart';
import '../../models/course_get_model.dart' show CourseListGetModel;
import '../../models/course_types_model.dart';
import '../../provider/course_details_provider.dart';
import '../../widget/breadcrumb_widget.dart';
import '../../widget/shimmer_loading.dart';
import '../QuestionBank/course_quiz_screen.dart';
import '../Test/test_list_screen.dart';
import 'content_widgets.dart';
import 'course_recall_tab.dart';
import 'course_settings_tab.dart';
import 'course_videos_tab.dart';

/// The four content tabs a student sees after picking an exam type, in the
/// student app's bottom-nav order (Home is the student's own dashboard and
/// has no admin counterpart).
enum CourseTab { qbank, tests, videos, recall }

extension CourseTabX on CourseTab {
  String get label => switch (this) {
        CourseTab.qbank => 'QBank',
        CourseTab.tests => 'Mock Tests',
        CourseTab.videos => 'Videos',
        CourseTab.recall => 'Rapid Recall',
      };

  /// The student app's icons for the same tabs (widget/app_bottom_nav.dart).
  IconData get icon => switch (this) {
        CourseTab.qbank => Icons.help_outline_rounded,
        CourseTab.tests => Icons.description_outlined,
        CourseTab.videos => Icons.play_circle_outline_rounded,
        CourseTab.recall => Icons.water_drop_outlined,
      };
}

/// One exam type of the open course, from whichever endpoint answered.
///
/// The full tree (/courses/:id) has every exam type with its chapters and
/// lessons; when it fails, the course-types endpoint still lists the
/// published ones, with no chapters.
class ExamTypeRef {
  final int id;
  final String title;
  final String? description;
  final String status;
  final String accessType;
  final List<Chapter> chapters;
  final int chapterCount;

  const ExamTypeRef({
    required this.id,
    required this.title,
    this.description,
    required this.status,
    required this.accessType,
    this.chapters = const [],
    required this.chapterCount,
  });

  bool get isPublished => status.toLowerCase() == 'published';

  factory ExamTypeRef.fromTree(CourseType type) => ExamTypeRef(
        id: type.id,
        title: type.title,
        description: type.description,
        status: type.status,
        accessType: type.accessType,
        chapters: type.chapters,
        chapterCount: type.chapters.length,
      );

  factory ExamTypeRef.fromSummary(CourseTypeSummary type) => ExamTypeRef(
        id: type.id,
        title: type.title,
        description: type.description,
        // The course-types endpoint only returns published exam types.
        status: 'published',
        accessType: type.accessType,
        chapterCount: type.chapterCount,
      );

  CourseTypeSummary toSummary() => CourseTypeSummary(
        id: id,
        title: title,
        description: description,
        accessType: accessType,
        displayOrder: 0,
        chapterCount: chapterCount,
      );
}

/// What a tab body is built from. Exposed so tests can swap the network-bound
/// tab screens for stand-ins via [CoursePage.tabBuilder].
class CourseTabContext {
  final CourseListGetModel course;
  final ExamTypeRef examType;
  final CourseTab tab;

  const CourseTabContext({
    required this.course,
    required this.examType,
    required this.tab,
  });
}

/// A course, the way a student walks into it.
///
///   Course ─▶ exam types (cards, like the app's "Your courses" picker)
///          └▶ exam type ─▶ QBank | Tests | Videos | Rapid Recall
///   Course ─▶ Settings (details, publish, exam types + syllabus, plans)
///
/// Each tab is scoped to this course + exam type and browses like the
/// student app, with the admin actions at every level. A clickable breadcrumb
/// (Course › Exam type › Tab › …) is the way back up.
class CoursePage extends StatefulWidget {
  final CourseListGetModel course;

  /// Title, status or exam types changed - the sidebar list should refresh.
  final VoidCallback onCourseChanged;

  /// The course was deleted from Settings.
  final VoidCallback onCourseDeleted;

  /// Test seam: supplies the course tree instead of the network.
  final CourseDetailsProvider? detailsProvider;

  /// Test seam: replaces the tab bodies.
  final Widget Function(CourseTabContext context)? tabBuilder;

  const CoursePage({
    super.key,
    required this.course,
    required this.onCourseChanged,
    required this.onCourseDeleted,
    this.detailsProvider,
    this.tabBuilder,
  });

  @override
  State<CoursePage> createState() => _CoursePageState();
}

class _CoursePageState extends State<CoursePage> {
  late final CourseDetailsProvider _details =
      widget.detailsProvider ?? CourseDetailsProvider();

  bool _showSettings = false;
  int? _examTypeId;
  CourseTab _tab = CourseTab.qbank;

  /// Levels a tab reported below itself (QBank › Topic …).
  List<ContentCrumb> _sub = const [];

  /// Bumped to send the open tab back to its first level.
  int _epoch = 0;

  CourseListGetModel get course => widget.course;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    if (widget.detailsProvider == null) _details.dispose();
    super.dispose();
  }

  Future<void> _reload() => _details.loadCourseDetails(course.id);

  List<ExamTypeRef> get _examTypes {
    final tree = _details.courseDetails;
    if (tree != null) return tree.courseTypes.map(ExamTypeRef.fromTree).toList();
    final summary = _details.courseTypesOnly;
    if (summary != null) {
      return summary.courseTypes.map(ExamTypeRef.fromSummary).toList();
    }
    return const [];
  }

  bool get _hasData =>
      _details.courseDetails != null || _details.courseTypesOnly != null;

  // ── Navigation ───────────────────────────────────────────────────────

  void _toCourseRoot() => setState(() {
        _showSettings = false;
        _examTypeId = null;
        _sub = const [];
      });

  void _openSettings() => setState(() {
        _showSettings = true;
        _examTypeId = null;
        _sub = const [];
      });

  void _openExamType(ExamTypeRef type, {CourseTab tab = CourseTab.qbank}) =>
      setState(() {
        _showSettings = false;
        _examTypeId = type.id;
        _tab = tab;
        _sub = const [];
        _epoch++;
      });

  void _openTab(CourseTab tab) => setState(() {
        _tab = tab;
        _sub = const [];
        _epoch++;
      });

  void _setSub(List<ContentCrumb> crumbs) {
    if (!mounted) return;
    setState(() => _sub = crumbs);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _details,
      builder: (context, _) {
        if (!_hasData) {
          if (_details.errorMessage != null) {
            return ContentNotice(
              icon: Icons.error_outline_rounded,
              color: LmsColors.error,
              text: _details.errorMessage!,
              action: TextButton(onPressed: _reload, child: const Text('Retry')),
            );
          }
          return const ShimmerListSkeleton(rowCount: 4, padding: EdgeInsets.zero);
        }

        final types = _examTypes;
        ExamTypeRef? open;
        for (final t in types) {
          if (t.id == _examTypeId) open = t;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _breadcrumb(open),
            const SizedBox(height: 14),
            if (_details.isDegraded) ...[
              ContentNotice(
                icon: Icons.warning_amber_rounded,
                color: const Color(0xFFB8860B),
                text: 'Showing published exam types only - the full course '
                    'could not be loaded (${_details.degradedReason}).',
                action:
                    TextButton(onPressed: _reload, child: const Text('Retry')),
              ),
              const SizedBox(height: 14),
            ],
            if (open == null) ...[
              _courseSections(),
              const SizedBox(height: 20),
              if (_showSettings)
                CourseSettingsTab(
                  course: course,
                  details: _details.courseDetails,
                  detailsError: _details.degradedReason,
                  onChanged: _reload,
                  onCourseChanged: widget.onCourseChanged,
                  onCourseDeleted: widget.onCourseDeleted,
                )
              else
                _examTypeCards(types),
            ] else ...[
              _tabBar(),
              const SizedBox(height: 22),
              KeyedSubtree(
                key: ValueKey('tab-${open.id}-${_tab.name}-$_epoch'),
                child: _tabBody(open),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _breadcrumb(ExamTypeRef? open) {
    final path = <String>[course.title];
    final taps = <VoidCallback?>[_toCourseRoot];

    if (_showSettings) {
      path.add('Settings');
      taps.add(null);
    } else if (open != null) {
      path
        ..add(open.title)
        ..add(_tab.label);
      taps
        ..add(() => _openExamType(open))
        ..add(() => _openTab(_tab));
      for (final crumb in _sub) {
        path.add(crumb.label);
        taps.add(crumb.onTap);
      }
    }

    return LmsBreadcrumb(path: path, onTaps: taps);
  }

  /// Course level: the exam types (what students browse) or Settings.
  Widget _courseSections() {
    Widget chip(String label, IconData icon, bool selected, VoidCallback onTap,
            Key key) =>
        ChoiceChip(
          key: key,
          avatar: Icon(icon,
              size: 16, color: selected ? Colors.white : LmsColors.textGrey),
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          selectedColor: LmsColors.primary,
          backgroundColor: LmsColors.surface,
          side: BorderSide(
              color: selected ? LmsColors.primary : LmsColors.border),
          labelStyle: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : LmsColors.textDark,
          ),
          onSelected: (_) => onTap(),
        );

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip('Exam types', Icons.school_outlined, !_showSettings,
            _toCourseRoot, const Key('course-section-exam-types')),
        chip('Settings', Icons.settings_outlined, _showSettings, _openSettings,
            const Key('course-section-settings')),
      ],
    );
  }

  Widget _examTypeCards(List<ExamTypeRef> types) {
    if (types.isEmpty) {
      return ContentNotice(
        icon: Icons.category_outlined,
        text: 'This course has no exam types yet. Students choose an exam '
            'type before they see any QBank, Tests, Videos or Rapid Recall - '
            'add one in Settings.',
        action: TextButton(
          key: const Key('open-settings-from-empty'),
          onPressed: _openSettings,
          child: const Text('Open Settings'),
        ),
      );
    }

    final isMobile = LmsResponsive.isMobile(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ContentLevelHeader(
          title: 'Exam types',
          subtitle: 'Students pick one of these on the "Your courses" screen, '
              'then see its QBank, Tests, Videos and Rapid Recall.',
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final type in types)
              SizedBox(
                width: isMobile ? double.infinity : 330,
                child: _ExamTypeCard(
                  key: Key('exam-type-${type.id}'),
                  type: type,
                  onTap: () => _openExamType(type),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _tabBar() {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: LmsColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LmsColors.border),
      ),
      child: Row(
        children: [
          for (final tab in CourseTab.values)
            Expanded(
              child: InkWell(
                key: Key('course-tab-${tab.name}'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => _openTab(tab),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: tab == _tab ? LmsColors.primarySoft : null,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Icon(tab.icon,
                          size: 19,
                          color: tab == _tab
                              ? LmsColors.primary
                              : LmsColors.textGrey),
                      const SizedBox(height: 3),
                      Text(
                        tab.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              tab == _tab ? FontWeight.w800 : FontWeight.w600,
                          color: tab == _tab
                              ? LmsColors.primary
                              : LmsColors.textDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabBody(ExamTypeRef type) {
    final builder = widget.tabBuilder;
    if (builder != null) {
      return builder(CourseTabContext(course: course, examType: type, tab: _tab));
    }

    final treeMissing = _details.courseDetails == null;
    Widget needsTree() => ContentNotice(
          icon: Icons.error_outline_rounded,
          color: LmsColors.error,
          text: 'This tab needs the full course, which could not be loaded.',
          action: TextButton(onPressed: _reload, child: const Text('Retry')),
        );

    switch (_tab) {
      case CourseTab.qbank:
        return CourseQuizScreen(
          courseId: course.id,
          courseTypeId: type.id,
          onPath: _setSub,
          onChanged: _reload,
        );
      case CourseTab.tests:
        return TestListScreen(
          courseId: course.id,
          courseTypeId: type.id,
          courseTitle: course.title,
          courseTypes: _examTypes.map((t) => t.toSummary()).toList(),
        );
      case CourseTab.videos:
        if (treeMissing) return needsTree();
        return CourseVideosTab(
          courseId: course.id,
          courseTypeId: type.id,
          chapters: type.chapters,
          onChanged: _reload,
          onPath: _setSub,
        );
      case CourseTab.recall:
        if (treeMissing) return needsTree();
        return CourseRecallTab(
          courseId: course.id,
          courseTypeId: type.id,
          chapters: type.chapters,
          onPath: _setSub,
        );
    }
  }
}

/// An exam type as the student's course picker lists it, plus what the admin
/// needs to know: whether students can see it, and how much is in it.
class _ExamTypeCard extends StatelessWidget {
  final ExamTypeRef type;
  final VoidCallback onTap;

  const _ExamTypeCard({super.key, required this.type, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final statusTag = ContentTag.forStatus(type.status);
    final isPremium = type.accessType.toLowerCase() == 'premium';

    return Material(
      color: LmsColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: LmsColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: LmsColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.assignment_outlined,
                        color: LmsColors.primary, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      type.title,
                      style: const TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (isPremium)
                    const Icon(Icons.workspace_premium_rounded,
                        size: 16, color: LmsColors.primary),
                  const Icon(Icons.chevron_right_rounded,
                      color: LmsColors.textGrey),
                ],
              ),
              if ((type.description ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(type.description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12.5, color: LmsColors.textGrey)),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ?statusTag,
                  ContentTag(
                      '${type.chapterCount} ${type.chapterCount == 1 ? 'SUBJECT' : 'SUBJECTS'}'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
