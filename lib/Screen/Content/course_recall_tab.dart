import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/course_details_model.dart';
import '../../models/rapid_recall_model.dart';
import '../../services/rapid_recall_service.dart';
import '../../widget/shimmer_loading.dart';
import '../RapidRecall/rapid_recall_editor_screen.dart';
import '../RapidRecall/rapid_recall_list_screen.dart';
import '../RapidRecall/recall_scope_picker.dart';
import 'content_widgets.dart';

/// One row of the Topics level: a lesson inside a topic, or the topic's own
/// decks (filed under the chapter with no lesson).
class RecallLessonGroup {
  /// Null = the chapter-wide decks.
  final int? lessonId;
  final String title;
  final int deckCount;

  const RecallLessonGroup({
    required this.lessonId,
    required this.title,
    required this.deckCount,
  });
}

/// Course › Exam type › Rapid Recall.
///
/// The student app's Recall tab, level for level: Topics (the chapters decks
/// are filed under, as chips; decks with no chapter go to "General", last) ›
/// the lessons of one topic › that lesson's decks › the cards (the deck
/// editor). The decks level is the existing RapidRecallListScreen, locked to
/// the scope, so New deck / publish / delete work exactly as before.
///
/// Like the student endpoint, an exam type shows its own decks plus the
/// course-wide ones (no exam type).
class CourseRecallTab extends StatefulWidget {
  final int courseId;
  final int courseTypeId;

  /// The exam type's chapters, in syllabus order, from the course tree.
  final List<Chapter> chapters;

  final ContentPathChanged? onPath;

  const CourseRecallTab({
    super.key,
    required this.courseId,
    required this.courseTypeId,
    required this.chapters,
    this.onPath,
  });

  /// Decks a student on [courseTypeId] would be offered: that exam type's
  /// and the course-wide ones, and only under this exam type's chapters.
  static List<RapidRecall> visibleDecks(
    List<RapidRecall> all, {
    required int courseTypeId,
    required Set<int> chapterIds,
  }) =>
      all
          .where((d) => d.courseTypeId == null || d.courseTypeId == courseTypeId)
          .where((d) => d.chapterId == null || chapterIds.contains(d.chapterId))
          .toList();

  /// The lessons of one topic that hold decks, then the topic's own decks
  /// (labelled "All" + the topic) last - the order the student app uses.
  static List<RecallLessonGroup> lessonGroups(
      List<RapidRecall> decks, int? chapterId, String topicTitle) {
    final inTopic = decks.where((d) => d.chapterId == chapterId).toList();
    final byLesson = <int, RecallLessonGroup>{};
    var chapterWide = 0;
    for (final d in inTopic) {
      final id = d.lessonId;
      if (id == null) {
        chapterWide++;
        continue;
      }
      final prev = byLesson[id];
      byLesson[id] = RecallLessonGroup(
        lessonId: id,
        title: d.lesson?.label ?? prev?.title ?? 'Lesson #$id',
        deckCount: (prev?.deckCount ?? 0) + 1,
      );
    }
    return [
      ...byLesson.values,
      if (chapterWide > 0)
        RecallLessonGroup(
          lessonId: null,
          title: chapterId == null ? 'General' : 'All $topicTitle',
          deckCount: chapterWide,
        ),
    ];
  }

  @override
  State<CourseRecallTab> createState() => _CourseRecallTabState();
}

/// Marks the "General" topic, whose chapter id is genuinely null.
const int _generalTopic = -1;

class _CourseRecallTabState extends State<CourseRecallTab> {
  final _service = RapidRecallService();

  List<RapidRecall> _decks = const [];
  bool _isLoading = true;
  String? _error;

  /// The chosen topic (chapter id, or [_generalTopic]). Null = the first.
  int? _topic;

