import 'dart:convert';

import 'package:drift/drift.dart';
import '../../../../core/database/app_database.dart';
import '../../domain/entities/user_progress.dart';

/// Maps between Drift [UserProgressTableData] rows and [UserProgress] entities.
class UserProgressMapper {
  static UserProgress toEntity(UserProgressTableData data) {
    final decoded = jsonDecode(data.unlockedCosmeticsJson);
    final cosmetics = decoded is List
        ? decoded.whereType<String>().toList()
        : const <String>[];

    return UserProgress(
      id: data.id,
      totalXp: data.totalXp,
      currentLevel: data.currentLevel,
      currentLevelXp: data.currentLevelXp,
      xpToNextLevel: data.xpToNextLevel,
      skillPoints: data.skillPoints,
      unlockedCosmetics: cosmetics,
      updatedAt: data.updatedAt,
    );
  }

  static UserProgressTableCompanion toCompanion(UserProgress entity) {
    return UserProgressTableCompanion.insert(
      id: entity.id,
      totalXp: Value(entity.totalXp),
      currentLevel: Value(entity.currentLevel),
      currentLevelXp: Value(entity.currentLevelXp),
      xpToNextLevel: Value(entity.xpToNextLevel),
      skillPoints: Value(entity.skillPoints),
      unlockedCosmeticsJson: Value(jsonEncode(entity.unlockedCosmetics)),
      updatedAt: entity.updatedAt,
    );
  }
}
