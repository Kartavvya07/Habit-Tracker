import '../../../habits/domain/entities/habit_frequency.dart';
import '../../../habits/domain/entities/habit_type.dart';
import '../entities/parsed_habit_draft.dart';

/// Pure on-device rule-based NLP parser that extracts structured habit fields
/// (title, frequency, habit type, target value, and reminder time) from natural
/// language input strings.
class NlpHabitParser {
  const NlpHabitParser();

  static final RegExp _leadingFillerRegex = RegExp(
    r'^(?:please\s+)?(?:remind me to|i want to|i need to|help me to|track|habit\s*:)\s+',
    caseSensitive: false,
  );

  static final RegExp _explicitClockRegex = RegExp(
    r'(?:\b(?:at|by|around)\s+)?\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b|\b(?:at|by|around)\s+([01]?\d|2[0-3]):([0-5]\d)\b',
    caseSensitive: false,
  );

  static final RegExp _timeOfDayRegex = RegExp(
    r'\b(?:in the\s+)?(morning|afternoon|evening|night|midday|noon|bedtime|before bed)\b',
    caseSensitive: false,
  );

  static final RegExp _monthlyFreqRegex = RegExp(
    r'\b(?:monthly|every\s+month|each\s+month|once\s+a\s+month|per\s+month)\b',
    caseSensitive: false,
  );

  static final RegExp _weeklyFreqRegex = RegExp(
    r'\b(?:weekly|every\s+week|each\s+week|once\s+a\s+week|per\s+week|on\s+weekends?|every\s+(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)s?)\b',
    caseSensitive: false,
  );

  static final RegExp _dailyFreqRegex = RegExp(
    r'\b(?:daily|everyday|every\s+day|each\s+day|every\s+morning|every\s+evening|every\s+night|on\s+weekdays?)\b',
    caseSensitive: false,
  );

  static final RegExp _compoundDurationRegex = RegExp(
    r'(?:\bfor\s+)?\b(\d+)\s*(?:hours?|hrs?|h)\s*(?:and\s*)?(\d+)\s*(?:minutes?|mins?|m)\b',
    caseSensitive: false,
  );

  static final RegExp _durationRegex = RegExp(
    r'(?:\bfor\s+)?\b(\d+(?:\.\d+)?)\s*(hours?|hrs?|hr|h|minutes?|mins?|min|m|seconds?|secs?|sec|s)\b',
    caseSensitive: false,
  );

  static final RegExp _halfHourRegex = RegExp(
    r'(?:\bfor\s+)?\bhalf\s+an\s+hour\b',
    caseSensitive: false,
  );

  static final RegExp _numericTargetRegex = RegExp(
    r'\b(\d+)\s+([a-zA-Z]+)\b',
    caseSensitive: false,
  );

  static const Set<String> _nonCountUnits = {
    'am',
    'pm',
    'day',
    'days',
    'week',
    'weeks',
    'month',
    'months',
    'year',
    'years',
  };

