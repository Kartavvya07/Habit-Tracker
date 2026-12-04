import 'dart:math' as math;

import '../../../habits/domain/entities/habit.dart';
import '../../../habits/domain/entities/habit_log.dart';
import '../../../habits/domain/repositories/habit_repository.dart';
import '../entities/optimal_timing_recommendation.dart';

/// Analyzes habit completion timestamps using circular time-of-day statistics
/// to recommend optimal reminder times that maximize completion probability.
class OptimalTimingEngine {
  static const int _minutesPerDay = 1440;
  static const String _defaultFallbackTime = '09:00';

  final HabitRepository? _repository;

  const OptimalTimingEngine([this._repository]);

  /// Fetches the habit and its logs from [HabitRepository] and computes an
  /// [OptimalTimingRecommendation].
  ///
  /// Throws [StateError] if constructed without a [HabitRepository].
  /// Throws [ArgumentError] if the habit with [habitId] does not exist.
  Future<OptimalTimingRecommendation> execute({
    required String habitId,
    List<DateTime>? completionTimestamps,
    int minimumSamples = 5,
    int leadTimeMinutes = 15,
    int minimumDeltaMinutes = 30,
    int bucketSizeMinutes = 15,
  }) async {
    final repo = _repository;
    if (repo == null) {
      throw StateError(
        'OptimalTimingEngine requires a HabitRepository to call execute().',
      );
    }

    final habit = await repo.getHabit(habitId);
    if (habit == null) {
      throw ArgumentError('Habit with id "$habitId" not found');
    }

    final logs = await repo.getLogsForHabit(habitId);
    return analyze(
      habit: habit,
      logs: logs,
      completionTimestamps: completionTimestamps,
      minimumSamples: minimumSamples,
      leadTimeMinutes: leadTimeMinutes,
      minimumDeltaMinutes: minimumDeltaMinutes,
      bucketSizeMinutes: bucketSizeMinutes,
    );
  }

  /// Pure synchronous timing analysis over [habit], [logs], and optional
  /// explicit [completionTimestamps].
  OptimalTimingRecommendation analyze({
    required Habit habit,
    required List<HabitLog> logs,
    List<DateTime>? completionTimestamps,
    int minimumSamples = 5,
    int leadTimeMinutes = 15,
    int minimumDeltaMinutes = 30,
    int bucketSizeMinutes = 15,
  }) {
    final currentReminder =
        habit.isReminderEnabled ? habit.reminderTime : null;
    final currentMinutes = parseTimeToMinutes(currentReminder);
    final timestamps = _extractTimestamps(logs, completionTimestamps);

    if (timestamps.length < minimumSamples) {
      final fallback = currentReminder ?? habit.reminderTime ?? _defaultFallbackTime;
      return OptimalTimingRecommendation(
        habitId: habit.id,
        currentReminderTime: currentReminder,
        suggestedReminderTime: fallback,
        deltaMinutes: 0,
        shouldAdjust: false,
        confidence: (timestamps.length / math.max(1, minimumSamples)) * 0.4,
        estimatedCompletionLift: 0.0,
        sampleSize: timestamps.length,
        reason: timestamps.isEmpty
            ? 'Not enough timestamped completions yet to suggest a better reminder time.'
            : 'Need at least $minimumSamples timestamped completions (currently ${timestamps.length}) for a reliable timing recommendation.',
      );
    }

    // Sort chronologically so recency weights increase monotonically.
    final sorted = List<DateTime>.from(timestamps)..sort();
    final n = sorted.length;

    var sumSin = 0.0;
    var sumCos = 0.0;
    var weightSum = 0.0;

    for (var i = 0; i < n; i++) {
      final ts = sorted[i];
      final minutesOfDay = ts.hour * 60 + ts.minute;
      final angle = 2 * math.pi * (minutesOfDay / _minutesPerDay);
      final recencyWeight = n == 1 ? 1.0 : 0.5 + 0.5 * (i / (n - 1));

      sumSin += recencyWeight * math.sin(angle);
      sumCos += recencyWeight * math.cos(angle);
      weightSum += recencyWeight;
    }

    final meanSin = sumSin / weightSum;
    final meanCos = sumCos / weightSum;
    final resultantLength =
        math.sqrt(meanSin * meanSin + meanCos * meanCos).clamp(0.0, 1.0);

    var meanAngle = math.atan2(meanSin, meanCos);
    if (meanAngle < 0) {
      meanAngle += 2 * math.pi;
    }

    final typicalMinutes =
        ((meanAngle / (2 * math.pi)) * _minutesPerDay).round() % _minutesPerDay;

    // Suggest reminder slightly ahead of the user's typical completion time.
    final rawSuggestedMinutes =
        (typicalMinutes - leadTimeMinutes + _minutesPerDay) % _minutesPerDay;
    final suggestedMinutes =
        roundMinutesToBucket(rawSuggestedMinutes, bucketSizeMinutes);
    final suggestedTime = formatMinutesToTime(suggestedMinutes);
    final typicalTime = formatMinutesToTime(
      roundMinutesToBucket(typicalMinutes, bucketSizeMinutes),
    );

    final sampleFactor = (n / (minimumSamples * 2)).clamp(0.0, 1.0);
    final confidence =
        (sampleFactor * 0.45 + resultantLength * 0.55).clamp(0.0, 1.0);

    final deltaMinutes = currentMinutes == null
        ? 0
        : shortestCircularDeltaMinutes(currentMinutes, suggestedMinutes);

    final hasStrongCluster = resultantLength >= 0.65 && confidence >= 0.55;
    final shouldAdjust = hasStrongCluster &&
        (currentMinutes == null || deltaMinutes.abs() >= minimumDeltaMinutes);

    final completionRate = _computeCompletionRate(logs);
    final estimatedLift = shouldAdjust
        ? _estimateLift(
            completionRate: completionRate,
            resultantLength: resultantLength,
            hasExistingReminder: currentMinutes != null,
          )
        : 0.0;

    final reason = _buildReason(
      shouldAdjust: shouldAdjust,
      hasStrongCluster: hasStrongCluster,
      typicalTime: typicalTime,
      suggestedTime: suggestedTime,
      currentReminder: currentReminder,
      sampleSize: n,
      deltaMinutes: deltaMinutes,
    );

    return OptimalTimingRecommendation(
      habitId: habit.id,
      currentReminderTime: currentReminder,
      suggestedReminderTime: shouldAdjust
          ? suggestedTime
          : (currentReminder ?? suggestedTime),
      deltaMinutes: shouldAdjust ? deltaMinutes : 0,
      shouldAdjust: shouldAdjust,
      confidence: double.parse(confidence.toStringAsFixed(2)),
      estimatedCompletionLift: double.parse(estimatedLift.toStringAsFixed(2)),
      sampleSize: n,
      reason: reason,
    );
  }

