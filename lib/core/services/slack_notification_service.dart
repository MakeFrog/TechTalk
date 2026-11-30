import 'package:techtalk/core/constants/slack_notification_type.enum.dart';
import 'package:techtalk/features/user/repositories/entities/user_entity.dart';

/// Compatibility entry points for mobile events until a server-side Slack
/// integration is available. Webhook credentials must never ship in the app.
abstract class SlackNotificationService {
  static Future<void> sendNotification({
    UserEntity? userInfo,
    String? message,
    required SlackNotificationType type,
  }) async {}

  static void updateUserInfo(UserEntity? info) {}
}
