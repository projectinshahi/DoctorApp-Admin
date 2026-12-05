import '../models/question_bank_model.dart';
import '../models/sheet_row_model.dart';
import 'question_bank_service.dart';
import 'sheet_csv_service.dart';
import 'subject_topic_service.dart';

/// What a sync did, so the caller can report it rather than guess.
class SyncResult {
  final bool isSuccess;

  /// The database ids the sheet's subject/topic names resolved to. Needed to
  /// build the quiz, which filters by id, not by name.
  final int? subjectId;
  final int? topicId;

  final int created;
  final int alreadyPresent;

  /// Ids of the questions this sync created, in row order. A pinned (manual)
  /// quiz only serves what is pinned, so these are what gets appended to it.
  final List<int> createdIds;

  /// Rows the API would have rejected, with the reason. Reported rather than
  /// silently dropped - a question missing from a quiz is invisible otherwise.
  final List<String> skipped;

  final String? errorMessage;

  const SyncResult._({
    required this.isSuccess,
    this.subjectId,
    this.topicId,
    this.created = 0,
    this.alreadyPresent = 0,
    this.createdIds = const [],
    this.skipped = const [],
    this.errorMessage,
  });

  factory SyncResult.success({
    required int subjectId,
    required int topicId,
    required int created,
    required int alreadyPresent,
    required List<String> skipped,
    List<int> createdIds = const [],
  }) =>
      SyncResult._(
        isSuccess: true,
        subjectId: subjectId,
        topicId: topicId,
        created: created,
        alreadyPresent: alreadyPresent,
        createdIds: createdIds,
        skipped: skipped,
      );

  factory SyncResult.failure(String message) =>
      SyncResult._(isSuccess: false, errorMessage: message);

  int get total => created + alreadyPresent;
}

/// Pushes rows read live from the spreadsheet (or from an uploaded CSV file)
/// into the question bank.
///
/// The sheet is the authoring surface and the database is what students read,
/// so something has to carry rows across. This does it for exactly the rows an
/// admin picked, at the moment they save the lesson - no import script, no
/// separate step, and nothing pushed that nobody asked for.
///
/// Order matters and each step feeds the next:
///   1. subject name  -> subjectId   (create if missing)
///   2. topic name    -> topicId     (create if missing, under that subject)
///   3. rows          -> questions   (skip ones already there, and invalid ones)
///
/// Step 3 uses POST /api/questions/bulk (at most 100 questions and ~1 MB per
/// request, each request all or nothing), and falls back to one
/// POST /api/questions per row on a server without the bulk route.
class SheetQuestionSyncService {
  final SubjectTopicService _taxonomy;
  final QuestionBankService _questions;

  SheetQuestionSyncService({
    SubjectTopicService? taxonomy,
    QuestionBankService? questions,
  })  : _taxonomy = taxonomy ?? SubjectTopicService(),
        _questions = questions ?? QuestionBankService();

  /// GET /api/questions caps limit at 100, so the dedupe reads the topic page
  /// by page. Bounded so a runaway topic cannot loop forever.
  static const int _existingLimit = 100;
  static const int _maxExistingPages = 200;

  /// Two rows are the same question when their text matches, ignoring case and
  /// surrounding space. There is no natural key in the sheet, and the API has
  /// no upsert - without this, saving the same lesson twice doubles the bank.
  static String _key(String questionText) =>
      questionText.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// The API rejects anything outside these, so a bad row is caught here with
  /// a readable reason instead of arriving as a 400 with no row attached.
  static String? rejectReason(SheetQuestion row) => questionImportProblem(row);

  static num _marks(String raw, num fallback) =>
      num.tryParse(raw.trim()) ?? fallback;

  /// Resolves [subjectName] / [topicName] (creating them when missing), then
  /// saves [rows] there.
  Future<SyncResult> sync({
    required String subjectName,
    required String topicName,
    required List<SheetQuestion> rows,
  }) async {
    final subjectId = await _resolveSubject(subjectName);
    if (subjectId == null) {
      return SyncResult.failure('Could not find or create subject "$subjectName".');
    }

    final topicId = await _resolveTopic(subjectId, topicName);
    if (topicId == null) {
      return SyncResult.failure('Could not find or create topic "$topicName".');
    }

    return syncInto(subjectId: subjectId, topicId: topicId, rows: rows);
  }

