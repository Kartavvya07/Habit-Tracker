import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

/// Visualization mode supported by [TrendChartWidget].
enum TrendChartType {
  /// Smooth Bezier trend line with subtle area fill and dashed target curve.
  line,

  /// Grouped target vs. actual rounded bars.
  bar,
}

/// Immutable data point representing target vs. actual habit performance on a given date.
@immutable
class TrendDataPoint {
  /// Calendar date for this data point.
  final DateTime date;

  /// Optional display label for the X-axis and inspection tooltip.
  final String? label;

  /// Target metric value (non-negative).
  final double target;

  /// Actual achieved metric value (non-negative).
  final double actual;

  /// Creates a [TrendDataPoint].
  const TrendDataPoint({
    required this.date,
    required this.target,
    required this.actual,
    this.label,
  });

  /// Returns [label] if provided, otherwise formats [date] concisely (e.g. `Nov 29`).
  String get displayLabel => label ?? DateFormat.MMMd().format(date);

  /// Ratio of [actual] to [target] clamped to `>= 0.0`, or `0.0` if [target] <= 0.
  double get attainmentRatio =>
      target <= 0 ? 0.0 : (actual / target).clamp(0.0, 9.99);
}

/// Interactive Material 3 trend and target-vs-actual comparison chart rendered with [CustomPainter].
///
/// Supports smooth line and grouped bar modes, legend display, and touch/drag inspection tooltips.
class TrendChartWidget extends StatefulWidget {
  /// Ordered chronological data points to render.
  final List<TrendDataPoint> points;

  /// Initial visualization mode ([TrendChartType.line] or [TrendChartType.bar]).
  final TrendChartType initialChartType;

  /// Whether to show a Line / Bar segmented switch in the header.
  final bool showModeToggle;

  /// Optional card title displayed above the chart.
  final String? title;

  /// Optional unit suffix appended to tooltip and axis metrics (e.g. `%` or `m`).
  final String unitLabel;

  /// Optional color for the actual metric series. Defaults to `colorScheme.primary`.
  final Color? actualColor;

  /// Optional color for the target metric series. Defaults to `colorScheme.tertiary`.
  final Color? targetColor;

  /// Height of the chart canvas area in logical pixels.
  final double chartHeight;

  /// Optional callback invoked whenever the inspected data point changes.
  final ValueChanged<TrendDataPoint>? onPointSelected;

  /// Creates a [TrendChartWidget].
  const TrendChartWidget({
    super.key,
    required this.points,
    this.initialChartType = TrendChartType.line,
    this.showModeToggle = true,
    this.title,
    this.unitLabel = '',
    this.actualColor,
    this.targetColor,
    this.chartHeight = 200.0,
    this.onPointSelected,
  });

  /// Maps a horizontal touch offset [dx] within a chart of [canvasWidth] to the closest point index.
  static int? hitTestIndex({
    required double dx,
    required double canvasWidth,
    required int pointCount,
    double leftPadding = _TrendChartPainter.leftPadding,
    double rightPadding = _TrendChartPainter.rightPadding,
  }) {
    if (pointCount <= 0) return null;
    if (pointCount == 1) return 0;

    final plotWidth = math.max(1.0, canvasWidth - leftPadding - rightPadding);
    final clampedDx = (dx - leftPadding).clamp(0.0, plotWidth);
    final step = plotWidth / (pointCount - 1);
    return (clampedDx / step).round().clamp(0, pointCount - 1);
  }

  @override
  State<TrendChartWidget> createState() => _TrendChartWidgetState();
}

class _TrendChartWidgetState extends State<TrendChartWidget> {
  late TrendChartType _chartType;
  int? _selectedIndex;

  @override
  void initState() {
    super.initState();
    _chartType = widget.initialChartType;
  }

