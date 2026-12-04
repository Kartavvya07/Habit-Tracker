import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Interactive GitHub-style contribution heatmap grid for habit completions.
///
/// Displays a 7-row (Monday–Sunday) by [weeksToShow]-column contribution grid
/// colored with intensity tiers derived from [baseColor] (or the active
/// Material 3 [ColorScheme.primary] token). Tapping any cell selects it,
/// invokes [onDaySelected], and optionally opens a tap-to-inspect bottom sheet.
class HabitHeatmapWidget extends StatefulWidget {
  /// Map of dates to completion counts (or intensity values).
  /// Date keys are normalized to year-month-day internally.
  final Map<DateTime, int> contributions;

  /// Number of week columns to render ending on the week containing [endDate].
  final int weeksToShow;

  /// End date of the heatmap window. Defaults to `DateTime.now()`.
  final DateTime? endDate;

  /// Optional upper bound used to scale intensity buckets.
  /// When omitted, the maximum positive value in [contributions] is used.
  final int? maxCount;

  /// Base accent color for active cells. Defaults to `Theme.of(context).colorScheme.primary`.
  final Color? baseColor;

  /// Side length of each square cell in logical pixels.
  final double cellSize;

  /// Gap between adjacent cells in logical pixels.
  final double cellSpacing;

  /// Whether to render month abbreviation headers above columns.
  final bool showMonthLabels;

  /// Whether to render weekday labels (`Mon`, `Wed`, `Fri`) to the left of the grid.
  final bool showWeekdayLabels;

  /// Whether to render the `Less ... More` legend below the grid.
  final bool showLegend;

  /// Whether tapping a cell opens an inspection modal bottom sheet.
  final bool showInspectModalOnTap;

  /// Optional builder to customize tooltip and inspection summary text.
  final String Function(DateTime date, int count)? tooltipBuilder;

  /// Optional callback fired when a day cell is tapped.
  final void Function(DateTime date, int count)? onDaySelected;

  /// Optional title displayed above the heatmap.
  final String? title;

  const HabitHeatmapWidget({
    super.key,
    required this.contributions,
    this.weeksToShow = 16,
    this.endDate,
    this.maxCount,
    this.baseColor,
    this.cellSize = 14.0,
    this.cellSpacing = 4.0,
    this.showMonthLabels = true,
    this.showWeekdayLabels = true,
    this.showLegend = true,
    this.showInspectModalOnTap = true,
    this.tooltipBuilder,
    this.onDaySelected,
    this.title,
  }) : assert(weeksToShow > 0, 'weeksToShow must be greater than 0');

  /// Computes the discrete intensity tier (0..4) for a [count] relative to [maxCount].
  static int intensityLevelFor(int count, int maxCount) {
    if (count <= 0 || maxCount <= 0) return 0;
    final ratio = (count / maxCount).clamp(0.0, 1.0);
    if (ratio <= 0.25) return 1;
    if (ratio <= 0.50) return 2;
    if (ratio <= 0.75) return 3;
    return 4;
  }

  /// Resolves the cell fill [Color] for a discrete intensity [level] (0..4).
  static Color colorForLevel(
    int level, {
    required Color baseColor,
    required Color emptyColor,
  }) {
    switch (level) {
      case 0:
        return emptyColor;
      case 1:
        return baseColor.withValues(alpha: 0.28);
      case 2:
        return baseColor.withValues(alpha: 0.50);
      case 3:
        return baseColor.withValues(alpha: 0.75);
      case 4:
      default:
        return baseColor;
    }
  }

  /// Returns a human-readable activity label for an intensity [level] (0..4).
  static String labelForLevel(int level) {
    switch (level) {
      case 0:
        return 'No activity';
      case 1:
        return 'Light activity';
      case 2:
        return 'Moderate activity';
      case 3:
        return 'High activity';
      case 4:
      default:
        return 'Peak activity';
    }
  }

  @override
  State<HabitHeatmapWidget> createState() => _HabitHeatmapWidgetState();
}

