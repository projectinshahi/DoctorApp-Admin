import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';

/// One level of the course page breadcrumb (Course › Exam type › Tab › …).
///
/// A tab that goes deeper than its first level (QBank › Topic, Videos ›
/// Subject) reports its own crumbs up through [ContentPathChanged]; the course
/// page puts them after its own and draws a single trail.
class ContentCrumb {
  final String label;

  /// Goes back to this level. Null for the level you are on.
  final VoidCallback? onTap;

  const ContentCrumb(this.label, [this.onTap]);
}

typedef ContentPathChanged = void Function(List<ContentCrumb> crumbs);

/// The row the course page lists things with - a topic, a subject, a lesson -
/// modelled on the student app's QbankRowTile (icon, title, subtitle,
/// chevron) with an optional admin menu on the right.
class ContentRowTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  /// Status chips (Draft, Hidden …) shown under the title.
  final List<Widget> tags;

  /// Admin actions, usually a PopupMenuButton.
  final Widget? trailing;

  /// Greys the row out - e.g. a topic students cannot see yet.
  final bool muted;

  const ContentRowTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.tags = const [],
    this.trailing,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: LmsColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LmsColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: muted ? LmsColors.bg : LmsColors.primarySoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon,
                      size: 20,
                      color: muted ? LmsColors.textGrey : LmsColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: muted ? LmsColors.textGrey : LmsColors.textDark,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                              fontSize: 12, color: LmsColors.textGrey),
                        ),
                      ],
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, runSpacing: 6, children: tags),
                      ],
                    ],
                  ),
                ),
                ?trailing,
                if (onTap != null)
                  const Padding(
                    padding: EdgeInsets.only(left: 2, right: 6),
                    child: Icon(Icons.chevron_right_rounded,
                        color: LmsColors.textGrey),
                  )
                else
                  const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small coloured label: "DRAFT", "HIDDEN FROM STUDENTS", "PUBLISHED".
class ContentTag extends StatelessWidget {
  final String label;
  final Color color;

  const ContentTag(this.label, {super.key, this.color = LmsColors.textGrey});

  /// The tag for a draft / published / archived status, or null when the
  /// status is the normal one (published) and needs no label.
  static ContentTag? forStatus(String status) {
    switch (status.toLowerCase()) {
      case 'published':
      case 'active':
        return null;
      case 'archived':
        return const ContentTag('ARCHIVED');
      default:
        return const ContentTag('DRAFT · HIDDEN FROM STUDENTS',
            color: Color(0xFFB8860B));
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 9.5, fontWeight: FontWeight.w800, color: color)),
      );
}

/// Empty / error state used across the course page.
class ContentNotice extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final Widget? action;

  const ContentNotice({
    super.key,
    required this.icon,
    required this.text,
    this.color = LmsColors.primary,
    this.action,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text,
                  style: TextStyle(fontSize: 12.5, height: 1.35, color: color)),
            ),
            ?action,
          ],
        ),
      );
}

/// Heading of one level inside a tab: title, a line of explanation, and the
/// level's main action ("Add MCQ subject", "New deck") on the right.
class ContentLevelHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? action;

  const ContentLevelHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!,
                      style: const TextStyle(
                          fontSize: 12.5, color: LmsColors.textGrey)),
                ],
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 12), action!],
        ],
      );
}

/// The filled "add" button used at each level.
class ContentAddButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;

  const ContentAddButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.add_rounded,
  });

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: LmsColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        ),
        icon: Icon(icon, size: 17),
        label: Text(label,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
      );
}
