import '../../../../core/widgets/widget_data_exporter.dart';
import '../repositories/habit_repository.dart';
import 'cancel_habit_reminders_use_case.dart';

/// Use case for archiving an existing habit by its unique ID.
class ArchiveHabitUseCase {
  final HabitRepository _repository;
  final CancelHabitRemindersUseCase? _cancelRemindersUseCase;
  final WidgetDataExporter? _widgetDataExporter;

  const ArchiveHabitUseCase(
    this._repository, [
    this._cancelRemindersUseCase,
    this._widgetDataExporter,
  ]);

  /// Archives the habit identified by [id] and cancels its reminders.
  Future<void> execute(String id) async {
    await _repository.archiveHabit(id);
    if (_cancelRemindersUseCase != null) {
      await _cancelRemindersUseCase.execute(id);
    }
    await _widgetDataExporter?.tryExportToday();
  }
}
