import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:techtalk/app/environment/firebase/firebase_options.dart'
    as prod_firebase;
import 'package:techtalk/app/environment/firebase/firebase_options_dev.dart'
    as dev_firebase;

enum Environment {
  dev(type: "DEV"),
  prod(type: "PROD");

  final String type;

  const Environment({
    required this.type,
  });

  /// Cloud Functions 프록시 루트 URL (path 끝에 `/v1` 없음).
  ///
  /// `dart_openai` 의 `OpenAI.baseUrl` 은 SDK 내부에서 `/v1` 을 자동으로 prepend 하므로
  /// 여기서는 루트만 지정한다. → 최종 URL: `<root>/v1/audio/transcriptions` 등.
  String get openAiProxyBaseUrl => switch (this) {
        dev =>
          'https://asia-northeast3-techtalk-dev-33.cloudfunctions.net/openaiProxy',
        prod =>
          'https://asia-northeast3-techtalk-prod-32.cloudfunctions.net/openaiProxy',
      };

  /// `chat_gpt_sdk` 의 `apiUrl` 용. SDK 가 path 를 그대로 이어붙이므로 `/v1/` 까지 포함한다.
  /// → 최종 URL: `<apiUrl>chat/completions` 등.
  String get openAiProxyApiUrl {
    const useVercelChatProxy = bool.fromEnvironment(
      'TECHTALK_USE_VERCEL_CHAT_PROXY',
      defaultValue: true,
    );
    if (this == prod && useVercelChatProxy) {
      return 'https://techtalk-xi.vercel.app/api/ai/v1/';
    }
    return '$openAiProxyBaseUrl/v1/';
  }

  // These hashes control visibility of the operator actions in the client UI.
  static const _operatorUidHashes = {
    '102f5d56fd3de99fe95f73212c95e0a3b97fc657c0f5e1f9c920eb8f15d4480a',
    '44dca3d8641b4e85c26dab1d2af991da80c282578ad60e9208352618b3334c2b',
    'd30d9cb96ed17779a34a215e81e1dd1ad0a68b25b4800deea463a5b29860a0e9',
    'e949946b815962bdaff4231836081d5416816acaf297f3a42b263c7499dd9bd9',
    'edf09179c958ef89906b8981af786e0801e8052e43048a079612be48d6055420',
    'f90ce04d910a1c3b5c10753abb461aaf4ef68cf06bb175ba5b4b3e20b31ab830',
  };

  bool isOperator(String? uid) =>
      uid != null &&
      uid.isNotEmpty &&
      _operatorUidHashes.contains(sha256.convert(utf8.encode(uid)).toString());

  FirebaseOptions get firebaseOption => switch (this) {
        prod => prod_firebase.DefaultFirebaseOptions.currentPlatform,
        dev => dev_firebase.DefaultFirebaseOptions.currentPlatform,
      };
}
