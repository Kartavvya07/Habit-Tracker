import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/notifications/mock_notification_service.dart';
import 'package:habit_tracker/core/notifications/notification_provider.dart';
import 'package:habit_tracker/core/widgets/widget_data_exporter.dart';
import 'package:habit_tracker/core/widgets/widget_provider.dart';
import 'package:habit_tracker/core/widgets/widget_snapshot.dart';
import 'package:habit_tracker/core/widgets/widget_storage_bridge.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_color.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_frequency.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_log.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_type.dart';
import 'package:habit_tracker/features/habits/presentation/providers/habit_providers.dart';
import 'package:habit_tracker/features/habits/presentation/providers/use_case_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/habits/domain/usecases/log_habit_progress_use_case_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WidgetSnapshot Serialization', () {
    test('serializes and deserializes WidgetSnapshot round-trip', () {
      const snapshot = WidgetSnapshot(
        date: '2026-11-29',
        updatedAt: '2026-11-29T08:00:00.000',
        totalCount: 2,
        completedCount: 1,
        habits: [
          WidgetHabitItem(
            id: 'h1',
            title: 'Drink Water',
            icon: 'water_drop',
            color: 'blue',
            habitType: 'numeric',
            targetCount: 8,
            currentValue: 8,
            isCompleted: true,
            frequency: 'daily',
          ),
          WidgetHabitItem(
            id: 'h2',
            title: 'Meditate',
            icon: 'self_improvement',
            color: 'purple',
            habitType: 'timer',
            targetCount: 600,
            currentValue: 120,
            isCompleted: false,
            frequency: 'daily',
          ),
        ],
      );

      final encoded = jsonEncode(snapshot.toJson());
      final decoded = WidgetSnapshot.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );

      expect(decoded, equals(snapshot));
      expect(decoded.habits.first.isCompleted, isTrue);
      expect(decoded.habits.last.currentValue, equals(120));
    });
  });

  group('WidgetDataExporter', () {
    late InMemoryHabitRepository repository;
    late MockWidgetStorageBridge storageBridge;
    late DateTime fixedNow;
    late WidgetDataExporter exporter;

    setUp(() {
      repository = InMemoryHabitRepository();
      storageBridge = MockWidgetStorageBridge();
      fixedNow = DateTime(2026, 11, 29, 9, 30);
      exporter = WidgetDataExporter(
        repository,
        storageBridge,
        clock: () => fixedNow,
      );
    });

    test('exports only active habits and maps today completion state', () async {
      await repository.createHabit(
        Habit(
          id: 'h-active-1',
          title: 'Morning Walk',
          icon: 'directions_walk',
          color: HabitColor.green,
          frequency: HabitFrequency.daily,
          habitType: HabitType.boolean,
          targetCount: 1,
          createdAt: fixedNow,
          updatedAt: fixedNow,
        ),
      );
      await repository.createHabit(
        Habit(
          id: 'h-active-2',
          title: 'Read Pages',
          icon: 'menu_book',
          color: HabitColor.orange,
          frequency: HabitFrequency.daily,
          habitType: HabitType.numeric,
          targetCount: 20,
          createdAt: fixedNow,
          updatedAt: fixedNow,
        ),
      );
      await repository.createHabit(
        Habit(
          id: 'h-archived',
          title: 'Old Habit',
          createdAt: fixedNow,
          updatedAt: fixedNow,
          isArchived: true,
        ),
      );

      await repository.saveHabitLog(
        HabitLog(
          id: 'log-1',
          habitId: 'h-active-1',
          targetDate: DateTime(2026, 11, 29),
          status: HabitLogStatus.completed,
          currentValue: 1,
        ),
      );
      await repository.saveHabitLog(
        HabitLog(
          id: 'log-2',
          habitId: 'h-active-2',
          targetDate: DateTime(2026, 11, 29),
          status: HabitLogStatus.inProgress,
          currentValue: 10,
        ),
      );

      final snapshot = await exporter.exportSnapshot();

      expect(snapshot.date, equals('2026-11-29'));
      expect(snapshot.totalCount, equals(2));
      expect(snapshot.completedCount, equals(1));
      expect(snapshot.habits.map((h) => h.id), equals(['h-active-1', 'h-active-2']));
      expect(snapshot.habits[0].isCompleted, isTrue);
      expect(snapshot.habits[1].isCompleted, isFalse);
      expect(snapshot.habits[1].currentValue, equals(10));

      final storedRaw = await storageBridge.readSnapshot();
      expect(storedRaw, isNotNull);
      final stored = WidgetSnapshot.fromJson(
        jsonDecode(storedRaw!) as Map<String, dynamic>,
      );
      expect(stored, equals(snapshot));
    });
  });

  group('PlatformWidgetStorageBridge', () {
    const channel = MethodChannel(PlatformWidgetStorageBridge.channelName);

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('writes snapshot to SharedPreferences and invokes native MethodChannel',
        () async {
      SharedPreferences.setMockInitialValues({});
      final invokedCalls = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        invokedCalls.add(call);
        return null;
      });

      final bridge = PlatformWidgetStorageBridge();
      const payload = '{"date":"2026-11-29","totalCount":1}';

      await bridge.writeSnapshot(payload);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(PlatformWidgetStorageBridge.snapshotKey),
        equals(payload),
      );
      expect(await bridge.readSnapshot(), equals(payload));
      expect(invokedCalls.length, equals(1));
      expect(invokedCalls.first.method, equals('updateWidgetSnapshot'));
      expect(
        invokedCalls.first.arguments,
        equals({
          'snapshot': payload,
          'appGroupId': PlatformWidgetStorageBridge.appGroupId,
        }),
      );

      await bridge.clearSnapshot();
      expect(await bridge.readSnapshot(), isNull);
      expect(invokedCalls.length, equals(2));
      expect(invokedCalls.last.method, equals('clearWidgetSnapshot'));
    });

    test('handles MissingPluginException gracefully when native side absent',
        () async {
      SharedPreferences.setMockInitialValues({});
      final bridge = PlatformWidgetStorageBridge();

      await bridge.writeSnapshot('{"date":"2026-11-29"}');
      expect(
        await bridge.readSnapshot(),
        equals('{"date":"2026-11-29"}'),
      );
    });
  });

  group('Habit Lifecycle Instant Widget Sync', () {
    late InMemoryHabitRepository repository;
    late MockWidgetStorageBridge storageBridge;
    late ProviderContainer container;

    setUp(() {
      repository = InMemoryHabitRepository();
      storageBridge = MockWidgetStorageBridge();
      container = ProviderContainer(
        overrides: [
          habitRepositoryProvider.overrideWithValue(repository),
          notificationServiceProvider.overrideWithValue(MockNotificationService()),
          widgetStorageBridgeProvider.overrideWithValue(storageBridge),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    WidgetSnapshot readLatestSnapshot() {
      expect(storageBridge.latestSnapshot, isNotNull);
      return WidgetSnapshot.fromJson(
        jsonDecode(storageBridge.latestSnapshot!) as Map<String, dynamic>,
      );
    }

    test('create, log progress, update, archive, restore, delete sync snapshot',
        () async {
      final now = DateTime.now();
      final habit = Habit(
        id: 'sync-h1',
        title: 'Stretch',
        createdAt: now,
        updatedAt: now,
      );

      await container.read(createHabitUseCaseProvider).execute(habit);
      var snap = readLatestSnapshot();
      expect(snap.totalCount, equals(1));
      expect(snap.completedCount, equals(0));
      expect(snap.habits.single.title, equals('Stretch'));

      await container.read(logHabitProgressUseCaseProvider).execute(
            habitId: 'sync-h1',
            status: HabitLogStatus.completed,
          );
      snap = readLatestSnapshot();
      expect(snap.completedCount, equals(1));
      expect(snap.habits.single.isCompleted, isTrue);

      await container
          .read(updateHabitUseCaseProvider)
          .execute(habit.copyWith(title: 'Morning Stretch'));
      snap = readLatestSnapshot();
      expect(snap.habits.single.title, equals('Morning Stretch'));

      await container.read(archiveHabitUseCaseProvider).execute('sync-h1');
      snap = readLatestSnapshot();
      expect(snap.totalCount, equals(0));

      await container.read(restoreHabitUseCaseProvider).execute('sync-h1');
      snap = readLatestSnapshot();
      expect(snap.totalCount, equals(1));

      await container.read(deleteHabitUseCaseProvider).execute('sync-h1');
      snap = readLatestSnapshot();
      expect(snap.totalCount, equals(0));
    });
  });
}
