import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../habits/presentation/providers/habit_providers.dart';
import '../../domain/entities/optimal_timing_recommendation.dart';
import '../../domain/usecases/optimal_timing_engine.dart';

/// Provides the [OptimalTimingEngine] backed by [habitRepositoryProvider].
final optimalTimingEngineProvider = Provider<OptimalTimingEngine>((ref) {
  final repository = ref.watch(habitRepositoryProvider);
  return OptimalTimingEngine(repository);
});

/// Computes the optimal reminder timing recommendation for a given [habitId].
final optimalTimingRecommendationProvider = FutureProvider.family
    .autoDispose<OptimalTimingRecommendation, String>((ref, habitId) async {
  final engine = ref.watch(optimalTimingEngineProvider);
  return engine.execute(habitId: habitId);
});
