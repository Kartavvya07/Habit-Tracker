import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/sync/conflict_resolver.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_color.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_frequency.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_log.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_type.dart';

void main() {
  const resolver = ConflictResolver();

  group('SyncVersion ordering', () {
    test('orders by UTC timestamp, then logicalClock, then nodeId', () {
      final t1 = DateTime.utc(2026, 11, 29, 10, 0, 0);
      final t2 = DateTime.utc(2026, 11, 29, 10, 0, 1);

      final a = SyncVersion(updatedAt: t1, logicalClock: 2, nodeId: 'dev-b');
      final b = SyncVersion(updatedAt: t2, logicalClock: 1, nodeId: 'dev-a');
      expect(a.compareTo(b), lessThan(0));

      final c = SyncVersion(updatedAt: t1, logicalClock: 3, nodeId: 'dev-a');
      expect(c.compareTo(a), greaterThan(0));

      final d = SyncVersion(updatedAt: t1, logicalClock: 2, nodeId: 'dev-a');
      expect(a.compareTo(d), greaterThan(0));
    });
  });

  group('ConflictResolver.resolveFieldMap', () {
    test('merges disjoint offline field edits commutatively without data loss', () {
      final t1 = DateTime.utc(2026, 11, 29, 9, 0);
      final t2 = DateTime.utc(2026, 11, 29, 9, 5);

      final local = {
        'title': VersionedField(
          value: 'Drink Water',
          version: SyncVersion(updatedAt: t2, nodeId: 'phone'),
        ),
        'targetCount': VersionedField(
          value: 8,
          version: SyncVersion(updatedAt: t1, nodeId: 'phone'),
        ),
      };

      final remote = {
        'title': VersionedField(
          value: 'Water',
          version: SyncVersion(updatedAt: t1, nodeId: 'tablet'),
        ),
        'targetCount': VersionedField(
          value: 10,
          version: SyncVersion(updatedAt: t2, nodeId: 'tablet'),
        ),
        'reminderTime': VersionedField(
          value: '08:30',
          version: SyncVersion(updatedAt: t2, nodeId: 'tablet'),
        ),
      };

      final forward = resolver.resolveFieldMap(local: local, remote: remote);
      final reverse = resolver.resolveFieldMap(local: remote, remote: local);

      expect(forward.winner, equals(ConflictWinner.merged));
      expect(forward.resolved['title']?.value, equals('Drink Water'));
      expect(forward.resolved['targetCount']?.value, equals(10));
      expect(forward.resolved['reminderTime']?.value, equals('08:30'));

      // Commutativity: identical resolved values regardless of merge direction
      expect(
        reverse.resolved.map((k, v) => MapEntry(k, v.value)),
        equals(forward.resolved.map((k, v) => MapEntry(k, v.value))),
      );
    });
  });

  group('ConflictResolver.resolveHabit', () {
    final created = DateTime.utc(2026, 11, 1, 8, 0);
    final tOld = DateTime.utc(2026, 11, 29, 8, 0);
    final tNew = DateTime.utc(2026, 11, 29, 9, 0);

    final baseHabit = Habit(
      id: 'h-1',
      title: 'Read',
      description: 'Read 10 pages',
      icon: 'book',
      color: HabitColor.blue,
      frequency: HabitFrequency.daily,
      habitType: HabitType.numeric,
      targetCount: 10,
      createdAt: created,
      updatedAt: tOld,
    );

    test('preserves simultaneous field-level edits and earliest createdAt', () {
      final local = baseHabit.copyWith(
        title: 'Read Non-Fiction',
        createdAt: created.add(const Duration(minutes: 5)),
        updatedAt: tNew,
      );
      final remote = baseHabit.copyWith(
        reminderTime: '21:00',
        isReminderEnabled: true,
        updatedAt: tNew,
      );

      final result = resolver.resolveHabit(
        local: local,
        remote: remote,
        localNodeId: 'device-a',
        remoteNodeId: 'device-b',
        localFieldVersions: {
          'title': SyncVersion(updatedAt: tNew, nodeId: 'device-a'),
          'reminderTime': SyncVersion(updatedAt: tOld, nodeId: 'device-a'),
          'isReminderEnabled': SyncVersion(updatedAt: tOld, nodeId: 'device-a'),
        },
        remoteFieldVersions: {
          'title': SyncVersion(updatedAt: tOld, nodeId: 'device-b'),
          'reminderTime': SyncVersion(updatedAt: tNew, nodeId: 'device-b'),
          'isReminderEnabled': SyncVersion(updatedAt: tNew, nodeId: 'device-b'),
        },
      );

      expect(result.winner, equals(ConflictWinner.merged));
      expect(result.resolved.title, equals('Read Non-Fiction'));
      expect(result.resolved.reminderTime, equals('21:00'));
      expect(result.resolved.isReminderEnabled, isTrue);
      expect(result.resolved.createdAt, equals(created));
      expect(
        result.conflictedFields,
        containsAll(['title', 'reminderTime', 'isReminderEnabled']),
      );
    });

    test('throws ArgumentError when habit IDs differ', () {
      expect(
        () => resolver.resolveHabit(
          local: baseHabit,
          remote: baseHabit.copyWith(id: 'h-2'),
        ),
        throwsArgumentError,
      );
    });
  });

  group('ConflictResolver.resolveHabitLog', () {
    final day = DateTime(2026, 11, 29);

    test('uses CRDT max-register and OR-freeze on simultaneous offline updates', () {
      final local = HabitLog(
        id: 'log-1',
        habitId: 'h-1',
        targetDate: day,
        status: HabitLogStatus.inProgress,
        currentValue: 4,
        isFrozen: true,
      );
      final remote = HabitLog(
        id: 'log-1',
        habitId: 'h-1',
        targetDate: day,
        status: HabitLogStatus.completed,
        currentValue: 8,
        isFrozen: false,
      );

      final result = resolver.resolveHabitLog(local: local, remote: remote);

      expect(result.winner, equals(ConflictWinner.merged));
      expect(result.resolved.currentValue, equals(8));
      expect(result.resolved.status, equals(HabitLogStatus.completed));
      expect(result.resolved.isFrozen, isTrue);
    });

    test('respects newer version timestamp while preserving freeze protection', () {
      final tOld = DateTime.utc(2026, 11, 29, 8, 0);
      final tNew = DateTime.utc(2026, 11, 29, 12, 0);

      final local = HabitLog(
        id: 'log-1',
        habitId: 'h-1',
        targetDate: day,
        status: HabitLogStatus.completed,
        currentValue: 10,
        isFrozen: false,
      );
      final remote = HabitLog(
        id: 'log-1',
        habitId: 'h-1',
        targetDate: day,
        status: HabitLogStatus.inProgress,
        currentValue: 6,
        isFrozen: true,
      );

      final result = resolver.resolveHabitLog(
        local: local,
        remote: remote,
        localVersion: SyncVersion(updatedAt: tOld, nodeId: 'a'),
        remoteVersion: SyncVersion(updatedAt: tNew, nodeId: 'b'),
      );

      expect(result.resolved.status, equals(HabitLogStatus.inProgress));
      expect(result.resolved.currentValue, equals(6));
      expect(result.resolved.isFrozen, isTrue);
      expect(result.winner, equals(ConflictWinner.remote));
    });

    test('throws ArgumentError for mismatched logId or habitId', () {
      final local = HabitLog(
        id: 'log-1',
        habitId: 'h-1',
        targetDate: day,
      );
      expect(
        () => resolver.resolveHabitLog(
          local: local,
          remote: local.copyWith(id: 'log-2'),
        ),
        throwsArgumentError,
      );
      expect(
        () => resolver.resolveHabitLog(
          local: local,
          remote: local.copyWith(habitId: 'h-2'),
        ),
        throwsArgumentError,
      );
    });
  });

  group('ConflictResolver.mergeCollection', () {
    test('unions unique items and resolves shared IDs', () {
      final day = DateTime(2026, 11, 29);
      final localLogs = [
        HabitLog(id: 'l1', habitId: 'h1', targetDate: day, currentValue: 2),
        HabitLog(id: 'l2', habitId: 'h1', targetDate: day, currentValue: 5),
      ];
      final remoteLogs = [
        HabitLog(id: 'l2', habitId: 'h1', targetDate: day, currentValue: 7),
        HabitLog(id: 'l3', habitId: 'h1', targetDate: day, currentValue: 1),
      ];

      final merged = resolver.mergeCollection<HabitLog>(
        local: localLogs,
        remote: remoteLogs,
        idOf: (l) => l.id,
        resolveItem: (l, r) => resolver.resolveHabitLog(local: l, remote: r),
      );

      expect(merged.map((l) => l.id).toList(), equals(['l1', 'l2', 'l3']));
      expect(merged.firstWhere((l) => l.id == 'l2').currentValue, equals(7));
    });
  });
}
