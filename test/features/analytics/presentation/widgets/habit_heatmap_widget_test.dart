import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/app/theme.dart';
import 'package:habit_tracker/features/analytics/presentation/widgets/habit_heatmap_widget.dart';

void main() {
  group('HabitHeatmapWidget', () {
    final anchorEnd = DateTime(2026, 8, 14); // Friday

    test('intensityLevelFor maps counts across 5 discrete tiers', () {
      expect(HabitHeatmapWidget.intensityLevelFor(0, 4), 0);
      expect(HabitHeatmapWidget.intensityLevelFor(-1, 4), 0);
      expect(HabitHeatmapWidget.intensityLevelFor(1, 0), 0);
      expect(HabitHeatmapWidget.intensityLevelFor(1, 4), 1);
      expect(HabitHeatmapWidget.intensityLevelFor(2, 4), 2);
      expect(HabitHeatmapWidget.intensityLevelFor(3, 4), 3);
      expect(HabitHeatmapWidget.intensityLevelFor(4, 4), 4);
      expect(HabitHeatmapWidget.intensityLevelFor(10, 4), 4);
    });

    test('colorForLevel derives shades from baseColor and emptyColor', () {
      const base = Color(0xFF635BFF);
      const empty = Color(0xFFE5E7F3);

      expect(
        HabitHeatmapWidget.colorForLevel(0, baseColor: base, emptyColor: empty),
        empty,
      );
      expect(
        HabitHeatmapWidget.colorForLevel(4, baseColor: base, emptyColor: empty),
        base,
      );
      expect(
        HabitHeatmapWidget.colorForLevel(1, baseColor: base, emptyColor: empty)
            .a,
        lessThan(
          HabitHeatmapWidget.colorForLevel(3, baseColor: base, emptyColor: empty)
              .a,
        ),
      );
    });

    testWidgets('renders title, total count, weekday labels, and legend',
        (tester) async {
      final contributions = <DateTime, int>{
        DateTime(2026, 8, 12, 9, 30): 2,
        DateTime(2026, 8, 12, 18, 0): 1,
        DateTime(2026, 8, 14): 4,
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: HabitHeatmapWidget(
                title: 'Consistency Grid',
                endDate: anchorEnd,
                weeksToShow: 8,
                contributions: contributions,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Consistency Grid'), findsOneWidget);
      expect(find.text('7 total'), findsOneWidget);
      expect(find.text('Mon'), findsOneWidget);
      expect(find.text('Wed'), findsOneWidget);
      expect(find.text('Fri'), findsOneWidget);
      expect(find.text('Less'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);

      final cellFinder = find.byKey(const ValueKey('heatmap_cell_2026_8_12'));
      expect(cellFinder, findsOneWidget);
      final tooltip = tester.widget<Tooltip>(
        find.ancestor(of: cellFinder, matching: find.byType(Tooltip)),
      );
      expect(tooltip.message, contains('3 completions'));
    });

    testWidgets(
        'tapping a cell invokes onDaySelected and opens inspect bottom sheet',
        (tester) async {
      DateTime? selectedDate;
      int? selectedCount;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: HabitHeatmapWidget(
              endDate: anchorEnd,
              weeksToShow: 4,
              maxCount: 4,
              contributions: {
                DateTime(2026, 8, 13): 3,
              },
              onDaySelected: (date, count) {
                selectedDate = date;
                selectedCount = count;
              },
            ),
          ),
        ),
      );

      final targetCell = find.byKey(const ValueKey('heatmap_cell_2026_8_13'));
      await tester.ensureVisible(targetCell);
      await tester.tap(targetCell);
      await tester.pumpAndSettle();

      expect(selectedDate, DateTime(2026, 8, 13));
      expect(selectedCount, 3);
      expect(find.text('3 completions recorded'), findsOneWidget);
      expect(find.text('High activity'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(find.text('3 completions recorded'), findsNothing);
    });

    testWidgets('colors active cells using theme primary token',
        (tester) async {
      const customPrimary = Color(0xFF128877);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: customPrimary)
                .copyWith(primary: customPrimary),
          ),
          home: Scaffold(
            body: HabitHeatmapWidget(
              endDate: anchorEnd,
              weeksToShow: 2,
              maxCount: 4,
              showInspectModalOnTap: false,
              contributions: {
                DateTime(2026, 8, 14): 4,
              },
            ),
          ),
        ),
      );

      final cellFinder = find.byKey(const ValueKey('heatmap_cell_2026_8_14'));
      final container = tester.widget<Container>(
        find.descendant(of: cellFinder, matching: find.byType(Container)),
      );
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, customPrimary);
    });
  });
}
