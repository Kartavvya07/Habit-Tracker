import '../../../../core/database/app_database.dart';
import '../../domain/entities/quest.dart';
import '../../domain/entities/user_progress.dart';
import '../../domain/repositories/gamification_repository.dart';
import '../mappers/quest_mapper.dart';
import '../mappers/user_progress_mapper.dart';

/// Drift SQLite implementation of [GamificationRepository].
class DriftGamificationRepository implements GamificationRepository {
  final AppDatabase _db;

  DriftGamificationRepository(this._db);

  @override
  Future<UserProgress?> getUserProgress({
    String userId = UserProgress.defaultUserId,
  }) async {
    final row = await _db.gamificationDao.getUserProgress(userId);
    return row != null ? UserProgressMapper.toEntity(row) : null;
  }

  @override
  Stream<UserProgress?> watchUserProgress({
    String userId = UserProgress.defaultUserId,
  }) {
    return _db.gamificationDao.watchUserProgress(userId).map(
          (row) => row != null ? UserProgressMapper.toEntity(row) : null,
        );
  }

  @override
  Future<void> saveUserProgress(UserProgress progress) async {
    await _db.gamificationDao.upsertUserProgress(
      UserProgressMapper.toCompanion(progress),
    );
  }

  @override
  Future<void> createQuest(Quest quest) async {
    await _db.gamificationDao.insertQuest(QuestMapper.toCompanion(quest));
  }

  @override
  Future<void> saveQuest(Quest quest) async {
    await _db.gamificationDao.upsertQuest(QuestMapper.toCompanion(quest));
  }

  @override
  Future<Quest?> getQuest(String id) async {
    final row = await _db.gamificationDao.getQuestById(id);
    return row != null ? QuestMapper.toEntity(row) : null;
  }

  @override
  Future<List<Quest>> getAllQuests() async {
    final rows = await _db.gamificationDao.getAllQuests();
    return rows.map(QuestMapper.toEntity).toList();
  }

  @override
  Stream<List<Quest>> watchAllQuests() {
    return _db.gamificationDao.watchAllQuests().map(
          (rows) => rows.map(QuestMapper.toEntity).toList(),
        );
  }

  @override
  Future<List<Quest>> getActiveQuests() async {
    final rows = await _db.gamificationDao.getActiveQuests();
    return rows.map(QuestMapper.toEntity).toList();
  }

  @override
  Stream<List<Quest>> watchActiveQuests() {
    return _db.gamificationDao.watchActiveQuests().map(
          (rows) => rows.map(QuestMapper.toEntity).toList(),
        );
  }

  @override
  Future<void> deleteQuest(String id) async {
    await _db.gamificationDao.deleteQuest(id);
  }
}
