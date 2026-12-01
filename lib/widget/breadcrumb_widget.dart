import 'package:flutter/material.dart';

import '../core/theam/theam_dart.dart';

/// Shows where you are in one of the two content trees:
///
///   Course > Exam Type > Syllabus > Lesson
///   Question Bank > Subject > Topic
///
/// The model names are easy to mix up (CourseType vs Chapter vs Subject),
/// so every nested screen states its own level rather than leaving the admin
/// to infer it from the page title.
///
/// [onTaps] (same length and order as [path]) makes a level a link back to
/// itself. The current level - the last one - is never a link.
class LmsBreadcrumb extends StatelessWidget {
  /// Root first, current level last. Empty segments are dropped, so callers
  /// can pass a nullable name straight through.
  final List<String?> path;

  /// Optional tap handler per segment of [path]; null entries stay plain text.
  final List<VoidCallback?>? onTaps;

  const LmsBreadcrumb({super.key, required this.path, this.onTaps});

  @override
  Widget build(BuildContext context) {
    final parts = <({String label, VoidCallback? onTap})>[
      for (int i = 0; i < path.length; i++)
        if (path[i] != null && path[i]!.trim().isNotEmpty)
          (
            label: path[i]!.trim(),
            onTap: onTaps != null && i < onTaps!.length ? onTaps![i] : null,
          ),
    ];

    if (parts.isEmpty) return const SizedBox.shrink();

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (int i = 0; i < parts.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.chevron_right_rounded, size: 15, color: LmsColors.textGrey),
            ),
          _segment(parts[i].label, parts[i].onTap, isLast: i == parts.length - 1),
        ],
      ],
    );
  }

  Widget _segment(String label, VoidCallback? onTap, {required bool isLast}) {
    final text = Text(
      label,
      style: TextStyle(
        fontSize: 12.5,
        // The level you're actually on is the one that matters.
        fontWeight: isLast ? FontWeight.w800 : FontWeight.w600,
        color: isLast
            ? LmsColors.textDark
            : onTap != null
                ? LmsColors.primary
                : LmsColors.textGrey,
      ),
    );
    if (isLast || onTap == null) return text;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: text,
      ),
    );
  }
}
