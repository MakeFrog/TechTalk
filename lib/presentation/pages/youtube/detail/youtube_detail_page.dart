import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:bounce_tapper/bounce_tapper.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_layout_grid/flutter_layout_grid.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:techtalk/app/environment/app_version.dart';
import 'package:techtalk/app/localization/locale_keys.g.dart';
import 'package:techtalk/app/style/app_color.dart';
import 'package:techtalk/app/style/app_text_style.dart';
import 'package:techtalk/app/util/app_formatter.dart';
import 'package:techtalk/app/util/app_logger.dart';
import 'package:techtalk/core/index.dart';
import 'package:techtalk/features/youtube/repositories/entities/video_overview_entity.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_detail_route_arg_provider.dart';
import 'package:techtalk/presentation/pages/youtube/detail/widgets/constants/contents_detail_tab_type.enum.dart';
import 'package:techtalk/presentation/pages/youtube/detail/widgets/section_title.dart';
import 'package:techtalk/presentation/pages/youtube/detail/widgets/selectable_qna_box.dart';
import 'package:techtalk/presentation/pages/youtube/detail/widgets/summary_note_foldable_item.dart';
import 'package:techtalk/presentation/pages/youtube/detail/youtube_detail_event.dart';
import 'package:techtalk/presentation/pages/youtube/detail/youtube_detail_state.dart';
import 'package:techtalk/presentation/widgets/common/box/async_skeleton_widget_builder.dart';
import 'package:techtalk/presentation/widgets/common/box/filled_text_box.dart';
import 'package:techtalk/presentation/widgets/common/button/all_button.dart';
import 'package:techtalk/presentation/widgets/common/button/book_mark_button.dart';
import 'package:techtalk/presentation/widgets/common/chip/outlined_chip.dart';
import 'package:techtalk/presentation/widgets/common/common.dart';
import 'package:techtalk/presentation/widgets/common/grid_view/expandable_youtube_content_grid_view.dart';
import 'package:techtalk/presentation/widgets/common/tab_bar/techtalk_tab_bar.dart';
import 'package:pod_player/pod_player.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_pod_player_provider.dart';
import 'package:url_launcher/url_launcher.dart';

part 'widgets/app_bar.p.dart';
part 'widgets/bottom_floating_View.p.dart';
part 'widgets/content_info_view.p.dart';
part 'widgets/embedded_youtube_player.p.dart';
part 'widgets/interview_tab_view.p.dart';
part 'widgets/scaffold.p.dart';
part 'widgets/summary_tab_view.p.dart';
part 'widgets/tab_bar.p.dart';
part 'widgets/youtube_player_place_holder.p.dart';

class YoutubeDetailPage extends ConsumerStatefulWidget with YoutubeDetailEvent {
  const YoutubeDetailPage({super.key, required this.argument});

  final YoutubeDetailArg argument;

  @override
  ConsumerState createState() => _YoutubeDetailPageState();

  static const double tabBarHeight = 48;
}

class _YoutubeDetailPageState extends ConsumerState<YoutubeDetailPage>
    with YoutubeDetailEvent, YoutubeDetailState {
  @override
  Widget build(BuildContext context) {
    return HookBuilder(
      builder: (context) {
        final tabController = useTabController(initialLength: 2);
        return _Scaffold(
          argOverride:
              youtubeDetailRouteArgProvider.overrideWithValue(widget.argument),
          appBar: const _AppBar(),
          youtubePlayerPlaceHolder: const _YoutubePlayerPlaceHolder(),
          contentInfoView: const _ContentInfoView(),
          tabBar: _TabBar(
            controller: tabController,
          ),
          summaryTabView: const _SummaryTabView(),
          interviewTabView: const _InterviewTabView(),
          bottomFloatingView: const _BottomFloatingView(),
          tabController: tabController,
        );
      },
    );
  }

  @override
  void initState() {
    setOrientation();
    super.initState();
  }

  @override
  void dispose() {
    setOrientation();
    super.dispose();

    /// [NOTE]
    /// player가 전체 모드가 활성화된 상태에서
    /// 화면을 이탈하면 iframe에 캐시가 남아 있어
    /// 다른 콘텐츠에 진입할 때 전체모드가 활성화된 상태로 진입하는 이슈가 존재.
    /// 해당 위젯을 pop할 때 orientation을 재설정해주는 로직 고려
    ///
  }
}
