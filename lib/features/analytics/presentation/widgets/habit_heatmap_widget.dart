import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Immutable data entry representing a single day's habit activity in [HabitHeatmapWidget].
@immutable
class HeatmapDayEntry {
  /// The calendar date for this entry (normalized to local year/month/day when indexed).
  final DateTime date;

  /// Normalized completion intensity between `0.0` (no activity) and `1.0` (full completion).
  final double intensity;

  /// Optional count of completed habits/units on [date].
  final int completedCount;

  /// Optional total scheduled habits/target units on [date].
  final int totalCount;

  /// Creates a [HeatmapDayEntry].
  const HeatmapDayEntry({
    required this.date,
    required this.intensity,
    this.completedCount = 0,
    this.totalCount = 0,
  });

  /// Returns [intensity] clamped to `[0.0, 1.0]`.
  double get normalizedIntensity => intensity.clamp(0.0, 1.0);
}

/// Interactive GitHub-style contribution heatmap grid displaying habit consistency over time.
///
/// Renders 7 weekday rows across [weeks] columns using color intensities derived from
/// [accentColor] or `Theme.of(context).colorScheme.primary`. Tapping any active or inactive
/// day cell opens a Material 3 inspection bottom sheet (or invokes [onDayTap]), and each
/// cell exposes an interactive [Tooltip] and semantic label.
class HabitHeatmapWidget extends StatelessWidget {
  /// Map of dates to [HeatmapDayEntry] records. Keys are matched by year, month, and day.
  final Map<DateTime, HeatmapDayEntry> entries;

  /// Number of week columns to render ending on the week containing [endDate].
  final int weeks;

  /// Anchor end date for the heatmap grid. Defaults to `DateTime.now()`.
  final DateTime? endDate;

  /// Optional accent color overriding `Theme.of(context).colorScheme.primary`.
  final Color? accentColor;

  /// Side length of each square cell in logical pixels.
  final double cellSize;

  /// Spacing between grid cells in logical pixels.
  final double cellSpacing;

  /// Optional header title displayed above the grid.
  final String? title;

  /// Optional callback invoked when a day cell is tapped.
  ///
  /// When omitted, tapping a cell opens a built-in Material 3 inspection modal bottom sheet.
  final ValueChanged<HeatmapDayEntry>? onDayTap;

  /// Creates a [HabitHeatmapWidget] from structured [HeatmapDayEntry] records.
  const HabitHeatmapWidget({
    super.key,
    required this.entries,
    this.weeks = 16,
    this.endDate,
    this.accentColor,
    this.cellSize = 14.0,
    this.cellSpacing = 4.0,
    this.title,
    this.onDayTap,
  }) : assert(weeks > 0, 'weeks must be positive');

  /// Convenience factory accepting a plain `DateTime -> double` completion rate map (`0.0..1.0`).
  factory HabitHeatmapWidget.fromCompletionRates({
    Key? key,
    required Map<DateTime, double> completionRates,
    int weeks = 16,
    DateTime? endDate,
    Color? accentColor,
    double cellSize = 14.0,
    double cellSpacing = 4.0,
    String? title,
    ValueChanged<HeatmapDayEntry>? onDayTap,
  }) {
    final mapped = <DateTime, HeatmapDayEntry>{
      for (final item in completionRates.entries)
        _normalizeDate(item.key): HeatmapDayEntry(
          date: _normalizeDate(item.key),
          intensity: item.value.clamp(0.0, 1.0),
        ),
    };
    return HabitHeatmapWidget(
      key: key,
      entries: mapped,
      weeks: weeks,
      endDate: endDate,
      accentColor: accentColor,
      cellSize: cellSize,
      cellSpacing: cellSpacing,
      title: title,
      onDayTap: onDayTap,
    );
  }

  static DateTime _normalizeDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Maps a normalized intensity `[0.0, 1.0]` into one of 5 discrete GitHub-style buckets (`0..4`).
  static int bucketForIntensity(double intensity) {
    final clamped = intensity.clamp(0.0, 1.0);
    if (clamped <= 0.0) return 0;
    if (clamped <= 0.25) return 1;
    if (clamped <= 0.50) return 2;
    if (clamped <= 0.75) return 3;
    return 4;
  }

