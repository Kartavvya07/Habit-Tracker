import '../../../habits/domain/entities/habit.dart';
import '../../../habits/domain/entities/habit_frequency.dart';
import '../../../habits/domain/entities/habit_log.dart';
import '../../../habits/domain/repositories/habit_repository.dart';
import '../entities/friction_insight.dart';

/// Pure on-device analyzer that inspects habit completion logs for friction patterns.
class FrictionAnalyzerEngine {
  final HabitRepository _repository;
  final DateTime Function() _clock;

  FrictionAnalyzerEngine(
    this._repository, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Loads active habits and recent logs locally and detects friction insights.
  Future<List<FrictionInsight>> execute({
    DateTime? now,
    int windowDays = 30,
  }) async {
    final effectiveNow = _normalizeDate(now ?? _clock());
    final startDate = effectiveNow.subtract(Duration(days: windowDays - 1));
    final habits = await _repository.getActiveHabits();
    if (habits.isEmpty) return const [];

    final logs = await _repository.getLogsForDateRange(
      startDate,
      effectiveNow,
      habitIds: habits.map((h) => h.id).toList(),
    );

    return analyze(
      habits: habits,
      logs: logs,
      now: effectiveNow,
      windowDays: windowDays,
    );
  }

  /// Pure synchronous analysis over [habits] and [logs] with zero I/O.
  List<FrictionInsight> analyze({
    required List<Habit> habits,
    required List<HabitLog> logs,
    DateTime? now,
    int windowDays = 30,
  }) {
    final effectiveNow = _normalizeDate(now ?? _clock());
    final windowStart = effectiveNow.subtract(Duration(days: windowDays - 1));

    final logsByHabit = <String, Map<DateTime, HabitLog>>{};
    for (final log in logs) {
      final day = _normalizeDate(log.targetDate);
      if (day.isBefore(windowStart) || day.isAfter(effectiveNow)) continue;
      logsByHabit.putIfAbsent(log.habitId, () => {})[day] = log;
    }

    final insights = <FrictionInsight>[];
    for (final habit in habits) {
      if (habit.isArchived) continue;
      final insight = _analyzeHabit(
        habit: habit,
        dailyLogs: logsByHabit[habit.id] ?? const {},
        windowStart: windowStart,
        windowEnd: effectiveNow,
      );
      if (insight != null) {
        insights.add(insight);
      }
    }

    insights.sort((a, b) {
      final severityCmp = b.severity.index.compareTo(a.severity.index);
      if (severityCmp != 0) return severityCmp;
      return b.missRate.compareTo(a.missRate);
    });

    return insights;
  }

  FrictionInsight? _analyzeHabit({
    required Habit habit,
    required Map<DateTime, HabitLog> dailyLogs,
    required DateTime windowStart,
    required DateTime windowEnd,
  }) {
    final createdDay = _normalizeDate(habit.createdAt);
    final effectiveStart =
        createdDay.isAfter(windowStart) ? createdDay : windowStart;

    if (effectiveStart.isAfter(windowEnd)) return null;

    if (habit.frequency != HabitFrequency.daily) {
      return _analyzeLoggedOnlyHabit(habit, dailyLogs);
    }

    final stats = _collectDailyStats(
      dailyLogs: dailyLogs,
      start: effectiveStart,
      end: windowEnd,
    );

    if (stats.evaluatedDays < 4 || stats.missRate < 0.25) {
      return null;
    }

    final pattern = _classifyPattern(stats);
    final severity = _classifySeverity(stats.missRate, pattern);

    return FrictionInsight(
      habitId: habit.id,
      habitTitle: habit.title,
      patternType: pattern,
      severity: severity,
      missRate: stats.missRate,
      worstDayOfWeek: stats.worstDayOfWeek,
      recommendation: _buildRecommendation(
        habitTitle: habit.title,
        pattern: pattern,
        worstDayOfWeek: stats.worstDayOfWeek,
      ),
    );
  }

  FrictionInsight? _analyzeLoggedOnlyHabit(
    Habit habit,
    Map<DateTime, HabitLog> dailyLogs,
  ) {
    final activeLogs = dailyLogs.values.where((l) => !l.isFrozen).toList();
    if (activeLogs.length < 3) return null;

    final missed = activeLogs
        .where((l) => l.status != HabitLogStatus.completed)
        .length;
    final missRate = missed / activeLogs.length;
    if (missRate < 0.25) return null;

    final missesByWeekday = <int, int>{};
    for (final log in activeLogs) {
      if (log.status != HabitLogStatus.completed) {
        final weekday = log.targetDate.weekday;
        missesByWeekday[weekday] = (missesByWeekday[weekday] ?? 0) + 1;
      }
    }
    final worstDay = _maxKey(missesByWeekday);

    return FrictionInsight(
      habitId: habit.id,
      habitTitle: habit.title,
      patternType: FrictionPatternType.consistentMisses,
      severity: _classifySeverity(missRate, FrictionPatternType.consistentMisses),
      missRate: missRate,
      worstDayOfWeek: worstDay,
      recommendation: _buildRecommendation(
        habitTitle: habit.title,
        pattern: FrictionPatternType.consistentMisses,
        worstDayOfWeek: worstDay,
      ),
    );
  }

  _DailyWindowStats _collectDailyStats({
    required Map<DateTime, HabitLog> dailyLogs,
    required DateTime start,
    required DateTime end,
  }) {
    var evaluatedDays = 0;
    var missedDays = 0;
    var weekdayTotal = 0;
    var weekdayMissed = 0;
    var weekendTotal = 0;
    var weekendMissed = 0;
    var recentTotal = 0;
    var recentMissed = 0;
    var priorTotal = 0;
    var priorMissed = 0;
    final missesByWeekday = <int, int>{};

    final recentThreshold = end.subtract(const Duration(days: 6));

    for (var day = start;
        !day.isAfter(end);
        day = day.add(const Duration(days: 1))) {
      final log = dailyLogs[day];
      if (log != null && log.isFrozen) {
        continue;
      }

      evaluatedDays++;
      final isCompleted = log?.status == HabitLogStatus.completed;
      final isMissed = !isCompleted;
      if (isMissed) {
        missedDays++;
        missesByWeekday[day.weekday] = (missesByWeekday[day.weekday] ?? 0) + 1;
      }

      final isWeekend =
          day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;
      if (isWeekend) {
        weekendTotal++;
        if (isMissed) weekendMissed++;
      } else {
        weekdayTotal++;
        if (isMissed) weekdayMissed++;
      }

      if (!day.isBefore(recentThreshold)) {
        recentTotal++;
        if (isMissed) recentMissed++;
      } else {
        priorTotal++;
        if (isMissed) priorMissed++;
      }
    }

    return _DailyWindowStats(
      evaluatedDays: evaluatedDays,
      missedDays: missedDays,
      weekdayMissRate: weekdayTotal == 0 ? 0.0 : weekdayMissed / weekdayTotal,
      weekendMissRate: weekendTotal == 0 ? 0.0 : weekendMissed / weekendTotal,
      recentMissRate: recentTotal == 0 ? 0.0 : recentMissed / recentTotal,
      priorMissRate: priorTotal == 0 ? 0.0 : priorMissed / priorTotal,
      hasWeekendSample: weekendTotal >= 2,
      hasWeekdaySample: weekdayTotal >= 3,
      hasPriorSample: priorTotal >= 5,
      worstDayOfWeek: _maxKey(missesByWeekday),
    );
  }

  FrictionPatternType _classifyPattern(_DailyWindowStats stats) {
    if (stats.hasWeekendSample &&
        stats.hasWeekdaySample &&
        stats.weekendMissRate - stats.weekdayMissRate >= 0.25) {
      return FrictionPatternType.weekendDropoff;
    }
    if (stats.hasWeekendSample &&
        stats.hasWeekdaySample &&
        stats.weekdayMissRate - stats.weekendMissRate >= 0.25) {
      return FrictionPatternType.weekdayDropoff;
    }
    if (stats.hasPriorSample &&
        stats.recentMissRate - stats.priorMissRate >= 0.25) {
      return FrictionPatternType.decliningTrend;
    }
    if (stats.recentMissRate >= 0.6 && stats.missRate < 0.5) {
      return FrictionPatternType.streakBreakRisk;
    }
    return FrictionPatternType.consistentMisses;
  }

  FrictionSeverity _classifySeverity(
    double missRate,
    FrictionPatternType pattern,
  ) {
    if (missRate >= 0.6 || pattern == FrictionPatternType.streakBreakRisk) {
      return FrictionSeverity.high;
    }
    if (missRate >= 0.4) {
      return FrictionSeverity.medium;
    }
    return FrictionSeverity.low;
  }

  static String _buildRecommendation({
    required String habitTitle,
    required FrictionPatternType pattern,
    required int? worstDayOfWeek,
  }) {
    final dayLabel = worstDayOfWeek != null ? _weekdayName(worstDayOfWeek) : null;
    switch (pattern) {
      case FrictionPatternType.weekendDropoff:
        return 'Completion for "$habitTitle" drops on weekends${dayLabel != null ? ' (especially $dayLabel)' : ''}. Consider a lighter weekend target or shifted reminder.';
      case FrictionPatternType.weekdayDropoff:
        return 'Completion for "$habitTitle" dips on workdays${dayLabel != null ? ' (peaking on $dayLabel)' : ''}. Try pairing it with an existing morning or evening routine.';
      case FrictionPatternType.decliningTrend:
        return 'Recent completion for "$habitTitle" has slipped over the past 7 days. Reducing the target temporarily can rebuild momentum.';
      case FrictionPatternType.streakBreakRisk:
        return '"$habitTitle" has frequent recent misses and is at risk of losing consistency. Consider adjusting reminder timing.';
      case FrictionPatternType.consistentMisses:
        return '"$habitTitle" shows recurring misses${dayLabel != null ? ' around $dayLabel' : ''}. Simplify the initial step to lower friction.';
    }
  }

  static int? _maxKey(Map<int, int> counts) {
    if (counts.isEmpty) return null;
    return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  static DateTime _normalizeDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static String _weekdayName(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'Monday';
      case DateTime.tuesday:
        return 'Tuesday';
      case DateTime.wednesday:
        return 'Wednesday';
      case DateTime.thursday:
        return 'Thursday';
      case DateTime.friday:
        return 'Friday';
      case DateTime.saturday:
        return 'Saturday';
      case DateTime.sunday:
        return 'Sunday';
      default:
        return 'that day';
    }
  }
}

class _DailyWindowStats {
  final int evaluatedDays;
  final int missedDays;
  final double weekdayMissRate;
  final double weekendMissRate;
  final double recentMissRate;
  final double priorMissRate;
  final bool hasWeekendSample;
  final bool hasWeekdaySample;
  final bool hasPriorSample;
  final int? worstDayOfWeek;

  const _DailyWindowStats({
    required this.evaluatedDays,
    required this.missedDays,
    required this.weekdayMissRate,
    required this.weekendMissRate,
    required this.recentMissRate,
    required this.priorMissRate,
    required this.hasWeekendSample,
    required this.hasWeekdaySample,
    required this.hasPriorSample,
    required this.worstDayOfWeek,
  });

  double get missRate => evaluatedDays == 0 ? 0.0 : missedDays / evaluatedDays;
}
