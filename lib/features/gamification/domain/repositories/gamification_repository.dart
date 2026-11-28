import '../entities/quest.dart';
import '../entities/user_progress.dart';

/// Repository contract for persisting and observing gamification state.
abstract class GamificationRepository {
  Future<UserProgress?> getUserProgress({
    String userId = UserProgress.defaultUserId,
  });

  Stream<UserProgress?> watchUserProgress({
    String userId = UserProgress.defaultUserId,
  });

  Future<void> saveUserProgress(UserProgress progress);

  Future<void> createQuest(Quest quest);

  Future<void> saveQuest(Quest quest);

  Future<Quest?> getQuest(String id);

  Future<List<Quest>> getAllQuests();

  Stream<List<Quest>> watchAllQuests();

  Future<List<Quest>> getActiveQuests();

  Stream<List<Quest>> watchActiveQuests();

  Future<void> deleteQuest(String id);
}