  @override
  void didUpdateWidget(covariant TrendChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.points.length) {
      _selectedIndex = null;
    }
  }

  void _selectAtOffset(double dx, double width) {
    final index = TrendChartWidget.hitTestIndex(
      dx: dx,
      canvasWidth: width,
      pointCount: widget.points.length,
    );
    if (index == null || index == _selectedIndex) return;
    setState(() {
      _selectedIndex = index;
    });
    widget.onPointSelected?.call(widget.points[index]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveActualColor =
        widget.actualColor ?? theme.colorScheme.primary;
    final effectiveTargetColor =
        widget.targetColor ?? theme.colorScheme.tertiary;

    final selectedPoint = (_selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < widget.points.length)
        ? widget.points[_selectedIndex!]
        : null;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(theme),
            const SizedBox(height: 12),
            if (widget.points.isEmpty)
              SizedBox(
                height: widget.chartHeight,
                child: Center(
                  child: Text(
                    'No trend data available',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else ...[
              if (selectedPoint != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _InspectionTooltipBanner(
                    point: selectedPoint,
                    unitLabel: widget.unitLabel,
                    actualColor: effectiveActualColor,
                    targetColor: effectiveTargetColor,
                    onClear: () => setState(() => _selectedIndex = null),
                  ),
                ),
              RepaintBoundary(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    return Semantics(
                      label: 'Target vs actual trend chart',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (details) =>
                            _selectAtOffset(details.localPosition.dx, width),
                        onHorizontalDragStart: (details) =>
                            _selectAtOffset(details.localPosition.dx, width),
                        onHorizontalDragUpdate: (details) =>
                            _selectAtOffset(details.localPosition.dx, width),
                        child: SizedBox(
                          width: width,
                          height: widget.chartHeight,
                          child: CustomPaint(
                            painter: _TrendChartPainter(
                              points: widget.points,
                              chartType: _chartType,
                              actualColor: effectiveActualColor,
                              targetColor: effectiveTargetColor,
                              gridColor: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.45),
                              labelColor: theme.colorScheme.onSurfaceVariant,
                              selectedIndex: _selectedIndex,
                              unitLabel: widget.unitLabel,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              _ChartLegend(
                actualColor: effectiveActualColor,
                targetColor: effectiveTargetColor,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    if (widget.title == null && !widget.showModeToggle) {
      return const SizedBox.shrink();
    }

    return Row(
      children: [
        if (widget.title != null)
          Expanded(
            child: Text(
              widget.title!,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
          )
        else
          const Spacer(),
        if (widget.showModeToggle)
          SegmentedButton<TrendChartType>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: const [
              ButtonSegment<TrendChartType>(
                value: TrendChartType.line,
                icon: Icon(Icons.show_chart_rounded, size: 16),
                label: Text('Line'),
              ),
              ButtonSegment<TrendChartType>(
                value: TrendChartType.bar,
                icon: Icon(Icons.bar_chart_rounded, size: 16),
                label: Text('Bar'),
              ),
            ],
            selected: {_chartType},
            onSelectionChanged: (selection) {
              setState(() {
                _chartType = selection.first;
              });
            },
          ),
      ],
    );
  }
}

class _InspectionTooltipBanner extends StatelessWidget {
  final TrendDataPoint point;
  final String unitLabel;
  final Color actualColor;
  final Color targetColor;
  final VoidCallback onClear;

  const _InspectionTooltipBanner({
    required this.point,
    required this.unitLabel,
    required this.actualColor,
    required this.targetColor,
    required this.onClear,
  });

  String _fmt(double value) {
    final rounded = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(1);
    return '$rounded$unitLabel';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = (point.attainmentRatio * 100).round();

    return Container(
      key: const ValueKey('trend_chart_tooltip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  point.displayLabel,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                _MetricPill(
                  color: actualColor,
                  label: 'Actual: ${_fmt(point.actual)}',
                ),
                _MetricPill(
                  color: targetColor,
                  label: 'Target: ${_fmt(point.target)}',
                ),
                Text(
                  '$pct%',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: onClear,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final Color color;
  final String label;

  const _MetricPill({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ],
    );
  }
}

class _ChartLegend extends StatelessWidget {
  final Color actualColor;
  final Color targetColor;

  const _ChartLegend({
    required this.actualColor,
    required this.targetColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _MetricPill(color: actualColor, label: 'Actual'),
        const SizedBox(width: 16),
        _MetricPill(color: targetColor, label: 'Target'),
      ],
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  static const double leftPadding = 38.0;
  static const double rightPadding = 12.0;
  static const double topPadding = 12.0;
  static const double bottomPadding = 26.0;

  final List<TrendDataPoint> points;
  final TrendChartType chartType;
  final Color actualColor;
  final Color targetColor;
  final Color gridColor;
  final Color labelColor;
  final int? selectedIndex;
  final String unitLabel;

  _TrendChartPainter({
    required this.points,
    required this.chartType,
    required this.actualColor,
    required this.targetColor,
    required this.gridColor,
    required this.labelColor,
    required this.selectedIndex,
    required this.unitLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const plotLeft = leftPadding;
    final plotRight = size.width - rightPadding;
    const plotTop = topPadding;
    final plotBottom = size.height - bottomPadding;
    final plotWidth = math.max(1.0, plotRight - plotLeft);
    final plotHeight = math.max(1.0, plotBottom - plotTop);

    final rawMax = points.fold<double>(
      0.0,
      (prev, p) => math.max(prev, math.max(p.actual, p.target)),
    );
    final maxY = rawMax <= 0 ? 1.0 : rawMax * 1.15;

    _paintGridAndYAxis(canvas, plotLeft, plotRight, plotTop, plotHeight, maxY);

    if (chartType == TrendChartType.bar) {
      _paintBars(canvas, plotLeft, plotWidth, plotBottom, plotHeight, maxY);
    } else {
      _paintLines(canvas, plotLeft, plotWidth, plotBottom, plotHeight, maxY);
    }

    _paintXAxisLabels(canvas, plotLeft, plotWidth, plotBottom);
    _paintSelectedIndicator(
      canvas,
      plotLeft,
      plotWidth,
      plotTop,
      plotBottom,
      plotHeight,
      maxY,
    );
  }

  double _xForIndex(int index, double plotLeft, double plotWidth) {
    if (points.length == 1) return plotLeft + plotWidth / 2;
    return plotLeft + (index / (points.length - 1)) * plotWidth;
  }

  double _yForValue(double value, double plotBottom, double plotHeight, double maxY) {
    final normalized = (value.clamp(0.0, maxY)) / maxY;
    return plotBottom - (normalized * plotHeight);
  }

  void _paintGridAndYAxis(
    Canvas canvas,
    double plotLeft,
    double plotRight,
    double plotTop,
    double plotHeight,
    double maxY,
  ) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    const steps = 2;
    for (var i = 0; i <= steps; i++) {
      final fraction = i / steps;
      final y = plotTop + plotHeight * (1 - fraction);
      canvas.drawLine(Offset(plotLeft, y), Offset(plotRight, y), gridPaint);

      final val = maxY * fraction;
      final labelText = val >= 10 || val == 0
          ? '${val.round()}$unitLabel'
          : '${val.toStringAsFixed(1)}$unitLabel';
      final tp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: TextStyle(color: labelColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPadding - 6);
      tp.paint(canvas, Offset(leftPadding - tp.width - 6, y - tp.height / 2));
    }
  }

  void _paintLines(
    Canvas canvas,
    double plotLeft,
    double plotWidth,
    double plotBottom,
    double plotHeight,
    double maxY,
  ) {
    final actualOffsets = <Offset>[];
    final targetOffsets = <Offset>[];

    for (var i = 0; i < points.length; i++) {
      final x = _xForIndex(i, plotLeft, plotWidth);
      actualOffsets.add(Offset(x, _yForValue(points[i].actual, plotBottom, plotHeight, maxY)));
      targetOffsets.add(Offset(x, _yForValue(points[i].target, plotBottom, plotHeight, maxY)));
    }

    // Target dashed curve
    final targetPath = _buildSmoothPath(targetOffsets);
    final targetPaint = Paint()
      ..color = targetColor.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    _drawDashedPath(canvas, targetPath, targetPaint);

    // Actual smooth curve + translucent gradient fill
    final actualPath = _buildSmoothPath(actualOffsets);
    if (actualOffsets.length > 1) {
      final areaPath = Path.from(actualPath)
        ..lineTo(actualOffsets.last.dx, plotBottom)
        ..lineTo(actualOffsets.first.dx, plotBottom)
        ..close();

      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            actualColor.withValues(alpha: 0.25),
            actualColor.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(plotLeft, plotBottom - plotHeight, plotWidth, plotHeight));
      canvas.drawPath(areaPath, areaPaint);
    }

    final actualPaint = Paint()
      ..color = actualColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.75
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(actualPath, actualPaint);

    final dotPaint = Paint()..color = actualColor;
    for (final pt in actualOffsets) {
      canvas.drawCircle(pt, 3.5, dotPaint);
    }
  }

  Path _buildSmoothPath(List<Offset> offsets) {
    final path = Path();
    if (offsets.isEmpty) return path;
    path.moveTo(offsets.first.dx, offsets.first.dy);
    if (offsets.length == 1) return path;

    for (var i = 0; i < offsets.length - 1; i++) {
      final p0 = offsets[i];
      final p1 = offsets[i + 1];
      final controlX = (p0.dx + p1.dx) / 2;
      path.cubicTo(controlX, p0.dy, controlX, p1.dy, p1.dx, p1.dy);
    }
    return path;
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    const dashLength = 5.0;
    const gapLength = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  void _paintBars(
    Canvas canvas,
    double plotLeft,
    double plotWidth,
    double plotBottom,
    double plotHeight,
    double maxY,
  ) {
    final slotWidth = plotWidth / math.max(1, points.length);
    final barWidth = math.min(14.0, math.max(4.0, slotWidth * 0.32));

    final targetPaint = Paint()..color = targetColor.withValues(alpha: 0.45);
    final actualPaint = Paint()..color = actualColor;

    for (var i = 0; i < points.length; i++) {
      final centerX = points.length == 1
          ? plotLeft + plotWidth / 2
          : _xForIndex(i, plotLeft, plotWidth);

      final targetTop = _yForValue(points[i].target, plotBottom, plotHeight, maxY);
      final actualTop = _yForValue(points[i].actual, plotBottom, plotHeight, maxY);

      final targetRect = RRect.fromRectAndCorners(
        Rect.fromLTRB(
          centerX - barWidth - 1.5,
          targetTop,
          centerX - 1.5,
          plotBottom,
        ),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      final actualRect = RRect.fromRectAndCorners(
        Rect.fromLTRB(
          centerX + 1.5,
          actualTop,
          centerX + barWidth + 1.5,
          plotBottom,
        ),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );

      canvas.drawRRect(targetRect, targetPaint);
      canvas.drawRRect(actualRect, actualPaint);
    }
  }

  void _paintXAxisLabels(
    Canvas canvas,
    double plotLeft,
    double plotWidth,
    double plotBottom,
  ) {
    final maxLabels = math.max(2, (plotWidth / 56).floor());
    final step = math.max(1, (points.length / maxLabels).ceil());

    for (var i = 0; i < points.length; i++) {
      final isFirst = i == 0;
      final isLast = i == points.length - 1;
      if (!isFirst && !isLast && i % step != 0) continue;

      final x = _xForIndex(i, plotLeft, plotWidth);
      final tp = TextPainter(
        text: TextSpan(
          text: points[i].displayLabel,
          style: TextStyle(color: labelColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 52);

      final dx = (x - tp.width / 2).clamp(plotLeft - 8, plotLeft + plotWidth - tp.width + 8);
      tp.paint(canvas, Offset(dx, plotBottom + 6));
    }
  }

  void _paintSelectedIndicator(
    Canvas canvas,
    double plotLeft,
    double plotWidth,
    double plotTop,
    double plotBottom,
    double plotHeight,
    double maxY,
  ) {
    if (selectedIndex == null ||
        selectedIndex! < 0 ||
        selectedIndex! >= points.length) {
      return;
    }

    final idx = selectedIndex!;
    final x = _xForIndex(idx, plotLeft, plotWidth);
    final guidePaint = Paint()
      ..color = actualColor.withValues(alpha: 0.45)
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(x, plotTop), Offset(x, plotBottom), guidePaint);

    final y = _yForValue(points[idx].actual, plotBottom, plotHeight, maxY);
    canvas.drawCircle(
      Offset(x, y),
      6.0,
      Paint()..color = actualColor.withValues(alpha: 0.25),
    );
    canvas.drawCircle(
      Offset(x, y),
      3.5,
      Paint()..color = actualColor,
    );
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.chartType != chartType ||
        oldDelegate.actualColor != actualColor ||
        oldDelegate.targetColor != targetColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.unitLabel != unitLabel;
  }
}
