import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/app/theme.dart';
import 'package:habit_tracker/features/analytics/presentation/widgets/trend_chart_widget.dart';

void main() {
  group('TrendChartWidget', () {
    final samplePoints = [
      TrendDataPoint(
        date: DateTime(2026, 8, 1),
        targetValue: 10,
        actualValue: 6,
      ),
      TrendDataPoint(
        date: DateTime(2026, 8, 2),
        targetValue: 10,
        actualValue: 8,
      ),
      TrendDataPoint(
        date: DateTime(2026, 8, 3),
        targetValue: 10,
        actualValue: 10,
      ),
      TrendDataPoint(
        date: DateTime(2026, 8, 4),
        targetValue: 10,
        actualValue: 12,
      ),
    ];

    test('nearestPointIndex maps dx accurately for line and bar modes', () {
      expect(
        TrendChartWidget.nearestPointIndex(
          dx: 40,
          leftPadding: 40,
          plotWidth: 300,
          pointCount: 4,
          mode: TrendChartMode.line,
        ),
        0,
      );
      expect(
        TrendChartWidget.nearestPointIndex(
          dx: 340,
          leftPadding: 40,
          plotWidth: 300,
          pointCount: 4,
          mode: TrendChartMode.line,
        ),
        3,
      );
      expect(
        TrendChartWidget.nearestPointIndex(
          dx: 140,
          leftPadding: 40,
          plotWidth: 300,
          pointCount: 4,
          mode: TrendChartMode.bar,
        ),
        1,
      );
    });

    test('computeMaxY adds headroom above maximum metric', () {
      final maxY = TrendChartWidget.computeMaxY(samplePoints);
      expect(maxY, closeTo(12 * 1.15, 0.001));
      expect(TrendChartWidget.computeMaxY(const []), 1.0);
    });

    testWidgets('renders empty state when points list is empty',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: TrendChartWidget(points: []),
          ),
        ),
      );

      expect(find.text('No trend data available yet'), findsOneWidget);
    });

    testWidgets(
        'renders CustomPaint, supports mode switch, and displays touch tooltip',
        (tester) async {
      int? selectedIdx;
      TrendDataPoint? selectedPoint;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: TrendChartWidget(
                title: 'Weekly Hydration',
                unitLabel: 'cups',
                points: samplePoints,
                onPointSelected: (idx, point) {
                  selectedIdx = idx;
                  selectedPoint = point;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Weekly Hydration'), findsOneWidget);
      expect(find.byKey(const ValueKey('trend_chart_canvas')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('trend_inspection_tooltip')),
        findsNothing,
      );

      // Tap right side of the chart to inspect the last data point
      final canvasFinder = find.byKey(const ValueKey('trend_chart_canvas'));
      final rect = tester.getRect(canvasFinder);
      await tester.tapAt(Offset(rect.right - 16, rect.center.dy));
      await tester.pumpAndSettle();

      expect(selectedIdx, 3);
      expect(selectedPoint, samplePoints[3]);
      expect(
        find.byKey(const ValueKey('trend_inspection_tooltip')),
        findsOneWidget,
      );
      expect(find.text('Actual: 12 cups'), findsOneWidget);
      expect(find.text('Target: 10 cups'), findsOneWidget);

      // Switch to Bar mode
      await tester.tap(find.text('Bar'));
      await tester.pumpAndSettle();

      // Drag across the chart to the first point
      await tester.dragFrom(
        Offset(rect.right - 20, rect.center.dy),
        Offset(-(rect.width - 60), 0),
      );
      await tester.pumpAndSettle();

      expect(selectedIdx, 0);
      expect(find.text('Actual: 6 cups'), findsOneWidget);
    });

    testWidgets('renders cleanly in dark theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: TrendChartWidget(
              initialMode: TrendChartMode.bar,
              points: samplePoints,
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('trend_chart_canvas')), findsOneWidget);
      expect(find.text('Actual'), findsOneWidget);
      expect(find.text('Target'), findsOneWidget);
    });
  });
}
