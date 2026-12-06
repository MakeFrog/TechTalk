import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pod_player/pod_player.dart';
import 'package:techtalk/features/user/repositories/entities/youtube_watch_history.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_pod_player_provider.dart';

class _Player extends Fake implements PodPlayerController {
  Duration? start;
  @override
  Future<void> initialise() async {}
  @override
  Future<void> videoSeekTo(Duration time) async {
    start = time;
  }

  @override
  void addListener(VoidCallback listener) {}
  @override
  void dispose() {}
  @override
  void play() {}
  @override
  void pause() {}
}

void main() {
  testWidgets(
      'native resume and embedded checkpoints survive pause, seek and completion',
      (tester) async {
    final player = _Player();
    final writes = <YoutubeWatchHistory>[];
    final notifier = YoutubePodPlayerNotifier(
      'a',
      controller: player,
      startSeconds: 37,
      writeHistory: (entry) async => writes.add(entry),
    );
    await tester.pump();
    expect(player.start, const Duration(seconds: 37));
    expect(writes, isEmpty);
    notifier.useEmbeddedPlayer();
    notifier.embeddedReady();
    expect(writes, isEmpty);
    notifier.recordPlayback();
    notifier.pauseHistory(45);
    expect(writes.last.positionSeconds, 45);
    notifier.recordPlayback();
    notifier.updatePosition(10);
    notifier.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(writes.last.positionSeconds, 10);
    notifier.finishPlayback();
    expect(writes.last.completed, isTrue);
    final count = writes.length;
    notifier.dispose();
    expect(writes.length, count);
  });
}
