import 'dart:async';
import 'dart:developer';

import 'package:flutter/cupertino.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:pod_player/pod_player.dart';
import 'package:techtalk/core/constants/slack_notification_type.enum.dart';
import 'package:techtalk/core/services/slack_notification_service.dart' as noti;
import 'package:techtalk/features/user/user.dart';
import 'package:techtalk/presentation/pages/youtube/detail/constant/youtube_play_state.enum.dart';

/// PodPlayer 기반 YouTube 플레이어 Notifier
/// youtube_player_iframe의 iOS 호환성 문제를 우회하기 위해 사용
class YoutubePodPlayerNotifier extends ChangeNotifier {
  final String videoId;

  YoutubePodPlayerNotifier(this.videoId, {PodPlayerController? controller}) {
    _onInit(controller);
  }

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
        if (controller.videoPlayerValue?.hasError == true) {
          useEmbeddedPlayer();
        } else if (controller.isVideoPlaying && !controller.isVideoBuffering) {
          recordPlayback();
        }
      });

      isInitialized = true;
      state = YoutubePlayState.cued;
      hasYoutubePlayerCued = true;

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
    if (_disposed || _recordedPlayback) return;
    _recordedPlayback = true;
    state = YoutubePlayState.playing;
    unawaited(_updateWatchedHistory(videoId));
    unawaited(
      noti.SlackNotificationService.sendNotification(
        type: SlackNotificationType.event,
        message: '영상을 시청하고 있어요',
      ),
    );
  }

  /// 시청 기록 업데이트
  Future<void> _updateWatchedHistory(String contentId) async {
    final response = await userRepository.updateYoutubeWatchHistory(contentId);
    response.fold(
      onSuccess: (_) {
        log('시청 기록 업데이트 성공');
      },
      onFailure: (e) {
        log('시청 기록 업데이트 실패 : $e');
      },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    podController?.dispose();
    super.dispose();
  }
}

final youtubePodPlayerProvider =
    AutoDisposeChangeNotifierProviderFamily<YoutubePodPlayerNotifier, String>(
        (ref, videoId) {
  final vm = YoutubePodPlayerNotifier(videoId);
  return vm;
});
