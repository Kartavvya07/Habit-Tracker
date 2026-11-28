import '../../../../core/widgets/widget_data_exporter.dart';
import '../repositories/habit_repository.dart';
import 'schedule_habit_reminders_use_case.dart';

/// Use case for restoring an archived habit by its unique ID.
class RestoreHabitUseCase {
  final HabitRepository _repository;
  final ScheduleHabitRemindersUseCase? _scheduleRemindersUseCase;
  final WidgetDataExporter? _widgetDataExporter;

  const RestoreHabitUseCase(
    this._repository, [
    this._scheduleRemindersUseCase,
    this._widgetDataExporter,
  ]);

  /// Restores the archived habit identified by [id] and reschedules reminders.
  Future<void> execute(String id) async {
    await _repository.restoreHabit(id);
    if (_scheduleRemindersUseCase != null) {
      final habit = await _repository.getHabit(id);
      if (habit != null && habit.isReminderEnabled) {
        await _scheduleRemindersUseCase.execute(habit);
      }
    }
    await _widgetDataExporter?.tryExportToday();
  }
}
