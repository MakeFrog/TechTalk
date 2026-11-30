import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:chat_gpt_sdk/chat_gpt_sdk.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:techtalk/app/localization/app_locale.dart';
import 'package:techtalk/app/network/openai_auth_service.dart';
import 'package:techtalk/core/index.dart';
import 'package:techtalk/features/chat/repositories/entities/proficiency_qna_entity.dart';
import 'package:techtalk/features/chat/repositories/enums/interview_level.enum.dart';
import 'package:techtalk/features/interview/index.dart';
import 'package:techtalk/features/interview/use_case/exception/ai_creation_failed_exception.dart';
import 'package:techtalk/features/interview/use_case/param/start_interview_flow_use_case_param.dart';
import 'package:techtalk/features/tech_set/repositories/entities/tech_set_entity.dart';

final class CreateProficiencyInterviewQnaUseCase extends BaseUseCase<
    ProficiencyInterviewFlowParam, List<ProficiencyQnaEntity>> {
  @override
  FutureOr<List<ProficiencyQnaEntity>> call(
    ProficiencyInterviewFlowParam req,
  ) async {
    final techSets = await req.topicSelectionCompleter.future ?? [];
    final selectedIds = techSets.map((techSet) => techSet.id).toSet();
    final skills = techSets.whereType<SkillEntity>();
    final jobGroups = techSets.whereType<JobGroupEntity>();
    final int questionCount = await req.questionCountCompleter.future ?? 4;
    final InterviewLevel level =
        await req.levelSelectionCompleter.future ?? InterviewLevel.intermediate;

    if (questionCount < 4 ||
        questionCount > 8 ||
        selectedIds.isEmpty ||
        selectedIds.length > questionCount) {
      throw const AiUnExpectedException();
    }

    // 기존 질문 히스토리 가져오기
    final skillHistory =
        interviewRepository.getSkillQuestionHistory().getOrThrow();
    final jobGroupHistory =
        interviewRepository.getJobGroupQuestionHistory().getOrThrow();

    // 선택된 스킬/직군의 기존 질문만 필터링
    final Map<String, List<String>> existingQuestions = {};

    for (final history in [...skillHistory, ...jobGroupHistory]) {
      for (final entry in history.entries) {
        if (selectedIds.contains(entry.key.id)) {
          existingQuestions[entry.key.id] = entry.value;
        }
      }
    }

    final historyPrompt = existingQuestions.entries.map((entry) {
      final questions = entry.value.map((question) => '- $question').join('\n');
      return 'ID: ${entry.key}\n질문들:\n$questions';
    }).join('\n');

    final prompt = '''
IT 회사의 면접관입니다. 선택된 개발 스킬과 직군과 관련된 프로그래밍 개념을 물어보는 면접 질문을 생성해주세요.

### 목표
- 선택된 개발 스킬과 직군에 대한 실무 중심의 기술 면접 질문 생성  
- 난이도가 높아짐에 따라 더 깊은 프로그래밍 개념 이해가 필요한 심층 질문 제시
- 기존에 사용된 질문과 중복되지 않는 새로운 질문 생성

### 요구사항  
1. **질문 구성**    
   - 요청된 질문 개수만큼 생성
   - 선택된 스킬과 직군별로 균형 잡힌 질문 분포
   - 각 스킬/직군별 최소 1개 이상의 질문 포함
   - 예시 코드 작성을 답변으로 요구하는 질문 지양
   - '상' 난이도는 심화 배경 지식을 요구하는 심층 질문 제시
   - 'OO직군 개발자로서'라는 표현 지양 
   -'심도 있게', '심화적인', '기본', '논의' 등의 단어 사용 자제
   
2. **중복 방지**
   - 아래 기존 질문들과 중복되지 않는 새로운 질문만 생성
   - 기존 질문과 유사한 내용의 질문도 피하기
   - 각 스킬/직군별로 새로운 관점의 질문 생성

3. **난이도별 질문 특성**
   - 상: 선택된 스킬/직군의 심화된 기술 개념과 원리
   - 중: 선택된 스킬/직군의 핵심 기술 개념과 원리
   - 하: 선택된 스킬/직군의 기초 기술 개념과 원리

4. **답안 구성**
   - 실제 개발자가 면접에서 답변하는 것처럼 *자연스럽*게 작성
   - 질문당 두 개의 간결한 모범 답안 작성
  
### 주의사항
- 실제 기술 면접에서 사용할 수 있는 수준의 질문 작성
- 선택된 스킬/직군 외의 내용은 제외
- 모든 답안은 검증 가능한 기술적 사실에 기반
- 질문과 답안은 지정된 언어로 작성

### 입력 데이터
- 선택된 스킬: `${skills.map((e) => e.toMap()).toList()}`
- 선택된 직군: `${jobGroups.map((e) => e.toMap()).toList()}`
- 선택된 레벨: `${tr(level.labelKey)}`
- 선택된 질문 개수: `$questionCount`
- 응답 언어: `${AppLocale.currentLocale.languageCode}`

### 기존 질문 히스토리
$historyPrompt

### 응답 형식
선택된 ID만 그대로 사용하고 요청한 개수와 정확히 일치하는 JSON 객체를 반환하세요.
선택된 ID: ${jsonEncode(selectedIds.toList())}
{
  "qnas": [
    {
      "question": "면접 질문",
      "techSetId": "선택된 직군 또는 스킬 ID",
      "answer": [
        "모범 답안1",
        "모범 답안2"
      ] 
    }
  ]
}
''';

    final stopwatch = Stopwatch()..start();
    try {
      await OpenAIAuthService.ensureFreshTokens();
      final completion = await OpenAI.instance.onChatCompletion(
        request: ChatCompleteText(
          model: ChatModelFromValue(model: 'gpt-4.1-mini'),
          messages: [Messages(role: Role.system, content: prompt).toJson()],
          temperature: 0.4,
          maxToken: 4096,
          responseFormat: ResponseFormat.jsonObject,
        ),
      );
      final choice = completion?.choices.firstOrNull;
      final content = choice?.message?.content;
      if (choice?.finishReason != 'stop' || content == null) {
        throw const AiJsonFormatException();
      }

      final result = _parseQuestions(
        content,
        questionCount: questionCount,
        selectedIds: selectedIds,
        existingQuestions:
            existingQuestions.values.expand((questions) => questions),
      );
      final history = <Map<TechSetEntity, List<String>>>[
        for (final techSet in techSets)
          {
            techSet: result
                .where((qna) => qna.techSetId == techSet.id)
                .map((qna) => qna.question)
                .toList(),
          },
      ];
      await interviewRepository.storeTechSetQuestionHistory(history);
      log('Proficiency interview questions generated in ${stopwatch.elapsedMilliseconds} ms');
      return result;
    } on AiCreationFailedException {
      rethrow;
    } on TimeoutException {
      throw const AiTimeoutException();
    } on FormatException {
      throw const AiJsonFormatException();
    } catch (error) {
      log('Proficiency interview question generation failed: ${error.runtimeType}');
      throw const AiUnExpectedException();
    }
  }

  List<ProficiencyQnaEntity> _parseQuestions(
    String content, {
    required int questionCount,
    required Set<String> selectedIds,
    required Iterable<String> existingQuestions,
  }) {
    final decoded = jsonDecode(content);
    final questions = decoded is Map<String, dynamic> ? decoded['qnas'] : null;
    if (questions is! List || questions.length != questionCount) {
      throw const AiJsonFormatException();
    }

    final questionsSeen = existingQuestions.map(_normalizeQuestion).toSet();
    final generatedIds = <String>{};
    final result = <ProficiencyQnaEntity>[];
    for (final question in questions) {
      if (question is! Map<String, dynamic>) {
        throw const AiJsonFormatException();
      }
      final title = question['question'];
      final id = question['techSetId'];
      final answers = question['answer'];
      if (title is! String ||
          title.trim().isEmpty ||
          id is! String ||
          !selectedIds.contains(id) ||
          answers is! List ||
          answers.isEmpty ||
          answers.any((answer) => answer is! String || answer.trim().isEmpty) ||
          !questionsSeen.add(_normalizeQuestion(title))) {
        throw const AiJsonFormatException();
      }
      generatedIds.add(id);
      result.add(ProficiencyQnaEntity.fromGptResponse(json: question));
    }
    if (!generatedIds.containsAll(selectedIds)) {
      throw const AiJsonFormatException();
    }
    return result;
  }

  String _normalizeQuestion(String question) =>
      question.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}
