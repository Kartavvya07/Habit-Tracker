import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/features/ai_coach/domain/entities/parsed_habit_draft.dart';
import 'package:habit_tracker/features/ai_coach/domain/usecases/nlp_habit_parser.dart';
import 'package:habit_tracker/features/ai_coach/presentation/providers/nlp_parser_provider.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_frequency.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_type.dart';

void main() {
  group('NlpHabitParser', () {
    const parser = NlpHabitParser();

    test('returns empty draft with zero confidence for blank input', () {
      final result = parser.parse('   ');

      expect(result.title, '');
      expect(result.confidence, 0.0);
      expect(result.isReminderEnabled, isFalse);
    });

    test('parses numeric daily habit with 12h AM reminder time', () {
      final result = parser.parse('Drink 8 glasses of water every day at 9am');

      expect(result.title, 'Drink 8 glasses of water');
      expect(result.frequency, HabitFrequency.daily);
      expect(result.habitType, HabitType.numeric);
      expect(result.targetCount, 8);
      expect(result.targetUnit, 'glasses');
      expect(result.reminderTime, '09:00');
      expect(result.isReminderEnabled, isTrue);
      expect(result.confidence, greaterThan(0.7));
    });

    test('parses timer habit with duration in minutes and morning hint', () {
      final result = parser.parse('Remind me to meditate for 20 minutes every morning');

      expect(result.frequency, HabitFrequency.daily);
      expect(result.habitType, HabitType.timer);
      expect(result.targetCount, 1200);
      expect(result.targetUnit, 'seconds');
      expect(result.reminderTime, '08:00');
      expect(result.isReminderEnabled, isTrue);
      expect(result.title.toLowerCase(), contains('meditate'));
    });

    test('parses compound hour and minute durations accurately', () {
      final result = parser.parse('Deep work for 1 hour 30 minutes at 10:15am');

      expect(result.habitType, HabitType.timer);
      expect(result.targetCount, 5400);
      expect(result.reminderTime, '10:15');
      expect(result.isReminderEnabled, isTrue);
    });

    test('parses half an hour timer phrase', () {
      final result = parser.parse('Practice piano for half an hour in the evening');

      expect(result.habitType, HabitType.timer);
      expect(result.targetCount, 1800);
      expect(result.reminderTime, '19:00');
    });

    test('parses weekly frequency and 24-hour clock time', () {
      final result = parser.parse('Review budget every week at 19:45');

      expect(result.title, 'Review budget');
      expect(result.frequency, HabitFrequency.weekly);
      expect(result.habitType, HabitType.boolean);
      expect(result.targetCount, 1);
      expect(result.reminderTime, '19:45');
      expect(result.isReminderEnabled, isTrue);
    });

    test('parses monthly frequency and numeric target', () {
      final result = parser.parse('Backup 3 drives once a month at 12:00pm');

      expect(result.frequency, HabitFrequency.monthly);
      expect(result.habitType, HabitType.numeric);
      expect(result.targetCount, 3);
      expect(result.targetUnit, 'drives');
      expect(result.reminderTime, '12:00');
    });

    test('parses midnight 12am and bedtime hint cleanly', () {
      final midnightResult = parser.parse('Journal at 12am');
      expect(midnightResult.reminderTime, '00:00');
      expect(midnightResult.habitType, HabitType.boolean);

      final bedtimeResult = parser.parse('Read 20 pages before bed');
      expect(bedtimeResult.habitType, HabitType.numeric);
      expect(bedtimeResult.targetCount, 20);
      expect(bedtimeResult.targetUnit, 'pages');
      expect(bedtimeResult.reminderTime, '21:30');
    });

    test('does not confuse clock time digits with numeric target count', () {
      final result = parser.parse('Stretch at 7pm every day');

      expect(result.title, 'Stretch');
      expect(result.habitType, HabitType.boolean);
      expect(result.targetCount, 1);
      expect(result.reminderTime, '19:00');
    });

    test('ParsedHabitDraft JSON serialization and Riverpod provider work', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final providerParser = container.read(nlpHabitParserProvider);
      final draft = providerParser.parse('Run 5 km weekly');

      expect(draft.frequency, HabitFrequency.weekly);
      expect(draft.habitType, HabitType.numeric);
      expect(draft.targetCount, 5);
      expect(draft.targetUnit, 'km');

      final roundtrip = ParsedHabitDraft.fromJson(draft.toJson());
      expect(roundtrip, draft);
    });
  });
}
