import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/database/app_database.dart';

void main() {
  group('Database Schema & Migration Tests', () {
    test('schema version is 4', () {
      final db = AppDatabase(NativeDatabase.memory());
      expect(db.schemaVersion, equals(4));
      db.close();
    });

    test('Migration to schema version 4 creates gamification tables', () async {
      // Step 1: Initialize database schema
      final executor = NativeDatabase.memory();
      final rawDb = AppDatabase(executor);

      // Verify opening db runs migration and creates tables
      await rawDb.customStatement('SELECT 1;');

      // Query sqlite_master to verify tables exist
      final tables = await rawDb.customSelect(
        "SELECT name FROM sqlite_master WHERE type='table';",
      ).get();

      final tableNames = tables.map((row) => row.read<String>('name')).toList();

      expect(tableNames, contains('habits'));
      expect(tableNames, contains('habit_logs'));
      expect(tableNames, contains('user_progress'));
      expect(tableNames, contains('quests'));

      // Verify reminder columns exist in habits table
      final pragmaColumns = await rawDb.customSelect(
        "PRAGMA table_info('habits');",
      ).get();

      final columnNames =
          pragmaColumns.map((row) => row.read<String>('name')).toList();

      expect(columnNames, contains('reminder_time'));
      expect(columnNames, contains('is_reminder_enabled'));

      await rawDb.close();
    });

    test('Upgrades v3 database to v4 creating user_progress and quests while preserving habits', () async {
      final db = AppDatabase(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('''
              CREATE TABLE habits (
                id TEXT NOT NULL PRIMARY KEY,
                title TEXT NOT NULL,
                description TEXT NOT NULL DEFAULT '',
                icon TEXT NOT NULL DEFAULT 'check',
                color TEXT NOT NULL,
                frequency TEXT NOT NULL,
                habit_type TEXT NOT NULL,
                target_count INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL,
                is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
                reminder_time TEXT,
                is_reminder_enabled INTEGER NOT NULL DEFAULT 0 CHECK (is_reminder_enabled IN (0, 1))
              );
            ''');
            rawDb.execute('''
              CREATE TABLE habit_logs (
                id TEXT NOT NULL PRIMARY KEY,
                habit_id TEXT NOT NULL REFERENCES habits(id) ON DELETE CASCADE,
                target_date TEXT NOT NULL,
                status TEXT NOT NULL,
                current_value INTEGER NOT NULL DEFAULT 0,
                is_frozen INTEGER NOT NULL DEFAULT 0 CHECK (is_frozen IN (0, 1))
              );
            ''');
            rawDb.execute('''
              INSERT INTO habits (
                id, title, color, frequency, habit_type, created_at, updated_at
              ) VALUES (
                'v3-habit-1', 'Existing v3 Habit', 'blue', 'daily', 'boolean',
                '2026-08-01T08:00:00.000', '2026-08-01T08:00:00.000'
              );
            ''');
            rawDb.execute('PRAGMA user_version = 3;');
          },
        ),
      );

      final tables = await db.customSelect(
        "SELECT name FROM sqlite_master WHERE type='table';",
      ).get();
      final tableNames = tables.map((row) => row.read<String>('name')).toList();

      expect(tableNames, contains('user_progress'));
      expect(tableNames, contains('quests'));

      final preservedHabit = await db.habitsDao.getHabitById('v3-habit-1');
      expect(preservedHabit, isNotNull);
      expect(preservedHabit!.title, equals('Existing v3 Habit'));

      await db.close();
    });

    test('Foreign key constraint enforces CASCADE deletion of habit_logs when habit is deleted', () async {
      final db = AppDatabase(NativeDatabase.memory());
      final now = DateTime.parse('2026-07-28T12:00:00.000Z');

      // Insert habit into habits table
      await db.into(db.habits).insert(
            HabitsCompanion.insert(
              id: 'habit-cascade-1',
              title: 'Cascade Test Habit',
              color: 'blue',
              frequency: 'daily',
              habitType: 'boolean',
              createdAt: now,
              updatedAt: now,
            ),
          );

      // Insert habit log into habit_logs table
      await db.habitLogsDao.insertLog(
        HabitLogsCompanion.insert(
          id: 'log-cascade-1',
          habitId: 'habit-cascade-1',
          targetDate: now,
          status: 'completed',
        ),
      );

      // Verify habit log exists
      final logBeforeDelete = await db.habitLogsDao.getLogById('log-cascade-1');
      expect(logBeforeDelete, isNotNull);

      // Delete parent habit from habits table
      await (db.delete(db.habits)..where((tbl) => tbl.id.equals('habit-cascade-1'))).go();

      // Verify habit log is automatically deleted via foreign key CASCADE
      final logAfterDelete = await db.habitLogsDao.getLogById('log-cascade-1');
      expect(logAfterDelete, isNull);

      await db.close();
    });

    test('Composite index idx_habit_logs_habit_target_date exists in SQLite master', () async {
      final db = AppDatabase(NativeDatabase.memory());

      // Trigger database opening and migration
      await db.customStatement('SELECT 1;');

      final indices = await db.customSelect(
        "SELECT name FROM sqlite_master WHERE type='index';",
      ).get();

      final indexNames = indices.map((row) => row.read<String>('name')).toList();

      expect(indexNames, contains('idx_habit_logs_habit_target_date'));

      await db.close();
    });
  });
}
