/// A named quiz: a saved *filter* over the Question Bank (subject + topic +
/// optional exam tag), not a copy of questions. Questions are authored
/// elsewhere and imported; this app never writes them.
///
/// The same shape comes back from three places, so one tolerant parser covers
/// all of them:
///   GET /api/quizzes            -> list rows, with nested subject/topic/lesson
///   GET /api/lessons/:id        -> under `quiz`, with the live pool counters
///   GET /api/quizzes/:id/preview -> under `quiz`
library;

class Quiz {
  final int id;
  final String title;
  final int subjectId;
  final int topicId;
  final String? examTag;

  /// How many questions this quiz serves per attempt.
  /// Null means "serve every question that matches".
  final int? questionCount;

  final String status; // active | inactive

  /// How many questions the quiz can draw on (active pins, or the active
  /// filter pool) and how many one attempt serves. Reported by the list
  /// (GET /api/quizzes), GET /api/quizzes/:id and the lesson response; 0 when
  /// a response leaves them out.
  final int availableQuestions;
  final int servedQuestions;

  /// Server-reported when present, computed otherwise: the quiz asks for more
  /// questions than the bank can supply.
  final bool isUnderfilled;

  /// Display names, present on list rows only.
  final String? subjectName;
  final String? topicName;

  /// Set when this quiz already serves another lesson. A quiz can only be
  /// linked once - the backend 400s on a second link, so the picker has to
  /// disable these rows rather than let the save fail.
  final int? linkedLessonId;
  final String? linkedLessonTitle;

  const Quiz({
    required this.id,
    required this.title,
    required this.subjectId,
    required this.topicId,
    this.examTag,
    this.questionCount,
    this.status = 'active',
    this.availableQuestions = 0,
    this.servedQuestions = 0,
    this.isUnderfilled = false,
    this.subjectName,
    this.topicName,
    this.linkedLessonId,
    this.linkedLessonTitle,
  });

  bool get isActive => status == 'active';

  /// Already serving another lesson.
  bool get isTaken => linkedLessonId != null;

  /// Nothing matches the filter - students would get an empty quiz.
  /// Only meaningful once the counters have been reported.
  bool get isEmpty => availableQuestions == 0;

  factory Quiz.fromJson(Map<String, dynamic> json) {
    final subject = json['subject'] as Map<String, dynamic>?;
    final topic = json['topic'] as Map<String, dynamic>?;
    final lesson = json['lesson'] as Map<String, dynamic>?;

    final count = (json['questionCount'] as num?)?.toInt();
    final available = (json['availableQuestions'] as num?)?.toInt() ?? 0;

    return Quiz(
      id: json['id'] as int,
      title: (json['title'] ?? '') as String,
      subjectId: (json['subjectId'] as num?)?.toInt() ?? 0,
      topicId: (json['topicId'] as num?)?.toInt() ?? 0,
      examTag: json['examTag'] as String?,
      questionCount: count,
      status: (json['status'] ?? 'active') as String,
      availableQuestions: available,
      servedQuestions: (json['servedQuestions'] as num?)?.toInt() ?? 0,
      // Trust the server when it says; fall back to the counters. Never
      // "underfilled" when the pool is simply unreported (both would be 0).
      isUnderfilled: json['isUnderfilled'] as bool? ??
          (count != null && available > 0 && available < count),
      subjectName: subject?['name'] as String?,
      topicName: topic?['name'] as String?,
      linkedLessonId: (lesson?['id'] as num?)?.toInt(),
      linkedLessonTitle: lesson?['title'] as String?,
    );
  }

  /// The create body. Subject/topic/tag come from whatever the admin already
  /// picked in the lesson sheet's filters.
  Map<String, dynamic> toPayload() => {
        'title': title,
        'subjectId': subjectId,
        'topicId': topicId,
        'examTag': examTag,
        'questionCount': questionCount,
      };
}