  /// Saves [rows] into an existing subject + topic - an existing quiz's pool.
  Future<SyncResult> syncInto({
    required int subjectId,
    required int topicId,
    required List<SheetQuestion> rows,
  }) async {
    // What the bank already holds for this topic, so re-saving is a no-op
    // rather than a duplicate.
    final seen = <String>{};
    for (var page = 1; page <= _maxExistingPages; page++) {
      final existing = await _questions.getQuestions(
        subjectId: subjectId,
        topicId: topicId,
        page: page,
        limit: _existingLimit,
      );
      if (!existing.isSuccess || existing.page == null) {
        return SyncResult.failure(
          existing.errorMessage ?? 'Could not read the existing questions.',
        );
      }
      seen.addAll(existing.page!.questions.map((q) => _key(q.questionText)));
      if (existing.page!.questions.length < _existingLimit ||
          page >= existing.page!.totalPages) {
        break;
      }
    }

    var alreadyPresent = 0;
    final skipped = <String>[];
    final toCreate = <SheetQuestion>[];

    for (final row in rows) {
      final reason = rejectReason(row);
      if (reason != null) {
        skipped.add('${_where(row)} - $reason');
        continue;
      }
      final key = _key(row.questionText);
      if (seen.contains(key)) {
        alreadyPresent++;
        continue;
      }
      // Guards against the same text appearing twice in one file or tab.
      seen.add(key);
      toCreate.add(row);
    }

    final createdIds = <int>[];
    var created = 0;
    var useBulk = true;

    // Batches are capped by count (100) and by size (~1 MB of JSON), so a
    // file of long MCQs goes up in more, smaller requests instead of one the
    // server refuses as too large.
    final pairs = [
      for (final row in toCreate)
        (
          row: row,
          question: _toQuestion(row, subjectId: subjectId, topicId: topicId),
        ),
    ];
    final batches = QuestionBankService.splitIntoBulkBatches(
      pairs,
      (p) => QuestionBankService.bulkPayloadBytes(p.question),
    );

    for (final batch in batches) {
      final chunk = [for (final p in batch) p.row];
      final payload = [for (final p in batch) p.question];

      if (useBulk) {
        final bulk = await _questions.bulkCreateQuestions(payload);
        if (bulk.isSuccess) {
          created += chunk.length;
          createdIds.addAll(bulk.ids);
          continue;
        }
        if (!bulk.endpointMissing) {
          // The whole chunk was refused and nothing in it was saved.
          if (bulk.problems.isEmpty) {
            for (final row in chunk) {
              skipped.add('${_where(row)} - ${bulk.errorMessage}');
            }
          } else {
            for (final p in bulk.problems) {
              if (p.index >= 0 && p.index < chunk.length) {
                skipped.add('${_where(chunk[p.index])} - ${p.message}');
              }
            }
            final refused = bulk.problems.length;
            if (refused < chunk.length) {
              skipped.add('${chunk.length - refused} other row(s) in the same '
                  'batch were not saved either, because the batch is all or '
                  'nothing. Fix the rows above and upload again.');
            }
          }
          continue;
        }
        useBulk = false; // older server: one at a time from here on
      }

      for (var i = 0; i < chunk.length; i++) {
        final result = await _questions.createQuestion(payload[i]);
        if (result.isSuccess) {
          created++;
          if (result.question != null) createdIds.add(result.question!.id);
        } else {
          skipped.add('${_where(chunk[i])} - ${result.errorMessage}');
        }
      }
    }

    return SyncResult.success(
      subjectId: subjectId,
      topicId: topicId,
      created: created,
      alreadyPresent: alreadyPresent,
      createdIds: createdIds,
      skipped: skipped,
    );
  }

  /// "Row 7 "Which nerve..."" for a file row, or just the text for a sheet.
  static String _where(SheetQuestion row) => row.rowNumber == null
      ? '"${_short(row.questionText)}"'
      : 'Row ${row.rowNumber} "${_short(row.questionText)}"';

  static String _short(String text) {
    final trimmed = text.trim();
    return trimmed.length <= 48 ? trimmed : '${trimmed.substring(0, 45)}...';
  }

  /// A name the API already knows, or a new one. A 409 means another request
  /// created it in between, so the list is re-read rather than treated as an
  /// error.
  Future<int?> _resolveSubject(String name) async {
    final wanted = name.trim().toLowerCase();

    final list = await _taxonomy.getSubjects(isActive: null);
    if (list.isSuccess) {
      for (final s in list.subjects ?? const <Subject>[]) {
        if (s.name.trim().toLowerCase() == wanted) return s.id;
      }
    }

    final created = await _taxonomy.createSubject(name: name.trim());
    if (created.isSuccess && created.subject != null) return created.subject!.id;

    final retry = await _taxonomy.getSubjects(isActive: null);
    if (retry.isSuccess) {
      for (final s in retry.subjects ?? const <Subject>[]) {
        if (s.name.trim().toLowerCase() == wanted) return s.id;
      }
    }
    return null;
  }

  Future<int?> _resolveTopic(int subjectId, String name) async {
    final wanted = name.trim().toLowerCase();

    final list = await _taxonomy.getTopics(subjectId: subjectId, isActive: null);
    if (list.isSuccess) {
      for (final t in list.topics ?? const <Topic>[]) {
        if (t.name.trim().toLowerCase() == wanted) return t.id;
      }
    }

    final created =
        await _taxonomy.createTopic(subjectId: subjectId, name: name.trim());
    if (created.isSuccess && created.topic != null) return created.topic!.id;

    final retry = await _taxonomy.getTopics(subjectId: subjectId, isActive: null);
    if (retry.isSuccess) {
      for (final t in retry.topics ?? const <Topic>[]) {
        if (t.name.trim().toLowerCase() == wanted) return t.id;
      }
    }
    return null;
  }

  /// Sheet row -> create payload.
  ///
  /// The sheet keeps marks as text so it round-trips exactly; the API wants
  /// numbers, and marksIncorrect is genuinely negative.
  static Question _toQuestion(
    SheetQuestion row, {
    required int subjectId,
    required int topicId,
  }) {
    return Question(
      id: 0, // server-assigned; toPayload() never sends it
      subjectId: subjectId,
      topicId: topicId,
      questionText: row.questionText.trim(),
      questionImageUrl: row.questionImageUrl,
      difficulty: DifficultyX.fromApiValue(row.difficulty.trim().toLowerCase()),
      marksCorrect: _marks(row.marksCorrect, 1),
      marksIncorrect: _marks(row.marksIncorrect, 0),
      explanation:
          row.explanation.trim().isEmpty ? null : row.explanation.trim(),
      status: QuestionStatus.active,
      tagNames: row.tags,
      options: [
        for (var i = 0; i < row.options.length; i++)
          QuestionOption(
            optionText: row.options[i],
            optionImageUrl:
                i < row.optionImageUrls.length ? row.optionImageUrls[i] : null,
            isCorrect: i == row.correctIndex,
            displayOrder: i,
          ),
      ],
    );
  }
}
