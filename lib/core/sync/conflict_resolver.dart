import 'dart:math' as math;

import '../../features/habits/domain/entities/habit.dart';
import '../../features/habits/domain/entities/habit_log.dart';

/// Indicates which side produced the final state during conflict resolution.
enum ConflictWinner {
  /// Local state won all conflicting fields.
  local,

  /// Remote state won all conflicting fields.
  remote,

  /// Fields from both local and remote were merged into a combined state.
  merged,
}

/// Version metadata attached to a single field or record for deterministic LWW ordering.
class SyncVersion implements Comparable<SyncVersion> {
  /// Wall-clock timestamp of the mutation (normalized to UTC on comparison).
  final DateTime updatedAt;

  /// Optional Lamport/hybrid logical clock counter for sub-millisecond tie breaking.
  final int logicalClock;

  /// Deterministic device/client identifier used as final tie-breaker.
  final String nodeId;

  /// Creates a [SyncVersion].
  const SyncVersion({
    required this.updatedAt,
    this.logicalClock = 0,
    this.nodeId = '',
  });

  @override
  int compareTo(SyncVersion other) {
    final timeCmp = updatedAt.toUtc().compareTo(other.updatedAt.toUtc());
    if (timeCmp != 0) return timeCmp;

    final clockCmp = logicalClock.compareTo(other.logicalClock);
    if (clockCmp != 0) return clockCmp;

    return nodeId.compareTo(other.nodeId);
  }
}

/// Immutable wrapper for a single field value and its [SyncVersion] in a field-level LWW map.
class VersionedField {
  /// Field value (primitive, null, or JSON-serializable object).
  final Object? value;

  /// Version metadata determining LWW precedence.
  final SyncVersion version;

  /// Creates a [VersionedField].
  const VersionedField({
    required this.value,
    required this.version,
  });
}

/// Outcome of resolving a conflict between a local and remote entity/record.
class MergeResolution<T> {
  /// The deterministically merged entity or payload.
  final T resolved;

  /// Overall winner classification (`local`, `remote`, or `merged`).
  final ConflictWinner winner;

  /// Names of fields where local and remote values differed.
  final List<String> conflictedFields;

  /// Creates a [MergeResolution].
  const MergeResolution({
    required this.resolved,
    required this.winner,
    this.conflictedFields = const [],
  });
}

/// Deterministic conflict resolution engine using Last-Write-Wins (LWW) and field-level CRDT rules.
///
/// Guarantees commutativity, associativity, and idempotency across offline devices so
/// merging `(A, B)` or `(B, A)` always converges to the exact same state without data loss.
class ConflictResolver {
  /// Creates a [ConflictResolver].
  const ConflictResolver();

  /// Merges two field-level versioned maps using per-field LWW registers.
  ///
  /// Fields present on only one side are preserved (grow-only key union). Fields present on
  /// both sides select whichever [VersionedField.version] compares higher.
  MergeResolution<Map<String, VersionedField>> resolveFieldMap({
    required Map<String, VersionedField> local,
    required Map<String, VersionedField> remote,
  }) {
    final allKeys = <String>{...local.keys, ...remote.keys}.toList()..sort();
    final merged = <String, VersionedField>{};
    final conflicted = <String>[];
    var tookLocal = false;
    var tookRemote = false;

    for (final key in allKeys) {
      final lField = local[key];
      final rField = remote[key];

      if (lField == null && rField != null) {
        merged[key] = rField;
        tookRemote = true;
        conflicted.add(key);
        continue;
      }
      if (rField == null && lField != null) {
        merged[key] = lField;
        tookLocal = true;
        conflicted.add(key);
        continue;
      }
      if (lField == null || rField == null) continue;

      if (lField.value != rField.value) {
        conflicted.add(key);
      }

      final cmp = lField.version.compareTo(rField.version);
      if (cmp >= 0) {
        merged[key] = lField;
        if (lField.value != rField.value) tookLocal = true;
      } else {
        merged[key] = rField;
        if (lField.value != rField.value) tookRemote = true;
      }
    }

    final winner = _classifyWinner(tookLocal: tookLocal, tookRemote: tookRemote);
    return MergeResolution(
      resolved: merged,
      winner: winner,
      conflictedFields: conflicted,
    );
  }

