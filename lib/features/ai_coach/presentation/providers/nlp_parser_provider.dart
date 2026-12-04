import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/usecases/nlp_habit_parser.dart';

/// Provides the on-device [NlpHabitParser] instance.
final nlpHabitParserProvider = Provider<NlpHabitParser>((ref) {
  return const NlpHabitParser();
});
