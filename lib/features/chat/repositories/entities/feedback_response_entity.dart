import 'package:techtalk/features/chat/chat.dart';

class FeedbackResponseEntity {
  final String feedback; // 면접자의 답변에 대한 피드백
  final int score; // 면접자의 답변에 대한 점수
  final bool isFollowUpQuestionNeeded; // 꼬리질문 필요 여부
  final ChatQnaEntity topicQuestion; // 메인 토픽 질문
  final List<BaseChatEntity> relatedChatHistory;
  final String userName;

  FeedbackResponseEntity({
    required this.feedback,
    required this.score,
    required this.isFollowUpQuestionNeeded,
    required this.topicQuestion,
    required this.relatedChatHistory,
    required this.userName,
  });

  factory FeedbackResponseEntity.fromJson(
    Map<String, dynamic> json,
    String feedback,
    ChatQnaEntity topicQuestion,
    List<BaseChatEntity> relatedChatHistory,
    String userName,
  ) {
    final score = int.tryParse(json['score'].toString());
    final followUp = bool.tryParse(json['isFollowUpQuestionNeeded'].toString());
    if (score == null || score < 0 || score > 5 || followUp == null) {
      throw const FormatException(
          'Invalid interview feedback score or follow-up');
    }
    return FeedbackResponseEntity(
      feedback: feedback,
      score: score,
      isFollowUpQuestionNeeded: followUp,
      topicQuestion: topicQuestion,
      relatedChatHistory: relatedChatHistory,
      userName: userName,
    );
  }

  FeedbackResponseEntity copyWith({
    String? feedback,
    int? score,
    bool? isFollowUpQuestionNeeded,
    ChatQnaEntity? topicQuestion,
    List<BaseChatEntity>? relatedChatHistory,
    String? userName,
  }) {
    return FeedbackResponseEntity(
      feedback: feedback ?? this.feedback,
      score: score ?? this.score,
      isFollowUpQuestionNeeded:
          isFollowUpQuestionNeeded ?? this.isFollowUpQuestionNeeded,
      topicQuestion: topicQuestion ?? this.topicQuestion,
      relatedChatHistory: relatedChatHistory ?? this.relatedChatHistory,
      userName: userName ?? this.userName,
    );
  }
}
