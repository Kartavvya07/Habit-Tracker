import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/features/ai_coach/domain/entities/friction_insight.dart';
import 'package:habit_tracker/features/ai_coach/domain/usecases/friction_analyzer_engine.dart';
import 'package:habit_tracker/features/ai_coach/presentation/providers/ai_coach_providers.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_log.dart';
import 'package:habit_tracker/features/habits/presentation/providers/habit_providers.dart';

import '../../../habits/domain/usecases/log_habit_progress_use_case_test.dart';

void main() {
  group('FrictionAnalyzerEngine', () {
    late InMemoryHabitRepository repository;
    late DateTime fixedNow;
    late FrictionAnalyzerEngine engine;

    setUp(() {
      repository = InMemoryHabitRepository();
      fixedNow = DateTime(2026, 11, 29); // Sunday
      engine = FrictionAnalyzerEngine(
        repository,
        clock: () => fixedNow,
      );
    });

    Habit makeHabit(
      String id,
      String title, {
      required DateTime createdAt,
      bool isArchived = false,
    }) {
      return Habit(
        id: id,
        title: title,
        createdAt: createdAt,
        updatedAt: createdAt,
        isArchived: isArchived,
      );
    }

    test('returns empty insights when no active habits exist', () async {
      final insights = await engine.execute();
      expect(insights, isEmpty);
    });

    test('emits no friction insight for consistent daily habit', () {
      final start = fixedNow.subtract(const Duration(days: 13));
      final habit = makeHabit('h1', 'Water', createdAt: start);
      final logs = List<HabitLog>.generate(14, (i) {
        final day = start.add(Duration(days: i));
        return HabitLog(
          id: 'l-$i',
          habitId: 'h1',
          targetDate: day,
          status: HabitLogStatus.completed,
          currentValue: 1,
        );
      });

      final insights = engine.analyze(
        habits: [habit],
        logs: logs,
        now: fixedNow,
        windowDays: 14,
      );

      expect(insights, isEmpty);
    });

    test('detects weekend drop-off and excludes archived habits', () {
      final start = fixedNow.subtract(const Duration(days: 20)); // Monday
      final habit = makeHabit('h-weekend', 'Running', createdAt: start);
      final archived = makeHabit(
        'h-arch',
        'Archived',
        createdAt: start,
        isArchived: true,
      );

      final logs = <HabitLog>[];
      for (var i = 0; i <= 20; i++) {
        final day = start.add(Duration(days: i));
        final isWeekend =
            day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;
        logs.add(
          HabitLog(
            id: 'log-$i',
            habitId: 'h-weekend',
            targetDate: day,
            status: isWeekend ? HabitLogStatus.failed : HabitLogStatus.completed,
            currentValue: isWeekend ? 0 : 1,
          ),
        );
      }

      final insights = engine.analyze(
        habits: [habit, archived],
        logs: logs,
        now: fixedNow,
        windowDays: 21,
      );

      expect(insights.length, equals(1));
      expect(insights.single.habitId, equals('h-weekend'));
      expect(
        insights.single.patternType,
        equals(FrictionPatternType.weekendDropoff),
      );
      expect(
        insights.single.worstDayOfWeek,
        anyOf(equals(DateTime.saturday), equals(DateTime.sunday)),
      );
    });

    test('detects declining trend over the last 7 days', () {
      final start = fixedNow.subtract(const Duration(days: 20));
      final habit = makeHabit('h-decline', 'Journaling', createdAt: start);

      final logs = <HabitLog>[];
      for (var i = 0; i <= 20; i++) {
        final day = start.add(Duration(days: i));
        final isRecent = i >= 14;
        logs.add(
          HabitLog(
            id: 'd-$i',
            habitId: 'h-decline',
            targetDate: day,
            status: isRecent ? HabitLogStatus.failed : HabitLogStatus.completed,
            currentValue: isRecent ? 0 : 1,
          ),
        );
      }

      final insights = engine.analyze(
        habits: [habit],
        logs: logs,
        now: fixedNow,
        windowDays: 21,
      );

      expect(insights.length, equals(1));
      expect(
        insights.single.patternType,
        equals(FrictionPatternType.decliningTrend),
      );
    });

    test('ignores frozen vacation days so vacation does not cause false friction',
        () {
      final start = fixedNow.subtract(const Duration(days: 9));
      final habit = makeHabit('h-vac', 'Meditation', createdAt: start);

      final logs = List<HabitLog>.generate(10, (i) {
        final day = start.add(Duration(days: i));
        final isVacation = i >= 5;
        return HabitLog(
          id: 'v-$i',
          habitId: 'h-vac',
          targetDate: day,
          status: isVacation ? HabitLogStatus.skipped : HabitLogStatus.completed,
          isFrozen: isVacation,
        );
      });

      final insights = engine.analyze(
        habits: [habit],
        logs: logs,
        now: fixedNow,
        windowDays: 10,
      );

      expect(insights, isEmpty);
    });

    test('execute works end-to-end via repository and Riverpod provider',
        () async {
      final start = fixedNow.subtract(const Duration(days: 10));
      await repository.createHabit(makeHabit('h-low', 'Low Habit', createdAt: start));
      await repository.createHabit(makeHabit('h-high', 'High Habit', createdAt: start));

      // Leave h-high with 0 completions (100% miss) and h-low with 4 misses (~36% miss)
      for (var i = 0; i <= 10; i++) {
        final day = start.add(Duration(days: i));
        await repository.saveHabitLog(
          HabitLog(
            id: 'low-$i',
            habitId: 'h-low',
            targetDate: day,
            status: i < 4 ? HabitLogStatus.failed : HabitLogStatus.completed,
          ),
        );
      }

      final container = ProviderContainer(
        overrides: [
          habitRepositoryProvider.overrideWithValue(repository),
          frictionAnalyzerEngineProvider.overrideWithValue(engine),
        ],
      );
      addTearDown(container.dispose);

      final insights = await container.read(habitFrictionInsightsProvider.future);
      expect(insights.length, equals(2));
      expect(insights.first.habitId, equals('h-high'));
      expect(insights.first.severity, equals(FrictionSeverity.high));
    });
  });
}
