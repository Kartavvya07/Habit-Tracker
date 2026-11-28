import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/database/app_database.dart';
import 'package:habit_tracker/features/gamification/data/repositories/drift_gamification_repository.dart';
import 'package:habit_tracker/features/gamification/domain/entities/quest.dart';
import 'package:habit_tracker/features/gamification/domain/entities/user_progress.dart';

void main() {
  group('Gamification Domain Models', () {
    test('UserProgress serializes and deserializes JSON round-trip', () {
      final now = DateTime(2026, 11, 29, 10, 0);
      final progress = UserProgress(
        id: UserProgress.defaultUserId,
        totalXp: 350,
        currentLevel: 4,
        currentLevelXp: 50,
        xpToNextLevel: 200,
        skillPoints: 2,
        unlockedCosmetics: const ['theme_midnight', 'badge_ember'],
        updatedAt: now,
      );

      final decoded = UserProgress.fromJson(
        jsonDecode(jsonEncode(progress.toJson())) as Map<String, dynamic>,
      );

      expect(decoded, equals(progress));
      expect(decoded.unlockedCosmetics, contains('theme_midnight'));
    });

    test('Quest serializes and deserializes JSON round-trip', () {
      final now = DateTime(2026, 11, 29, 10, 0);
      final quest = Quest(
        id: 'quest-1',
        title: 'Early Bird',
        description: 'Complete 3 habits before noon',
        questType: QuestType.weekly,
        targetCount: 3,
        currentCount: 2,
        xpReward: 120,
        status: QuestStatus.active,
        expiresAt: now.add(const Duration(days: 7)),
        createdAt: now,
      );

      final decoded = Quest.fromJson(
        jsonDecode(jsonEncode(quest.toJson())) as Map<String, dynamic>,
      );

      expect(decoded, equals(quest));
      expect(decoded.questType, equals(QuestType.weekly));
    });
  });

  group('DriftGamificationRepository', () {
    late AppDatabase db;
    late DriftGamificationRepository repository;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repository = DriftGamificationRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('saves, reads, updates, and watches UserProgress', () async {
      expect(await repository.getUserProgress(), isNull);

      final now = DateTime(2026, 11, 29, 11, 0);
      final initial = UserProgress(
        totalXp: 150,
        currentLevel: 2,
        currentLevelXp: 50,
        xpToNextLevel: 150,
        skillPoints: 1,
        unlockedCosmetics: const ['theme_ocean'],
        updatedAt: now,
      );

      await repository.saveUserProgress(initial);

      final loaded = await repository.getUserProgress();
      expect(loaded, equals(initial));

      final streamValues = <UserProgress?>[];
      final sub = repository.watchUserProgress().listen(streamValues.add);

      final updated = initial.copyWith(
        totalXp: 250,
        skillPoints: 2,
        unlockedCosmetics: const ['theme_ocean', 'icon_star'],
      );
      await repository.saveUserProgress(updated);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await sub.cancel();

      expect(streamValues.last, equals(updated));
    });

    test('creates, queries active/all, updates, and deletes quests', () async {
      final now = DateTime(2026, 11, 29, 11, 0);
      final activeQuest = Quest(
        id: 'q-active',
        title: 'Daily Sweep',
        questType: QuestType.daily,
        targetCount: 3,
        currentCount: 1,
        xpReward: 50,
        status: QuestStatus.active,
        createdAt: now,
      );
      final completedQuest = Quest(
        id: 'q-done',
        title: 'First Step',
        questType: QuestType.milestone,
        targetCount: 1,
        currentCount: 1,
        xpReward: 100,
        status: QuestStatus.completed,
        completedAt: now,
        createdAt: now.subtract(const Duration(minutes: 5)),
      );

      await repository.createQuest(activeQuest);
      await repository.createQuest(completedQuest);

      expect(await repository.getQuest('q-active'), equals(activeQuest));
      expect((await repository.getAllQuests()).length, equals(2));

      final activeList = await repository.getActiveQuests();
      expect(activeList.map((q) => q.id), equals(['q-active']));

      await repository.saveQuest(
        activeQuest.copyWith(
          currentCount: 3,
          status: QuestStatus.completed,
          completedAt: now,
        ),
      );
      expect(await repository.getActiveQuests(), isEmpty);

      await repository.deleteQuest('q-done');
      expect((await repository.getAllQuests()).length, equals(1));
    });
  });
}
