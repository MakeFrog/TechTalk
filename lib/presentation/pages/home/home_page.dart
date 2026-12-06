import 'package:flutter/material.dart';
import 'package:techtalk/app/router/router.dart';
import 'package:techtalk/app/util/app_formatter.dart';
import 'package:techtalk/features/user/user.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_detail_route_arg_provider.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_main_info_provider.dart';
import 'package:techtalk/presentation/widgets/common/item/youtube_content_small_item_view.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:techtalk/app/environment/app_version.dart';
import 'package:techtalk/app/localization/locale_keys.g.dart';
import 'package:techtalk/app/style/app_color.dart';
import 'package:techtalk/app/style/app_text_style.dart';
import 'package:techtalk/core/index.dart';
import 'package:techtalk/features/chat/chat.dart';
import 'package:techtalk/presentation/pages/home/home_event.dart';
import 'package:techtalk/presentation/pages/home/widgets/proficiency_interview_card.dart';
import 'package:techtalk/presentation/pages/home/widgets/cheer_up_message_card.dart';
import 'package:techtalk/presentation/pages/home/widgets/common_interview_card.dart';
import 'package:techtalk/presentation/pages/home/widgets/home_state.dart';
import 'package:techtalk/presentation/pages/home/widgets/interview_indicator_card.dart';
import 'package:techtalk/presentation/widgets/base/base_page.dart';
import 'package:techtalk/presentation/widgets/base/controller_holder.dart';
import 'package:techtalk/presentation/widgets/common/common.dart';

part 'widgets/youtube_content_feature_card.p.dart';
part 'widgets/youtube_interview_card.p.dart';
part 'widgets/new_feature_card.p.dart';
part 'widgets/recent_youtube_card.p.dart';

class HomePage extends BasePage with HomeState, HomeEvent {
  const HomePage({super.key});

  @override
  void onInit(WidgetRef ref) async {
    super.onInit(ref);

    await requestNotificationPermission(ref);
  }

  @override
  Widget buildPage(BuildContext context, WidgetRef ref) {
    useAutomaticKeepAlive();
    final scrollController = useScrollController();

    return ControllerHolder<ScrollController>(
      controller: scrollController,
      child: userAsync(ref).when(
        data: (user) {
          return ListView(
            controller: scrollController,
            physics: const ScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            children: [
              if (AppVersion().isOnReview)
                const CheerUpMessageCard()
              else ...[
                const _NewFeatureCard(),
                if (user != null) RecentYoutubeCard(uid: user.uid),
              ],
              const Gap(16),
              const CommonInterviewCard(),
              const Gap(16),
              const ProficiencyInterviewCard(),
              if (!AppVersion().isOnReview) ...[
                const Gap(16),
                const _YoutubeInterviewCard(),
              ],
              const Gap(48)
            ],
          );
        },
        error: (e, __) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ExceptionIndicator(
                title: tr(LocaleKeys.home_error_title),
                subTitle: tr(LocaleKeys.home_error_description),
              ),
              FilledButton(
                onPressed: () => onRetryBtnTapped(ref),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 34,
                    vertical: 14,
                  ),
                ),
                child: Text(tr(LocaleKeys.home_error_retryButton)),
              )
            ],
          ),
        ),
        loading: () => const Center(
          child: CircularProgressIndicator(),
        ),
      ),
    );
  }

  @override
  bool get canPop => false;

  @override
  Color? get screenBackgroundColor => AppColor.of.background1;

  @override
  Color? get unSafeAreaColor => AppColor.of.background1;

  @override
  PreferredSizeWidget? buildAppBar(BuildContext context, WidgetRef ref) =>
      AppBar(
        backgroundColor: AppColor.of.background1,
        title: SvgPicture.asset(
          Assets.iconsTechTalkLogo,
          height: 26,
        ),
      );
}
