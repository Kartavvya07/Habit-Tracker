import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/features/ai_coach/domain/usecases/nlp_habit_parser.dart';
import 'package:habit_tracker/features/ai_coach/presentation/providers/nlp_habit_parser_provider.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_frequency.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_type.dart';

void main() {
  const parser = NlpHabitParser();

  group('NlpHabitParser', () {
    test('returns empty draft for blank input', () {
      final result = parser.parse('   ');
      expect(result.title, isEmpty);
      expect(result.isReminderEnabled, isFalse);
      expect(result.reminderTime, isNull);
    });

    test('parses numeric daily habit with explicit 12-hour reminder time', () {
      final result = parser.parse('Drink 8 glasses of water daily at 8:30 AM');

      expect(result.title, equals('Drink 8 glasses of water'));
      expect(result.frequency, equals(HabitFrequency.daily));
      expect(result.habitType, equals(HabitType.numeric));
      expect(result.targetCount, equals(8));
      expect(result.unit, equals('glasses'));
      expect(result.reminderTime, equals('08:30'));
      expect(result.isReminderEnabled, isTrue);
      expect(result.confidence, greaterThanOrEqualTo(0.8));
    });

    test('parses timer habit with compound duration and morning keyword', () {
      final result = parser.parse('Meditate for 1 hour 30 minutes every morning');

      expect(result.title, equals('Meditate'));
      expect(result.frequency, equals(HabitFrequency.daily));
      expect(result.habitType, equals(HabitType.timer));
      expect(result.targetCount, equals(5400));
      expect(result.unit, equals('seconds'));
      expect(result.reminderTime, equals('08:00'));
      expect(result.isReminderEnabled, isTrue);
    });

    test('parses weekly habit with weekday phrase and 24-hour time', () {
      final result = parser.parse('Review weekly goals on Sundays at 19:45');

      expect(result.frequency, equals(HabitFrequency.weekly));
      expect(result.habitType, equals(HabitType.boolean));
      expect(result.targetCount, equals(1));
      expect(result.reminderTime, equals('19:45'));
      expect(result.isReminderEnabled, isTrue);
      expect(result.title, equals('Review goals'));
    });

    test('parses monthly numeric habit without reminder', () {
      final result = parser.parse('Read 2 books monthly');

      expect(result.frequency, equals(HabitFrequency.monthly));
      expect(result.habitType, equals(HabitType.boolean));
      expect(result.reminderTime, isNull);
      expect(result.isReminderEnabled, isFalse);
      expect(result.title, equals('Read 2 books'));
    });

    test('parses 12am and 12pm edge cases accurately', () {
      final noon = parser.parse('Stretch at 12pm');
      final midnight = parser.parse('Journal at 12am');

      expect(noon.reminderTime, equals('12:00'));
      expect(midnight.reminderTime, equals('00:00'));
    });

    test('parses single minute timer duration and bedtime hint', () {
      final result = parser.parse('Read for 25 min before bed');

      expect(result.habitType, equals(HabitType.timer));
      expect(result.targetCount, equals(1500));
      expect(result.reminderTime, equals('21:30'));
      expect(result.title, equals('Read'));
    });

    test('provider exposes NlpHabitParser instance', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final provided = container.read(nlpHabitParserProvider);
      expect(provided.parse('Walk 5000 steps daily').targetCount, equals(5000));
    });
  });
}
