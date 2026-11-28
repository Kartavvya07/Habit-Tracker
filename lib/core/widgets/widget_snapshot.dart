import 'package:freezed_annotation/freezed_annotation.dart';

part 'widget_snapshot.freezed.dart';
part 'widget_snapshot.g.dart';

/// Serializable snapshot of an active habit for native home screen widgets.
@freezed
class WidgetHabitItem with _$WidgetHabitItem {
  const factory WidgetHabitItem({
    required String id,
    required String title,
    required String icon,
    required String color,
    required String habitType,
    required int targetCount,
    required int currentValue,
    required bool isCompleted,
    required String frequency,
  }) = _WidgetHabitItem;

  factory WidgetHabitItem.fromJson(Map<String, dynamic> json) =>
      _$WidgetHabitItemFromJson(json);
}

/// Serializable daily snapshot payload exported to shared native widget storage.
@freezed
class WidgetSnapshot with _$WidgetSnapshot {
  const factory WidgetSnapshot({
    required String date,
    required String updatedAt,
    required int totalCount,
    required int completedCount,
    required List<WidgetHabitItem> habits,
  }) = _WidgetSnapshot;

  factory WidgetSnapshot.fromJson(Map<String, dynamic> json) =>
      _$WidgetSnapshotFromJson(json);
}
