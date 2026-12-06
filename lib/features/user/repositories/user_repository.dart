import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:techtalk/core/firebase_pagination_result.dart';
import 'package:techtalk/core/modules/error_handling/result.dart';
import 'package:techtalk/features/chat/repositories/entities/selectable_qna_entity.dart';
import 'package:techtalk/features/tech_set/repositories/entities/tech_set_entity.dart';
import 'package:techtalk/features/topic/repositories/entities/common_qna_entity.dart';
import 'package:techtalk/features/user/data_source/remote/models/bookmarked_youtube_content_model.dart';
import 'package:techtalk/features/user/data_source/remote/models/uploaded_youtube_content_model.dart';
import 'package:techtalk/features/user/data_source/remote/models/watched_youtube_content_model.dart';
import 'package:techtalk/features/user/repositories/entities/user_entity.dart';
import 'package:techtalk/features/user/repositories/entities/youtube_watch_history.dart';
import 'package:techtalk/features/youtube/data_source/remote/models/youtube_main_entity.dart';

abstract interface class UserRepository {
  ///
  /// 유저 정보 생성
  ///
  Future<Result<void>> createUser(UserEntity data);

  ///
  /// 유저의 면접 실행 기록 여부
  ///
  Result<bool> hasEnteredFirstInterview();

  ///
  /// 유튜브 신기능 처음 노출 여부
  ///
  Result<bool> hasSeenNewYoutubeFeature();

  ///
  /// 유튜브 신기능 처음 노출 여부 값 해제
  ///
  Future<Result<void>> disableNewFeatureShowState();

  ///
  /// 유저 정보 호출
  ///
  Future<Result<UserEntity>> getUser([String? uid]);

  ///
  /// 유저 정보 업데이트
  ///
  Future<Result<void>> updateUser(UserEntity data);

  ///
  /// 유저 정보 삭제
  ///
  Future<Result<void>> deleteUser(UserEntity user);

  ///
  /// storage에 이미지 파일을 업로드하고 url를 리턴
  ///
  Future<Result<String>> uploadImgFileAndGetUrl(File imageFile);

  ///
  /// 닉네임 중복 여부
  ///
  Future<Result<bool>> isNicknameDuplicated(String nickname);

  ///
  /// 면접 기록 존재 여부 필드 값 업데이트
  ///
  Future<Result<void>> storeUserLocalInfo(UserEntity user);

  ///
  /// 마지막 접속 일자 갱신
  ///
  Future<Result<void>> updateLastLoginDate();

  ///
  /// 완료된 면접 개수 필드 증가 및 값 리턴
  ///
  Future<Result<int>> increaseCompletedInterviewCount();

  ///
  /// 유저 앱 평가 요청 가능 상태를 비활성화
  ///
  Future<Result<void>> disableReviewAvailableState();

  ///
  /// 면접을 처음 실행했는지 여부 값 업데이트
  ///
  Future<Result<void>> changeFirstEnteredFieldToTrue();

  ///
  /// 북마크 되어 잇는 콘텐츠인지 여부
  ///
  Future<Result<bool>> isContentBookMarked(String contentId);

  ///
  /// 북마크 상태 업데이트
  ///
  Future<Result<void>> updateBookMarkState({
    required String contentId,
    required bool targetState,
  });

  ///
  /// 유튜브 영상 시청 기록 추가
  ///
  Stream<YoutubeWatchHistory?> watchLatestYoutubeHistory(String uid);

  Future<Result<void>> updateYoutubeWatchHistory(
      String uid, YoutubeWatchHistory history);

  ///
  ///
  ///
  ///
  /// 유튜브 영상 기록 호출
  ///
  Future<
          Result<
              FirebasePaginatedResult<YoutubeMainEntity, WatchedYoutubeModel>>>
      getPagedWatchedYoutubeHistory({
    DocumentSnapshot<WatchedYoutubeModel>? lastDocument,
    required int limit,
  });

  ///
  ///
  ///
  ///
  /// 북마크한 유튜브 영상 기록 호출
  ///
  Future<
      Result<
          FirebasePaginatedResult<YoutubeMainEntity,
              BookmarkedYoutubeModel>>> getPagedBookmarkedYoutube({
    DocumentSnapshot<BookmarkedYoutubeModel>? lastDocument,
    required int limit,
  });

  ///
  /// 내가 업로드한 유튜브 영상 호출
  ///
  Future<
          Result<
              FirebasePaginatedResult<YoutubeMainEntity, UploadedYoutubeModel>>>
      getPagedUploadedYoutube({
    DocumentSnapshot<UploadedYoutubeModel>? lastDocument,
    required int limit,
  });

  ///
  /// 북마크된 질문 목록 호출
  ///
  Future<Result<List<SelectableQnaEntity<CommonQnaEntity>>>> getBookMarkedQnas({
    required String techSetId,
  });

  ///
  /// 단골 qna 북마크 상태 토글
  ///
  Future<Result<void>> togglCommonQnaBookMark({
    required CommonQnaEntity question,
    required bool setBookMark,
  });
}
