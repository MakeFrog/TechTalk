import 'dart:async';
import 'dart:developer';

import 'package:flutter/cupertino.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:pod_player/pod_player.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_detail_route_arg_provider.dart';
import 'package:techtalk/presentation/providers/user/user_auth_provider.dart';
import 'package:techtalk/core/constants/slack_notification_type.enum.dart';
import 'package:techtalk/core/services/slack_notification_service.dart' as noti;
import 'package:techtalk/features/user/user.dart';
import 'package:techtalk/presentation/pages/youtube/detail/constant/youtube_play_state.enum.dart';

/// PodPlayer 기반 YouTube 플레이어 Notifier
/// youtube_player_iframe의 iOS 호환성 문제를 우회하기 위해 사용
class YoutubePodPlayerNotifier extends ChangeNotifier
    with WidgetsBindingObserver {
  final String videoId;

  YoutubePodPlayerNotifier(this.videoId,
      {PodPlayerController? controller,
      this.writeHistory,
      int startSeconds = 0})
      : positionSeconds = startSeconds {
    if (writeHistory != null) WidgetsBinding.instance.addObserver(this);
    _onInit(controller);
  }

  final Future<void> Function(YoutubeWatchHistory)? writeHistory;
  int positionSeconds;
  DateTime? _playedAt;
  final _sinceSave = Stopwatch()..start();
  YoutubeWatchHistory? _lastSave;

  /// PodPlayer 컨트롤러
  PodPlayerController? podController;

  /// 초기화 완료 여부
  bool isInitialized = false;

  /// 초기화 에러
  String? initError;

  /// 재생 상태
  YoutubePlayState state = YoutubePlayState.unStarted;

  /// 영상 로드 완료 여부
  bool hasYoutubePlayerCued = false;
  bool showEmbeddedPlayer = false;
  InAppWebViewController? embeddedController;
  bool _disposed = false;
  bool _recordedPlayback = false;
  bool _pauseRequested = false;

  bool get shouldAutoplay => !_pauseRequested;

  void _onInit(PodPlayerController? initialController) async {
    log('[Pod Player] _onInit 시작 - videoId: $videoId');

    try {
      final controller = initialController ??
          PodPlayerController(
            playVideoFrom: PlayVideoFrom.youtube(
              'https://www.youtube.com/watch?v=$videoId',
            ),
            podPlayerConfig: const PodPlayerConfig(
              autoPlay: false,
              isLooping: false,
            ),
          );

      podController = controller;

      await controller.initialise().timeout(const Duration(seconds: 15));
      if (_disposed) return;
      log('[Pod Player] 컨트롤러 초기화 완료');

      // iOS에서 autoPlay가 작동하지 않을 수 있으므로 명시적으로 play() 호출
      controller.addListener(() {
        if (_disposed || showEmbeddedPlayer || state.isExceptionState) return;
        final value = controller.videoPlayerValue;
        if (value?.hasError == true) {
          useEmbeddedPlayer();
        } else if (controller.isVideoPlaying && !controller.isVideoBuffering) {
          recordPlayback();
          if (value != null) updatePosition(value.position.inSeconds);
        } else if (value != null && _playedAt != null) {
          if (value.isCompleted) {
            finishPlayback();
          } else if (!value.isBuffering && !value.isPlaying) {
            pauseHistory(value.position.inSeconds);
          }
        }
      });

      isInitialized = true;
      state = YoutubePlayState.cued;
      hasYoutubePlayerCued = true;

      if (positionSeconds > 0)
        await controller.videoSeekTo(Duration(seconds: positionSeconds));
      if (_disposed) return;
      if (shouldAutoplay) controller.play();
      notifyListeners();

      log('[Pod Player] _onInit 완료');
    } catch (e) {
      log('[Pod Player] 초기화 에러: $e');
      initError = e.toString();
      useEmbeddedPlayer();
    }
  }

  void useEmbeddedPlayer() {
    if (_disposed || showEmbeddedPlayer || state.isExceptionState) return;
    if (isInitialized) podController?.pause();
    showEmbeddedPlayer = true;
    isInitialized = false;
    hasYoutubePlayerCued = false;
    state = YoutubePlayState.unStarted;
    notifyListeners();
  }

  void embeddedReady() {
    if (_disposed || !showEmbeddedPlayer) return;
    hasYoutubePlayerCued = true;
    notifyListeners();
  }

  void embeddedFailed() {
    if (_disposed || !showEmbeddedPlayer) return;
    showEmbeddedPlayer = false;
    hasYoutubePlayerCued = false;
    embeddedController = null;
    state = YoutubePlayState.errorOccured;
    notifyListeners();
  }

  Future<void> seekTo(Duration timestamp) async {
    if (_disposed) return;
    if (showEmbeddedPlayer) {
      await embeddedController?.evaluateJavascript(
        source: 'player.seekTo(${timestamp.inMilliseconds / 1000},true)',
      );
    } else if (isInitialized) {
      await podController?.videoSeekTo(timestamp);
    }
  }

  Future<void> pause() async {
    if (_disposed) return;
    _pauseRequested = true;
    if (showEmbeddedPlayer) {
      if (hasYoutubePlayerCued) {
        await embeddedController?.evaluateJavascript(
          source: 'player.pauseVideo()',
        );
      }
    } else if (isInitialized) {
      podController?.pause();
    }
  }

  void recordPlayback() {
    if (_disposed) return;
    if (state != YoutubePlayState.playing) {
      _playedAt = DateTime.timestamp();
      state = YoutubePlayState.playing;
      _save();
    }
    if (_recordedPlayback) return;
    _recordedPlayback = true;
    state = YoutubePlayState.playing;

    unawaited(
      noti.SlackNotificationService.sendNotification(
        type: SlackNotificationType.event,
        message: '영상을 시청하고 있어요',
      ),
    );
  }

  void updatePosition(int seconds) {
    if (_disposed || state != YoutubePlayState.playing || seconds < 0) return;
    positionSeconds = seconds;
    if (_sinceSave.elapsed >= const Duration(seconds: 15)) _save();
  }

  void pauseHistory(int seconds) {
    if (state != YoutubePlayState.playing) return;
    updatePosition(seconds);
    state = YoutubePlayState.paused;
    _save();
  }

  void finishPlayback() {
    if (_playedAt == null) return;
    state = YoutubePlayState.ended;
    _save();
  }

  void _save() {
    final write = writeHistory;
    final playedAt = _playedAt;
    if (write == null || playedAt == null) return;
    final completed = state == YoutubePlayState.ended;
    final previous = _lastSave;
    if (previous?.watchedAt == playedAt &&
        previous?.positionSeconds == positionSeconds &&
        previous?.completed == completed) return;
    final entry = YoutubeWatchHistory(
        id: videoId,
        watchedAt: playedAt,
        positionSeconds: positionSeconds,
        completed: completed);
    _lastSave = entry;
    _sinceSave.reset();
    unawaited(write(entry).catchError((Object error) {
      if (identical(entry, _lastSave)) _lastSave = null;
      log('시청 기록 업데이트 실패: $error');
    }));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _save();
  }

  @override
  void dispose() {
    if (writeHistory != null) WidgetsBinding.instance.removeObserver(this);
    _save();
    _disposed = true;
    podController?.dispose();
    super.dispose();
  }
}

final _writerProvider = Provider.autoDispose.family<
    Future<void> Function(YoutubeWatchHistory),
    ({String uid, String videoId})>((ref, key) {
  DateTime? latest;
  return (entry) async {
    if (latest?.isAfter(entry.watchedAt) ?? false) return;
    latest = entry.watchedAt;
    (await userRepository.updateYoutubeWatchHistory(key.uid, entry))
        .getOrThrow();
  };
});

final youtubePodPlayerProvider =
    AutoDisposeChangeNotifierProviderFamily<YoutubePodPlayerNotifier, String>(
  (ref, videoId) {
    final uid = ref.read(userAuthProvider)?.uid;
    return YoutubePodPlayerNotifier(
      videoId,
      startSeconds: ref.watch(youtubeDetailRouteArgProvider).startSeconds,
      writeHistory: uid == null
          ? null
          : ref.watch(_writerProvider((uid: uid, videoId: videoId))),
    );
  },
  dependencies: [youtubeDetailRouteArgProvider, _writerProvider],
);
