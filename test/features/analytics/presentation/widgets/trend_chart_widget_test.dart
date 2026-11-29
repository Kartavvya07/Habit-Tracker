import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/features/analytics/presentation/widgets/trend_chart_widget.dart';

void main() {
  group('TrendChartWidget', () {
    final samplePoints = [
      TrendDataPoint(
        date: DateTime(2026, 11, 25),
        label: 'Wed',
        target: 100,
        actual: 60,
      ),
      TrendDataPoint(
        date: DateTime(2026, 11, 26),
        label: 'Thu',
        target: 100,
        actual: 80,
      ),
      TrendDataPoint(
        date: DateTime(2026, 11, 27),
        label: 'Fri',
        target: 100,
        actual: 100,
      ),
    ];

    test('hitTestIndex maps horizontal positions accurately', () {
      expect(
        TrendChartWidget.hitTestIndex(dx: 0, canvasWidth: 300, pointCount: 0),
        isNull,
      );
      expect(
        TrendChartWidget.hitTestIndex(dx: 120, canvasWidth: 300, pointCount: 1),
        equals(0),
      );
      expect(
        TrendChartWidget.hitTestIndex(dx: 38, canvasWidth: 300, pointCount: 3),
        equals(0),
      );
      expect(
        TrendChartWidget.hitTestIndex(dx: 163, canvasWidth: 300, pointCount: 3),
        equals(1),
      );
      expect(
        TrendChartWidget.hitTestIndex(dx: 288, canvasWidth: 300, pointCount: 3),
        equals(2),
      );
    });

    testWidgets('renders empty state gracefully when points are empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TrendChartWidget(
              title: 'Weekly Trend',
              points: [],
            ),
          ),
        ),
      );

      expect(find.text('Weekly Trend'), findsOneWidget);
      expect(find.text('No trend data available'), findsOneWidget);
    });

    testWidgets('renders CustomPaint, legend, and toggles between Line and Bar modes', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TrendChartWidget(
              title: 'Completion Trend',
              unitLabel: '%',
              points: samplePoints,
            ),
          ),
        ),
      );

      expect(find.text('Completion Trend'), findsOneWidget);
      expect(find.text('Actual'), findsOneWidget);
      expect(find.text('Target'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);

      // Switch to Bar mode
      await tester.tap(find.text('Bar'));
      await tester.pumpAndSettle();

      final segmented = tester.widget<SegmentedButton<TrendChartType>>(
        find.byType(SegmentedButton<TrendChartType>),
      );
      expect(segmented.selected, equals({TrendChartType.bar}));
    });

    testWidgets('shows touch inspection tooltip on tap and clears on close', (tester) async {
      TrendDataPoint? selected;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: TrendChartWidget(
                title: 'Target vs Actual',
                unitLabel: '%',
                points: samplePoints,
                onPointSelected: (pt) => selected = pt,
              ),
            ),
          ),
        ),
      );

      final customPaintFinder = find.descendant(
        of: find.byType(GestureDetector).last,
        matching: find.byType(CustomPaint),
      );
      expect(customPaintFinder, findsOneWidget);

      final rect = tester.getRect(customPaintFinder);
      await tester.tapAt(rect.centerRight - const Offset(14, 0));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('trend_chart_tooltip')), findsOneWidget);
      expect(find.text('Fri'), findsOneWidget);
      expect(find.text('Actual: 100%'), findsOneWidget);
      expect(find.text('Target: 100%'), findsOneWidget);
      expect(selected?.label, equals('Fri'));

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('trend_chart_tooltip')), findsNothing);
    });
  });
}
