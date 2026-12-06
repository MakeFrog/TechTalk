part of '../home_page.dart';

final latestYoutubeHistoryProvider =
    StreamProvider.autoDispose.family<YoutubeWatchHistory?, String>(
  (ref, uid) => userRepository.watchLatestYoutubeHistory(uid),
);

class RecentYoutubeCard extends ConsumerWidget {
  const RecentYoutubeCard({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(latestYoutubeHistoryProvider(uid)).asData?.value;
    if (history == null || history.completed) return const SizedBox.shrink();
    final video = ref.watch(youtubeMainInfoProvider(history.id)).asData?.value;
    if (video == null) return const SizedBox.shrink();

    final duration = video.videoDuration.inSeconds;
    final seconds = history.resumeSeconds(video.videoDuration);
    final title = tr(
      seconds > 0
          ? LocaleKeys.home_continueWatching
          : LocaleKeys.home_recentlyWatched,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Material(
        color: AppColor.of.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => YoutubeDetailRoute(
            YoutubeDetailArg.entryFromMainList(
              overView: video,
              startSeconds: seconds,
            ),
          ).push(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.play_circle_fill,
                      color: AppColor.of.brand3,
                      size: 20,
                    ),
                    const Gap(6),
                    Expanded(child: Text(title, style: AppTextStyle.title2)),
                    if (seconds > 0)
                      Text(
                        AppFormatter.formatDurationTommssOrHHmmss(
                          Duration(seconds: seconds),
                        ),
                        style: AppTextStyle.body3
                            .copyWith(color: AppColor.of.gray5),
                      ),
                  ],
                ),
                const Gap(8),
                YoutubeContentSmallItemView(
                  videoId: video.id,
                  thumbnailImgUrl: video.thumbnailImgUrl,
                  title: video.contentsTitle,
                  channelName: video.channel.name,
                ),
                if (seconds > 0 && duration > 0) ...[
                  const Gap(8),
                  LinearProgressIndicator(
                    value: seconds / duration,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(2),
                    color: AppColor.of.brand3,
                    backgroundColor: AppColor.of.gray1,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
