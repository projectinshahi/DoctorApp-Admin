import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:admin_drapp/services/quiz_service.dart';

/// The question-set endpoints live at /api/quizzes/:id/questions - there is no
/// /api/admin prefix on the quiz routes. Calling the /admin path 404s and the
/// Question Bank shows "The server has no endpoint to load the questions".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({'admin_access_token': 'tok'});
  });

  final body = jsonEncode({'quizId': 7, 'mode': 'manual', 'totalQuestions': 0, 'questions': []});

  test('getQuestionSet GETs /api/quizzes/<id>/questions', () async {
    final seen = <http.Request>[];
    final result = await http.runWithClient(
      () => QuizService(baseUrl: 'https://x.test/api').getQuestionSet(7),
      () => MockClient((req) async {
        seen.add(req);
        return http.Response(body, 200);
      }),
    );

    expect(seen.single.method, 'GET');
    expect(seen.single.url.toString(), 'https://x.test/api/quizzes/7/questions');
    expect(result.isSuccess, isTrue);
  });

  // A filter (un-pinned) quiz has no pins, so the MCQ subject screen asks for
  // its pool; without ?pool=1 it always read "No question in the bank
  // matches" even while students were served its questions.
  test('getQuestionSet(includePool) asks for the filter pool', () async {
    final seen = <http.Request>[];
    final poolBody = jsonEncode({
      'quizId': 7,
      'mode': 'filter',
      'totalQuestions': 2,
      'questionCount': 1,
      'questions': [
        {'id': 1, 'questionText': 'a', 'options': []},
        {'id': 2, 'questionText': 'b', 'options': []},
      ],
    });
    final result = await http.runWithClient(
      () => QuizService(baseUrl: 'https://x.test/api')
          .getQuestionSet(7, includePool: true),
      () => MockClient((req) async {
        seen.add(req);
        return http.Response(poolBody, 200);
      }),
    );

    expect(seen.single.url.toString(),
        'https://x.test/api/quizzes/7/questions?pool=1');
    expect(result.set!.isManual, isFalse);
    expect(result.set!.questionIds, [1, 2]);
    expect(result.set!.questionCount, 1);
  });

  test('setQuestionSet PUTs /api/quizzes/<id>/questions', () async {
    final seen = <http.Request>[];
    await http.runWithClient(
      () => QuizService(baseUrl: 'https://x.test/api')
          .setQuestionSet(quizId: 7, questionIds: [3, 1]),
      () => MockClient((req) async {
        seen.add(req);
        return http.Response(body, 200);
      }),
    );

    expect(seen.single.method, 'PUT');
    expect(seen.single.url.toString(), 'https://x.test/api/quizzes/7/questions');
    expect(jsonDecode(seen.single.body), {'questionIds': [3, 1]});
  });
}
