import 'package:freezed_annotation/freezed_annotation.dart';

part 'friction_insight.freezed.dart';
part 'friction_insight.g.dart';

enum FrictionSeverity {
  low,
  medium,
  high,
}

enum FrictionPatternType {
  consistentMisses,
  weekdayDropoff,
  weekendDropoff,
  decliningTrend,
  streakBreakRisk,
}

/// Local behavioral friction finding generated on-device without network calls.
@freezed
class FrictionInsight with _$FrictionInsight {
  const factory FrictionInsight({
    required String habitId,
    required String habitTitle,
    required FrictionPatternType patternType,
    required FrictionSeverity severity,
    required double missRate,
    int? worstDayOfWeek,
    required String recommendation,
  }) = _FrictionInsight;

  factory FrictionInsight.fromJson(Map<String, dynamic> json) =>
      _$FrictionInsightFromJson(json);
}
