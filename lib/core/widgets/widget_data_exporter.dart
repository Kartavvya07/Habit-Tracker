import 'dart:convert';

import '../../features/habits/domain/entities/habit.dart';
import '../../features/habits/domain/entities/habit_log.dart';
import '../../features/habits/domain/repositories/habit_repository.dart';
import 'widget_snapshot.dart';
import 'widget_storage_bridge.dart';

/// Exports active habit and daily completion snapshots to shared native storage.
class WidgetDataExporter {
  final HabitRepository _repository;
  final WidgetStorageBridge _storageBridge;
  final DateTime Function() _clock;

  WidgetDataExporter(
    this._repository,
    this._storageBridge, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Builds a snapshot for [targetDate] (defaults to today) and persists it.
  Future<WidgetSnapshot> exportSnapshot({DateTime? targetDate}) async {
    final now = _clock();
    final effectiveDate = targetDate ?? now;
    final normalizedDate = DateTime(
      effectiveDate.year,
      effectiveDate.month,
      effectiveDate.day,
    );

    final activeHabits = await _repository.getActiveHabits();
    final logs = await _repository.getLogsForDate(normalizedDate);

    final logsByHabitId = <String, HabitLog>{
      for (final log in logs) log.habitId: log,
    };

    final items = activeHabits
        .map((habit) => _toWidgetItem(habit, logsByHabitId[habit.id]))
        .toList();

    final completedCount = items.where((item) => item.isCompleted).length;

    final snapshot = WidgetSnapshot(
      date: _formatDate(normalizedDate),
      updatedAt: now.toIso8601String(),
      totalCount: items.length,
      completedCount: completedCount,
      habits: items,
    );

    await _storageBridge.writeSnapshot(jsonEncode(snapshot.toJson()));
    return snapshot;
  }

  /// Best-effort export for today used by lifecycle hooks without failing writes.
  Future<void> tryExportToday() async {
    try {
      await exportSnapshot();
    } catch (_) {
      // Widget export must never break primary habit persistence.
    }
  }

  WidgetHabitItem _toWidgetItem(Habit habit, HabitLog? log) {
    final currentValue = log?.currentValue ?? 0;
    final isCompleted = log != null &&
        (log.status == HabitLogStatus.completed ||
            currentValue >= habit.targetCount);

    return WidgetHabitItem(
      id: habit.id,
      title: habit.title,
      icon: habit.icon,
      color: habit.color.name,
      habitType: habit.habitType.name,
      targetCount: habit.targetCount,
      currentValue: currentValue,
      isCompleted: isCompleted,
      frequency: habit.frequency.name,
    );
  }

  static String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
