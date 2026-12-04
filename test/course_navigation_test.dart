// The admin's content area mirrors the student app: courses in the sidebar,
// a course opens on its exam types, an exam type opens on the student's tabs
// (QBank, Tests, Videos, Rapid Recall), with a breadcrumb back up.
import 'package:admin_drapp/Screen/Content/course_page.dart';
import 'package:admin_drapp/Screen/Content/course_recall_tab.dart';
import 'package:admin_drapp/Screen/Content/course_videos_tab.dart';
import 'package:admin_drapp/Screen/Content/sidebar_course_list.dart';
import 'package:admin_drapp/Screen/Dashbord/dashboard_overview.dart';
import 'package:admin_drapp/models/course_details_model.dart';
import 'package:admin_drapp/models/course_get_model.dart';
import 'package:admin_drapp/models/course_types_model.dart';
import 'package:admin_drapp/models/rapid_recall_model.dart';
import 'package:admin_drapp/provider/admin_student_provider.dart';
import 'package:admin_drapp/provider/course_details_provider.dart';
import 'package:admin_drapp/provider/course_get_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

CourseListGetModel _course(int id, String title, {String status = 'published'}) =>
    CourseListGetModel.fromJson({
      'id': id,
      'title': title,
      'description': null,
      'thumbnail': null,
      'courseTypes': const [],
      'status': status,
      'accessType': 'premium',
    });

CourseDetails _tree(List<Map<String, dynamic>> courseTypes) =>
    CourseDetails.fromJson({
      'id': 1,
      'title': 'GP Gulf',
      'status': 'published',
      'accessType': 'premium',
      'createdAt': '2026-01-01T00:00:00Z',
      'updatedAt': '2026-01-01T00:00:00Z',
      'courseTypes': courseTypes,
    });

/// Hands the page a fixed course tree instead of calling the API.
class _FakeDetails extends CourseDetailsProvider {
  _FakeDetails({this.tree, this.summary, this.reason});

  final CourseDetails? tree;
  final CourseTypesResponse? summary;
  final String? reason;
  int loads = 0;

  @override
  Future<void> loadCourseDetails(int courseId) async {
    loads++;
    notifyListeners();
  }

  @override
  CourseDetails? get courseDetails => tree;
  @override
  CourseTypesResponse? get courseTypesOnly => summary;
  @override
  bool get isLoading => false;
  @override
  String? get errorMessage => null;
  @override
  String? get degradedReason => reason;
  @override
  bool get isDegraded => reason != null && summary != null;
}

/// The sidebar's course list with fixed courses instead of the API.
class _FakeCourses extends CourseListGetProvider {
  _FakeCourses(List<CourseListGetModel> list) {
    courses = list;
  }

  @override
  Future<void> fetchCourses({
    String? status,
    String? accessType,
    String? search,
    int page = 1,
    int limit = 20,
  }) async {}
}

