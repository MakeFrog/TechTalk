import 'dart:async';
import 'dart:developer';

import 'package:chat_gpt_sdk/chat_gpt_sdk.dart' as chatgpt;
import 'package:dart_openai/dart_openai.dart' as forWhisper;
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// OpenAI 호출을 Cloud Functions 프록시로 라우팅할 때 필요한 인증 헤더를 관리한다.
///
/// 프록시는 두 가지 헤더로 호출자를 식별한다:
/// - `Authorization: Bearer <Firebase ID Token>`  → `admin.auth().verifyIdToken`
/// - `X-Firebase-AppCheck: <App Check Token>`    → `admin.appCheck().verifyToken`
///
/// 두 토큰 모두 ~1시간 후 만료되므로 다음 두 경로로 갱신값을 SDK 에 반영한다.
/// - Firebase Auth `idTokenChanges()` 스트림: ID Token 갱신 시 자동 호출
/// - 본 서비스가 주기 타이머로 App Check 토큰을 선제 재발급
class OpenAIAuthService {
  OpenAIAuthService._();

  static String? _appCheckToken;
  static Timer? _appCheckRefreshTimer;
  static StreamSubscription<User?>? _idTokenSub;

  /// 앱 부팅 시 1회 호출. App Check 활성화 + 토큰 동기화 시작.
  ///
  /// debug 빌드(시뮬레이터/에뮬레이터/개발 빌드)는 App Attest / Play Integrity 가 동작하지 않으므로
  /// debug provider 로 자동 전환된다. 발급된 debug token 은 콘솔에 출력되며,
  /// Firebase Console → App Check → 디버그 토큰 관리에 등록해야 해당 기기에서만 호출이 통과한다.
  static Future<void> init() async {
    await FirebaseAppCheck.instance.activate(
      appleProvider:
          kDebugMode ? AppleProvider.debug : AppleProvider.appAttest,
      androidProvider: kDebugMode
          ? AndroidProvider.debug
          : AndroidProvider.playIntegrity,
    );

    chatgpt.extraHeadersProvider = _buildExtraHeaders;

    _idTokenSub = FirebaseAuth.instance.idTokenChanges().listen(
      _onIdTokenChanged,
      onError: (Object e) => log('[OpenAIAuth] idTokenChanges error: $e'),
    );

    await _refreshAppCheckToken();
    _appCheckRefreshTimer?.cancel();
    _appCheckRefreshTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => _refreshAppCheckToken(),
    );

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      await _onIdTokenChanged(currentUser);
    }
  }

  static Future<void> dispose() async {
    _appCheckRefreshTimer?.cancel();
    _appCheckRefreshTimer = null;
    await _idTokenSub?.cancel();
    _idTokenSub = null;
  }

  /// 호출 직전에 토큰 신선도를 보장하고 싶을 때 사용. (긴 SSE 스트림 직전 등)
  static Future<void> ensureFreshTokens({bool forceRefresh = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('AI request requires a signed-in user');
    final tokens = await Future.wait([
      user.getIdToken(forceRefresh),
      FirebaseAppCheck.instance.getToken(forceRefresh),
    ]);
    final idToken = tokens.first;
    final appCheckToken = tokens.last;
    if (idToken == null || idToken.isEmpty ||
        appCheckToken == null || appCheckToken.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw StateError('AI request authentication unavailable');
    }

    _appCheckToken = appCheckToken;
    chatgpt.extraHeadersProvider = _buildExtraHeaders;
    chatgpt.OpenAI.instance.setToken(idToken);
    forWhisper.OpenAI.apiKey = idToken;
    _applyAppCheckTokenToDartOpenAI();
  }

  static Future<void> _refreshAppCheckToken() async {
    try {
      final token = await FirebaseAppCheck.instance.getToken();
      _appCheckToken = token;
      _applyAppCheckTokenToDartOpenAI();
    } catch (e) {
      log('[OpenAIAuth] AppCheck token fetch failed: $e');
    }
  }

  static Future<void> _onIdTokenChanged(User? user) async {
    if (user == null) {
      chatgpt.OpenAI.instance.setToken('');
      forWhisper.OpenAI.apiKey = '';
      return;
    }
    try {
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return;
      chatgpt.OpenAI.instance.setToken(idToken);
      forWhisper.OpenAI.apiKey = idToken;
    } catch (e) {
      log('[OpenAIAuth] ID token fetch failed: $e');
    }
  }

  static Map<String, String> _buildExtraHeaders() {
    final token = _appCheckToken;
    if (token == null || token.isEmpty) return const {};
    return {'X-Firebase-AppCheck': token};
  }

  static void _applyAppCheckTokenToDartOpenAI() {
    final token = _appCheckToken;
    if (token == null || token.isEmpty) return;
    forWhisper.OpenAI.includeHeaders({'X-Firebase-AppCheck': token});
  }
}
