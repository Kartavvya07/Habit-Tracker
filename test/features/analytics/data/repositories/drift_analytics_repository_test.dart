import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/database/app_database.dart';
import 'package:habit_tracker/features/analytics/data/repositories/drift_analytics_repository.dart';

void main() {
  group('DriftAnalyticsRepository', () {
    late AppDatabase db;
    late DriftAnalyticsRepository analyticsRepo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      analyticsRepo = DriftAnalyticsRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> seedHabit(String id, String title) async {
      final now = DateTime(2026, 1, 1);
      await db.habitsDao.insertHabit(
        HabitsCompanion.insert(
          id: id,
          title: title,
          color: 'blue',
          frequency: 'daily',
          habitType: 'boolean',
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    test('returns zeroed summary when no logs exist', () async {
      final summary = await analyticsRepo.getCompletionRateSummary();
      expect(summary.totalLogs, equals(0));
      expect(summary.completedLogs, equals(0));
      expect(summary.completionRate, equals(0.0));
      expect(await analyticsRepo.getMonthlyCompletionCounts(), isEmpty);
    });

    test('aggregates completion rates, monthly counts, and daily trends accurately',
        () async {
      await seedHabit('h1', 'Water');
      await seedHabit('h2', 'Exercise');

      await db.habitLogsDao.upsertLogs([
        HabitLogsCompanion.insert(
          id: 'l1',
          habitId: 'h1',
          targetDate: DateTime(2026, 10, 15),
          status: 'completed',
          currentValue: const Value(8),
        ),
        HabitLogsCompanion.insert(
          id: 'l2',
          habitId: 'h2',
          targetDate: DateTime(2026, 10, 15),
          status: 'skipped',
          currentValue: const Value(0),
        ),
        HabitLogsCompanion.insert(
          id: 'l3',
          habitId: 'h1',
          targetDate: DateTime(2026, 11, 2),
          status: 'completed',
          currentValue: const Value(10),
        ),
        HabitLogsCompanion.insert(
          id: 'l4',
          habitId: 'h1',
          targetDate: DateTime(2026, 11, 3),
          status: 'failed',
          currentValue: const Value(2),
          isFrozen: const Value(true),
        ),
      ]);

      final overall = await analyticsRepo.getCompletionRateSummary();
      expect(overall.totalLogs, equals(4));
      expect(overall.completedLogs, equals(2));
      expect(overall.skippedLogs, equals(1));
      expect(overall.failedLogs, equals(1));
      expect(overall.frozenLogs, equals(1));
      expect(overall.completionRate, closeTo(0.5, 0.0001));

      final h1Summary =
          await analyticsRepo.getCompletionRateSummary(habitId: 'h1');
      expect(h1Summary.totalLogs, equals(3));
      expect(h1Summary.completedLogs, equals(2));
      expect(h1Summary.completionRate, closeTo(2 / 3, 0.0001));

      final monthly = await analyticsRepo.getMonthlyCompletionCounts();
      expect(monthly.length, equals(2));
      expect(monthly[0].month, equals('2026-10'));
      expect(monthly[0].totalLogs, equals(2));
      expect(monthly[0].completedLogs, equals(1));
      expect(monthly[1].month, equals('2026-11'));
      expect(monthly[1].totalLogs, equals(2));
      expect(monthly[1].completedLogs, equals(1));

      final trend = await analyticsRepo.getDailyTrend(
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 11, 30),
      );
      expect(trend.length, equals(3));
      expect(trend[0].date, equals('2026-10-15'));
      expect(trend[0].totalLogs, equals(2));
      expect(trend[0].completedLogs, equals(1));
      expect(trend[0].totalValue, equals(8));
      expect(trend[1].date, equals('2026-11-02'));
      expect(trend[1].totalValue, equals(10));
    });

    test('executes aggregation queries in <50ms over 10,000+ log rows',
        () async {
      await seedHabit('h-perf-1', 'Perf Habit 1');
      await seedHabit('h-perf-2', 'Perf Habit 2');

      final baseDate = DateTime(2025, 1, 1);
      final batchLogs = List<HabitLogsCompanion>.generate(10500, (i) {
        final habitId = i.isEven ? 'h-perf-1' : 'h-perf-2';
        final day = baseDate.add(Duration(days: i % 365));
        final status = i % 3 == 0 ? 'completed' : 'inProgress';
        return HabitLogsCompanion.insert(
          id: 'perf-log-$i',
          habitId: habitId,
          targetDate: day,
          status: status,
          currentValue: Value(i % 10),
        );
      });

      await db.habitLogsDao.upsertLogs(batchLogs);

      final swSummary = Stopwatch()..start();
      final summary =
          await analyticsRepo.getCompletionRateSummary(habitId: 'h-perf-1');
      swSummary.stop();

      final swMonthly = Stopwatch()..start();
      final monthly =
          await analyticsRepo.getMonthlyCompletionCounts(habitId: 'h-perf-1');
      swMonthly.stop();

      final swTrend = Stopwatch()..start();
      final trend = await analyticsRepo.getDailyTrend(
        startDate: DateTime(2025, 1, 1),
        endDate: DateTime(2025, 12, 31),
        habitId: 'h-perf-1',
      );
      swTrend.stop();

      expect(summary.totalLogs, equals(5250));
      expect(monthly, isNotEmpty);
      expect(trend, isNotEmpty);
      expect(swSummary.elapsedMilliseconds, lessThan(50));
      expect(swMonthly.elapsedMilliseconds, lessThan(50));
      expect(swTrend.elapsedMilliseconds, lessThan(50));
    });
  });
}
