import 'package:drift/drift.dart';
import 'daos/gamification_dao.dart';
import 'daos/habit_logs_dao.dart';
import 'daos/habits_dao.dart';
import 'tables/habit_logs_table.dart';
import 'tables/habits_table.dart';
import 'tables/quests_table.dart';
import 'tables/user_progress_table.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [Habits, HabitLogs, UserProgressTable, QuestsTable],
  daos: [HabitLogsDao, HabitsDao, GamificationDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON;');
      },
      onUpgrade: (migrator, from, to) async {
        if (from < 2) {
          await migrator.createTable(habitLogs);
        }
        if (from < 3) {
          await migrator.addColumn(habits, habits.reminderTime);
          await migrator.addColumn(habits, habits.isReminderEnabled);
        }
        if (from < 4) {
          await migrator.createTable(userProgressTable);
          await migrator.createTable(questsTable);
        }
      },
    );
  }
}