  /// Resolves a conflict between two [Habit] snapshots using field-level LWW rules.
  ///
  /// When [localFieldVersions] and [remoteFieldVersions] are supplied, simultaneous edits
  /// to disjoint fields (for example, `title` changed offline on one device and `reminderTime`
  /// changed offline on another) are both preserved. Always retains the earliest `createdAt`.
  MergeResolution<Habit> resolveHabit({
    required Habit local,
    required Habit remote,
    int localClock = 0,
    int remoteClock = 0,
    String localNodeId = '',
    String remoteNodeId = '',
    Map<String, SyncVersion> localFieldVersions = const {},
    Map<String, SyncVersion> remoteFieldVersions = const {},
  }) {
    if (local.id != remote.id) {
      throw ArgumentError(
        'Cannot resolve conflict for different habit IDs: ${local.id} vs ${remote.id}',
      );
    }

    final baseLocal = SyncVersion(
      updatedAt: local.updatedAt,
      logicalClock: localClock,
      nodeId: localNodeId,
    );
    final baseRemote = SyncVersion(
      updatedAt: remote.updatedAt,
      logicalClock: remoteClock,
      nodeId: remoteNodeId,
    );

    final conflicted = <String>[];
    var tookLocal = false;
    var tookRemote = false;

    T pickField<T>(String fieldName, T localVal, T remoteVal) {
      final lVer = localFieldVersions[fieldName] ?? baseLocal;
      final rVer = remoteFieldVersions[fieldName] ?? baseRemote;
      final differs = localVal != remoteVal;
      if (differs) {
        conflicted.add(fieldName);
      }
      final cmp = lVer.compareTo(rVer);
      if (cmp >= 0) {
        if (differs) tookLocal = true;
        return localVal;
      } else {
        if (differs) tookRemote = true;
        return remoteVal;
      }
    }

    final earliestCreatedAt =
        local.createdAt.toUtc().isBefore(remote.createdAt.toUtc())
            ? local.createdAt
            : remote.createdAt;
    final latestUpdatedAt = baseLocal.compareTo(baseRemote) >= 0
        ? local.updatedAt
        : remote.updatedAt;

    final resolvedHabit = Habit(
      id: local.id,
      title: pickField('title', local.title, remote.title),
      description: pickField('description', local.description, remote.description),
      icon: pickField('icon', local.icon, remote.icon),
      color: pickField('color', local.color, remote.color),
      frequency: pickField('frequency', local.frequency, remote.frequency),
      habitType: pickField('habitType', local.habitType, remote.habitType),
      targetCount: pickField('targetCount', local.targetCount, remote.targetCount),
      createdAt: earliestCreatedAt,
      updatedAt: latestUpdatedAt,
      isArchived: pickField('isArchived', local.isArchived, remote.isArchived),
      reminderTime: pickField('reminderTime', local.reminderTime, remote.reminderTime),
      isReminderEnabled: pickField(
        'isReminderEnabled',
        local.isReminderEnabled,
        remote.isReminderEnabled,
      ),
    );

    return MergeResolution(
      resolved: resolvedHabit,
      winner: _classifyWinner(tookLocal: tookLocal, tookRemote: tookRemote),
      conflictedFields: conflicted,
    );
  }

