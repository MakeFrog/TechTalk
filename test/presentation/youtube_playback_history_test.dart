import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pod_player/pod_player.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_pod_player_provider.dart';

class _Player extends Fake implements PodPlayerController {
  @override
  bool isVideoPlaying = false;
  @override
  bool isVideoBuffering = false;

  late VoidCallback signalPlayback;

  @override
  Future<void> initialise() async {}
  @override
  void play() {}
  @override
  void addListener(VoidCallback listener) => signalPlayback = listener;
  @override
  get videoPlayerValue => null;
  @override
  void dispose() {}
}

class _HistoryProbe extends YoutubePodPlayerNotifier {
  _HistoryProbe(_Player player) : super('video-id', controller: player);
  bool recorded = false;
  @override
  void recordPlayback() => recorded = true;
}

void main() {
  test('only actual playback records native watch history', () async {
    final player = _Player();
    final notifier = _HistoryProbe(player);
    await Future<void>.delayed(Duration.zero);
    expect(notifier.recorded, isFalse);
    player.signalPlayback();
    expect(notifier.recorded, isFalse);
    player.isVideoPlaying = true;
    player.isVideoBuffering = true;
    player.signalPlayback();
    expect(notifier.recorded, isFalse);
    player.isVideoBuffering = false;
    player.signalPlayback();
    expect(notifier.recorded, isTrue);
    notifier.dispose();
  });
}
