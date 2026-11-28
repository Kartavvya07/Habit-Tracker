import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/quests_table.dart';
import '../tables/user_progress_table.dart';

part 'gamification_dao.g.dart';

/// Data Access Object for gamification user progress and quest records.
@DriftAccessor(tables: [UserProgressTable, QuestsTable])
class GamificationDao extends DatabaseAccessor<AppDatabase>
    with _$GamificationDaoMixin {
  GamificationDao(super.db);

  Future<UserProgressTableData?> getUserProgress(String id) =>
      (select(userProgressTable)..where((t) => t.id.equals(id)))
          .getSingleOrNull();

  Stream<UserProgressTableData?> watchUserProgress(String id) =>
      (select(userProgressTable)..where((t) => t.id.equals(id)))
          .watchSingleOrNull();

  Future<void> upsertUserProgress(UserProgressTableCompanion progress) =>
      into(userProgressTable).insertOnConflictUpdate(progress);

  Future<void> insertQuest(QuestsTableCompanion quest) =>
      into(questsTable).insert(quest);

  Future<void> upsertQuest(QuestsTableCompanion quest) =>
      into(questsTable).insertOnConflictUpdate(quest);

  Future<QuestTableData?> getQuestById(String id) =>
      (select(questsTable)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<QuestTableData>> getAllQuests() => (select(questsTable)
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
      .get();

  Stream<List<QuestTableData>> watchAllQuests() => (select(questsTable)
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
      .watch();

  Future<List<QuestTableData>> getActiveQuests() => (select(questsTable)
        ..where((t) => t.status.equals('active'))
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
      .get();

  Stream<List<QuestTableData>> watchActiveQuests() => (select(questsTable)
        ..where((t) => t.status.equals('active'))
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
      .watch();

  Future<int> deleteQuest(String id) =>
      (delete(questsTable)..where((t) => t.id.equals(id))).go();
}
