import 'package:freezed_annotation/freezed_annotation.dart';

part 'analytics_models.freezed.dart';
part 'analytics_models.g.dart';

/// Aggregated completion statistics for a habit or across all habits.
@freezed
class CompletionRateSummary with _$CompletionRateSummary {
  const factory CompletionRateSummary({
    @Default(0) int totalLogs,
    @Default(0) int completedLogs,
    @Default(0) int skippedLogs,
    @Default(0) int failedLogs,
    @Default(0) int inProgressLogs,
    @Default(0) int frozenLogs,
    @Default(0.0) double completionRate,
  }) = _CompletionRateSummary;

  factory CompletionRateSummary.fromJson(Map<String, dynamic> json) =>
      _$CompletionRateSummaryFromJson(json);
}

/// Monthly habit completion totals grouped by `YYYY-MM`.
@freezed
class MonthlyCompletionCount with _$MonthlyCompletionCount {
  const factory MonthlyCompletionCount({
    required String month,
    required int totalLogs,
    required int completedLogs,
    required double completionRate,
  }) = _MonthlyCompletionCount;

  factory MonthlyCompletionCount.fromJson(Map<String, dynamic> json) =>
      _$MonthlyCompletionCountFromJson(json);
}

/// Daily trend point grouped by `YYYY-MM-DD`.
@freezed
class DailyTrendPoint with _$DailyTrendPoint {
  const factory DailyTrendPoint({
    required String date,
    required int totalLogs,
    required int completedLogs,
    required int totalValue,
    required double completionRate,
  }) = _DailyTrendPoint;

  factory DailyTrendPoint.fromJson(Map<String, dynamic> json) =>
      _$DailyTrendPointFromJson(json);
}
