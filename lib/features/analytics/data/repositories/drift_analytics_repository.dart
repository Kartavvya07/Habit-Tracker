import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../domain/entities/analytics_models.dart';
import '../../domain/repositories/analytics_repository.dart';

/// Drift SQLite implementation of [AnalyticsRepository] using single-pass SQL aggregations.
class DriftAnalyticsRepository implements AnalyticsRepository {
  final AppDatabase _db;

  DriftAnalyticsRepository(this._db);

  DateTime _startOfDay(DateTime date) => date.isUtc
      ? DateTime.utc(date.year, date.month, date.day)
      : DateTime(date.year, date.month, date.day);

  DateTime _endOfDay(DateTime date) => date.isUtc
      ? DateTime.utc(date.year, date.month, date.day, 23, 59, 59, 999, 999)
      : DateTime(date.year, date.month, date.day, 23, 59, 59, 999, 999);

  ({String whereSql, List<Variable> variables}) _buildWhereClause({
    DateTime? startDate,
    DateTime? endDate,
    String? habitId,
  }) {
    final clauses = <String>[];
    final variables = <Variable>[];

    if (habitId != null && habitId.isNotEmpty) {
      clauses.add('habit_id = ?');
      variables.add(Variable.withString(habitId));
    }
    if (startDate != null) {
      clauses.add('target_date >= ?');
      variables.add(Variable.withDateTime(_startOfDay(startDate)));
    }
    if (endDate != null) {
      clauses.add('target_date <= ?');
      variables.add(Variable.withDateTime(_endOfDay(endDate)));
    }

    final whereSql = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    return (whereSql: whereSql, variables: variables);
  }

  @override
  Future<CompletionRateSummary> getCompletionRateSummary({
    DateTime? startDate,
    DateTime? endDate,
    String? habitId,
  }) async {
    final filter = _buildWhereClause(
      startDate: startDate,
      endDate: endDate,
      habitId: habitId,
    );

    final row = await _db
        .customSelect(
          '''
          SELECT
            COUNT(*) AS total_logs,
            COALESCE(SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END), 0) AS completed_logs,
            COALESCE(SUM(CASE WHEN status = 'skipped' THEN 1 ELSE 0 END), 0) AS skipped_logs,
            COALESCE(SUM(CASE WHEN status = 'failed' THEN 1 ELSE 0 END), 0) AS failed_logs,
            COALESCE(SUM(CASE WHEN status = 'inProgress' THEN 1 ELSE 0 END), 0) AS in_progress_logs,
            COALESCE(SUM(CASE WHEN is_frozen = 1 THEN 1 ELSE 0 END), 0) AS frozen_logs
          FROM habit_logs
          ${filter.whereSql}
          ''',
          variables: filter.variables,
          readsFrom: {_db.habitLogs},
        )
        .getSingle();

    final totalLogs = row.read<int>('total_logs');
    final completedLogs = row.read<int>('completed_logs');
    final completionRate = totalLogs == 0 ? 0.0 : completedLogs / totalLogs;

    return CompletionRateSummary(
      totalLogs: totalLogs,
      completedLogs: completedLogs,
      skippedLogs: row.read<int>('skipped_logs'),
      failedLogs: row.read<int>('failed_logs'),
      inProgressLogs: row.read<int>('in_progress_logs'),
      frozenLogs: row.read<int>('frozen_logs'),
      completionRate: completionRate,
    );
  }

  @override
  Future<List<MonthlyCompletionCount>> getMonthlyCompletionCounts({
    DateTime? startDate,
    DateTime? endDate,
    String? habitId,
  }) async {
    final filter = _buildWhereClause(
      startDate: startDate,
      endDate: endDate,
      habitId: habitId,
    );

    final rows = await _db
        .customSelect(
          '''
          SELECT
            substr(target_date, 1, 7) AS month_key,
            COUNT(*) AS total_logs,
            COALESCE(SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END), 0) AS completed_logs
          FROM habit_logs
          ${filter.whereSql}
          GROUP BY month_key
          ORDER BY month_key ASC
          ''',
          variables: filter.variables,
          readsFrom: {_db.habitLogs},
        )
        .get();

    return rows.map((row) {
      final totalLogs = row.read<int>('total_logs');
      final completedLogs = row.read<int>('completed_logs');
      return MonthlyCompletionCount(
        month: row.read<String>('month_key'),
        totalLogs: totalLogs,
        completedLogs: completedLogs,
        completionRate: totalLogs == 0 ? 0.0 : completedLogs / totalLogs,
      );
    }).toList();
  }

  @override
  Future<List<DailyTrendPoint>> getDailyTrend({
    required DateTime startDate,
    required DateTime endDate,
    String? habitId,
  }) async {
    final filter = _buildWhereClause(
      startDate: startDate,
      endDate: endDate,
      habitId: habitId,
    );

    final rows = await _db
        .customSelect(
          '''
          SELECT
            substr(target_date, 1, 10) AS day_key,
            COUNT(*) AS total_logs,
            COALESCE(SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END), 0) AS completed_logs,
            COALESCE(SUM(current_value), 0) AS total_value
          FROM habit_logs
          ${filter.whereSql}
          GROUP BY day_key
          ORDER BY day_key ASC
          ''',
          variables: filter.variables,
          readsFrom: {_db.habitLogs},
        )
        .get();

    return rows.map((row) {
      final totalLogs = row.read<int>('total_logs');
      final completedLogs = row.read<int>('completed_logs');
      return DailyTrendPoint(
        date: row.read<String>('day_key'),
        totalLogs: totalLogs,
        completedLogs: completedLogs,
        totalValue: row.read<int>('total_value'),
        completionRate: totalLogs == 0 ? 0.0 : completedLogs / totalLogs,
      );
    }).toList();
  }
}