  /// Resolves the cell fill color for [bucket] using [theme] and [baseColor].
  static Color colorForBucket(
    int bucket,
    ThemeData theme,
    Color baseColor,
  ) {
    switch (bucket) {
      case 1:
        return baseColor.withValues(alpha: 0.25);
      case 2:
        return baseColor.withValues(alpha: 0.50);
      case 3:
        return baseColor.withValues(alpha: 0.75);
      case 4:
        return baseColor;
      case 0:
      default:
        return theme.colorScheme.surfaceContainerHighest;
    }
  }

  Map<DateTime, HeatmapDayEntry> _buildNormalizedLookup() {
    final lookup = <DateTime, HeatmapDayEntry>{};
    for (final item in entries.entries) {
      final normalized = _normalizeDate(item.key);
      lookup[normalized] = item.value;
    }
    return lookup;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseColor = accentColor ?? theme.colorScheme.primary;
    final effectiveEnd = _normalizeDate(endDate ?? DateTime.now());
    // Align grid columns to Monday..Sunday weeks ending on the week of effectiveEnd.
    final endWeekStart =
        effectiveEnd.subtract(Duration(days: effectiveEnd.weekday - 1));
    final gridStart = endWeekStart.subtract(Duration(days: (weeks - 1) * 7));
    final lookup = _buildNormalizedLookup();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null) ...[
              Text(
                title!,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
            ],
            RepaintBoundary(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _WeekdayAxis(
                    cellSize: cellSize,
                    cellSpacing: cellSpacing,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _MonthHeaderRow(
                            gridStart: gridStart,
                            weeks: weeks,
                            cellSize: cellSize,
                            cellSpacing: cellSpacing,
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: List.generate(weeks, (weekIndex) {
                              final weekStart =
                                  gridStart.add(Duration(days: weekIndex * 7));
                              return Padding(
                                padding: EdgeInsets.only(
                                  right: weekIndex < weeks - 1 ? cellSpacing : 0,
                                ),
                                child: Column(
                                  children: List.generate(7, (dayIndex) {
                                    final date =
                                        weekStart.add(Duration(days: dayIndex));
                                    final isFuture = date.isAfter(effectiveEnd);
                                    final entry = lookup[date] ??
                                        HeatmapDayEntry(
                                          date: date,
                                          intensity: 0.0,
                                        );
                                    return Padding(
                                      padding: EdgeInsets.only(
                                        bottom: dayIndex < 6 ? cellSpacing : 0,
                                      ),
                                      child: _HeatmapCell(
                                        entry: entry,
                                        isFuture: isFuture,
                                        cellSize: cellSize,
                                        baseColor: baseColor,
                                        onTap: isFuture
                                            ? null
                                            : () => _handleDayTap(context, entry),
                                      ),
                                    );
                                  }),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _HeatmapLegend(
              baseColor: baseColor,
              cellSize: 12,
            ),
          ],
        ),
      ),
    );
  }

  void _handleDayTap(BuildContext context, HeatmapDayEntry entry) {
    if (onDayTap != null) {
      onDayTap!(entry);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => _HeatmapInspectionSheet(
        entry: entry,
        accentColor: accentColor ?? Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class _WeekdayAxis extends StatelessWidget {
  final double cellSize;
  final double cellSpacing;

  const _WeekdayAxis({
    required this.cellSize,
    required this.cellSpacing,
  });

  static const _labels = ['M', '', 'W', '', 'F', '', 'S'];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 10,
        );

    return Padding(
      // Offset for month header row (16px height + 6px gap)
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        children: List.generate(7, (index) {
          return Container(
            height: cellSize,
            margin: EdgeInsets.only(bottom: index < 6 ? cellSpacing : 0),
            alignment: Alignment.centerLeft,
            child: Text(_labels[index], style: style),
          );
        }),
      ),
    );
  }
}

class _MonthHeaderRow extends StatelessWidget {
  final DateTime gridStart;
  final int weeks;
  final double cellSize;
  final double cellSpacing;

  const _MonthHeaderRow({
    required this.gridStart,
    required this.weeks,
    required this.cellSize,
    required this.cellSpacing,
  });

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 10,
        );
    final monthFmt = DateFormat('MMM');

    return Row(
      children: List.generate(weeks, (weekIndex) {
        final weekStart = gridStart.add(Duration(days: weekIndex * 7));
        final prevWeekStart = weekIndex > 0
            ? gridStart.add(Duration(days: (weekIndex - 1) * 7))
            : null;
        final showMonth =
            prevWeekStart == null || weekStart.month != prevWeekStart.month;

        return SizedBox(
          width: cellSize + (weekIndex < weeks - 1 ? cellSpacing : 0),
          height: 16,
          child: showMonth
              ? Text(
                  monthFmt.format(weekStart),
                  style: style,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                )
              : null,
        );
      }),
    );
  }
}

class _HeatmapCell extends StatelessWidget {
  final HeatmapDayEntry entry;
  final bool isFuture;
  final double cellSize;
  final Color baseColor;
  final VoidCallback? onTap;

  const _HeatmapCell({
    required this.entry,
    required this.isFuture,
    required this.cellSize,
    required this.baseColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bucket = isFuture
        ? 0
        : HabitHeatmapWidget.bucketForIntensity(entry.normalizedIntensity);
    final fillColor = isFuture
        ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35)
        : HabitHeatmapWidget.colorForBucket(bucket, theme, baseColor);
    final percentage = (entry.normalizedIntensity * 100).round();
    final formattedDate = DateFormat.yMMMd().format(entry.date);
    final tooltipText = isFuture
        ? '$formattedDate: Upcoming'
        : entry.totalCount > 0
            ? '$formattedDate: ${entry.completedCount}/${entry.totalCount} ($percentage%)'
            : '$formattedDate: $percentage% completed';

    final cell = Container(
      key: ValueKey(
        'heatmap_cell_${entry.date.year}_${entry.date.month}_${entry.date.day}',
      ),
      width: cellSize,
      height: cellSize,
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: bucket == 0
              ? theme.colorScheme.outlineVariant.withValues(alpha: 0.4)
              : Colors.transparent,
          width: 0.75,
        ),
      ),
    );

    if (isFuture) {
      return cell;
    }

    return Semantics(
      button: true,
      label: tooltipText,
      child: Tooltip(
        message: tooltipText,
        child: GestureDetector(
          onTap: onTap,
          child: cell,
        ),
      ),
    );
  }
}