  /// Parses [input] into a structured [ParsedHabitDraft].
  ParsedHabitDraft parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      return ParsedHabitDraft(
        rawInput: input,
        title: '',
        confidence: 0.0,
      );
    }

    var working = trimmed;
    var extractedSignals = 0;

    // 1. Extract explicit clock reminder time first so numbers like "7am" do
    //    not interfere with numeric target extraction.
    String? reminderTime;
    final clockMatch = _explicitClockRegex.firstMatch(working);
    if (clockMatch != null) {
      reminderTime = _parseClockMatch(clockMatch);
      if (reminderTime != null) {
        extractedSignals++;
        working = _removeMatch(working, clockMatch);
      }
    }

    // 2. Extract frequency (monthly -> weekly -> daily).
    var frequency = HabitFrequency.daily;
    final monthlyMatch = _monthlyFreqRegex.firstMatch(working);
    if (monthlyMatch != null) {
      frequency = HabitFrequency.monthly;
      extractedSignals++;
      working = _removeMatch(working, monthlyMatch);
    } else {
      final weeklyMatch = _weeklyFreqRegex.firstMatch(working);
      if (weeklyMatch != null) {
        frequency = HabitFrequency.weekly;
        extractedSignals++;
        working = _removeMatch(working, weeklyMatch);
      } else {
        final dailyMatch = _dailyFreqRegex.firstMatch(working);
        if (dailyMatch != null) {
          frequency = HabitFrequency.daily;
          extractedSignals++;
          // Check if daily phrase carried a time-of-day hint like "every morning".
          reminderTime ??= _inferTimeOfDayHint(dailyMatch.group(0)!);
          working = _removeMatch(working, dailyMatch);
        }
      }
    }

    // 3. Extract time-of-day hint if no explicit clock time was found.
    final todMatch = _timeOfDayRegex.firstMatch(working);
    if (todMatch != null) {
      if (reminderTime == null) {
        reminderTime = _inferTimeOfDayHint(todMatch.group(0)!);
        if (reminderTime != null) extractedSignals++;
      }
      working = _removeMatch(working, todMatch);
    }

    // 4. Extract timer duration or numeric count from remaining text.
    var habitType = HabitType.boolean;
    var targetCount = 1;
    String? targetUnit;

    final compoundMatch = _compoundDurationRegex.firstMatch(working);
    if (compoundMatch != null) {
      final hours = int.tryParse(compoundMatch.group(1)!) ?? 0;
      final mins = int.tryParse(compoundMatch.group(2)!) ?? 0;
      final totalSeconds = hours * 3600 + mins * 60;
      if (totalSeconds > 0) {
        habitType = HabitType.timer;
        targetCount = totalSeconds;
        targetUnit = 'seconds';
        extractedSignals++;
      }
    } else if (_halfHourRegex.hasMatch(working)) {
      habitType = HabitType.timer;
      targetCount = 1800;
      targetUnit = 'seconds';
      extractedSignals++;
    } else {
      final durMatch = _durationRegex.firstMatch(working);
      if (durMatch != null) {
        final rawVal = double.tryParse(durMatch.group(1)!) ?? 0;
        final unit = durMatch.group(2)!.toLowerCase();
        final seconds = _durationToSeconds(rawVal, unit);
        if (seconds > 0) {
          habitType = HabitType.timer;
          targetCount = seconds;
          targetUnit = 'seconds';
          extractedSignals++;
        }
      } else {
        for (final numMatch in _numericTargetRegex.allMatches(working)) {
          final count = int.tryParse(numMatch.group(1)!);
          final unit = numMatch.group(2)!.toLowerCase();
          if (count != null && count > 0 && !_nonCountUnits.contains(unit)) {
            habitType = HabitType.numeric;
            targetCount = count;
            targetUnit = unit;
            extractedSignals++;
            break;
          }
        }
      }
    }

    // 5. Clean title text.
    final title = _cleanTitle(working, fallback: trimmed);
    final confidence = title.isEmpty
        ? 0.0
        : (0.45 + extractedSignals * 0.18).clamp(0.45, 0.98);

    return ParsedHabitDraft(
      rawInput: input,
      title: title,
      frequency: frequency,
      habitType: habitType,
      targetCount: targetCount,
      targetUnit: targetUnit,
      reminderTime: reminderTime,
      isReminderEnabled: reminderTime != null,
      confidence: double.parse(confidence.toStringAsFixed(2)),
    );
  }

  String? _parseClockMatch(RegExpMatch match) {
    // Branch 1: 12h with am/pm (groups 1, 2, 3)
    final g1 = match.group(1);
    if (g1 != null) {
      var hour = int.tryParse(g1);
      final minute = match.group(2) != null ? int.tryParse(match.group(2)!) : 0;
      final meridiem = match.group(3)?.toLowerCase();
      if (hour == null || minute == null || hour < 1 || hour > 12 || minute > 59) {
        return null;
      }
      if (meridiem == 'pm' && hour != 12) {
        hour += 12;
      } else if (meridiem == 'am' && hour == 12) {
        hour = 0;
      }
      return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
    }

    // Branch 2: 24h HH:mm (groups 4, 5)
    final g4 = match.group(4);
    final g5 = match.group(5);
    if (g4 != null && g5 != null) {
      final hour = int.tryParse(g4);
      final minute = int.tryParse(g5);
      if (hour == null || minute == null || hour > 23 || minute > 59) {
        return null;
      }
      return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
    }
    return null;
  }

  String? _inferTimeOfDayHint(String phrase) {
    final lower = phrase.toLowerCase();
    if (lower.contains('morning')) return '08:00';
    if (lower.contains('noon') || lower.contains('midday')) return '12:00';
    if (lower.contains('afternoon')) return '15:00';
    if (lower.contains('evening')) return '19:00';
    if (lower.contains('night') || lower.contains('bed')) return '21:30';
    return null;
  }

  int _durationToSeconds(double value, String unit) {
    if (value <= 0) return 0;
    if (unit.startsWith('h')) return (value * 3600).round();
    if (unit.startsWith('m')) return (value * 60).round();
    return value.round();
  }

  String _removeMatch(String source, RegExpMatch match) {
    final before = source.substring(0, match.start);
    final after = source.substring(match.end);
    return '$before $after';
  }

  String _cleanTitle(String raw, {required String fallback}) {
    var cleaned = raw.replaceAll(_leadingFillerRegex, '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Trim dangling prepositions/punctuation left after removing time/frequency clauses.
    cleaned = cleaned.replaceAll(RegExp(r'^[,;:\-\s]+|[,;:\-\s]+$'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+(?:at|by|for|on|in)$', caseSensitive: false), '');
    cleaned = cleaned.trim();

    if (cleaned.isEmpty) {
      cleaned = fallback.replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    if (cleaned.isEmpty) return '';
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}
