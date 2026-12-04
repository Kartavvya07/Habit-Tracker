import 'package:freezed_annotation/freezed_annotation.dart';

part 'optimal_timing_recommendation.freezed.dart';
part 'optimal_timing_recommendation.g.dart';

/// Recommendation produced by [OptimalTimingEngine] indicating whether a
/// habit's reminder time should be shifted to maximize completion probability.
@freezed
class OptimalTimingRecommendation with _$OptimalTimingRecommendation {
  const factory OptimalTimingRecommendation({
    required String habitId,
    String? currentReminderTime,
    required String suggestedReminderTime,
    required int deltaMinutes,
    required bool shouldAdjust,
    required double confidence,
    required double estimatedCompletionLift,
    required int sampleSize,
    required String reason,
  }) = _OptimalTimingRecommendation;

  factory OptimalTimingRecommendation.fromJson(Map<String, dynamic> json) =>
      _$OptimalTimingRecommendationFromJson(json);
}
