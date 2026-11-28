import '../entities/analytics_models.dart';

/// Repository interface for optimized SQL analytics aggregations.
abstract class AnalyticsRepository {
  Future<CompletionRateSummary> getCompletionRateSummary({
    DateTime? startDate,
    DateTime? endDate,
    String? habitId,
  });

  Future<List<MonthlyCompletionCount>> getMonthlyCompletionCounts({
    DateTime? startDate,
    DateTime? endDate,
    String? habitId,
  });

  Future<List<DailyTrendPoint>> getDailyTrend({
    required DateTime startDate,
    required DateTime endDate,
    String? habitId,
  });
}
