import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/course_get_model.dart';

/// The sidebar's "content" group: one entry per course, in the order the
/// server returns them (the order the student app lists them in), then an
/// "Add course" button.
///
/// Stateless on purpose - the dashboard owns the list and refreshes it after
/// a course is added, renamed, published or deleted.
class SidebarCourseList extends StatelessWidget {
  final List<CourseListGetModel> courses;
  final bool isLoading;
  final String? error;

  /// The open course, if a course page is showing.
  final int? selectedCourseId;

  /// The "Add course" page is showing.
  final bool addSelected;

  final ValueChanged<CourseListGetModel> onSelect;
  final VoidCallback onAdd;
  final VoidCallback onRetry;

  const SidebarCourseList({
    super.key,
    required this.courses,
    required this.isLoading,
    required this.onSelect,
    required this.onAdd,
    required this.onRetry,
    this.error,
    this.selectedCourseId,
    this.addSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isLoading && courses.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 6, 10, 10),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Text('Loading courses…',
                    style: TextStyle(fontSize: 12.5, color: LmsColors.textGrey)),
              ],
            ),
          )
        else if (error != null && courses.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 4, 6),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded,
                    size: 16, color: LmsColors.error),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Courses did not load',
                      style: TextStyle(fontSize: 12.5, color: LmsColors.error)),
                ),
                TextButton(
                  key: const Key('sidebar-courses-retry'),
                  onPressed: onRetry,
                  child: const Text('Retry', style: TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
          )
        else if (courses.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 2, 10, 8),
            child: Text('No courses yet',
                style: TextStyle(fontSize: 12.5, color: LmsColors.textGrey)),
          )
        else
          for (final course in courses)
            _CourseTile(
              key: Key('sidebar-course-${course.id}'),
              course: course,
              isSelected: course.id == selectedCourseId,
              onTap: () => onSelect(course),
            ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: OutlinedButton.icon(
            key: const Key('sidebar-add-course'),
            onPressed: onAdd,
            style: OutlinedButton.styleFrom(
              foregroundColor: LmsColors.primary,
              backgroundColor:
                  addSelected ? LmsColors.primarySoft : Colors.transparent,
              side: BorderSide(
                  color: LmsColors.primary.withValues(alpha: 0.5)),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add course',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }
}

class _CourseTile extends StatelessWidget {
  final CourseListGetModel course;
  final bool isSelected;
  final VoidCallback onTap;

  const _CourseTile({
    super.key,
    required this.course,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDraft = course.status != 'published';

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
                Icon(
                  Icons.menu_book_outlined,
                  size: 19,
                  color: isSelected ? LmsColors.primary : LmsColors.textGrey,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    course.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color:
                          isSelected ? LmsColors.primary : LmsColors.textDark,
                    ),
                  ),
                ),
                // Students never see an unpublished course; say so here so
                // the admin is not surprised by a "missing" course in the app.
                if (isDraft)
                  Tooltip(
                    message: 'Not published - hidden from students',
                    child: Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: LmsColors.textGrey.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        course.status == 'archived' ? 'Archived' : 'Draft',
                        style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: LmsColors.textGrey),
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
