import 'dart:math' as math;

class YoutubeWatchHistory {
  const YoutubeWatchHistory({
    required this.id,
    required this.watchedAt,
    this.positionSeconds = 0,
    this.completed = false,
  });

  final String id;
  final DateTime watchedAt;
  final int positionSeconds;
  final bool completed;

  int resumeSeconds(Duration duration) {
    final seconds = math.max(0, positionSeconds);
    return duration.inSeconds > 0
        ? math.min(seconds, duration.inSeconds - 1)
        : seconds;
  }
}