/// One option of a quiz question.
class QuizOption {
  final int id;
  final String optionText;
  final String? optionImageUrl;
  final int displayOrder;

  /// Populated by the admin preview only - the student-facing serve strips it.
  /// Treat null as "unknown", never as "wrong".
  final bool? isCorrect;

  const QuizOption({
    required this.id,
    required this.optionText,
    required this.displayOrder,
    this.optionImageUrl,
    this.isCorrect,
  });

  factory QuizOption.fromJson(Map<String, dynamic> json) => QuizOption(
        id: json['id'] as int,
        optionText: (json['optionText'] ?? '') as String,
        optionImageUrl: json['optionImageUrl'] as String?,
        displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
        isCorrect: json['isCorrect'] as bool?,
      );
}

class QuizQuestion {
  final int id;
  final String questionText;
  final String? questionImageUrl;
  final String difficulty; // easy | medium | hard
  final double marksCorrect;
  final double marksIncorrect;
  final String? explanation;
  final int? correctOptionId;
  final List<String> tagNames;
  final List<QuizOption> options;

  const QuizQuestion({
    required this.id,
    required this.questionText,
    required this.difficulty,
    required this.marksCorrect,
    required this.marksIncorrect,
    required this.options,
    this.questionImageUrl,
    this.explanation,
    this.correctOptionId,
    this.tagNames = const [],
  });

  /// "+2 / -0.5", or just "+2" when there is no negative marking.
  String get marksLabel {
    final correct = '+${_trim(marksCorrect)}';
    if (marksIncorrect == 0) return correct;
    return '$correct / ${_trim(marksIncorrect)}';
  }

  static String _trim(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : value.toString();

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
        id: json['id'] as int,
        questionText: (json['questionText'] ?? '') as String,
        questionImageUrl: json['questionImageUrl'] as String?,
        difficulty: (json['difficulty'] ?? 'easy') as String,
        marksCorrect: (json['marksCorrect'] as num?)?.toDouble() ?? 0,
        marksIncorrect: (json['marksIncorrect'] as num?)?.toDouble() ?? 0,
        explanation: json['explanation'] as String?,
        correctOptionId: (json['correctOptionId'] as num?)?.toInt(),
        tagNames: ((json['tagNames'] ?? const []) as List).map((t) => t.toString()).toList(),
        options: ((json['options'] ?? const []) as List)
            .whereType<Map<String, dynamic>>()
            .map(QuizOption.fromJson)
            .toList()
          ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder)),
      );
}

/// Response of GET /api/quizzes/:id/preview - the same questions a student
/// would be served, but WITH the answer key. Admin-only.
class QuizPreview {
  final Quiz quiz;
  final int availableQuestions;
  final bool isUnderfilled;
  final int totalQuestions;
  final double totalMarks;
  final List<QuizQuestion> questions;

  const QuizPreview({
    required this.quiz,
    required this.availableQuestions,
    required this.isUnderfilled,
    required this.totalQuestions,
    required this.totalMarks,
    required this.questions,
  });

  factory QuizPreview.fromJson(Map<String, dynamic> json) => QuizPreview(
        quiz: Quiz.fromJson((json['quiz'] ?? const <String, dynamic>{}) as Map<String, dynamic>),
        availableQuestions: (json['availableQuestions'] as num?)?.toInt() ?? 0,
        isUnderfilled: json['isUnderfilled'] as bool? ?? false,
        totalQuestions: (json['totalQuestions'] as num?)?.toInt() ?? 0,
        totalMarks: (json['totalMarks'] as num?)?.toDouble() ?? 0,
        questions: ((json['questions'] ?? const []) as List)
            .whereType<Map<String, dynamic>>()
            .map(QuizQuestion.fromJson)
            .toList(),
      );
}

