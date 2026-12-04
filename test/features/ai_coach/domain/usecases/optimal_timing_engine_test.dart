import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/features/ai_coach/domain/entities/optimal_timing_recommendation.dart';
import 'package:habit_tracker/features/ai_coach/domain/usecases/optimal_timing_engine.dart';
import 'package:habit_tracker/features/ai_coach/presentation/providers/optimal_timing_providers.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_log.dart';
import 'package:habit_tracker/features/habits/presentation/providers/habit_providers.dart';

import '../../../habits/domain/usecases/log_habit_progress_use_case_test.dart';

void main() {
  Habit buildHabit({
    String id = 'h-1',
    String? reminderTime = '07:00',
    bool isReminderEnabled = true,
  }) {
    final now = DateTime(2026, 8, 1);
    return Habit(
      id: id,
      title: 'Morning Meditation',
      createdAt: now,
      updatedAt: now,
      reminderTime: reminderTime,
      isReminderEnabled: isReminderEnabled,
    );
  }

  List<HabitLog> buildLogs(
    String habitId,
    List<DateTime> timestamps, {
    HabitLogStatus status = HabitLogStatus.completed,
  }) {
    return List.generate(timestamps.length, (i) {
      return HabitLog(
        id: 'log-$i',
        habitId: habitId,
        targetDate: timestamps[i],
        status: status,
        currentValue: status == HabitLogStatus.completed ? 1 : 0,
      );
    });
  }

  group('OptimalTimingEngine', () {
    const engine = OptimalTimingEngine();

    test('returns shouldAdjust=false when fewer than minimumSamples exist', () {
      final habit = buildHabit(reminderTime: '07:00');
      final logs = buildLogs('h-1', [
        DateTime(2026, 8, 1, 9, 0),
        DateTime(2026, 8, 2, 9, 10),
        DateTime(2026, 8, 3, 9, 5),
      ]);

      final result = engine.analyze(habit: habit, logs: logs);

      expect(result.shouldAdjust, isFalse);
      expect(result.sampleSize, 3);
      expect(result.suggestedReminderTime, '07:00');
      expect(result.estimatedCompletionLift, 0.0);
    });

    test('ignores midnight-only normalized logs when no explicit timestamps', () {
      final habit = buildHabit(reminderTime: '08:00');
      final logs = buildLogs('h-1', [
        DateTime(2026, 8, 1),
        DateTime(2026, 8, 2),
        DateTime(2026, 8, 3),
        DateTime(2026, 8, 4),
        DateTime(2026, 8, 5),
      ]);

      final result = engine.analyze(habit: habit, logs: logs);

      expect(result.shouldAdjust, isFalse);
      expect(result.sampleSize, 0);
      expect(result.suggestedReminderTime, '08:00');
    });

    test('recommends later reminder when user consistently completes later', () {
      final habit = buildHabit(reminderTime: '07:00');
      final logs = buildLogs('h-1', [
        DateTime(2026, 8, 1, 8, 30),
        DateTime(2026, 8, 2, 8, 25),
        DateTime(2026, 8, 3, 8, 35),
        DateTime(2026, 8, 4, 8, 30),
        DateTime(2026, 8, 5, 8, 40),
        DateTime(2026, 8, 6, 8, 28),
      ])
        ..add(
          HabitLog(
            id: 'missed-1',
            habitId: 'h-1',
            targetDate: DateTime(2026, 8, 7),
            status: HabitLogStatus.failed,
          ),
        );

      final result = engine.analyze(habit: habit, logs: logs);

      expect(result.shouldAdjust, isTrue);
      expect(result.currentReminderTime, '07:00');
      expect(result.suggestedReminderTime, '08:15');
      expect(result.deltaMinutes, 75);
      expect(result.confidence, greaterThanOrEqualTo(0.75));
      expect(result.estimatedCompletionLift, greaterThan(0.0));
      expect(result.sampleSize, 6);
    });

    test('recommends earlier reminder when user completes ahead of reminder', () {
      final habit = buildHabit(reminderTime: '21:00');
      final logs = buildLogs('h-1', [
        DateTime(2026, 8, 1, 19, 30),
        DateTime(2026, 8, 2, 19, 25),
        DateTime(2026, 8, 3, 19, 35),
        DateTime(2026, 8, 4, 19, 30),
        DateTime(2026, 8, 5, 19, 28),
      ]);

      final result = engine.analyze(habit: habit, logs: logs);

      expect(result.shouldAdjust, isTrue);
      expect(result.suggestedReminderTime, '19:15');
      expect(result.deltaMinutes, -105);
    });

    test('does not recommend adjustment when current reminder already aligns', () {
      final habit = buildHabit(reminderTime: '08:15');
      final logs = buildLogs('h-1', [
        DateTime(2026, 8, 1, 8, 30),
        DateTime(2026, 8, 2, 8, 25),
        DateTime(2026, 8, 3, 8, 32),
        DateTime(2026, 8, 4, 8, 28),
        DateTime(2026, 8, 5, 8, 35),
      ]);

      final result = engine.analyze(habit: habit, logs: logs);

      expect(result.shouldAdjust, isFalse);
      expect(result.deltaMinutes, 0);
      expect(result.suggestedReminderTime, '08:15');
    });

    test('does not recommend adjustment when completion times are scattered', () {
      final habit = buildHabit(reminderTime: '12:00');
      final logs = buildLogs('h-1', [
        DateTime(2026, 8, 1, 6, 0),
        DateTime(2026, 8, 2, 22, 0),
        DateTime(2026, 8, 3, 13, 0),
        DateTime(2026, 8, 4, 3, 0),
        DateTime(2026, 8, 5, 18, 0),
        DateTime(2026, 8, 6, 9, 0),
      ]);

      final result = engine.analyze(habit: habit, logs: logs);

      expect(result.shouldAdjust, isFalse);
    });

    test('handles circular wrap-around near midnight accurately', () {
      final habit = buildHabit(reminderTime: '20:00');
      final timestamps = [
        DateTime(2026, 8, 1, 23, 50),
        DateTime(2026, 8, 2, 0, 10),
        DateTime(2026, 8, 3, 23, 55),
        DateTime(2026, 8, 4, 0, 5),
        DateTime(2026, 8, 5, 0, 0),
      ];

      final result = engine.analyze(
        habit: habit,
        logs: const [],
        completionTimestamps: timestamps,
      );

      expect(result.shouldAdjust, isTrue);
      // Typical completion ~00:00 -> 15 min lead => 23:45
      expect(result.suggestedReminderTime, '23:45');
      expect(result.deltaMinutes, 225);
    });

    test('suggests enabling reminder when disabled and pattern is strong', () {
      final habit = buildHabit(reminderTime: null, isReminderEnabled: false);
      final logs = buildLogs('h-1', [
        DateTime(2026, 8, 1, 18, 0),
        DateTime(2026, 8, 2, 18, 5),
        DateTime(2026, 8, 3, 17, 55),
        DateTime(2026, 8, 4, 18, 10),
        DateTime(2026, 8, 5, 18, 0),
      ]);

      final result = engine.analyze(habit: habit, logs: logs);

      expect(result.shouldAdjust, isTrue);
      expect(result.currentReminderTime, isNull);
      expect(result.suggestedReminderTime, '17:45');
      expect(result.estimatedCompletionLift, greaterThan(0.0));
    });

    test('execute() reads from HabitRepository and Riverpod provider resolves',
        () async {
      final repo = InMemoryHabitRepository();
      final habit = buildHabit(id: 'repo-h1', reminderTime: '07:00');
      await repo.createHabit(habit);
      final logs = buildLogs('repo-h1', [
        DateTime(2026, 8, 1, 10, 15),
        DateTime(2026, 8, 2, 10, 20),
        DateTime(2026, 8, 3, 10, 10),
        DateTime(2026, 8, 4, 10, 15),
        DateTime(2026, 8, 5, 10, 18),
      ]);
      await repo.saveHabitLogs(logs);

      final container = ProviderContainer(
        overrides: [
          habitRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final recommendation = await container.read(
        optimalTimingRecommendationProvider('repo-h1').future,
      );

      expect(recommendation.shouldAdjust, isTrue);
      expect(recommendation.suggestedReminderTime, '10:00');
    });

    test('OptimalTimingRecommendation supports JSON serialization roundtrip', () {
      const rec = OptimalTimingRecommendation(
        habitId: 'h-1',
        currentReminderTime: '07:00',
        suggestedReminderTime: '08:15',
        deltaMinutes: 75,
        shouldAdjust: true,
        confidence: 0.86,
        estimatedCompletionLift: 0.25,
        sampleSize: 6,
        reason: 'Test reason',
      );

      final roundtrip = OptimalTimingRecommendation.fromJson(rec.toJson());
      expect(roundtrip, rec);
    });
  });
}
