import '../../../habits/domain/entities/habit_frequency.dart';
import '../../../habits/domain/entities/habit_type.dart';
import '../entities/parsed_habit_draft.dart';

/// On-device natural language habit parser that extracts structured habit fields
/// (`title`, `frequency`, `habitType`, `targetCount`, `reminderTime`, `isReminderEnabled`)
/// from freeform user input without external network calls.
class NlpHabitParser {
  /// Creates an [NlpHabitParser].
  const NlpHabitParser();

  static final RegExp _explicit12hRegex = RegExp(
    r'\b(?:at|@|by)?\s*(1[0-2]|0?[1-9])(?::([0-5]\d))?\s*(am|pm)\b',
    caseSensitive: false,
  );

  static final RegExp _explicit24hRegex = RegExp(
    r'\b(?:at|@|by)\s*([01]?\d|2[0-3]):([0-5]\d)\b',
    caseSensitive: false,
  );

  static final RegExp _timeOfDayRegex = RegExp(
    r'\b(?:in\s+the\s+|every\s+)?(morning|afternoon|evening|night|midday|noon|bedtime|before\s+bed)\b',
    caseSensitive: false,
  );

  static final RegExp _monthlyRegex = RegExp(
    r'\b(?:monthly|every\s+month|each\s+month|once\s+a\s+month)\b',
    caseSensitive: false,
  );

  static final RegExp _weeklyRegex = RegExp(
    r'\b(?:weekly|every\s+week|each\s+week|once\s+a\s+week|(?:every|on)\s+(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)s?|(?:every|on)\s+weekends?)\b',
    caseSensitive: false,
  );

  static final RegExp _dailyRegex = RegExp(
    r'\b(?:daily|everyday|every\s+day|each\s+day)\b',
    caseSensitive: false,
  );

  static final RegExp _compoundDurationRegex = RegExp(
    r'\b(?:for\s+)?(\d+)\s*(?:hours?|hrs?|h)\s*(?:and\s+)?(\d+)\s*(?:minutes?|mins?|m)\b',
    caseSensitive: false,
  );

  static final RegExp _singleDurationRegex = RegExp(
    r'\b(?:for\s+)?(\d+)\s*(hours?|hrs?|hr|minutes?|mins?|min|seconds?|secs?|sec)\b',
    caseSensitive: false,
  );

  static final RegExp _numericTargetRegex = RegExp(
    r'\b(\d+)\s*(glasses?|cups?|pages?|steps?|reps?|pushups?|pullups?|squats?|laps?|km|kilometers?|miles?|liters?|litres?|ml|oz|times?|chapters?|articles?|tasks?|sets?)\b',
    caseSensitive: false,
  );