class _HabitHeatmapWidgetState extends State<HabitHeatmapWidget> {
  DateTime? _selectedDate;

  static DateTime _normalizeDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  Map<DateTime, int> _buildNormalizedMap() {
    final normalized = <DateTime, int>{};
    for (final entry in widget.contributions.entries) {
      final key = _normalizeDate(entry.key);
      normalized[key] = (normalized[key] ?? 0) + entry.value;
    }
    return normalized;
  }

  int _resolveEffectiveMax(Map<DateTime, int> normalized) {
    if (widget.maxCount != null && widget.maxCount! > 0) {
      return widget.maxCount!;
    }
    var highest = 0;
    for (final value in normalized.values) {
      if (value > highest) highest = value;
    }
    return highest > 0 ? highest : 1;
  }

  String _formatTooltip(DateTime date, int count) {
    if (widget.tooltipBuilder != null) {
      return widget.tooltipBuilder!(date, count);
    }
    final formattedDate = DateFormat.yMMMd().format(date);
    final unit = count == 1 ? 'completion' : 'completions';
    return '$formattedDate: $count $unit';
  }

  void _handleCellTap(
    BuildContext context, {
    required DateTime date,
    required int count,
    required int level,
    required Color cellColor,
  }) {
    setState(() {
      _selectedDate = date;
    });
    widget.onDaySelected?.call(date, count);

    if (!widget.showInspectModalOnTap) return;

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final formattedDate = DateFormat.yMMMMEEEEd().format(date);
        final unit = count == 1 ? 'completion' : 'completions';

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: cellColor,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      formattedDate,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '$count $unit recorded',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                HabitHeatmapWidget.labelForLevel(level),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final activeColor = widget.baseColor ?? colorScheme.primary;
    final emptyColor = colorScheme.surfaceContainerHigh;

    final normalized = _buildNormalizedMap();
    final effectiveMax = _resolveEffectiveMax(normalized);

    final anchorEnd = _normalizeDate(widget.endDate ?? DateTime.now());
    // Align grid end to Sunday of anchorEnd's week (weekday: Mon=1..Sun=7).
    final daysUntilSunday = DateTime.sunday - anchorEnd.weekday;
    final gridEnd = anchorEnd.add(Duration(days: daysUntilSunday));
    final totalDays = widget.weeksToShow * 7;
    final gridStart = gridEnd.subtract(Duration(days: totalDays - 1));

    var windowTotal = 0;
    for (var i = 0; i < totalDays; i++) {
      final d = gridStart.add(Duration(days: i));
      if (!d.isAfter(anchorEnd)) {
        windowTotal += normalized[d] ?? 0;
      }
    }

    final columnStep = widget.cellSize + widget.cellSpacing;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title ?? 'Activity Heatmap',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '$windowTotal total',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            RepaintBoundary(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.showWeekdayLabels)
                    Padding(
                      padding: EdgeInsets.only(
                        top: widget.showMonthLabels ? 20.0 : 0.0,
                        right: 8.0,
                      ),
                      child: _WeekdayLabelsColumn(
                        cellSize: widget.cellSize,
                        cellSpacing: widget.cellSpacing,
                        textStyle: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.showMonthLabels)
                            _MonthLabelsRow(
                              gridStart: gridStart,
                              weeksToShow: widget.weeksToShow,
                              columnStep: columnStep,
                              textStyle: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 10,
                              ),
                            ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: List.generate(widget.weeksToShow, (weekIdx) {
                              final weekStart =
                                  gridStart.add(Duration(days: weekIdx * 7));
                              return Padding(
                                padding: EdgeInsets.only(
                                  right: weekIdx == widget.weeksToShow - 1
                                      ? 0
                                      : widget.cellSpacing,
                                ),
                                child: Column(
                                  children: List.generate(7, (dayIdx) {
                                    final date =
                                        weekStart.add(Duration(days: dayIdx));
                                    final isFuture = date.isAfter(anchorEnd);
                                    final count =
                                        isFuture ? 0 : (normalized[date] ?? 0);
                                    final level = isFuture
                                        ? 0
                                        : HabitHeatmapWidget.intensityLevelFor(
                                            count,
                                            effectiveMax,
                                          );
                                    final cellColor = isFuture
                                        ? emptyColor.withValues(alpha: 0.35)
                                        : HabitHeatmapWidget.colorForLevel(
                                            level,
                                            baseColor: activeColor,
                                            emptyColor: emptyColor,
                                          );
                                    final isSelected = _selectedDate != null &&
                                        _selectedDate == date;
                                    final tooltip = _formatTooltip(date, count);

                                    return Padding(
                                      padding: EdgeInsets.only(
                                        bottom:
                                            dayIdx == 6 ? 0 : widget.cellSpacing,
                                      ),
                                      child: Semantics(
                                        label: tooltip,
                                        button: !isFuture,
                                        selected: isSelected,
                                        child: Tooltip(
                                          message: tooltip,
                                          child: InkWell(
                                            key: ValueKey(
                                              'heatmap_cell_${date.year}_${date.month}_${date.day}',
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                            onTap: isFuture
                                                ? null
                                                : () => _handleCellTap(
                                                      context,
                                                      date: date,
                                                      count: count,
                                                      level: level,
                                                      cellColor: cellColor,
                                                    ),
                                            child: Container(
                                              width: widget.cellSize,
                                              height: widget.cellSize,
                                              decoration: BoxDecoration(
                                                color: cellColor,
                                                borderRadius:
                                                    BorderRadius.circular(3.5),
                                                border: Border.all(
                                                  color: isSelected
                                                      ? colorScheme.onSurface
                                                      : colorScheme
                                                          .outlineVariant
                                                          .withValues(
                                                          alpha:
                                                              isFuture ? 0.15 : 0.3,
                                                        ),
                                                  width: isSelected ? 1.5 : 0.75,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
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
            if (widget.showLegend) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Less',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  ...List.generate(5, (tier) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: HabitHeatmapWidget.colorForLevel(
                            tier,
                            baseColor: activeColor,
                            emptyColor: emptyColor,
                          ),
                          borderRadius: BorderRadius.circular(2.5),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(width: 6),
                  Text(
                    'More',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WeekdayLabelsColumn extends StatelessWidget {
  final double cellSize;
  final double cellSpacing;
  final TextStyle? textStyle;

  const _WeekdayLabelsColumn({
    required this.cellSize,
    required this.cellSpacing,
    required this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    const labels = <int, String>{
      0: 'Mon',
      2: 'Wed',
      4: 'Fri',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(7, (index) {
        final label = labels[index] ?? '';
        return Padding(
          padding: EdgeInsets.only(bottom: index == 6 ? 0 : cellSpacing),
          child: SizedBox(
            height: cellSize,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(label, style: textStyle),
            ),
          ),
        );
      }),
    );
  }
}

class _MonthLabelsRow extends StatelessWidget {
  final DateTime gridStart;
  final int weeksToShow;
  final double columnStep;
  final TextStyle? textStyle;

  const _MonthLabelsRow({
    required this.gridStart,
    required this.weeksToShow,
    required this.columnStep,
    required this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    int? lastMonth;
    final labels = <Widget>[];

    for (var weekIdx = 0; weekIdx < weeksToShow; weekIdx++) {
      final weekStart = gridStart.add(Duration(days: weekIdx * 7));
      final month = weekStart.month;
      final showLabel = lastMonth == null || month != lastMonth;
      lastMonth = month;

      labels.add(
        SizedBox(
          width: columnStep,
          height: 16,
          child: showLabel
              ? Text(
                  DateFormat.MMM().format(weekStart),
                  style: textStyle,
                  overflow: TextOverflow.visible,
                  softWrap: false,
                )
              : null,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: labels),
    );
  }
}