class _HeatmapLegend extends StatelessWidget {
  final Color baseColor;
  final double cellSize;

  const _HeatmapLegend({
    required this.baseColor,
    required this.cellSize,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text('Less', style: labelStyle),
        const SizedBox(width: 6),
        for (var bucket = 0; bucket <= 4; bucket++) ...[
          Container(
            width: cellSize,
            height: cellSize,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: HabitHeatmapWidget.colorForBucket(bucket, theme, baseColor),
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                color: bucket == 0
                    ? theme.colorScheme.outlineVariant.withValues(alpha: 0.4)
                    : Colors.transparent,
                width: 0.75,
              ),
            ),
          ),
        ],
        const SizedBox(width: 6),
        Text('More', style: labelStyle),
      ],
    );
  }
}

class _HeatmapInspectionSheet extends StatelessWidget {
  final HeatmapDayEntry entry;
  final Color accentColor;

  const _HeatmapInspectionSheet({
    required this.entry,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percentage = (entry.normalizedIntensity * 100).round();
    final formattedDate = DateFormat.yMMMMEEEEd().format(entry.date);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formattedDate,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: HabitHeatmapWidget.colorForBucket(
                    HabitHeatmapWidget.bucketForIntensity(
                      entry.normalizedIntensity,
                    ),
                    theme,
                    accentColor,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$percentage% daily completion',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          if (entry.totalCount > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${entry.completedCount} of ${entry.totalCount} habits completed',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else if (percentage == 0) ...[
            const SizedBox(height: 8),
            Text(
              'No completions recorded on this date.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    );
  }
}
