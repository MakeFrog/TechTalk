import 'dart:developer';

import 'package:chat_gpt_sdk/chat_gpt_sdk.dart';
import 'package:dart_openai/dart_openai.dart' as forWhisper;
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:techtalk/app/di/app_binding.dart';
import 'package:techtalk/app/environment/environment.enum.dart';
import 'package:techtalk/app/network/openai_auth_service.dart';
import 'package:techtalk/app/notification/app_local_notification.dart';
import 'package:techtalk/core/modules/device/app_device.dart';
import 'package:techtalk/core/modules/local/app_local.dart';

/// OpenAI SDK 초기 토큰 자리표시자.
/// 실제 인증은 [OpenAIAuthService] 가 Firebase ID Token 으로 매번 갱신해서 주입한다.
/// (SDK 가 빈 문자열 토큰을 거부하므로 placeholder 가 필요)
const String _kOpenAIInitTokenPlaceholder = 'pending-firebase-id-token';

class Flavor {
  Flavor._();

  static final Flavor _instance = Flavor._();
  static late Environment _env;

  static Flavor get instance => _instance;

  static Environment get env => _env;

  static void initialize(Environment type) {
    _env = type;
  }

  /// [env]에 따라 어플리케이션 초기 설정을 진행한다.
  Future<void> setup() async {
    WidgetsFlutterBinding.ensureInitialized();

    final rootIsolateToken = RootIsolateToken.instance;
    if (rootIsolateToken != null) {
      BackgroundIsolateBinaryMessenger.ensureInitialized(rootIsolateToken);
    }

    final option = env.firebaseOption;

    /// LocalStorage Hive 초기화

    await AppLocal.initHive();
    // AppLocal.clearAllLocalStorage();

    /// FireBase 초기화
    await Firebase.initializeApp(
      options: option,
    );

    try {
      await AppDevice.init();
    } catch (e) {
      log('디바이스 정보 호출 실패 :$e');
    }

    try {
      await AppLocalNotification().initialize();
    } catch (e) {
      print('Local Notification 초기화 실패 :$e');
    }

    /// OpenAI SDK 들을 Cloud Functions 프록시로 라우팅한다.
    /// - apiUrl/baseUrl: 프록시 엔드포인트 (서버에서 진짜 OPENAI_KEY 로 forward)
    /// - token: 자리표시자. 이후 [OpenAIAuthService] 가 Firebase ID Token 으로 교체한다.
    ///
    /// 두 SDK 의 URL 조립 방식이 달라서 base 값을 따로 넘긴다:
    /// - `dart_openai` 는 `/v1` 을 자동 prepend → 루트만 전달 (`openAiProxyBaseUrl`)
    /// - `chat_gpt_sdk` 는 path 를 그대로 이어붙임 → `/v1/` 포함 전달 (`openAiProxyApiUrl`)
    OpenAI.instance.build(
      token: _kOpenAIInitTokenPlaceholder,
      apiUrl: env.openAiProxyApiUrl,
      baseOption: HttpSetup(
        receiveTimeout: const Duration(seconds: 60),
        connectTimeout: const Duration(seconds: 60),
      ),
      enableLog: kDebugMode,
    );

    forWhisper.OpenAI.baseUrl = env.openAiProxyBaseUrl;
    forWhisper.OpenAI.apiKey = _kOpenAIInitTokenPlaceholder;
    forWhisper.OpenAI.requestsTimeOut = const Duration(seconds: 90);

    try {
      await OpenAIAuthService.init();
    } catch (e) {
      log('OpenAIAuthService 초기화 실패: $e');
    }

    /// 앱 DI 실행
    await AppBinder.init();

    await EasyLocalization.ensureInitialized();

    await FirebaseAnalytics.instance
        .setAnalyticsCollectionEnabled(_env == Environment.prod ? true : false);
    if (_env == Environment.prod) {
      await FirebaseAnalytics.instance.logAppOpen();
    }
  }
}