  List<DateTime> _extractTimestamps(
    List<HabitLog> logs,
    List<DateTime>? completionTimestamps,
  ) {
    if (completionTimestamps != null && completionTimestamps.isNotEmpty) {
      return completionTimestamps;
    }

    // Extract completed logs that carry a non-midnight time-of-day component.
    return logs
        .where(
          (log) =>
              log.status == HabitLogStatus.completed &&
              (log.targetDate.hour != 0 ||
                  log.targetDate.minute != 0 ||
                  log.targetDate.second != 0),
        )
        .map((log) => log.targetDate)
        .toList();
  }

  double _computeCompletionRate(List<HabitLog> logs) {
    final activeLogs = logs.where((l) => !l.isFrozen).toList();
    if (activeLogs.isEmpty) return 0.5;
    final completed =
        activeLogs.where((l) => l.status == HabitLogStatus.completed).length;
    return (completed / activeLogs.length).clamp(0.0, 1.0);
  }

  double _estimateLift({
    required double completionRate,
    required double resultantLength,
    required bool hasExistingReminder,
  }) {
    final baseGap = (1.0 - completionRate).clamp(0.1, 1.0);
    final multiplier = hasExistingReminder ? 0.45 : 0.60;
    return (baseGap * (0.35 + multiplier * resultantLength)).clamp(0.05, 0.55);
  }

  String _buildReason({
    required bool shouldAdjust,
    required bool hasStrongCluster,
    required String typicalTime,
    required String suggestedTime,
    required String? currentReminder,
    required int sampleSize,
    required int deltaMinutes,
  }) {
    if (!hasStrongCluster) {
      return 'Your $sampleSize completions occur at varied times of day, so keeping your current schedule is recommended.';
    }
    if (!shouldAdjust && currentReminder != null) {
      return 'Your current $currentReminder reminder already aligns well with your typical $typicalTime completion window.';
    }
    if (currentReminder == null) {
      return 'You usually complete this habit around $typicalTime ($sampleSize completions). Setting a reminder at $suggestedTime can boost consistency.';
    }
    final direction = deltaMinutes > 0 ? 'later' : 'earlier';
    return 'You usually complete this habit around $typicalTime ($sampleSize completions). Moving your reminder $direction from $currentReminder to $suggestedTime aligns with your natural window.';
  }

  /// Parses an `"HH:mm"` string into minutes since midnight, or `null` if invalid.
  static int? parseTimeToMinutes(String? time) {
    if (time == null) return null;
    final parts = time.trim().split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  /// Rounds [minutesSinceMidnight] to the nearest [bucketSize] minutes, wrapping 24h.
  static int roundMinutesToBucket(int minutesSinceMidnight, int bucketSize) {
    if (bucketSize <= 1) return minutesSinceMidnight % _minutesPerDay;
    final rounded = ((minutesSinceMidnight / bucketSize).round() * bucketSize) %
        _minutesPerDay;
    return rounded < 0 ? rounded + _minutesPerDay : rounded;
  }

  /// Formats minutes since midnight into `"HH:mm"`.
  static String formatMinutesToTime(int minutesSinceMidnight) {
    final normalized =
        ((minutesSinceMidnight % _minutesPerDay) + _minutesPerDay) %
            _minutesPerDay;
    final hour = (normalized ~/ 60).toString().padLeft(2, '0');
    final minute = (normalized % 60).toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  /// Computes signed shortest delta in minutes from [fromMinutes] to [toMinutes]
  /// in the range `[-720, +720]`.
  static int shortestCircularDeltaMinutes(int fromMinutes, int toMinutes) {
    var diff = (toMinutes - fromMinutes) % _minutesPerDay;
    if (diff > _minutesPerDay ~/ 2) diff -= _minutesPerDay;
    if (diff < -(_minutesPerDay ~/ 2)) diff += _minutesPerDay;
    return diff;
  }
}
