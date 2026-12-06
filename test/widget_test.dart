import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:techtalk/features/user/repositories/entities/youtube_watch_history.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:easy_localization/src/localization.dart';
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:techtalk/app/style/app_color.dart';
import 'package:techtalk/features/user/data_source/remote/models/watched_youtube_content_model.dart';
import 'package:techtalk/features/youtube/index.dart';
import 'package:techtalk/presentation/pages/home/home_page.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_detail_route_arg_provider.dart';
import 'package:techtalk/presentation/pages/youtube/detail/providers/youtube_main_info_provider.dart';

class _VideoInfo extends YoutubeMainInfo {
  _VideoInfo(this.duration);
  final Duration duration;

  @override
  Future<YoutubeMainEntity> build(String contentId) async => YoutubeMainEntity(
        id: contentId,
        thumbnailImgUrl: 'https://example.com/video.jpg',
        contentsTitle: 'Flutter에서 긴 제목의 유튜브 영상을 이어서 보는 방법',
        channel: ChannelEntity(id: 'c', name: '테크톡 채널'),
        relatedSkillIds: {},
        relatedJobs: {},
        techtalkUploadDate: DateTime(2025),
        videoPublishDate: DateTime(2025),
        videoDuration: duration,
      );
}

void main() {
  final date = DateTime(2025);
  final legacy = WatchedYoutubeModel.fromJson(
      {'id': 'v', 'watched_at': Timestamp.fromDate(date)}).toEntity();
  final watched =
      YoutubeWatchHistory(id: 'v', watchedAt: date, positionSeconds: 37);
  final completed = YoutubeWatchHistory(
      id: 'v', watchedAt: date, positionSeconds: 120, completed: true);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('pretendard')
      ..addFont(
          rootBundle.load('assets/fonts/pretendard/Pretendard-Regular.otf'));
    await fonts.load();
    Localization.load(const Locale('ko'),
        translations: Translations(jsonDecode(
            File('assets/translations/ko.json').readAsStringSync())));
  });
  for (final (name, history, duration, width, scale) in [
    ('resume', watched, 120, 390.0, 1.0),
    ('large text', watched, 120, 320.0, 2.0),
    ('unknown duration', watched, 0, 390.0, 1.0),
    ('legacy', legacy, 120, 390.0, 1.0),
    ('completed', completed, 120, 390.0, 1.0),
    ('empty', null, 120, 390.0, 1.0),
  ]) {
    testWidgets(name, (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder);
      final pixel = recorder.endRecording().toImageSync(1, 1);
      PaintingBinding.instance.imageCache.putIfAbsent(
        const NetworkImage('https://example.com/video.jpg'),
        () =>
            OneFrameImageStreamCompleter(Future.value(ImageInfo(image: pixel))),
      );
      YoutubeDetailArg? opened;
      final router = GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
                    body: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: const [RecentYoutubeCard(uid: 'user')],
                ))),
        GoRoute(
            path: '/youtube-detail/:id',
            builder: (context, state) {
              opened = state.extra as YoutubeDetailArg;
              return const SizedBox();
            }),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
          overrides: [
            latestYoutubeHistoryProvider('user')
                .overrideWith((ref) => Stream.value(history)),
            youtubeMainInfoProvider('v')
                .overrideWith(() => _VideoInfo(Duration(seconds: duration))),
          ],
          child: MaterialApp.router(
              routerConfig: router,
              theme: ThemeData(extensions: [AppColor()]),
              builder: (context, child) {
                AppColor.init(context);
                return MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!);
              })));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (history == null || history.completed) {
        // No history or a finished video: the card and its spacing are hidden.
        expect(find.text('이어서 보기'), findsNothing);
        expect(find.text('최근 시청한 영상'), findsNothing);
        expect(find.byType(InkWell), findsNothing);
        return;
      }
      final resumes = history.positionSeconds > 0;
      final label = find.text(resumes ? '이어서 보기' : '최근 시청한 영상');
      expect(label, findsOneWidget);
      expect(find.byType(LinearProgressIndicator),
          resumes && duration > 0 ? findsOneWidget : findsNothing);
      if (resumes && duration > 0) {
        final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(bar.value, history.positionSeconds / duration);
        expect(bar.borderRadius, BorderRadius.circular(bar.minHeight! / 2));
      }
      final size = tester.getSize(find.byType(RecentYoutubeCard));
      debugPrint('$name: ${size.width} × ${size.height} dp');
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(opened?.contentId, 'v');
      expect(opened?.startSeconds, history.positionSeconds);
    });
  }
}
