part of 'chat_message_history_provider.dart';

///
/// 단골질문 관련 provider event
///
extension ChatMessageHistoryInternalEvent on ChatMessageHistory {
  ///
  /// 꼬리질문 생성
  ///
  Future<void> _startFollowUpQuestion({
    required List<BaseChatEntity> chatHistory,
    required FeedbackResponseEntity rootFeedbackResponse,
    required AnswerChatEntity rootAnswerChat,
    required bool Function() isCurrentAttempt,
    required void Function(Object, StackTrace) onError,
  }) async {
    log('👀: 피드백 필요함!!!!!!');

    final feedbackChat = FeedbackChatEntity.createStatic(
      message: rootFeedbackResponse.feedback,
      timestamp: DateTime.now(),
      qnaId: rootFeedbackResponse.topicQuestion.qna.id,
    );

    /// NOTE
    /// 꼬리질문 id 형태
    /// "rootQnaId=난수"
    final followUpQuestionId =
        '${rootFeedbackResponse.topicQuestion.qna.id}=${const Uuid().v1()}';

    final response = SetAiFollowUpQuestionUseCase().call((
      interviewType: ref.read(selectedChatRoomProvider).type,
      chatHistory: chatHistory,
      youtubeExtra: ref.read(selectedChatRoomProvider).youtubeExtra,
      onFollowUpQuestionCompleted: ({required String followUpQuestion}) async {
        if (!isCurrentAttempt()) return;
        final followUpQuestionChat = QuestionChatEntity.createStatic(
          qnaId: followUpQuestionId,
          rootQnaId: rootFeedbackResponse.topicQuestion.qna.id,
          message: followUpQuestion,
          timestamp: DateTime.now(),
        );

        await _uploadMessage(
            [rootAnswerChat, feedbackChat, followUpQuestionChat]);
        if (!isCurrentAttempt()) return;
        await ref.read(chatQnasProvider.notifier).updateState(rootAnswerChat);
        if (!isCurrentAttempt()) return;
        ref.read(selectedChatRoomProvider.notifier).updateProgressInfo(
              isCorrect: rootAnswerChat.answerState.isCorrect,
              lastChatMessage: followUpQuestionChat,
              updateTotalCount: true,
            );
      },
      rootQna: rootFeedbackResponse.topicQuestion,
      userName: rootFeedbackResponse.userName,
      onError: onError,
    ));

    await response.fold(
      onSuccess: (questionStreamChat) async {
        if (!isCurrentAttempt()) return;

        /// 3) 유저 답변에 대한 피드백 채팅 전달
        await showMessage(
          message: QuestionChatEntity(
            message: questionStreamChat,
            qnaId: followUpQuestionId,
            rootQnaId: rootFeedbackResponse.topicQuestion.qna.id,
          ),
        );
      },
      onFailure: (e) {
        onError(e, StackTrace.current);
      },
    );
  }

  ///
  /// 채팅 메세지 상태 업데이트
  ///
  Future<void> showMessage({
    required BaseChatEntity message,
    void Function()? onDone,
  }) async {
    unawaited(HapticFeedback.lightImpact());
    await update(
      (previous) => [
        message,
        ...previous,
      ],
    );
    message.message.listen(
      null,
      onDone: () {
        onDone?.call();
        message.message.close();
        message.isStreamApplied = false;
      },
    );
  }

  ///
  /// 채팅 메세지 데이터를 서버에 업로드
  ///
  Future<void> _uploadMessage(List<BaseChatEntity> messages) async {
    final interviewType = ref.read(selectedChatRoomProvider).type;
    if (interviewType.isYoutube) return;
    final result = await createChatMessagesUseCase(
      messages: messages,
      chatRoomId: ref.read(selectedChatRoomProvider).id,
    );
    result.getOrThrow();
  }

  ///
  /// 유저 답변 메세지 정답 여부를 확인하고
  /// 상태를 업데이트
  ///
  Future<AnswerChatEntity> _updateUserAnswerState({
    required AnswerState answerState,
    required List<BaseChatEntity> targetChatHistory,
  }) async {
    final chatList = state.requireValue.toList();

    final answeredChat = targetChatHistory
        .lastWhere((chat) => chat.type.isSentMessage) as AnswerChatEntity;

    final followUpQna =
        targetChatHistory.whereType<QuestionChatEntity>().toList().last;

    final resolvedAnsweredChat = answeredChat.copyWith(
      answerState: answerState,
      followUpQuestion: followUpQna.message.value,
      qnaId: followUpQna.isFollowUpQuestion ? followUpQna.qnaId : null,
      // followUpQuestion: followUpQna.message.value,
    );
    final targetIndex = chatList.indexWhere((chat) => chat == answeredChat);

    chatList[targetIndex] = resolvedAnsweredChat;

    await update((_) => chatList);

    return resolvedAnsweredChat;
  }

  ///
  /// 새로운 Qna 추출
  ///
  ChatQnaEntity? _getNewQna() {
    var qna = ref
        .read(chatQnasProvider)
        .requireValue
        .firstWhereOrNull((qna) => !qna.hasUserResponded);

    /// TODO
    /// 비동기 순서가 꼬여서 아직 제시할 질문이 하나가 남았지만
    /// 이미 응답이 완료되었기 때문에 마지막 질문을 못가져오는 경우가 잇음
    /// 이런 경우 마지막 질문을 리턴함
    /// 추후에 근본적인 해결 방법 필요
    // qna ??= ref.read(chatQnasProvider).requireValue.first;

    return qna;
  }

  ///
  /// AI 응답 과정에서 에러 발생했을 때 실행하는 프로세스
  ///
  void _onAiFeedbackErrorOccured(
    AnswerChatEntity submission,
    Object? error,
    StackTrace? stackTrace,
  ) {
    logger.e('$stackTrace 에러 발생 : $error');
    unawaited(_rollbackToPreviousChatStep(submission.qnaId));
    SnackBarService.showSnackBar(
        tr(LocaleKeys.interview_aiFeedbackErrorOccured));
  }

  ///
  /// 가장 최근 유저가 질문에 답변하기 이전의 채팅 상태로 롤백
  ///
  Future<void> _rollbackToPreviousChatStep(String questionId) async {
    final chatList = state.valueOrNull;
    if (chatList == null) return;

    final targetIndex = chatList.indexWhere(
      (chat) => chat is QuestionChatEntity && chat.qnaId == questionId,
    );
    if (targetIndex <= 0) return;

    final answer = chatList
        .take(targetIndex)
        .whereType<AnswerChatEntity>()
        .firstWhereOrNull(
          (chat) => chat.qnaId == questionId,
        );
    if (answer != null && ref.exists(mainInputControllerProvider)) {
      final controller = ref.read(mainInputControllerProvider);
      if (controller.text.isEmpty) {
        final draft = answer.message.value;
        controller.value = TextEditingValue(
          text: draft,
          selection: TextSelection.collapsed(offset: draft.length),
        );
      }
    }

    await update((_) => chatList.sublist(targetIndex));
  }
}
