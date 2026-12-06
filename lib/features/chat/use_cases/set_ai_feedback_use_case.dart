import 'dart:async';
import 'dart:convert';

import 'package:chat_gpt_sdk/chat_gpt_sdk.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:rxdart/rxdart.dart';
import 'package:techtalk/app/localization/app_locale.dart';
import 'package:techtalk/app/network/openai_auth_service.dart';
import 'package:techtalk/core/index.dart';
import 'package:techtalk/features/chat/chat.dart';
import 'package:techtalk/features/chat/repositories/entities/feedback_response_entity.dart';
import 'package:techtalk/features/chat/repositories/entities/proficiency_qna_entity.dart';
import 'package:techtalk/features/chat/repositories/entities/youtube_interview_room_entity.dart';
import 'package:techtalk/features/chat/repositories/entities/youtube_qna_entity.dart';
import 'package:techtalk/features/chat/repositories/enums/interview_level.enum.dart';
import 'package:techtalk/features/tech_set/repositories/entities/tech_set_entity.dart';
import 'package:techtalk/features/topic/repositories/entities/common_qna_entity.dart';

class SetAiFeedbackUseCase extends BaseNoFutureUseCase<GetQuestionFeedbackParam,
    BehaviorSubject<String>> {
  SetAiFeedbackUseCase({
    Stream<String> Function(GetQuestionFeedbackParam)? requestFeedback,
  }) : _requestFeedback = requestFeedback ?? _requestFeedbackFromApi;

  final Stream<String> Function(GetQuestionFeedbackParam) _requestFeedback;

  @override
  BehaviorSubject<String> call(GetQuestionFeedbackParam param) {
    final feedback = BehaviorSubject<String>();
    unawaited(_readFeedback(param, feedback));
    return feedback;
  }

  Future<void> _readFeedback(
    GetQuestionFeedbackParam param,
    BehaviorSubject<String> feedback,
  ) async {
    var response = '';
    final metadata = StringBuffer();
    AnswerState? answerState;
    try {
      await for (final chunk in _requestFeedback(param)) {
        if (chunk.isEmpty) continue;
        if (metadata.isNotEmpty) {
          metadata.write(chunk);
          continue;
        }
        final metadataStart = chunk.indexOf('{');
        response +=
            metadataStart < 0 ? chunk : chunk.substring(0, metadataStart);
        if (metadataStart >= 0) metadata.write(chunk.substring(metadataStart));
        if (answerState == null) {
          for (final candidate in [
            AnswerState.correct,
            AnswerState.wrong,
            AnswerState.inappropriate,
          ]) {
            if (response.trimLeft().startsWith(candidate.tag)) {
              answerState = candidate;
              param.checkAnswer(answerState: candidate);
              unawaited(HapticFeedback.lightImpact());
              break;
            }
          }
        }
        feedback.add(_formatAdvice(response));
      }

      final advice = _formatAdvice(response);
      if (answerState == null || advice.isEmpty || metadata.isEmpty) {
        throw const FormatException('Incomplete interview feedback');
      }
      final json = jsonDecode(metadata.toString().trim().replaceFirst(
            RegExp(r'\s*```$'),
            '',
          ));
      if (json is! Map<String, dynamic>) {
        throw const FormatException('Invalid interview feedback metadata');
      }
      await param.onFeedBackCompleted(
        feedbackResponse: FeedbackResponseEntity.fromJson(
          json,
          advice,
          param.qna,
          param.chatHistory,
          param.userName,
        ),
      );
    } catch (error, stackTrace) {
      param.onError(error, stackTrace);
    } finally {
      await feedback.close();
    }
  }

  static Stream<String> _requestFeedbackFromApi(
      GetQuestionFeedbackParam param) async* {
    await OpenAIAuthService.ensureFreshTokens();
    try {
      yield* _streamFeedback(param);
    } on OpenAIAuthError {
      // The proxy rejects unauthenticated requests before opening the stream.
      await OpenAIAuthService.ensureFreshTokens(forceRefresh: true);
      yield* _streamFeedback(param);
    }
  }

  static Stream<String> _streamFeedback(GetQuestionFeedbackParam param) {
    return OpenAI.instance
        .onChatCompletionSSE(
          request: ChatCompleteText(
            functionCall: FunctionCall.auto,
            messages: _createChatMessage(param),
            maxToken: 300,
            model: ChatModelFromValue(model: 'gpt-4.1-mini'),
            temperature: 0.5,
            stream: true,
            user: FirebaseAuth.instance.currentUser!.uid,
          ),
        )
        .map((event) => event.choices?.lastOrNull?.message?.content ?? '');
  }

  /// 프롬프트 메세지 히스토리를 만드는 함수
  /// 추후에 메세지 히스토리 기반으로 채팅을 구현할 수도 있을 것 같아 따로 분리했습니다.
  static List<Map<String, dynamic>> _createChatMessage(
      GetQuestionFeedbackParam param) {
    return [
      param.interviewType.typedBranch(
        common: (_) {
          return Messages(
            role: Role.system,
            content:
                '면접 질문을 물어보고 유저 답변의 정답 여부를 확인합니다. 당신은 면접관, 유저는 지원자입니다. 이제부터 진행할 면접은 ${StoredTopics.getById(param.qna.qna.id.getFirstPartOfSpliited).text}와 관련된 질문입니다.',
          ).toJson();
        },
        resume: (_) {
          return Messages(
            role: Role.system,
            content:
                '면접 질문을 물어보고 유저 답변의 정답 여부를 확인합니다. 당신은 면접관, 유저는 지원자입니다. 유저의 개발자 이력서 또는 포트폴로리오에 관련된 질문입니다.',
          ).toJson();
        },
        youtube: (_) {
          return Messages(
            role: Role.system,
            content:
                '면접 질문을 물어보고 유저 답변의 정답 여부를 확인합니다. 당신은 면접관, 유저는 지원자입니다. ${param.youtubeExtra}라는 제목의 유튜브 프로그래밍 콘텐츠를 기반해 제시된 면접 질문입니다.',
          ).toJson();
        },
        proficiency: (_) {
          return Messages(
            role: Role.system,
            content:
                '면접 질문을 물어보고 유저 답변의 정답 여부를 확인합니다. 당신은 면접관, 유저는 ${tr(param.level.titleKey)}수준의 역량을 가진 지원자입니다. 이제부터 진행할 면접은 ${TechSetEntity.mappedFromId((param.qna.qna as ProficiencyQnaEntity).techSetId).name}와 관련된 질문입니다.',
          ).toJson();
        },
      ),
      Messages(
        role: Role.system,
        content: '${AppLocale.currentLocale.languageCode}언어로 면접을 진행합니다',
      ).toJson(),
      ...param.chatHistory.map(
        (element) => switch (element) {
          QuestionChatEntity() => Messages(
              role: Role.assistant,
              content: element.message.value,
            ).toJson(),
          FeedbackChatEntity() => Messages(
              role: Role.assistant,
              content: element.message.value,
            ).toJson(),
          AnswerChatEntity() => Messages(
              role: Role.user,
              content: element.message.value,
            ).toJson(),
          _ => Messages(
              role: Role.assistant,
              content: element.message.value,
            ).toJson()
        },
      ),
      param.interviewType.typedBranch(
        common: (_) {
          return Messages(
            role: Role.system,
            content:
                '면접 질문에 대한 모범답안은 다음과 같습니다: ${(param.qna.qna as CommonQnaEntity).answers.map((str) => '-$str').join(' ')}',
          ).toJson();
        },
        resume: (_) {
          return Messages(
            role: Role.system,
            content: '',
          ).toJson();
        },
        youtube: (_) {
          return Messages(
            role: Role.system,
            content:
                '면접 질문에 대한 모범답안은 다음과 같습니다: ${(param.qna.qna as YoutubeQnaEntity).answer}',
          ).toJson();
        },
        proficiency: (InterviewType type) {
          return Messages(
            role: Role.system,
            content:
                '면접 질문에 대한 모범답안은 다음과 같습니다: ${(param.qna.qna as ProficiencyQnaEntity).answers.map((str) => '-$str').join(' ')}',
          ).toJson();
        },
      ),
      Messages(
        role: Role.system,
        content:
            '먼저 반드시 면접자의 답변에 대한 조언을 80글자 이내의 문자열 형태로 제공해야 합니다. 조언 가장 앞에 면접자의 답변이 틀렸다면 [w]를, 답변이 맞았다고 판단되면 [c]를 붙입니다. 조언을 제공한 다음, 유저의 답변을 평가하여 JSON형식으로 0~5점 사이의 점수와, 꼬리질문 필요 여부를 제공해주세요. 꼬리질문은 유저의 면접 답변을 기반으로 면접관이 제시한 질문에 대해 확실하고 심화적인 이해를 가지고 있는지 확인하기 위해 필요합니다. JSON 형식은 {"score": 3, "isFollowUpQuestionNeeded": false}입니다. score은 0~5 정수이며 isFollowUpQuestionNeeded는 불리언입니다. 두 값을 모두 포함해주세요.',

        /// 꼬리질문까지 생성할 경우 프롬프트 - 추후에 꼬리질문 usecase에서 사용하기 위해 임시 주석해두었습니다.
        /* '먼저 유저의 답변에 대한 피드백을 80글자 이내의 문자열 형태로 반드시 제공해야 합니다. 조언 가장 앞에 면접자의 답변이 틀렸다면 [w]를, 답변이 맞았다고 판단되면 [c]를 붙입니다. 조언을 제공한 다음, 유저의 답변에 대한 점수를 0~5점까지로 매긴 뒤 점수가 1점 이상이고 면접자가 주제에 대한 심화적인 이해를 가지고 있는지 확인하기 위한 꼬리질문이 필요할 경우 JSON 형식으로 0~5점 사이의 점수, 꼬리질문, 꼬리질문이 필요한 이유를 제공해주세요. 꼬리질문은 제시된 질문과 연관이 있어야 합니다. JSON 형식은 {"score": 점수, "followUpQuestion": "꼬리 질문", "cause": "꼬리질문이 나온 이유" }입니다. score은 필수값입니다' */
      ).toJson(),
    ];
  }

  /// 응답값 포맷
  /// 1. [c] & [w] 인디에키터 포맷, [AnswerState]
  /// 2. 불필요 줄바꿈 제거
  String _formatAdvice(String response) {
    String formattedText = response
        .trimRight()
        .replaceFirst(RegExp(r'```(?:json)?$'), '')
        .replaceAll('\n', '')
        .trim();

    if (formattedText.length <= 3) return '';

    for (final state in AnswerState.values) {
      if (formattedText.contains(state.tag)) {
        return formattedText.replaceFirst(state.tag, '').trim();
      }
    }

    return formattedText;
  }
}

/// [SetAiFeedbackUseCase] 파라미터
typedef GetQuestionFeedbackParam = ({
  List<BaseChatEntity> chatHistory,
  ChatQnaEntity qna,
  String userName,
  InterviewType interviewType,
  InterviewLevel level,
  YoutubeInterviewRoomEntity? youtubeExtra,
  FutureOr<void> Function(
      {required FeedbackResponseEntity feedbackResponse}) onFeedBackCompleted,
  void Function({required AnswerState answerState}) checkAnswer,
  void Function(Object error, StackTrace startTrace) onError,
});
