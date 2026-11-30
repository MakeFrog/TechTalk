part of 'youtube_repository_impl.dart';

/* Top level 호출문 / [getRelatedVideo]에서 사용됨 */
Future<List<Video>?> _fetchRelatedVideos(Video video) async {
  final relatedVideosList =
      await AppYoutubeExplode.getInstance().videos.getRelatedVideos(video);

  return relatedVideosList?.toList();
}

Future<Video> _fetchVideo(String contentId) async {
  final response = await AppYoutubeExplode.getInstance().videos.get(contentId);
  return response;
}

Future<Channel> _fetchChannel(String contentId) async {
  // _youtubeApiDataSource.channels.get(video.channelId),
  final response =
      await AppYoutubeExplode.getInstance().channels.get(contentId);
  return response;
}

Future<ClosedCaptionManifest> _fetchCaptionManifest(String contentId) async {
  final response = await AppYoutubeExplode.getInstance()
      .videos
      .closedCaptions
      .getManifest(contentId, formats: [ClosedCaptionFormat.srv3]);

  log('[Caption] Manifest 트랙 수: ${response.tracks.length}');

  return response;
}

/// 여러 자막 트랙을 시도하며 성공하면 반환
Future<ClosedCaptionTrack> _fetchCaptionTrackWithFallback({
  required List<ClosedCaptionTrackInfo> tracks,
}) async {
  for (final track in tracks) {
    try {
      final response = await AppYoutubeExplode.getInstance()
          .videos
          .closedCaptions
          .get(track);
      if (response.captions.isNotEmpty) return response;
    } catch (e) {
      log('[Caption] 트랙 실패: ${track.language.name} - $e');
      continue;
    }
  }

  // 모든 트랙이 실패한 경우
  throw const YtNoCaptionException();
}
