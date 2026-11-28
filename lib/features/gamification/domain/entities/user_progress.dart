import 'package:freezed_annotation/freezed_annotation.dart';

part 'user_progress.freezed.dart';
part 'user_progress.g.dart';

/// Domain entity representing the user's gamification level, XP, and unlocks.
@freezed
class UserProgress with _$UserProgress {
  static const String defaultUserId = 'default_user';

  const factory UserProgress({
    @Default(UserProgress.defaultUserId) String id,
    @Default(0) int totalXp,
    @Default(1) int currentLevel,
    @Default(0) int currentLevelXp,
    @Default(100) int xpToNextLevel,
    @Default(0) int skillPoints,
    @Default(<String>[]) List<String> unlockedCosmetics,
    required DateTime updatedAt,
  }) = _UserProgress;

  factory UserProgress.fromJson(Map<String, dynamic> json) =>
      _$UserProgressFromJson(json);
}
