import 'package:admin_drapp/Screen/Dashbord/student_list_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/const/responsive_const.dart';
import '../../core/theam/theam_dart.dart';
import '../../models/course_get_model.dart';
import '../../provider/admin_student_provider.dart';
import '../../provider/course_get_provider.dart';
import '../../provider/course_provider.dart';
import '../Content/course_page.dart';
import '../Content/content_widgets.dart';
import '../Content/sidebar_course_list.dart';
import '../../widget/shimmer_loading.dart';
import 'add_course_screen.dart';
import 'dashboard_overview.dart';
import 'comment_moderation_screen.dart';
import 'plans_screen.dart';
import '../Login/Login_screen.dart';
import '../../core/const/local_storegae.dart';
import '../../services/admin_account_service.dart';
import '../../services/admin_comment_service.dart';
import 'admin_settings_screen.dart';

// ── Simple data models ──────────────────────────────────────────────

/// A sidebar entry. [badgeOf] returns the red-dot count for this item, read
/// from the dashboard's state so a nav item can carry live news.
class NavItem {
  final IconData icon;
  final String label;
  const NavItem(this.icon, this.label);
}

class NavSection {
  final String title;
  final List<NavItem> items;
  const NavSection(this.title, this.items);
}

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

/// [_selected] for the "Add course" page. A course page is [_coursePrefix]
/// plus the course id, so no course title can collide with a section name.
const String _addCourse = "Add course";
const String _coursePrefix = "course:";

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  String _selected = "Dashboard";

  /// The "content" group has no fixed items: it lists the courses themselves
  /// (see [SidebarCourseList]), the way the student app starts from a course.
  static const List<NavSection> _sections = [
    NavSection("overview", [NavItem(Icons.grid_view_rounded, "Dashboard")]),
    NavSection("content", []),
    NavSection("people", [
      NavItem(Icons.people_outline_rounded, "Students"),
      NavItem(Icons.chat_bubble_outline_rounded, "Comments"),
    ]),
    NavSection("business", [
      NavItem(Icons.sell_outlined, "Plans"),
    ]),
  ];

  /// The sidebar's course list. Its own instance, so the screens that reload
  /// the global course list with filters never reshuffle the sidebar.
  final CourseListGetProvider _courses = CourseListGetProvider();

  Future<void> _refreshCourses() => _courses.fetchCourses(limit: 100);

  void _onCoursesChanged() {
    if (mounted) setState(() {});
  }

  int? get _selectedCourseId => _selected.startsWith(_coursePrefix)
      ? int.tryParse(_selected.substring(_coursePrefix.length))
      : null;

  CourseListGetModel? get _selectedCourse {
    final id = _selectedCourseId;
    if (id == null) return null;
    for (final c in _courses.courses) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// What the top bar says: the course title on a course page.
  String get _title => _selectedCourseId != null
      ? (_selectedCourse?.title ?? 'Course')
      : _selected;

  /// New or reported comments the moderator has not seen. Drives the red dot.
  int _reportedComments = 0;
  Timer? _badgeTimer;

  Future<void> _refreshBadge() async {
    final count = await AdminCommentService().unseenCount();
    if (!mounted || count == null) return;
    if (count != _reportedComments) {
      setState(() => _reportedComments = count);
    }
  }

  @override
  void dispose() {
    _badgeTimer?.cancel();
    _courses.removeListener(_onCoursesChanged);
    _courses.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // The sidebar and the top bar title read the course list.
    _courses.addListener(_onCoursesChanged);
    _refreshCourses();
    _refreshBadge();
    // Slow on purpose: a moderation queue is not a chat, and a tighter poll
    // would cost a request a minute for a number that rarely moves.
    _badgeTimer =
        Timer.periodic(const Duration(minutes: 2), (_) => _refreshBadge());
    // Checked at boot so a dead session sends the admin to login before they
    // lose work in a half-filled form. Only 401/403 end the session - a
    // network failure must not.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final result = await AdminAccountService().getMe();
      if (mounted && result.mustReauthenticate) {
        _endSession(reason: result.errorMessage);
      }
    });
  }

  /// Clears the stored token and returns to login.
  void _endSession({String? reason}) async {
    await AdminLocalStorage.clearAdminData();
    if (!mounted) return;

    if (reason != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(reason), backgroundColor: LmsColors.error),
      );
    }
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
      (route) => false,
    );
  }

  Future<void> _onAccountAction(String action) async {
    if (action == 'settings') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              elevation: 0,
              foregroundColor: LmsColors.textDark,
              title: const Text('Settings',
                  style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: AdminSettingsScreen(onSessionEnded: _endSession),
            ),
          ),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Log out?'),
        content: const Text(
          'You will need your email and password to sign back in.',
          style: TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: LmsColors.error),
            child: const Text('Log out'),
          ),
        ],
      ),
    );

    if (confirmed == true) _endSession();
  }

  void _selectNav(String label) {
    // Leaving Comments usually means something was just acted on.
    if (_selected == "Comments" && label != "Comments") _refreshBadge();
    setState(() => _selected = label);
    if (LmsResponsive.isMobile(context) && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = LmsResponsive.isMobile(context);

    return Scaffold(
      backgroundColor: LmsColors.bg,
      appBar: isMobile
          ? AppBar(
              backgroundColor: LmsColors.surface,
              elevation: 0,
              foregroundColor: LmsColors.textDark,
              title: Text(
                _title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: LmsColors.textDark,
                ),
              ),
            )
          : null,
      drawer: isMobile
          ? Drawer(
              child: _Sidebar(
                selected: _selected,
                sections: _sections,
                onSelect: _selectNav,
                courseList: _courseList(),
                badges: {"Comments": _reportedComments},
              ),
            )
          : null,
      body: Row(
        children: [
          if (!isMobile)
            _Sidebar(
              selected: _selected,
              sections: _sections,
              onSelect: _selectNav,
              courseList: _courseList(),
              badges: {"Comments": _reportedComments},
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Full-width header: title stays pinned to the left
                // edge next to the sidebar, independent of the content's
                // max-width centering below. This is what fixes the
                // "title looks centered on wide screens" issue.
                if (!isMobile)
                  Container(
                    width: double.infinity,
                    color: LmsColors.bg,
                    padding: EdgeInsets.symmetric(
                      horizontal: LmsResponsive.value(
                        context,
                        mobile: 16,
                        tablet: 24,
                        desktop: 32,
                      ),
                      vertical: 20,
                    ),
                    child: _TopBar(
                      title: _title,
                      onAccountAction: _onAccountAction,
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        LmsResponsive.value(
                          context,
                          mobile: 16,
                          tablet: 24,
                          desktop: 32,
                        ),
                        isMobile ? 20 : 0,
                        LmsResponsive.value(
                          context,
                          mobile: 16,
                          tablet: 24,
                          desktop: 32,
                        ),
                        40,
                      ),
                      child: LmsResponsiveCenter(
                        maxWidth: 1100,
                        child: _buildMainContent(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent() {
    if (_selected == _addCourse) {
      return CourseListAddForm(onCreated: _onCourseCreated);
    }

    final courseId = _selectedCourseId;
    if (courseId != null) {
      final course = _selectedCourse;
      if (course == null) {
        if (_courses.isLoadingCourses) {
          return const ShimmerListSkeleton(rowCount: 4, padding: EdgeInsets.zero);
        }
        return ContentNotice(
          icon: Icons.menu_book_outlined,
          text: 'This course is no longer available.',
          action: TextButton(
            onPressed: () => _selectNav("Dashboard"),
            child: const Text('Back to dashboard'),
          ),
        );
      }
      return CoursePage(
        key: ValueKey('course-$courseId'),
        course: course,
        onCourseChanged: _refreshCourses,
        onCourseDeleted: _onCourseDeleted,
      );
    }

    switch (_selected) {
      case "Plans":
        return ChangeNotifierProvider(
          create: (_) => CourseListGetProvider(),
          child: const PlansScreen(),
        );
      case "Comments":
        return const CommentModerationScreen();
      case "Students":
        return ChangeNotifierProvider(
          create: (_) => AdminStudentProvider(),
          child: const AdminStudentListScreen(),
        );
      case "Dashboard":
      default:
        return MultiProvider(
          providers: [
            // The sidebar's own list, so the dashboard cards and the sidebar
            // always show the same courses, and a reload here updates both.
            ChangeNotifierProvider<CourseListGetProvider>.value(
                value: _courses),
            ChangeNotifierProvider(create: (_) => AdminStudentProvider()),
          ],
          child: DashboardOverview(onOpenCourse: _openCourse),
        );
    }
  }

  /// The sidebar's "content" group.
  Widget _courseList() => SidebarCourseList(
        courses: _courses.courses,
        isLoading: _courses.isLoadingCourses,
        error: _courses.coursesErrorMessage,
        selectedCourseId: _selectedCourseId,
        addSelected: _selected == _addCourse,
        onSelect: (course) => _selectNav('$_coursePrefix${course.id}'),
        onAdd: () => _selectNav(_addCourse),
        onRetry: _refreshCourses,
      );

  /// Opens a course's page - the same one its sidebar entry opens. Unlike
  /// [_selectNav] it never pops: it is called from the page, not the drawer.
  void _openCourse(CourseListGetModel course) {
    setState(() => _selected = '$_coursePrefix${course.id}');
  }

  /// Reuses the old course list's create form; the new course opens straight
  /// away, as the next thing the admin does is give it exam types.
  Future<void> _onCourseCreated() async {
    final createdId = context.read<CourseProvider>().createdCourse?.id;
    await _refreshCourses();
    if (!mounted) return;
    setState(() {
      _selected = createdId != null ? '$_coursePrefix$createdId' : "Dashboard";
    });
  }

  Future<void> _onCourseDeleted() async {
    setState(() => _selected = "Dashboard");
    await _refreshCourses();
  }
}

// ── Sidebar ─────────────────────────────────────────────────────────
class _Sidebar extends StatelessWidget {
  final String selected;
  final List<NavSection> sections;
  final ValueChanged<String> onSelect;

  /// Drawn in place of the "content" section's items: the course list.
  final Widget courseList;

  /// Red-dot counts by nav label. Absent or zero means no dot.
  final Map<String, int> badges;

  const _Sidebar({
    required this.selected,
    required this.sections,
    required this.onSelect,
    required this.courseList,
    this.badges = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 250,
      color: LmsColors.surface,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: LmsColors.primary,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(
                      Icons.school_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      "Dr. SKM's Academy",
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: LmsColors.textDark,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              for (final section in sections) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 0, 8),
                  child: Text(
                    section.title,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: LmsColors.textGrey,
                    ),
                  ),
                ),
                if (section.title == "content") courseList,
                for (final item in section.items)
                  _NavTile(
                    item: item,
                    isSelected: item.label == selected,
                    badge: badges[item.label] ?? 0,
                    onTap: () => onSelect(item.label),
                  ),
                const SizedBox(height: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final NavItem item;
  final bool isSelected;
  final VoidCallback onTap;

  /// Zero draws nothing - an empty queue should look empty, not like a zero
  /// someone still has to read.
  final int badge;

  const _NavTile({
    required this.item,
    required this.isSelected,
    required this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected ? LmsColors.primarySoft : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                // The dot sits on the icon, the way an unread badge does -
                // it is news about the section, not part of its name.
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      item.icon,
                      size: 19,
                      color:
                          isSelected ? LmsColors.primary : LmsColors.textGrey,
                    ),
                    if (badge > 0)
                      Positioned(
                        right: -7,
                        top: -6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          constraints: const BoxConstraints(minWidth: 16),
                          decoration: BoxDecoration(
                            color: LmsColors.error,
                            borderRadius: BorderRadius.circular(9),
                            border:
                                Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Text(
                            badge > 99 ? '99+' : '$badge',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Text(
                  item.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? LmsColors.primary : LmsColors.textDark,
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

// ── Top bar: title left, avatar right — pinned full-width above the
// centered content, so it never visually drifts to the middle. ──────
class _TopBar extends StatelessWidget {
  final ValueChanged<String> onAccountAction;
  final String title;
  const _TopBar({required this.title, required this.onAccountAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: LmsResponsive.value<double>(
                context,
                mobile: 24,
                tablet: 28,
                desktop: 32,
              ),
              fontWeight: FontWeight.w800,
              color: LmsColors.textDark,
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Settings and Log out live on the avatar rather than in the nav.
        // Neither is a section of the app to browse - they are things you do
        // to your own account, which is what this control already represents.
        PopupMenuButton<String>(
          tooltip: 'Account',
          offset: const Offset(0, 48),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          onSelected: onAccountAction,
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'settings',
              child: Row(
                children: [
                  Icon(Icons.settings_outlined,
                      size: 17, color: LmsColors.textGrey),
                  SizedBox(width: 10),
                  Text('Account settings', style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: 'logout',
              child: Row(
                children: [
                  Icon(Icons.logout_rounded, size: 17, color: LmsColors.error),
                  SizedBox(width: 10),
                  Text('Log out',
                      style:
                          TextStyle(fontSize: 13, color: LmsColors.error)),
                ],
              ),
            ),
          ],
          child: const CircleAvatar(
            radius: 20,
            backgroundColor: LmsColors.border,
            child: Text(
              "AD",
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: LmsColors.textDark,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Stat cards row (unchanged) ────────────────────────────────────
