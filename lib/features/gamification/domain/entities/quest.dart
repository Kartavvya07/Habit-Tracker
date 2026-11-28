import 'package:freezed_annotation/freezed_annotation.dart';

part 'quest.freezed.dart';
part 'quest.g.dart';

enum QuestType {
  daily,
  weekly,
  milestone,
}

enum QuestStatus {
  active,
  completed,
  claimed,
  expired,
}

/// Domain entity representing an achievable gamification quest or challenge.
@freezed
class Quest with _$Quest {
  const factory Quest({
    required String id,
    required String title,
    @Default('') String description,
    @Default(QuestType.daily) QuestType questType,
    @Default(1) int targetCount,
    @Default(0) int currentCount,
    @Default(25) int xpReward,
    @Default(QuestStatus.active) QuestStatus status,
    DateTime? expiresAt,
    DateTime? completedAt,
    required DateTime createdAt,
  }) = _Quest;

  factory Quest.fromJson(Map<String, dynamic> json) => _$QuestFromJson(json);
}
