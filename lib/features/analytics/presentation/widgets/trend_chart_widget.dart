import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

/// Visualization style supported by [TrendChartWidget].
enum TrendChartMode {
  line,
  bar,
}

/// A single data point comparing a target metric against an actual metric.
class TrendDataPoint extends Equatable {
  final DateTime date;
  final double targetValue;
  final double actualValue;
  final String? label;

  const TrendDataPoint({
    required this.date,
    required this.targetValue,
    required this.actualValue,
    this.label,
  });

  double get completionRatio =>
      targetValue <= 0 ? (actualValue > 0 ? 1.0 : 0.0) : (actualValue / targetValue);

  @override
  List<Object?> get props => [date, targetValue, actualValue, label];
}

/// CustomPainter-backed chart visualizing target vs. actual metrics with
/// smooth line/bar rendering and touch inspection tooltips.
class TrendChartWidget extends StatefulWidget {
  final List<TrendDataPoint> points;
  final TrendChartMode initialMode;
  final bool allowModeSwitch;
  final String? title;
  final String? unitLabel;
  final double height;
  final Color? actualColor;
  final Color? targetColor;
  final void Function(int index, TrendDataPoint point)? onPointSelected;

  const TrendChartWidget({
    super.key,
    required this.points,
    this.initialMode = TrendChartMode.line,
    this.allowModeSwitch = true,
    this.title,
    this.unitLabel,
    this.height = 220,
    this.actualColor,
    this.targetColor,
    this.onPointSelected,
  });

  /// Maps a horizontal pointer offset [dx] within a plot width [plotWidth]
  /// to the nearest index in `[0, pointCount - 1]`.
  static int nearestPointIndex({
    required double dx,
    required double leftPadding,
    required double plotWidth,
    required int pointCount,
    TrendChartMode mode = TrendChartMode.line,
  }) {
    if (pointCount <= 1 || plotWidth <= 0) return 0;
    final clamped = (dx - leftPadding).clamp(0.0, plotWidth);
    if (mode == TrendChartMode.bar) {
      final slot = plotWidth / pointCount;
      return (clamped / slot).floor().clamp(0, pointCount - 1);
    }
    final normalized = clamped / plotWidth;
    return (normalized * (pointCount - 1)).round().clamp(0, pointCount - 1);
  }

  /// Computes a clean upper bound for the Y axis across target and actual values.
  static double computeMaxY(List<TrendDataPoint> points) {
    var maxVal = 0.0;
    for (final p in points) {
      if (p.targetValue > maxVal) maxVal = p.targetValue;
      if (p.actualValue > maxVal) maxVal = p.actualValue;
    }
    if (maxVal <= 0) return 1.0;
    return maxVal * 1.15;
  }

  @override
  State<TrendChartWidget> createState() => _TrendChartWidgetState();
}

class _TrendChartWidgetState extends State<TrendChartWidget> {
  static const double _leftPadding = 40.0;
  static const double _rightPadding = 12.0;
  static const double _topPadding = 12.0;
  static const double _bottomPadding = 26.0;

