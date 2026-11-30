import 'package:flutter_test/flutter_test.dart';
import 'package:techtalk/features/chat/chat.dart';
import 'package:techtalk/features/chat/repositories/entities/feedback_response_entity.dart';
import 'package:techtalk/features/chat/repositories/enums/interview_level.enum.dart';
import 'package:techtalk/features/chat/use_cases/set_ai_feedback_use_case.dart';

class _Question extends Fake implements ChatQnaEntity {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(List<FeedbackResponseEntity>, List<Object>)> consume(
    Stream<String> chunks, {
    Future<void> Function()? saveFeedback,
  }) async {
    final results = <FeedbackResponseEntity>[];
    final errors = <Object>[];
    final useCase = SetAiFeedbackUseCase(requestFeedback: (_) => chunks);
    await useCase((
      chatHistory: [],
      qna: _Question(),
      userName: 'tester',
      interviewType: InterviewType.resume,
      level: InterviewLevel.intermediate,
      youtubeExtra: null,
      onFeedBackCompleted: ({required feedbackResponse}) async {
        await saveFeedback?.call();
        results.add(feedbackResponse);
      },
      checkAnswer: ({required answerState}) {},
      onError: (error, _) => errors.add(error),
    )).drain<void>();
    return (results, errors);
  }

  for (final input in [
    ['[c] 피드백'],
    ['[c] 피드백 { "score": 4'],
    ['[c] 피드백 { "score": "bad", "isFollowUpQuestionNeeded": false }'],
    ['[c] 피드백 { "score": 0 }'],
    ['피드백 { "score": 5, "isFollowUpQuestionNeeded": true }'],
  ]) {
    test('incomplete or invalid feedback returns one error: $input', () async {
      final (results, errors) = await consume(Stream.fromIterable(input));
      expect(results, isEmpty);
      expect(errors.single, isA<FormatException>());
    });
  }

  test('a rejected asynchronous save reports failure and closes the stream',
      () async {
    final failure = StateError('save failed');
    final (results, errors) = await consume(
      Stream.value('[c] 피드백 {"score":3,"isFollowUpQuestionNeeded":false}'),
      saveFeedback: () async => throw failure,
    );
    expect(results, isEmpty);
    expect(errors, [same(failure)]);
  });

  test('all graded follow-up answers can finish the interview', () {
    expect(AnswerState.values.where((state) => state.isCompleted), [
      AnswerState.correct,
      AnswerState.wrong,
      AnswerState.inappropriate,
    ]);
  });

  test('transport error closes output and reports failure once', () async {
    final (results, errors) =
        await consume(Stream.error(StateError('lost connection')));
    expect(results, isEmpty);
    expect(errors.single, isA<StateError>());
  });

  test('accepts complete split feedback including a valid zero score',
      () async {
    final (results, errors) = await consume(Stream.fromIterable([
      '[',
      'w] 피드백',
      '{"score":',
      '0,"isFollowUpQuestionNeeded":false}',
    ]));
    expect(errors, isEmpty);
    expect(results.single.feedback, '피드백');
    expect(results.single.score, 0);
    expect(results.single.isFollowUpQuestionNeeded, isFalse);
  });
}
