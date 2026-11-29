import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/features/analytics/presentation/widgets/habit_heatmap_widget.dart';

void main() {
  group('HabitHeatmapWidget', () {
    final anchorEnd = DateTime(2026, 11, 29);

    test('bucketForIntensity maps boundaries and clamps values', () {
      expect(HabitHeatmapWidget.bucketForIntensity(-0.2), 0);
      expect(HabitHeatmapWidget.bucketForIntensity(0.0), 0);
      expect(HabitHeatmapWidget.bucketForIntensity(0.1), 1);
      expect(HabitHeatmapWidget.bucketForIntensity(0.25), 1);
      expect(HabitHeatmapWidget.bucketForIntensity(0.5), 2);
      expect(HabitHeatmapWidget.bucketForIntensity(0.75), 3);
      expect(HabitHeatmapWidget.bucketForIntensity(0.9), 4);
      expect(HabitHeatmapWidget.bucketForIntensity(1.5), 4);
    });

    testWidgets('renders title, weekday labels, cells, and legend using theme primary', (tester) async {
      final theme = ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
      );
      final targetDate = DateTime(2026, 11, 25);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: HabitHeatmapWidget(
              title: 'Consistency Heatmap',
              weeks: 4,
              endDate: anchorEnd,
              entries: {
                targetDate: HeatmapDayEntry(
                  date: targetDate,
                  intensity: 1.0,
                  completedCount: 4,
                  totalCount: 4,
                ),
              },
            ),
          ),
        ),
      );

      expect(find.text('Consistency Heatmap'), findsOneWidget);
      expect(find.text('Less'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      expect(find.text('W'), findsOneWidget);
      expect(find.text('F'), findsOneWidget);

      final cellFinder = find.byKey(const ValueKey('heatmap_cell_2026_11_25'));
      expect(cellFinder, findsOneWidget);

      final container = tester.widget<Container>(cellFinder);
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, equals(theme.colorScheme.primary));
    });

    testWidgets('exposes interactive tooltips and opens tap-to-inspect modal', (tester) async {
      final activeDate = DateTime(2026, 11, 27);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HabitHeatmapWidget(
              weeks: 4,
              endDate: anchorEnd,
              entries: {
                activeDate: HeatmapDayEntry(
                  date: activeDate,
                  intensity: 0.75,
                  completedCount: 3,
                  totalCount: 4,
                ),
              },
            ),
          ),
        ),
      );

      expect(
        find.byTooltip('Nov 27, 2026: 3/4 (75%)'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('heatmap_cell_2026_11_27')));
      await tester.pumpAndSettle();

      expect(find.text('75% daily completion'), findsOneWidget);
      expect(find.text('3 of 4 habits completed'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('75% daily completion'), findsNothing);
    });

    testWidgets('supports fromCompletionRates factory and custom onDayTap', (tester) async {
      HeatmapDayEntry? tappedEntry;
      final nonMidnightDate = DateTime(2026, 11, 20, 18, 45);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HabitHeatmapWidget.fromCompletionRates(
              weeks: 4,
              endDate: anchorEnd,
              completionRates: {
                nonMidnightDate: 0.5,
              },
              onDayTap: (entry) => tappedEntry = entry,
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('heatmap_cell_2026_11_20')));
      await tester.pump();

      expect(tappedEntry, isNotNull);
      expect(tappedEntry!.date, equals(DateTime(2026, 11, 20)));
      expect(tappedEntry!.intensity, equals(0.5));
      expect(find.text('50% daily completion'), findsNothing);
    });
  });
}