class _FakeStudents extends AdminStudentProvider {
  @override
  Future<void> loadStudents({int page = 1, int limit = 10}) async {}
}

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  group('SidebarCourseList', () {
    testWidgets('lists courses in server order, then Add course', (tester) async {
      CourseListGetModel? picked;
      var added = 0;
      await tester.pumpWidget(_host(SidebarCourseList(
        courses: [_course(7, 'GP Gulf'), _course(3, 'Specialist', status: 'draft')],
        isLoading: false,
        selectedCourseId: 7,
        onSelect: (c) => picked = c,
        onAdd: () => added++,
        onRetry: () {},
      )));

      final gp = tester.getTopLeft(find.text('GP Gulf'));
      final sp = tester.getTopLeft(find.text('Specialist'));
      final add = tester.getTopLeft(find.text('Add course'));
      expect(gp.dy < sp.dy, isTrue, reason: 'server order is kept');
      expect(sp.dy < add.dy, isTrue, reason: 'Add course sits at the bottom');

      // An unpublished course is labelled - students do not see it.
      expect(find.text('Draft'), findsOneWidget);

      await tester.tap(find.byKey(const Key('sidebar-course-3')));
      expect(picked?.id, 3);

      await tester.tap(find.byKey(const Key('sidebar-add-course')));
      expect(added, 1);
    });

    testWidgets('loading, error and empty states', (tester) async {
      var retried = 0;
      Widget list({bool loading = false, String? error}) => _host(SidebarCourseList(
            courses: const [],
            isLoading: loading,
            error: error,
            onSelect: (_) {},
            onAdd: () {},
            onRetry: () => retried++,
          ));

      await tester.pumpWidget(list(loading: true));
      expect(find.text('Loading courses…'), findsOneWidget);

      await tester.pumpWidget(list(error: 'boom'));
      expect(find.text('Courses did not load'), findsOneWidget);
      await tester.tap(find.byKey(const Key('sidebar-courses-retry')));
      expect(retried, 1);

      await tester.pumpWidget(list());
      expect(find.text('No courses yet'), findsOneWidget);
      // Add course is always there, even with nothing to list.
      expect(find.byKey(const Key('sidebar-add-course')), findsOneWidget);
    });
  });

  group('CoursePage', () {
    final tree = _tree([
      {'id': 11, 'title': 'DHA', 'status': 'published', 'accessType': 'premium', 'chapters': []},
      {'id': 12, 'title': 'MOH', 'status': 'draft', 'accessType': 'premium', 'chapters': []},
    ]);

    Future<_FakeDetails> pumpPage(WidgetTester tester, _FakeDetails details) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_host(CoursePage(
        course: _course(1, 'GP Gulf'),
        onCourseChanged: () {},
        onCourseDeleted: () {},
        detailsProvider: details,
        tabBuilder: (ctx) =>
            Text('BODY ${ctx.examType.title} ${ctx.tab.label}'),
      )));
      await tester.pump();
      return details;
    }

    testWidgets('course > exam type > tabs, in the student app order',
        (tester) async {
      final details = await pumpPage(tester, _FakeDetails(tree: tree));
      expect(details.loads, 1);

      // Exam types first, as cards; the draft one is flagged.
      expect(find.byKey(const Key('exam-type-11')), findsOneWidget);
      expect(find.byKey(const Key('exam-type-12')), findsOneWidget);
      expect(find.text('DRAFT · HIDDEN FROM STUDENTS'), findsOneWidget);

      await tester.tap(find.byKey(const Key('exam-type-11')));
      await tester.pump();

      // The four tabs, left to right: QBank, Mock Tests, Videos, Rapid Recall.
      final xs = [
        for (final tab in CourseTab.values)
          tester.getCenter(find.byKey(Key('course-tab-${tab.name}'))).dx,
      ];
      expect(xs, orderedEquals([...xs]..sort()));
      expect(CourseTab.values.map((t) => t.label),
          ['QBank', 'Mock Tests', 'Videos', 'Rapid Recall']);

      // Opens on QBank, scoped to the exam type.
      expect(find.text('BODY DHA QBank'), findsOneWidget);

      await tester.tap(find.byKey(const Key('course-tab-tests')));
      await tester.pump();
      expect(find.text('BODY DHA Mock Tests'), findsOneWidget);

      // Breadcrumb: Course › Exam type › Tab - and the course goes back up.
      expect(find.text('GP Gulf'), findsOneWidget);
      expect(find.text('DHA'), findsOneWidget);
      await tester.tap(find.text('GP Gulf'));
      await tester.pump();
      expect(find.byKey(const Key('exam-type-11')), findsOneWidget);
      expect(find.byKey(const Key('course-tab-tests')), findsNothing);
    });

    testWidgets('a course with no exam types points to Settings',
        (tester) async {
      await pumpPage(tester, _FakeDetails(tree: _tree(const [])));

      expect(find.textContaining('no exam types yet'), findsOneWidget);
      expect(find.byKey(const Key('open-settings-from-empty')), findsOneWidget);
      expect(find.byKey(const Key('course-section-settings')), findsOneWidget);
    });

    testWidgets('without the full tree, published exam types still open',
        (tester) async {
      final summary = CourseTypesResponse.fromJson({
        'course': {'id': 1, 'title': 'GP Gulf'},
        'courseTypes': [
          {'id': 11, 'title': 'DHA', 'accessType': 'premium', 'chapterCount': 4},
        ],
      });
      await pumpPage(
          tester, _FakeDetails(summary: summary, reason: 'Server error'));

      expect(find.textContaining('Showing published exam types only'),
          findsOneWidget);
      await tester.tap(find.byKey(const Key('exam-type-11')));
      await tester.pump();
      expect(find.text('BODY DHA QBank'), findsOneWidget);
    });
  });

  group('DashboardOverview', () {
    testWidgets('a course card opens that course\'s page', (tester) async {
      tester.view.physicalSize = const Size(1400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      CourseListGetModel? opened;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MultiProvider(
            providers: [
              ChangeNotifierProvider<CourseListGetProvider>.value(
                  value: _FakeCourses([
                _course(7, 'GP Gulf'),
                _course(3, 'Specialist', status: 'draft'),
              ])),
              ChangeNotifierProvider<AdminStudentProvider>.value(
                  value: _FakeStudents()),
            ],
            child: DashboardOverview(onOpenCourse: (c) => opened = c),
          ),
        ),
      ));
      await tester.pump();

      expect(find.text('Courses (2)'), findsOneWidget);
      // Same status chips as the course's Settings tab.
      expect(find.text('PUBLISHED'), findsOneWidget);
      expect(find.text('DRAFT'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dashboard-course-3')));
      expect(opened?.id, 3);
    });
  });

  group('tab helpers', () {
    test('Videos lists every lesson but the MCQs', () {
      final chapter = Chapter.fromJson({
        'id': 1,
        'title': 'Cardiology',
        'lessons': [
          {'id': 1, 'title': 'ECG', 'type': 'video'},
          {'id': 2, 'title': 'ECG MCQs', 'type': 'quiz'},
          {'id': 3, 'title': 'Notes', 'type': 'text'},
        ],
      });
      expect(CourseVideosTab.videoLessonsOf(chapter).map((l) => l.id), [1, 3]);
    });

    RapidRecall deck(int id,
            {int? type, int? chapter, int? lesson, String? lessonTitle}) =>
        RapidRecall(
          id: id,
          title: 'Deck $id',
          courseId: 1,
          courseTypeId: type,
          chapterId: chapter,
          lessonId: lesson,
          lesson: lesson == null
              ? null
              : RecallScopeRef(id: lesson, label: lessonTitle ?? 'L$lesson'),
        );

    test('Rapid Recall shows the exam type\'s decks plus course-wide ones', () {
      final visible = CourseRecallTab.visibleDecks(
        [
          deck(1, type: 11, chapter: 100),
          deck(2, type: null, chapter: null), // course-wide, "General"
          deck(3, type: 12, chapter: 200), // another exam type
          deck(4, type: null, chapter: 200), // under another type's chapter
        ],
        courseTypeId: 11,
        chapterIds: {100},
      );
      expect(visible.map((d) => d.id), [1, 2]);
    });

    test('a topic lists its lessons, then its own decks last', () {
      final groups = CourseRecallTab.lessonGroups(
        [
          deck(1, chapter: 100),
          deck(2, chapter: 100, lesson: 5, lessonTitle: 'Arrhythmias'),
          deck(3, chapter: 100, lesson: 5, lessonTitle: 'Arrhythmias'),
          deck(4, chapter: 999, lesson: 6),
        ],
        100,
        'Cardiology',
      );
      expect(groups.map((g) => g.title), ['Arrhythmias', 'All Cardiology']);
      expect(groups.map((g) => g.deckCount), [2, 1]);
      expect(groups.last.lessonId, isNull);
    });
  });
}
