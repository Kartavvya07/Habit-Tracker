import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/habits/presentation/providers/habit_providers.dart';
import 'widget_data_exporter.dart';
import 'widget_storage_bridge.dart';

bool _isTestEnvironment() {
  try {
    return Platform.environment.containsKey('FLUTTER_TEST');
  } catch (_) {
    return false;
  }
}

/// Provider for [WidgetStorageBridge].
final widgetStorageBridgeProvider = Provider<WidgetStorageBridge>((ref) {
  if (_isTestEnvironment()) {
    return MockWidgetStorageBridge();
  }
  return PlatformWidgetStorageBridge();
});

/// Provider for [WidgetDataExporter].
final widgetDataExporterProvider = Provider<WidgetDataExporter>((ref) {
  final repository = ref.watch(habitRepositoryProvider);
  final storageBridge = ref.watch(widgetStorageBridgeProvider);
  return WidgetDataExporter(repository, storageBridge);
});
