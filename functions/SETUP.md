# OpenAI Proxy 셋업 가이드

OpenAI 키를 클라이언트에서 제거하고 Cloud Functions 프록시 + App Check 로 보호하기 위한
사용자(=콘솔/CLI 작업자) 측 절차입니다. 코드 변경은 이미 완료되어 있습니다.

> 작업 순서대로 따라가세요. **각 단계가 끝난 뒤 그 다음으로 이동**해야 합니다.

---

## 0. 사전 확인

```bash
# Firebase CLI 설치/업데이트 (v13 이상 필요)
npm install -g firebase-tools
firebase --version

# 로그인
firebase login

# Node 20 권장 (functions/package.json engines)
node --version   # v20.x 권장
```

> 현재 Node v24 가 설치되어 있어도 deploy 는 가능하지만 `package.json` 의 `engines` 와 맞춰 두면 안전합니다. nvm/asdf 등으로 20 으로 맞춰 두는 걸 권장.

---

## 1. Firebase 프로젝트 확인

`.firebaserc` 에 이미 alias 가 설정되어 있습니다:
```
default → techtalk-prod-32
dev     → techtalk-dev-33
prod    → techtalk-prod-32
```

```bash
firebase use dev    # dev 환경 대상 작업 시
firebase use prod   # prod 환경 대상 작업 시
firebase projects:list
```

---

## 2. App Check 활성화 (가장 중요)

> **이 단계가 없으면 누구나 프록시를 호출할 수 있습니다.** 반드시 dev / prod 둘 다 설정하세요.

### 2-1. Firebase Console → App Check
1. https://console.firebase.google.com/project/techtalk-dev-33/appcheck (dev)
2. https://console.firebase.google.com/project/techtalk-prod-32/appcheck (prod)
3. 등록된 앱 목록에서 **iOS / Android 앱마다** 공급자 선택 후 등록:
   - **iOS**: App Attest 선택. (DeviceCheck 는 fallback 으로만)
     - iOS 14+ 만 App Attest 지원. 그 이하 사용자도 받으려면 DeviceCheck 도 같이 사용.
   - **Android**: Play Integrity 선택.

### 2-2. 디버그 토큰 (시뮬레이터/에뮬레이터/개발 빌드)
App Attest / Play Integrity 는 실기기·서명된 앱에서만 동작합니다. **이미 코드에서 `kDebugMode`
일 때 자동으로 debug provider 로 전환**되도록 처리되어 있어요 (`OpenAIAuthService.init()`).
개발 중 시뮬레이터에서 호출하려면:

1. `flutter run` 실행 시 콘솔/Xcode log 에 출력되는
   `Enter this debug secret into the allow list in the Firebase Console for your project: <UUID>` 를 복사.
2. Firebase Console → App Check → (해당 앱) → ⋮ 메뉴 → **디버그 토큰 관리** → 토큰 추가.
3. 토큰별 이름을 명시적으로 두세요 (예: `haejooo-mac-simulator`).

릴리스 빌드는 자동으로 App Attest / Play Integrity 를 사용하므로 별도 작업 불필요.

### 2-3. (아직 enforce 하지 말 것)
`appCheck().verifyToken()` 은 코드에서 호출되지만, **Firebase 콘솔에서 "API 강제 적용(Enforcement)"
은 아직 켜지 않아도 됩니다.** 프록시는 자체적으로 토큰을 검증하기 때문. (Firestore/Auth/Storage
API 의 enforcement 는 별도 결정사항이며 이번 작업과 무관.)

---

## 3. OPENAI_KEY Secret 등록

**새 OpenAI 키를 발급받은 직후** 이 단계를 진행하세요. 키는 절대 로컬 파일로 저장하지 마세요.

```bash
# dev
firebase use dev
firebase functions:secrets:set OPENAI_KEY
# → 프롬프트에 새 키(sk-…) 붙여넣기

# prod
firebase use prod
firebase functions:secrets:set OPENAI_KEY
# → 동일하게 입력 (dev/prod 키 분리 권장)

# 확인 (값은 노출되지 않고 메타데이터만 보임)
firebase functions:secrets:access OPENAI_KEY --version=latest
```

> **OpenAI Dashboard 권장 설정** (필수):
> - 키별 monthly budget cap: dev `$10`, prod `$50` 정도부터 시작
> - Usage alerts: 50% / 80% / 100%
> - 키 이름: `techtalk-prod-2026-05-cloudfunctions` 처럼 출처 명시

---

## 4. Firestore 보안 규칙

프록시는 사용량 카운터를 `aiUsage` 컬렉션에 기록합니다. 클라이언트가 이 컬렉션을 직접 읽지/쓰지
못하게 막아야 합니다. 기존 `firestore.rules` 에 다음 규칙을 추가하세요.

```javascript
match /aiUsage/{docId} {
  allow read, write: if false;  // 서버(Admin SDK)만 접근
}
```

---

## 5. Functions 배포

> ⚠️ **충돌 회피**: 같은 Firebase 프로젝트에 별도 레포(`~/web/tech-blog-crawl/`) 의 크롤러 functions
> 가 `codebase: "default"` 로 이미 배포되어 있습니다. 이번 레포의 `firebase.json` 은
> **`codebase: "openai-proxy"`** 로 분리되어 있어서 크롤러를 건드리지 않습니다.
> 그래도 deploy 직전 Firebase 가 보여주는 "to be deleted" 목록에 크롤러 함수가 없는지
> **반드시 눈으로 확인**한 뒤 `Y` 를 입력하세요.

