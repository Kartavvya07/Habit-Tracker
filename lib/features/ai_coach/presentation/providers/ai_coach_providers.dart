import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../habits/presentation/providers/habit_providers.dart';
import '../../domain/entities/friction_insight.dart';
import '../../domain/usecases/friction_analyzer_engine.dart';

/// Provider exposing the local [FrictionAnalyzerEngine].
final frictionAnalyzerEngineProvider = Provider<FrictionAnalyzerEngine>((ref) {
  final repository = ref.watch(habitRepositoryProvider);
  return FrictionAnalyzerEngine(repository);
});

/// FutureProvider returning prioritized local behavioral friction insights.
final habitFrictionInsightsProvider =
    FutureProvider<List<FrictionInsight>>((ref) {
  final engine = ref.watch(frictionAnalyzerEngineProvider);
  return engine.execute();
});