  late TrendChartMode _mode;
  int? _selectedIndex;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  @override
  void didUpdateWidget(covariant TrendChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.points.length) {
      _selectedIndex = widget.points.isEmpty ? null : widget.points.length - 1;
    }
  }

  void _selectAtOffset(Offset localPosition, double width) {
    if (widget.points.isEmpty) return;
    final plotWidth = math.max(1.0, width - _leftPadding - _rightPadding);
    final idx = TrendChartWidget.nearestPointIndex(
      dx: localPosition.dx,
      leftPadding: _leftPadding,
      plotWidth: plotWidth,
      pointCount: widget.points.length,
      mode: _mode,
    );
    if (_selectedIndex != idx) {
      setState(() {
        _selectedIndex = idx;
      });
      widget.onPointSelected?.call(idx, widget.points[idx]);
    }
  }

  String _formatMetric(double value) {
    final formatted =
        value == value.roundToDouble() ? value.toInt().toString() : value.toStringAsFixed(1);
    if (widget.unitLabel == null || widget.unitLabel!.isEmpty) {
      return formatted;
    }
    return '$formatted ${widget.unitLabel}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final actualColor = widget.actualColor ?? colorScheme.primary;
    final targetColor = widget.targetColor ?? colorScheme.tertiary;

    final selectedPoint = (_selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < widget.points.length)
        ? widget.points[_selectedIndex!]
        : null;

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
                    widget.title ?? 'Target vs Actual Trend',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (widget.allowModeSwitch)
                  SegmentedButton<TrendChartMode>(
                    segments: const [
                      ButtonSegment<TrendChartMode>(
                        value: TrendChartMode.line,
                        icon: Icon(Icons.show_chart, size: 16),
                        label: Text('Line'),
                      ),
                      ButtonSegment<TrendChartMode>(
                        value: TrendChartMode.bar,
                        icon: Icon(Icons.bar_chart, size: 16),
                        label: Text('Bar'),
                      ),
                    ],
                    selected: {_mode},
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onSelectionChanged: (selection) {
                      setState(() {
                        _mode = selection.first;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _LegendItem(color: actualColor, label: 'Actual'),
                const SizedBox(width: 16),
                _LegendItem(
                  color: targetColor,
                  label: 'Target',
                  dashed: _mode == TrendChartMode.line,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (selectedPoint != null)
              Container(
                key: const ValueKey('trend_inspection_tooltip'),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        DateFormat.yMMMd().format(selectedPoint.date),
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      'Actual: ${_formatMetric(selectedPoint.actualValue)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: actualColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Target: ${_formatMetric(selectedPoint.targetValue)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: targetColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            if (widget.points.isEmpty)
              SizedBox(
                height: widget.height,
                child: Center(
                  child: Text(
                    'No trend data available yet',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              Semantics(
                label:
                    '${widget.title ?? 'Target vs Actual Trend'} chart with ${widget.points.length} data points',
                child: RepaintBoundary(
                  child: SizedBox(
                    height: widget.height,
                    width: double.infinity,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (details) => _selectAtOffset(
                            details.localPosition,
                            constraints.maxWidth,
                          ),
                          onHorizontalDragStart: (details) => _selectAtOffset(
                            details.localPosition,
                            constraints.maxWidth,
                          ),
                          onHorizontalDragUpdate: (details) => _selectAtOffset(
                            details.localPosition,
                            constraints.maxWidth,
                          ),
                          child: CustomPaint(
                            key: const ValueKey('trend_chart_canvas'),
                            size: Size(constraints.maxWidth, widget.height),
                            painter: _TrendChartPainter(
                              points: widget.points,
                              mode: _mode,
                              selectedIndex: _selectedIndex,
                              actualColor: actualColor,
                              targetColor: targetColor,
                              gridColor: colorScheme.outlineVariant
                                  .withValues(alpha: 0.4),
                              labelStyle: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontSize: 10,
                                  ) ??
                                  TextStyle(
                                    color: colorScheme.onSurfaceVariant,
                                    fontSize: 10,
                                  ),
                              leftPadding: _leftPadding,
                              rightPadding: _rightPadding,
                              topPadding: _topPadding,
                              bottomPadding: _bottomPadding,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;

  const _LegendItem({
    required this.color,
    required this.label,
    this.dashed = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 4,
          decoration: BoxDecoration(
            color: dashed ? color.withValues(alpha: 0.7) : color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  final List<TrendDataPoint> points;
  final TrendChartMode mode;
  final int? selectedIndex;
  final Color actualColor;
  final Color targetColor;
  final Color gridColor;
  final TextStyle labelStyle;
  final double leftPadding;
  final double rightPadding;
  final double topPadding;
  final double bottomPadding;

  _TrendChartPainter({
    required this.points,
    required this.mode,
    required this.selectedIndex,
    required this.actualColor,
    required this.targetColor,
    required this.gridColor,
    required this.labelStyle,
    required this.leftPadding,
    required this.rightPadding,
    required this.topPadding,
    required this.bottomPadding,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final plotLeft = leftPadding;
    final plotRight = math.max(plotLeft + 1, size.width - rightPadding);
    final plotTop = topPadding;
    final plotBottom = math.max(plotTop + 1, size.height - bottomPadding);
    final plotWidth = plotRight - plotLeft;
    final plotHeight = plotBottom - plotTop;
    final maxY = TrendChartWidget.computeMaxY(points);

    _drawHorizontalGridAndYLabels(
      canvas,
      plotLeft: plotLeft,
      plotRight: plotRight,
      plotTop: plotTop,
      plotHeight: plotHeight,
      maxY: maxY,
    );

    if (mode == TrendChartMode.line) {
      _paintLineChart(
        canvas,
        plotLeft: plotLeft,
        plotTop: plotTop,
        plotWidth: plotWidth,
        plotHeight: plotHeight,
        plotBottom: plotBottom,
        maxY: maxY,
      );
    } else {
      _paintBarChart(
        canvas,
        plotLeft: plotLeft,
        plotTop: plotTop,
        plotWidth: plotWidth,
        plotHeight: plotHeight,
        plotBottom: plotBottom,
        maxY: maxY,
      );
    }

    _drawXLabels(
      canvas,
      plotLeft: plotLeft,
      plotWidth: plotWidth,
      plotBottom: plotBottom,
    );

    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < points.length) {
      _drawSelectionCrosshair(
        canvas,
        index: selectedIndex!,
        plotLeft: plotLeft,
        plotTop: plotTop,
        plotWidth: plotWidth,
        plotHeight: plotHeight,
        plotBottom: plotBottom,
        maxY: maxY,
      );
    }
  }

  double _xForIndex(int i, double plotLeft, double plotWidth) {
    if (points.length == 1) return plotLeft + plotWidth / 2;
    return plotLeft + (i / (points.length - 1)) * plotWidth;
  }

  double _yForValue(double value, double plotTop, double plotHeight, double maxY) {
    final ratio = (value / maxY).clamp(0.0, 1.0);
    return plotTop + plotHeight * (1.0 - ratio);
  }

  void _drawHorizontalGridAndYLabels(
    Canvas canvas, {
    required double plotLeft,
    required double plotRight,
    required double plotTop,
    required double plotHeight,
    required double maxY,
  }) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    const ticks = 4;
    for (var i = 0; i <= ticks; i++) {
      final fraction = i / ticks;
      final y = plotTop + plotHeight * (1.0 - fraction);
      canvas.drawLine(Offset(plotLeft, y), Offset(plotRight, y), gridPaint);

      final labelVal = maxY * fraction;
      final text = labelVal >= 10
          ? labelVal.round().toString()
          : labelVal.toStringAsFixed(1);
      final tp = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPadding - 6);

      tp.paint(
        canvas,
        Offset(leftPadding - tp.width - 6, y - tp.height / 2),
      );
    }
  }

  void _paintLineChart(
    Canvas canvas, {
    required double plotLeft,
    required double plotTop,
    required double plotWidth,
    required double plotHeight,
    required double plotBottom,
    required double maxY,
  }) {
    final targetOffsets = <Offset>[];
    final actualOffsets = <Offset>[];

    for (var i = 0; i < points.length; i++) {
      final x = _xForIndex(i, plotLeft, plotWidth);
      targetOffsets.add(
        Offset(x, _yForValue(points[i].targetValue, plotTop, plotHeight, maxY)),
      );
      actualOffsets.add(
        Offset(x, _yForValue(points[i].actualValue, plotTop, plotHeight, maxY)),
      );
    }

    // Target dashed polyline
    final targetPaint = Paint()
      ..color = targetColor.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final targetPath = _buildSmoothPath(targetOffsets);
    _drawDashedPath(canvas, targetPath, targetPaint, dashLength: 6, gapLength: 4);

    // Actual gradient fill + smooth curve
    final actualPath = _buildSmoothPath(actualOffsets);
    if (actualOffsets.length >= 2) {
      final fillPath = Path.from(actualPath)
        ..lineTo(actualOffsets.last.dx, plotBottom)
        ..lineTo(actualOffsets.first.dx, plotBottom)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            actualColor.withValues(alpha: 0.25),
            actualColor.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(plotLeft, plotTop, plotWidth, plotHeight));

      canvas.drawPath(fillPath, fillPaint);
    }

    final actualPaint = Paint()
      ..color = actualColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(actualPath, actualPaint);

    // Data point dots
    final dotPaint = Paint()..color = actualColor;
    for (final offset in actualOffsets) {
      canvas.drawCircle(offset, 3.0, dotPaint);
    }
  }

  void _paintBarChart(
    Canvas canvas, {
    required double plotLeft,
    required double plotTop,
    required double plotWidth,
    required double plotHeight,
    required double plotBottom,
    required double maxY,
  }) {
    final slotWidth = plotWidth / points.length;
    final barWidth = math.min(20.0, slotWidth * 0.34);
    final gap = math.min(4.0, slotWidth * 0.08);

    final targetPaint = Paint()..color = targetColor.withValues(alpha: 0.45);
    final actualPaint = Paint()..color = actualColor;

    for (var i = 0; i < points.length; i++) {
      final centerX = plotLeft + slotWidth * (i + 0.5);
      final targetTop =
          _yForValue(points[i].targetValue, plotTop, plotHeight, maxY);
      final actualTop =
          _yForValue(points[i].actualValue, plotTop, plotHeight, maxY);

      final targetRect = RRect.fromRectAndCorners(
        Rect.fromLTRB(
          centerX - barWidth - gap / 2,
          targetTop,
          centerX - gap / 2,
          plotBottom,
        ),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      canvas.drawRRect(targetRect, targetPaint);

      final actualRect = RRect.fromRectAndCorners(
        Rect.fromLTRB(
          centerX + gap / 2,
          actualTop,
          centerX + gap / 2 + barWidth,
          plotBottom,
        ),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      canvas.drawRRect(actualRect, actualPaint);
    }
  }

  Path _buildSmoothPath(List<Offset> offsets) {
    final path = Path();
    if (offsets.isEmpty) return path;
    path.moveTo(offsets.first.dx, offsets.first.dy);
    if (offsets.length == 1) return path;

    for (var i = 0; i < offsets.length - 1; i++) {
      final current = offsets[i];
      final next = offsets[i + 1];
      final controlX = (current.dx + next.dx) / 2;
      path.cubicTo(
        controlX,
        current.dy,
        controlX,
        next.dy,
        next.dx,
        next.dy,
      );
    }
    return path;
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    required double dashLength,
    required double gapLength,
  }) {
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gapLength;
      }
    }
  }

  void _drawXLabels(
    Canvas canvas, {
    required double plotLeft,
    required double plotWidth,
    required double plotBottom,
  }) {
    if (points.isEmpty) return;
    final maxLabels = math.min(points.length, 5);
    final step = points.length <= maxLabels
        ? 1
        : ((points.length - 1) / (maxLabels - 1)).ceil();

    for (var i = 0; i < points.length; i += step) {
      final point = points[i];
      final label = point.label ?? DateFormat.Md().format(point.date);
      final x = mode == TrendChartMode.line
          ? _xForIndex(i, plotLeft, plotWidth)
          : plotLeft + (plotWidth / points.length) * (i + 0.5);

      final tp = TextPainter(
        text: TextSpan(text: label, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();

      final clampedX = (x - tp.width / 2)
          .clamp(plotLeft, plotLeft + plotWidth - tp.width);
      tp.paint(canvas, Offset(clampedX, plotBottom + 6));
    }
  }

  void _drawSelectionCrosshair(
    Canvas canvas, {
    required int index,
    required double plotLeft,
    required double plotTop,
    required double plotWidth,
    required double plotHeight,
    required double plotBottom,
    required double maxY,
  }) {
    final x = mode == TrendChartMode.line
        ? _xForIndex(index, plotLeft, plotWidth)
        : plotLeft + (plotWidth / points.length) * (index + 0.5);
    final y = _yForValue(points[index].actualValue, plotTop, plotHeight, maxY);

    final guidePaint = Paint()
      ..color = actualColor.withValues(alpha: 0.45)
      ..strokeWidth = 1.25;
    canvas.drawLine(Offset(x, plotTop), Offset(x, plotBottom), guidePaint);

    final haloPaint = Paint()..color = actualColor.withValues(alpha: 0.25);
    canvas.drawCircle(Offset(x, y), 7.5, haloPaint);
    canvas.drawCircle(Offset(x, y), 4.5, Paint()..color = actualColor);
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.mode != mode ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.actualColor != actualColor ||
        oldDelegate.targetColor != targetColor ||
        oldDelegate.gridColor != gridColor;
  }
}
