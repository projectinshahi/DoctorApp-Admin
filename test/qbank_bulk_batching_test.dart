import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:admin_drapp/models/question_bank_model.dart';
import 'package:admin_drapp/models/sheet_row_model.dart';
import 'package:admin_drapp/services/question_bank_service.dart';
import 'package:admin_drapp/services/sheet_question_sync_service.dart';

/// Long MCQs: a 100-question bulk create used to pass the server's 100 KB JSON
/// limit and come back 413 "request entity too large" on every row. Batches
/// are now capped by size as well as by count.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('splitIntoBulkBatches', () {
    test('small items: batches of at most 100, order kept', () {
      final items = List.generate(250, (i) => i);
      final batches = QuestionBankService.splitIntoBulkBatches(items, (_) => 10);
      expect(batches.map((b) => b.length), [100, 100, 50]);
      expect(batches.expand((b) => b).toList(), items);
    });

    test('large items: batches stay under the byte cap', () {
      final items = List.generate(10, (i) => i);
      final batches = QuestionBankService.splitIntoBulkBatches(
        items,
        (_) => 300,
        maxBytes: 1000,
      );
      // 64 bytes of envelope + 3 * 300 = 964 fits; a fourth would not.
      expect(batches.map((b) => b.length), [3, 3, 3, 1]);
      expect(batches.expand((b) => b).toList(), items);
    });

    test('an item bigger than the cap goes alone', () {
      final batches = QuestionBankService.splitIntoBulkBatches(
        ['a', 'HUGE', 'b'],
        (s) => s == 'HUGE' ? 5000 : 10,
        maxBytes: 1000,
      );
      expect(batches, [
        ['a'],
        ['HUGE'],
        ['b'],
      ]);
    });

    test('empty input gives no batches', () {
      expect(QuestionBankService.splitIntoBulkBatches(<int>[], (_) => 1),
          isEmpty);
    });

    test('bulkPayloadBytes counts UTF-8 bytes of the payload', () {
      Question q(String text) => Question(
            id: 0,
            subjectId: 1,
            topicId: 2,
            questionText: text,
            difficulty: Difficulty.easy,
            marksCorrect: 1,
            marksIncorrect: 0,
            status: QuestionStatus.active,
          );
      final ascii = QuestionBankService.bulkPayloadBytes(q('aa'));
      final greek = QuestionBankService.bulkPayloadBytes(q('αα'));
      expect(greek - ascii, 2); // each α is 2 bytes in UTF-8
      expect(ascii, utf8.encode(jsonEncode(q('aa').toPayload())).length + 1);
    });
  });

  test('syncInto splits 100 long MCQs into requests under 1 MB', () async {
    final bank = _RecordingBank();
    final long = 'A long clinical vignette with lots of detail. ' * 600; // ~28 KB
    final rows = [
      for (var i = 0; i < 100; i++)
        SheetQuestion(
          questionText: 'Q$i $long',
          options: const ['a', 'b', 'c', 'd'],
          optionImageUrls: const [null, null, null, null],
          correctOption: 1,
          explanation: long,
        ),
    ];

    final result = await SheetQuestionSyncService(questions: bank)
        .syncInto(subjectId: 1, topicId: 2, rows: rows);

    expect(result.isSuccess, isTrue);
    expect(result.created, 100);
    expect(bank.batchSizes.length, greaterThan(1));
    expect(bank.batchSizes.fold<int>(0, (a, b) => a + b), 100);
    for (final bytes in bank.batchBytes) {
      expect(bytes, lessThanOrEqualTo(QuestionBankService.bulkMaxBytes));
    }
  });

  group('a 413 from the server', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'admin_access_token': 'tok'});
    });

    Future<BulkQuestionResult> send(http.Response response) =>
        http.runWithClient(
          () => QuestionBankService(baseUrl: 'https://x.test/api')
              .bulkCreateQuestions(const []),
          () => MockClient((_) async => response),
        );

    test('shows the server message', () async {
      final result = await send(http.Response(
          jsonEncode({
            'error': {
              'message': 'This upload is too big to send at once. '
                  'Try fewer questions per upload.',
              'status': 413,
              'code': 'PAYLOAD_TOO_LARGE',
            }
          }),
          413));
      expect(result.isSuccess, isFalse);
      expect(result.errorMessage, startsWith('This upload is too big'));
    });

    test('an old server or a proxy page gets the same plain words', () async {
      final old = await send(http.Response(
          jsonEncode({
            'error': {'message': 'request entity too large', 'status': 413}
          }),
          413));
      expect(old.errorMessage, startsWith('This upload is too big'));

      final html = await send(http.Response('<html>413</html>', 413));
      expect(html.errorMessage, startsWith('This upload is too big'));
    });
  });
}

class _RecordingBank extends QuestionBankService {
  final batchSizes = <int>[];
  final batchBytes = <int>[];
  var _nextId = 1;

  @override
  Future<QuestionListResult> getQuestions({
    int? subjectId,
    int? topicId,
    Difficulty? difficulty,
    QuestionStatus? status,
    String? tag,
    String? search,
    String? sort,
    int page = 1,
    int limit = 20,
  }) async =>
      QuestionListResult.success(QuestionPage(
        questions: const [],
        total: 0,
        page: page,
        limit: limit,
      ));

  @override
  Future<BulkQuestionResult> bulkCreateQuestions(
    List<Question> questions, {
    bool notify = false,
  }) async {
    batchSizes.add(questions.length);
    batchBytes.add(utf8
        .encode(jsonEncode({
          'questions': questions.map((q) => q.toPayload()).toList(),
          'notify': notify,
        }))
        .length);
    return BulkQuestionResult.success(
        [for (final _ in questions) _nextId++]);
  }
}
