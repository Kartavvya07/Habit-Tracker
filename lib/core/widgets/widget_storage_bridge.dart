import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abstraction over platform-specific shared storage for home screen widgets.
///
/// Android Glance reads from `FlutterSharedPreferences`, while iOS WidgetKit
/// receives updates via the platform channel into App Group `UserDefaults`.
abstract class WidgetStorageBridge {
  /// Persists the serialized JSON [jsonPayload] to shared native storage.
  Future<void> writeSnapshot(String jsonPayload);

  /// Reads the currently persisted JSON snapshot, if any.
  Future<String?> readSnapshot();

  /// Clears any previously persisted widget snapshot.
  Future<void> clearSnapshot();
}

/// Production implementation backed by [SharedPreferences] and a [MethodChannel].
class PlatformWidgetStorageBridge implements WidgetStorageBridge {
  /// SharedPreferences key storing the JSON-encoded [WidgetSnapshot].
  static const String snapshotKey = 'widget_habits_snapshot';

  /// MethodChannel used to notify Android Glance / iOS WidgetKit of updates.
  static const String channelName = 'com.habittracker.app/widget';

  /// iOS App Group identifier shared with the WidgetKit extension.
  static const String appGroupId = 'group.com.habittracker.app';

  final Future<SharedPreferences> Function() _prefsProvider;
  final MethodChannel _channel;

  PlatformWidgetStorageBridge({
    Future<SharedPreferences> Function()? prefsProvider,
    MethodChannel? channel,
  })  : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
        _channel = channel ?? const MethodChannel(channelName);

  @override
  Future<void> writeSnapshot(String jsonPayload) async {
    final prefs = await _prefsProvider();
    await prefs.setString(snapshotKey, jsonPayload);
    await _invokeNative('updateWidgetSnapshot', {
      'snapshot': jsonPayload,
      'appGroupId': appGroupId,
    });
  }

  @override
  Future<String?> readSnapshot() async {
    final prefs = await _prefsProvider();
    return prefs.getString(snapshotKey);
  }

  @override
  Future<void> clearSnapshot() async {
    final prefs = await _prefsProvider();
    await prefs.remove(snapshotKey);
    await _invokeNative('clearWidgetSnapshot', {
      'appGroupId': appGroupId,
    });
  }

  Future<void> _invokeNative(String method, Map<String, dynamic> args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Native widget channel is optional on unsupported platforms or unit tests.
    } on PlatformException {
      // Do not fail Flutter persistence if native widget refresh fails.
    }
  }
}

/// In-memory [WidgetStorageBridge] for deterministic unit and widget testing.
class MockWidgetStorageBridge implements WidgetStorageBridge {
  String? latestSnapshot;
  final List<String> writtenSnapshots = [];
  int clearCount = 0;

  @override
  Future<void> writeSnapshot(String jsonPayload) async {
    latestSnapshot = jsonPayload;
    writtenSnapshots.add(jsonPayload);
  }

  @override
  Future<String?> readSnapshot() async => latestSnapshot;

  @override
  Future<void> clearSnapshot() async {
    latestSnapshot = null;
    clearCount++;
  }
}