  /// Parses [input] into a [ParsedHabitDraft].
  ///
  /// Returns an empty draft (`title: ''`) when [input] is blank so callers such as
  /// live form inputs can invoke `parse` safely on every keystroke.
  ParsedHabitDraft parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      return const ParsedHabitDraft(title: '');
    }

    var working = trimmed;
    var signals = 0;

    // 1. Extract reminder time (explicit clock first, then time-of-day hints).
    String? reminderTime;
    final match12 = _explicit12hRegex.firstMatch(working);
    if (match12 != null) {
      var hour = int.parse(match12.group(1)!);
      final minute = int.tryParse(match12.group(2) ?? '0') ?? 0;
      final meridiem = match12.group(3)!.toLowerCase();
      if (meridiem == 'pm' && hour < 12) hour += 12;
      if (meridiem == 'am' && hour == 12) hour = 0;
      reminderTime = _formatHm(hour, minute);
      working = working.replaceRange(match12.start, match12.end, ' ');
      signals++;
    } else {
      final match24 = _explicit24hRegex.firstMatch(working);
      if (match24 != null) {
        final hour = int.parse(match24.group(1)!);
        final minute = int.parse(match24.group(2)!);
        reminderTime = _formatHm(hour, minute);
        working = working.replaceRange(match24.start, match24.end, ' ');
        signals++;
      }
    }

    // 2. Extract frequency (monthly -> weekly -> daily).
    var frequency = HabitFrequency.daily;
    if (_monthlyRegex.hasMatch(working)) {
      frequency = HabitFrequency.monthly;
      working = working.replaceAll(_monthlyRegex, ' ');
      signals++;
    } else if (_weeklyRegex.hasMatch(working)) {
      frequency = HabitFrequency.weekly;
      working = working.replaceAll(_weeklyRegex, ' ');
      signals++;
    } else if (_dailyRegex.hasMatch(working)) {
      frequency = HabitFrequency.daily;
      working = working.replaceAll(_dailyRegex, ' ');
      signals++;
    }

    // Check time-of-day phrases (also implies daily if "every morning/evening/night").
    final todMatch = _timeOfDayRegex.firstMatch(working);
    if (todMatch != null) {
      final fullPhrase = todMatch.group(0)!.toLowerCase();
      final keyword = todMatch.group(1)!.toLowerCase();
      if (reminderTime == null) {
        reminderTime = _defaultTimeForKeyword(keyword);
        signals++;
      }
      if (fullPhrase.contains('every') ||
          fullPhrase.contains('in the') ||
          keyword == 'before bed') {
        working = working.replaceRange(todMatch.start, todMatch.end, ' ');
      }
    }

    // 3. Extract habit type & targetCount (timer duration first, then numeric target).
    var habitType = HabitType.boolean;
    var targetCount = 1;
    String? unit;

    final compoundDur = _compoundDurationRegex.firstMatch(working);
    if (compoundDur != null) {
      final hrs = int.parse(compoundDur.group(1)!);
      final mins = int.parse(compoundDur.group(2)!);
      final totalSeconds = (hrs * 3600) + (mins * 60);
      if (totalSeconds > 0) {
        habitType = HabitType.timer;
        targetCount = totalSeconds;
        unit = 'seconds';
        working = working.replaceRange(compoundDur.start, compoundDur.end, ' ');
        signals++;
      }
    } else {
      final singleDur = _singleDurationRegex.firstMatch(working);
      if (singleDur != null) {
        final amount = int.parse(singleDur.group(1)!);
        final rawUnit = singleDur.group(2)!.toLowerCase();
        final seconds = _toSeconds(amount, rawUnit);
        if (seconds > 0) {
          habitType = HabitType.timer;
          targetCount = seconds;
          unit = 'seconds';
          working = working.replaceRange(singleDur.start, singleDur.end, ' ');
          signals++;
        }
      } else {
        final numMatch = _numericTargetRegex.firstMatch(working);
        if (numMatch != null) {
          final count = int.parse(numMatch.group(1)!);
          if (count > 0) {
            habitType = HabitType.numeric;
            targetCount = count;
            unit = numMatch.group(2)!.toLowerCase();
            signals++;
          }
        }
      }
    }

    final cleanTitle = _cleanTitle(working, fallback: trimmed);
    final confidence = (0.4 + (signals * 0.2)).clamp(0.0, 1.0);

    return ParsedHabitDraft(
      title: cleanTitle,
      frequency: frequency,
      habitType: habitType,
      targetCount: targetCount,
      reminderTime: reminderTime,
      isReminderEnabled: reminderTime != null,
      unit: unit,
      confidence: confidence,
    );
  }

  static String _formatHm(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static String? _defaultTimeForKeyword(String keyword) {
    if (keyword.contains('morning')) return '08:00';
    if (keyword.contains('noon') || keyword.contains('midday')) return '12:00';
    if (keyword.contains('afternoon')) return '15:00';
    if (keyword.contains('evening')) return '19:00';
    if (keyword.contains('night') ||
        keyword.contains('bedtime') ||
        keyword.contains('bed')) {
      return '21:30';
    }
    return null;
  }

  static int _toSeconds(int value, String unit) {
    if (unit.startsWith('hour') || unit.startsWith('hr')) {
      return value * 3600;
    }
    if (unit.startsWith('min')) {
      return value * 60;
    }
    return value;
  }

  static String _cleanTitle(String raw, {required String fallback}) {
    var cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    cleaned = cleaned.replaceAll(
      RegExp(r'^(?:to|at|on|in|for|by|every)\s+', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'\s+(?:at|on|in|for|by|every)$', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceAll(RegExp(r'^[,.\-:@]+|[,.\-:@]+$'), '').trim();

    if (cleaned.isEmpty) {
      cleaned = fallback;
    }

    if (cleaned.isEmpty) return '';
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}
