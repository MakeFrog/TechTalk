part of '../youtube_detail_page.dart';

class _EmbeddedYoutubePlayer extends HookWidget {
  const _EmbeddedYoutubePlayer({super.key, required this.player});

  final YoutubePodPlayerNotifier player;

  @override
  Widget build(BuildContext context) {
    final packageInfo = useFuture(useMemoized(PackageInfo.fromPlatform));
    final eventNonce = useMemoized(() {
      final random = Random.secure();
      return base64UrlEncode(List.generate(16, (_) => random.nextInt(256)));
    }, [player]);
    final timer = useRef<Timer?>(null);
    void waitForPlayer() {
      timer.value?.cancel();
      timer.value = Timer(const Duration(seconds: 15), player.embeddedFailed);
    }

    useEffect(() {
      waitForPlayer();
      return () => timer.value?.cancel();
    }, [player]);

    final startSeconds = useMemoized(() => player.positionSeconds, [player]);
    final appId = packageInfo.data?.packageName;
    if (appId == null) return const ColoredBox(color: Colors.black);
    if (!RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(player.videoId)) {
      return const ColoredBox(color: Colors.black);
    }
    final origin = Uri.https(appId, '/').origin;
    final videoId = jsonEncode(player.videoId);
    final originValue = jsonEncode(origin);

    return InAppWebView(
      initialData: InAppWebViewInitialData(
        baseUrl: WebUri('$origin/'),
        data: '''<!doctype html>
<html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body,#player{width:100%;height:100%;margin:0;background:#000}</style>
</head><body><div id="player"></div>
<script>
let player;
function send(event) {
  window.flutter_inappwebview.callHandler('playerEvent', '$eventNonce', event);
}
function sendPlayback(event) {
  if (player.getVideoData().video_id === $videoId) {
    send([event, Math.floor(player.getCurrentTime())]);
  }
}
function onYouTubeIframeAPIReady() {
  player = new YT.Player('player', {
    width: '100%', height: '100%', videoId: $videoId,
    playerVars: { start: $startSeconds, playsinline: 1, origin: $originValue, rel: 0 },
    events: {
      onReady: () => send('ready'),
      onStateChange: e => {
        if ([0,1,2].includes(e.data)) sendPlayback('state:' + e.data);
        else send('state:' + e.data);
      },
      onAutoplayBlocked: () => send('autoplayBlocked'),
      onError: e => send('error:' + e.data)
    }
  });
}
setInterval(() => {
  if (player && player.getPlayerState && player.getPlayerState() === 1) sendPlayback('position');
}, 1000);
</script><script src="https://www.youtube.com/iframe_api"></script>
</body></html>''',
      ),
      initialSettings: InAppWebViewSettings(
        allowsInlineMediaPlayback: true,
        mediaPlaybackRequiresUserGesture: false,
        disableHorizontalScroll: true,
        disableVerticalScroll: true,
        useShouldOverrideUrlLoading: true,
      ),
      shouldOverrideUrlLoading: (_, action) async {
        if (!action.isForMainFrame) return NavigationActionPolicy.ALLOW;
        final url = action.request.url;
        return url?.scheme == 'https' && url?.host == appId
            ? NavigationActionPolicy.ALLOW
            : NavigationActionPolicy.CANCEL;
      },
      onWebViewCreated: (controller) {
        if (!context.mounted) return;
        player.embeddedController = controller;
        controller.addJavaScriptHandler(
          handlerName: 'playerEvent',
          callback: (args) async {
            if (!context.mounted || args.length != 2 || args[0] != eventNonce) {
              return;
            }
            final payload = args[1];
            final event = payload is List && payload.length == 2
                ? payload.first
                : payload;
            final seconds =
                payload is List && payload.length == 2 && payload.last is int
                    ? payload.last as int
                    : 0;
            if (event == 'position') {
              player.updatePosition(seconds);
              return;
            }
            if (event == 'ready') {
              timer.value?.cancel();
              player.embeddedReady();
              if (player.shouldAutoplay &&
                  ModalRoute.isCurrentOf(context) != false) {
                waitForPlayer();
                await controller.evaluateJavascript(
                    source: 'player.playVideo()');
              }
            } else if (event == 'state:1') {
              timer.value?.cancel();
              if (ModalRoute.isCurrentOf(context) == false) {
                await player.pause();
              } else {
                player.recordPlayback();
                player.updatePosition(seconds);
              }
            } else if (event == 'state:3') {
              waitForPlayer();
            } else if (event == 'autoplayBlocked' ||
                event == 'state:2' ||
                event == 'state:0') {
              timer.value?.cancel();
              if (event == 'state:2') player.pauseHistory(seconds);
              if (event == 'state:0') player.finishPlayback();
            } else if (event is String && event.startsWith('error:')) {
              logger.w('YouTube embedded playback $event');
              player.embeddedFailed();
            }
          },
        );
      },
      onReceivedError: (_, request, error) {
        if (context.mounted && request.isForMainFrame == true) {
          logger.w('YouTube embedded WebView: ${error.type}');
          player.embeddedFailed();
        }
      },
    );
  }
}