  /// The open lesson group, when the decks level is showing.
  RecallLessonGroup? _group;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final result = await _service.list(courseId: widget.courseId);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _error = result.isSuccess ? null : result.errorMessage;
      _decks = CourseRecallTab.visibleDecks(
        result.recalls,
        courseTypeId: widget.courseTypeId,
        chapterIds: {for (final c in widget.chapters) c.id},
      );
    });
  }

  /// Every chapter of the exam type is a topic chip (an empty one shows 0 and
  /// is hidden from students); "General" is added only when it has decks.
  List<({int key, String title, int count})> get _topics {
    int countIn(int? chapterId) =>
        _decks.where((d) => d.chapterId == chapterId).length;
    return [
      for (final c in widget.chapters)
        (key: c.id, title: c.title, count: countIn(c.id)),
      if (countIn(null) > 0)
        (key: _generalTopic, title: 'General', count: countIn(null)),
    ];
  }

  ({int key, String title, int count})? get _currentTopic {
    final topics = _topics;
    if (topics.isEmpty) return null;
    for (final t in topics) {
      if (t.key == _topic) return t;
    }
    return topics.first;
  }

  int? _chapterIdOf(int topicKey) =>
      topicKey == _generalTopic ? null : topicKey;

  void _pickTopic(int key) {
    setState(() {
      _topic = key;
      _group = null;
    });
    final t = _currentTopic;
    widget.onPath?.call([if (t != null) ContentCrumb(t.title)]);
  }

  void _openGroup(({int key, String title, int count}) topic,
      RecallLessonGroup group) {
    setState(() {
      _topic = topic.key;
      _group = group;
    });
    widget.onPath?.call([
      ContentCrumb(topic.title, () => _closeGroup(topic)),
      ContentCrumb(group.title),
    ]);
  }

  void _closeGroup(({int key, String title, int count}) topic) {
    setState(() => _group = null);
    widget.onPath?.call([ContentCrumb(topic.title)]);
    _load();
  }

  Future<void> _newDeck(int topicKey) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RapidRecallEditorScreen(
          initialScope: RecallScope(
            courseId: widget.courseId,
            courseTypeId: widget.courseTypeId,
            chapterId: _chapterIdOf(topicKey),
          ),
          // This page already chose them; subject and lesson stay open.
          lockCourse: true,
          lockExamType: true,
        ),
      ),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final topic = _currentTopic;
    final group = _group;

    if (topic != null && group != null) {
      final chapterId = _chapterIdOf(topic.key);
      return RapidRecallListScreen(
        key: ValueKey('recall-${topic.key}-${group.lessonId}'),
        title: group.title,
        scope: RecallScope(
          courseId: widget.courseId,
          courseTypeId: widget.courseTypeId,
          chapterId: chapterId,
          lessonId: group.lessonId,
        ),
        where: (d) =>
            (d.courseTypeId == null || d.courseTypeId == widget.courseTypeId) &&
            d.chapterId == chapterId &&
            d.lessonId == group.lessonId,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ContentLevelHeader(
          title: 'Rapid Recall',
          subtitle: 'Revision decks students flip through, by topic. Drafts '
              'are hidden until published.',
          action: topic == null
              ? null
              : ContentAddButton(
                  label: 'New deck', onPressed: () => _newDeck(topic.key)),
        ),
        const SizedBox(height: 16),
        if (_isLoading && _decks.isEmpty)
          const ShimmerListSkeleton(rowCount: 4, padding: EdgeInsets.zero)
        else if (_error != null)
          ContentNotice(
            icon: Icons.error_outline_rounded,
            color: LmsColors.error,
            text: _error!,
            action: TextButton(onPressed: _load, child: const Text('Retry')),
          )
        else if (topic == null)
          const ContentNotice(
            icon: Icons.style_outlined,
            text: 'No topics on this exam type yet. Add a subject under '
                'Videos or Settings, then file decks under it.',
          )
        else ...[
          const Text('Topics',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: LmsColors.textDark)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _topics)
                ChoiceChip(
                  label: Text('${t.title} · ${t.count}'),
                  selected: t.key == topic.key,
                  showCheckmark: false,
                  selectedColor: LmsColors.primary,
                  backgroundColor: LmsColors.surface,
                  side: BorderSide(
                      color: t.key == topic.key
                          ? LmsColors.primary
                          : LmsColors.border),
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: t.key == topic.key
                        ? Colors.white
                        : LmsColors.textDark,
                  ),
                  onSelected: (_) => _pickTopic(t.key),
                ),
            ],
          ),
          const SizedBox(height: 20),
          _groupsOf(topic),
        ],
      ],
    );
  }

  Widget _groupsOf(({int key, String title, int count}) topic) {
    final groups = CourseRecallTab.lessonGroups(
        _decks, _chapterIdOf(topic.key), topic.title);

    if (groups.isEmpty) {
      return ContentNotice(
        icon: Icons.style_outlined,
        text: 'No recall decks in ${topic.title} yet, so students do not see '
            'this topic.',
        action: TextButton(
          onPressed: () => _newDeck(topic.key),
          child: const Text('New deck'),
        ),
      );
    }

    return Column(
      children: [
        for (final g in groups)
          ContentRowTile(
            icon: g.lessonId == null
                ? Icons.collections_bookmark_outlined
                : Icons.style_outlined,
            title: g.title,
            subtitle: '${g.deckCount} ${g.deckCount == 1 ? 'deck' : 'decks'}',
            onTap: () => _openGroup(topic, g),
          ),
      ],
    );
  }
}
