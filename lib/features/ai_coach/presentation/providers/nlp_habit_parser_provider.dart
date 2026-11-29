import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/usecases/nlp_habit_parser.dart';

/// Riverpod provider exposing [NlpHabitParser] for natural-language habit creation.
final nlpHabitParserProvider = Provider<NlpHabitParser>(
  (ref) => const NlpHabitParser(),
);
