import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../habits/domain/entities/habit_frequency.dart';
import '../../../habits/domain/entities/habit_type.dart';

part 'parsed_habit_draft.freezed.dart';
part 'parsed_habit_draft.g.dart';

/// Structured habit draft extracted from a natural language prompt by [NlpHabitParser].
@freezed
class ParsedHabitDraft with _$ParsedHabitDraft {
  const factory ParsedHabitDraft({
    required String rawInput,
    required String title,
    @Default(HabitFrequency.daily) HabitFrequency frequency,
    @Default(HabitType.boolean) HabitType habitType,
    @Default(1) int targetCount,
    String? targetUnit,
    String? reminderTime,
    @Default(false) bool isReminderEnabled,
    @Default(0.0) double confidence,
  }) = _ParsedHabitDraft;

  factory ParsedHabitDraft.fromJson(Map<String, dynamic> json) =>
      _$ParsedHabitDraftFromJson(json);
}
