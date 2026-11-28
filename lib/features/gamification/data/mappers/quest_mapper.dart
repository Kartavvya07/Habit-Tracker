import 'package:drift/drift.dart';
import '../../../../core/database/app_database.dart';
import '../../domain/entities/quest.dart';

/// Maps between Drift [QuestTableData] rows and [Quest] domain entities.
class QuestMapper {
  static Quest toEntity(QuestTableData data) {
    return Quest(
      id: data.id,
      title: data.title,
      description: data.description,
      questType: QuestType.values.firstWhere(
        (t) => t.name == data.questType,
        orElse: () => QuestType.daily,
      ),
      targetCount: data.targetCount,
      currentCount: data.currentCount,
      xpReward: data.xpReward,
      status: QuestStatus.values.firstWhere(
        (s) => s.name == data.status,
        orElse: () => QuestStatus.active,
      ),
      expiresAt: data.expiresAt,
      completedAt: data.completedAt,
      createdAt: data.createdAt,
    );
  }

  static QuestsTableCompanion toCompanion(Quest entity) {
    return QuestsTableCompanion.insert(
      id: entity.id,
      title: entity.title,
      description: Value(entity.description),
      questType: entity.questType.name,
      targetCount: Value(entity.targetCount),
      currentCount: Value(entity.currentCount),
      xpReward: Value(entity.xpReward),
      status: Value(entity.status.name),
      expiresAt: Value(entity.expiresAt),
      completedAt: Value(entity.completedAt),
      createdAt: entity.createdAt,
    );
  }
}
