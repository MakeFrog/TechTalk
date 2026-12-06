import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:techtalk/core/modules/converter/time_stamp_converter.dart';

import 'package:techtalk/features/user/repositories/entities/youtube_watch_history.dart';

part 'watched_youtube_content_model.g.dart';

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class WatchedYoutubeModel {
  const WatchedYoutubeModel(
      {required this.id,
      required this.watchedAt,
      this.positionSeconds = 0,
      this.completed = false});

  final String id;

  final int positionSeconds;
  final bool completed;

  /// 최근 재생 시각
  @TimeStampConverter()
  final DateTime watchedAt;

  factory WatchedYoutubeModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? options,
  ) {
    return WatchedYoutubeModel.fromJson(snapshot.data()!);
  }

  factory WatchedYoutubeModel.fromJson(Map<String, dynamic> json) {
    return _$WatchedYoutubeModelFromJson(json);
  }

  Map<String, dynamic> toJson() => _$WatchedYoutubeModelToJson(this);

  YoutubeWatchHistory toEntity() => YoutubeWatchHistory(
        id: id,
        watchedAt: watchedAt,
        positionSeconds: positionSeconds,
        completed: completed,
      );

  factory WatchedYoutubeModel.fromEntity(YoutubeWatchHistory history) =>
      WatchedYoutubeModel(
        id: history.id,
        watchedAt: history.watchedAt,
        positionSeconds: history.positionSeconds,
        completed: history.completed,
      );
}