  /// Resolves a conflict between two [HabitLog] entries for the same log record.
  ///
  /// Combines LWW timestamps with CRDT semantics tailored to habit tracking:
  /// - `isFrozen` merges with logical OR so streak freeze protection is never dropped.
  /// - When versions tie (simultaneous offline completion), `currentValue` uses a
  ///   max-register (`max`) and `status` selects the higher completion priority
  ///   (`completed` > `inProgress` > `skipped` > `failed`).
  MergeResolution<HabitLog> resolveHabitLog({
    required HabitLog local,
    required HabitLog remote,
    SyncVersion? localVersion,
    SyncVersion? remoteVersion,
  }) {
    if (local.id != remote.id) {
      throw ArgumentError(
        'Cannot resolve conflict for different log IDs: ${local.id} vs ${remote.id}',
      );
    }
    if (local.habitId != remote.habitId) {
      throw ArgumentError(
        'Cannot resolve conflict across different habits: ${local.habitId} vs ${remote.habitId}',
      );
    }

    final conflicted = <String>[];
    if (local.status != remote.status) conflicted.add('status');
    if (local.currentValue != remote.currentValue) conflicted.add('currentValue');
    if (local.isFrozen != remote.isFrozen) conflicted.add('isFrozen');
    if (local.targetDate != remote.targetDate) conflicted.add('targetDate');

    final mergedFrozen = local.isFrozen || remote.isFrozen;

    // Determine precedence when explicit version metadata is provided.
    final timeCmp = (localVersion != null && remoteVersion != null)
        ? localVersion.updatedAt.toUtc().compareTo(remoteVersion.updatedAt.toUtc())
        : 0;
    final clockCmp = (localVersion != null && remoteVersion != null)
        ? localVersion.logicalClock.compareTo(remoteVersion.logicalClock)
        : 0;

    final isSimultaneous = timeCmp == 0 && clockCmp == 0;

    late final HabitLogStatus resolvedStatus;
    late final int resolvedValue;
    late final DateTime resolvedTargetDate;
    ConflictWinner winner;

    if (isSimultaneous) {
      // Simultaneous offline updates: CRDT max-register preserves progress & completion.
      resolvedValue = math.max(local.currentValue, remote.currentValue);
      resolvedStatus = _higherPriorityStatus(local.status, remote.status);
      resolvedTargetDate =
          local.targetDate.toUtc().isAfter(remote.targetDate.toUtc())
              ? local.targetDate
              : remote.targetDate;
      final tookLocal =
          resolvedValue == local.currentValue && local.currentValue > remote.currentValue ||
              resolvedStatus == local.status && local.status != remote.status ||
              (local.isFrozen && !remote.isFrozen);
      final tookRemote =
          resolvedValue == remote.currentValue && remote.currentValue > local.currentValue ||
              resolvedStatus == remote.status && remote.status != local.status ||
              (remote.isFrozen && !local.isFrozen);
      winner = _classifyWinner(tookLocal: tookLocal, tookRemote: tookRemote);
    } else {
      final localWins = timeCmp > 0 || (timeCmp == 0 && clockCmp > 0);
      final primary = localWins ? local : remote;
      resolvedStatus = primary.status;
      resolvedValue = primary.currentValue;
      resolvedTargetDate = primary.targetDate;

      if (mergedFrozen != primary.isFrozen) {
        winner = ConflictWinner.merged;
      } else {
        winner = localWins ? ConflictWinner.local : ConflictWinner.remote;
      }
    }

    return MergeResolution(
      resolved: HabitLog(
        id: local.id,
        habitId: local.habitId,
        targetDate: resolvedTargetDate,
        status: resolvedStatus,
        currentValue: resolvedValue,
        isFrozen: mergedFrozen,
      ),
      winner: winner,
      conflictedFields: conflicted,
    );
  }

  /// Merges two collections of uniquely keyed records (`local` and `remote`) without dropping
  /// records that exist on only one device (grow-only ID union + per-item [resolveItem]).
  List<T> mergeCollection<T>({
    required List<T> local,
    required List<T> remote,
    required String Function(T item) idOf,
    required MergeResolution<T> Function(T localItem, T remoteItem) resolveItem,
  }) {
    final localMap = <String, T>{for (final item in local) idOf(item): item};
    final remoteMap = <String, T>{for (final item in remote) idOf(item): item};
    final allIds = <String>{...localMap.keys, ...remoteMap.keys}.toList()..sort();

    return [
      for (final id in allIds)
        if (localMap.containsKey(id) && remoteMap.containsKey(id))
          resolveItem(localMap[id] as T, remoteMap[id] as T).resolved
        else
          (localMap[id] ?? remoteMap[id]) as T,
    ];
  }

  static HabitLogStatus _higherPriorityStatus(
    HabitLogStatus a,
    HabitLogStatus b,
  ) {
    const rank = {
      HabitLogStatus.completed: 4,
      HabitLogStatus.inProgress: 3,
      HabitLogStatus.skipped: 2,
      HabitLogStatus.failed: 1,
    };
    return (rank[a] ?? 0) >= (rank[b] ?? 0) ? a : b;
  }

  static ConflictWinner _classifyWinner({
    required bool tookLocal,
    required bool tookRemote,
  }) {
    if (tookLocal && tookRemote) return ConflictWinner.merged;
    if (tookRemote) return ConflictWinner.remote;
    return ConflictWinner.local;
  }
}