```bash
cd functions
npm install
npm run build

# dev 부터
firebase use dev
firebase deploy --only functions:openaiProxy --project techtalk-dev-33

# 검증 후 prod
firebase use prod
firebase deploy --only functions:openaiProxy --project techtalk-prod-32
```

함수 단위 (`--only functions:openaiProxy`) 로 한정해 두면 다른 codebase 의 함수는 절대 영향
받지 않습니다.

배포가 끝나면 다음 URL 이 활성화됩니다:
- dev: `https://asia-northeast3-techtalk-dev-33.cloudfunctions.net/openaiProxy`
- prod: `https://asia-northeast3-techtalk-prod-32.cloudfunctions.net/openaiProxy`

> 이 URL 들은 이미 `lib/app/environment/environment.enum.dart` 의
> `openAiProxyBaseUrl` (루트) / `openAiProxyApiUrl` (`/v1/` 포함) 에 하드코딩되어 있습니다.
> SDK 별 URL 조립 방식 차이 때문에 두 getter 로 분리됨.

---

## 6. 동작 확인

### 6-1. 직접 curl (401 이 나와야 정상)
```bash
curl -i -X POST https://asia-northeast3-techtalk-dev-33.cloudfunctions.net/openaiProxy/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"hi"}]}'
# 기대: 401 "Missing App Check token"
```

이게 401 이 나오는 것이 핵심. 누구나 호출해도 차단된다는 의미입니다.

### 6-2. dev 앱 빌드 (debug token 등록 후)
```bash
flutter run --flavor dev -t lib/app/entrypoints/main_dev.dart
```

- 로그에 `App Check Debug Token: <UUID>` 가 출력되어야 함 → 2-2 절차로 토큰 등록
- 면접 피드백 / YouTube 요약 / Whisper 등 OpenAI 사용 기능을 실행해서 200 응답 확인

### 6-3. 로그 모니터링
```bash
firebase functions:log --only openaiProxy
```
- `Proxy request failed`, `Upstream stream error` 가 있는지 확인
- 한 UID 가 1시간에 너무 많이 호출하지 않는지 확인

---

## 7. 기존 키 폐기 + 잔여 정리

1. ✅ **(이미 완료)** 유출된 기존 OpenAI 키 revoke
2. 새 키가 정상 동작 확인된 후, **`.env` 파일에서 `OPENAPI_KEY`, `GEMINI_API_KEY` 라인 삭제**.
   (코드에서는 이미 더 이상 참조하지 않지만 파일에 남아있으면 다시 leak 위험)
3. `.env` 의 다음 항목들도 잠재적 leak 대상 → **다음 단계 작업으로 이전 예정**:
   - `SLACK_NOTIFICATION_KEY` (webhook 토큰) → Cloud Functions 로 이전 권장
   - `FIREBASE_DEV_ID` / `FIREBASE_PROD_ID` (RTDB ID) → 코드 상수화 가능
   - `OPERATIONS_UUID_LIST` → Firestore `admins` 컬렉션으로 이전 + 보안 규칙

---

## 8. 모니터링 / 운영

- **OpenAI Usage Dashboard**: 일 단위 사용량 추적
- **Cloud Functions 메트릭**: 호출 수, 에러율, latency
- **Firestore `aiUsage` 컬렉션**: 사용자별 호출 패턴 확인 (`uid_h_YYYY-MM-DDTHH` / `uid_d_YYYY-MM-DD`)
- 비정상 패턴(특정 UID 가 시간당 80회 초과)이면 자동 429 응답 + 로그 누적됨

### Rate limit 조정
`functions/src/config.ts` 의 `RATE_LIMIT_PER_HOUR` / `RATE_LIMIT_PER_DAY` 수정 후 재배포.

---

## 9. 트러블슈팅

| 증상 | 원인 | 해결 |
|------|------|------|
| 401 "Missing App Check token" | 시뮬레이터/디버그 빌드인데 debug token 미등록 | 2-2 절차로 토큰 등록 |
| 401 "Invalid App Check token" | 정품 앱이 아님 (재서명/디컴파일) | **정상**. 차단되는 게 목적 |
| 401 "Invalid Firebase ID token" | 사용자 로그인 안됨 / 토큰 만료 | 앱 재로그인 |
| 429 "Rate limit exceeded" | 사용자가 한도 초과 | 한도 조정 또는 사용자에게 안내 |
| 502 "Upstream request failed" | OpenAI 측 장애 또는 secret 누락 | OpenAI status 확인, `firebase functions:secrets:access` 로 secret 존재 확인 |
| 500 / Functions 실행 자체가 안 됨 | 배포 누락, 권한 문제 | `firebase functions:log` 확인 |

---

## 10. 다음 단계 (별도 PR)

본 마이그레이션 이후 추가로 진행하면 좋을 작업:

- [ ] Slack webhook 도 Functions 로 이전 (현재 webhook 토큰 leak 상태)
- [ ] `.env` 자산 등록 자체 제거 (`pubspec.yaml:151`)
- [ ] `flutter_dotenv` 제거 (RTDB ID / admin list 를 다른 방식으로 옮긴 후)
- [ ] Functions onCall 로 전환 (현재 onRequest + 수동 검증, onCall 이 더 안전)
- [ ] App Check Enforcement 를 Firestore/Storage 에도 적용