/// Reads a quiz list out of whichever envelope the API uses.
List<Quiz> parseQuizzes(dynamic decoded) {
  if (decoded is List) {
    return decoded.whereType<Map<String, dynamic>>().map(Quiz.fromJson).toList();
  }
  if (decoded is Map) {
    for (final key in const ['quizzes', 'data', 'items']) {
      final value = decoded[key];
      if (value is List) {
        return value.whereType<Map<String, dynamic>>().map(Quiz.fromJson).toList();
      }
    }
  }
  return const [];
}

/// Distinct exam tags across a set of quizzes, sorted.
///
/// There's no endpoint that lists exam tags, so the picker derives them from
/// the quizzes already loaded for the chosen subject + topic.
List<String> examTagsOf(List<Quiz> quizzes) {
  return quizzes
      .map((q) => q.examTag)
      .whereType<String>()
      .where((t) => t.trim().isNotEmpty)
      .toSet()
      .toList()
    ..sort();
}

/// The questions pinned to a quiz, plus the mode that decides whether an order
/// exists at all.
class QuizQuestionSet {
  final int quizId;

  /// 'manual' - the admin pinned exactly these, in this order.
  /// 'filter' - drawn from subject and topic at serve time.
  final String mode;

  final int totalQuestions;

  /// How many questions one attempt gets (null = all), as the server reports
  /// it next to the list; null when absent.
  final int? questionCount;

  /// Manual: the pinned questions. Filter: empty, unless the set was read
  /// with `includePool`, in which case it is the whole pool the quiz draws
  /// from (each student gets [questionCount] of them, or all).
  final List<QuizSetQuestion> questions;

  const QuizQuestionSet({
    required this.quizId,
    required this.mode,
    this.totalQuestions = 0,
    this.questionCount,
    this.questions = const [],
  });

  /// Only a manual quiz has an order to arrange. A filter quiz samples fresh
  /// per student, so "question 3" is a different question for each of them -
  /// dragging one would look like it worked and change nothing anyone sees.
  bool get isManual => mode.toLowerCase() == 'manual';

  List<int> get questionIds => questions.map((q) => q.id).toList();

  factory QuizQuestionSet.fromJson(Map<String, dynamic> json) {
    final raw = json['questions'];
    return QuizQuestionSet(
      quizId: (json['quizId'] as num?)?.toInt() ?? 0,
      mode: (json['mode'] ?? 'filter') as String,
      totalQuestions: (json['totalQuestions'] as num?)?.toInt() ?? 0,
      questionCount: (json['questionCount'] as num?)?.toInt(),
      questions: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(QuizSetQuestion.fromJson)
              .toList()
          : const [],
    );
  }
}

/// One question in a quiz's pinned set.
class QuizSetQuestion {
  final int id;
  final String questionText;

  /// A question can be a figure alone, so this is not decoration - dropping it
  /// here is why the list used to render "(image only)" over nothing.
  final String? questionImageUrl;

  final String? difficulty;

  /// The server's own position. Rendered rather than the array index, which is
  /// only the local guess and disagrees the moment a save fails.
  final int? displayOrder;

  final List<QuizOption> options;

  const QuizSetQuestion({
    required this.id,
    required this.questionText,
    this.questionImageUrl,
    this.difficulty,
    this.displayOrder,
    this.options = const [],
  });

  factory QuizSetQuestion.fromJson(Map<String, dynamic> json) {
    final raw = json['options'];
    return QuizSetQuestion(
      id: (json['id'] as num?)?.toInt() ?? 0,
      questionText:
          (json['questionText'] ?? json['question_text'] ?? '') as String,
      questionImageUrl: (json['questionImageUrl'] ??
          json['question_image_url'] ??
          json['imageUrl']) as String?,
      difficulty: json['difficulty'] as String?,
      displayOrder: (json['displayOrder'] as num?)?.toInt(),
      options: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(QuizOption.fromJson)
              .toList()
          : const [],
    );
  }

  bool get hasImage => (questionImageUrl ?? '').trim().isNotEmpty;
}

