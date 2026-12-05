/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 wger Team
 *
 * wger Workout Manager is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/features/measurements/charts/series.dart';
import 'package:wger/features/measurements/widgets/charts/bar_chart.dart';

import '../../../../helpers/pump_app.dart';

Widget _wrap(Widget child) => testApp(
  Scaffold(
    body: SizedBox(width: 400, height: 300, child: child),
  ),
);
void main() {
  MeasurementChartEntry entry(num value, DateTime date) => MeasurementChartEntry(value, date);

  group('MeasurementBarChartWidgetFl', () {
    testWidgets('renders without error for empty entries', (tester) async {
      await tester.pumpWidget(
        _wrap(const MeasurementBarChartWidgetFl([], 'steps')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MeasurementBarChartWidgetFl), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('BarChart is present for non-empty entries', (tester) async {
      final entries = [
        entry(1000, DateTime(2026, 1, 1)),
        entry(2000, DateTime(2026, 1, 2)),
        entry(1500, DateTime(2026, 1, 3)),
      ];
      await tester.pumpWidget(_wrap(MeasurementBarChartWidgetFl(entries, 'steps')));
      await tester.pumpAndSettle();

      expect(find.byType(BarChart), findsOneWidget);
    });

    testWidgets('the tooltip stays inside the chart', (tester) async {
      // Without this the reading at either end shows a tooltip that is cut
      // off by the chart edge, or lies outside it altogether
      await tester.pumpWidget(
        _wrap(MeasurementBarChartWidgetFl([entry(1000, DateTime(2026, 1, 1))], 'steps')),
      );
      await tester.pumpAndSettle();

      final tooltip = tester
          .widget<BarChart>(find.byType(BarChart))
          .data
          .barTouchData
          .touchTooltipData;
      expect(tooltip.fitInsideHorizontally, isTrue);
      expect(tooltip.fitInsideVertically, isTrue);
    });

    testWidgets('only labels a few dates on the x axis', (tester) async {
      final entries = List.generate(
        40,
        (i) => entry(1000 + i, DateTime(2026, 1, 1).add(Duration(days: i))),
      );
      await tester.pumpWidget(_wrap(MeasurementBarChartWidgetFl(entries, 'steps')));
      await tester.pumpAndSettle();

      final dateLabels = find.byWidgetPredicate(
        (w) => w is Text && RegExp(r'^\d+/\d+$').hasMatch(w.data ?? ''),
      );
      expect(dateLabels, findsNWidgets(4));
      // the labels are spread out and kept away from the axis edges
      expect(find.text('1/6'), findsOneWidget);
      expect(find.text('2/5'), findsOneWidget);
      expect(find.text('1/1'), findsNothing);
    });

    testWidgets('writes the day first on the x axis of a device set to English (Australia)', (
      tester,
    ) async {
      tester.platformDispatcher.localeTestValue = const Locale('en', 'AU');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);

      final entries = List.generate(
        40,
        (i) => entry(1000 + i, DateTime(2026, 1, 1).add(Duration(days: i))),
      );
      await tester.pumpWidget(_wrap(MeasurementBarChartWidgetFl(entries, 'steps')));
      await tester.pumpAndSettle();

      // 6 January and 5 February, which the US test above reads as 1/6 and 2/5
      expect(find.text('6/1'), findsOneWidget);
      expect(find.text('5/2'), findsOneWidget);
      expect(find.text('1/6'), findsNothing);
    });
  });

  group('MeasurementBarChartWidgetFl ranges', () {
    BarChartData chartData(WidgetTester tester) =>
        tester.widget<BarChart>(find.byType(BarChart)).data;

    testWidgets('a range entry becomes a bar spanning its bounds', (tester) async {
      await tester.pumpWidget(
        _wrap(
          MeasurementBarChartWidgetFl([
            MeasurementChartEntry(100, DateTime(2026, 1, 1), min: 80, max: 120),
          ], 'mmHg'),
        ),
      );
      await tester.pumpAndSettle();

      final rod = chartData(tester).barGroups.single.barRods.single;
      expect(rod.fromY, 80);
      expect(rod.toY, 120);
    });

    testWidgets('a plain entry still grows from zero', (tester) async {
      await tester.pumpWidget(
        _wrap(MeasurementBarChartWidgetFl([entry(1500, DateTime(2026, 1, 1))], 'steps')),
      );
      await tester.pumpAndSettle();

      final rod = chartData(tester).barGroups.single.barRods.single;
      expect(rod.fromY, 0);
      expect(rod.toY, 1500);
    });

    testWidgets('bars get thinner the more of them share the width', (tester) async {
      Future<double> barWidthFor(int count) async {
        await tester.pumpWidget(
          _wrap(
            MeasurementBarChartWidgetFl(
              List.generate(count, (i) => entry(100, DateTime(2026, 1, 1).add(Duration(days: i)))),
              'steps',
            ),
          ),
        );
        await tester.pumpAndSettle();
        return chartData(tester).barGroups.first.barRods.single.width;
      }

      // a handful of bars stay comfortably wide, a season of readings must not
      // overflow into a solid block
      expect(await barWidthFor(5), 12.0);
      expect(await barWidthFor(120), lessThan(4));
      expect(await barWidthFor(120), greaterThanOrEqualTo(1));
    });
  });

  group('MeasurementBarChartWidgetFl changes', () {
    BarChartData chartData(WidgetTester tester) =>
        tester.widget<BarChart>(find.byType(BarChart)).data;

    Future<BarChartData> pumpSigned(
      WidgetTester tester,
      List<MeasurementChartEntry> entries,
    ) async {
      await tester.pumpWidget(_wrap(MeasurementBarChartWidgetFl(entries, 'kg', signed: true)));
      await tester.pumpAndSettle();
      return chartData(tester);
    }

    testWidgets('a decrease hangs below the zero line, an increase above it', (tester) async {
      final data = await pumpSigned(tester, [
        entry(-1.5, DateTime(2026, 1, 5)),
        entry(0.5, DateTime(2026, 1, 12)),
      ]);

      expect(data.barGroups.map((g) => g.barRods.single.fromY), [0, 0]);
      expect(data.barGroups.map((g) => g.barRods.single.toY), [-1.5, 0.5]);
      // the rounded end is the one away from the baseline
      expect(data.barGroups.first.barRods.single.borderRadius?.bottomLeft, isNot(Radius.zero));
      expect(data.barGroups.last.barRods.single.borderRadius?.topLeft, isNot(Radius.zero));
    });

    testWidgets('the two directions are told apart by colour', (tester) async {
      final data = await pumpSigned(tester, [
        entry(-1.5, DateTime(2026, 1, 5)),
        entry(0.5, DateTime(2026, 1, 12)),
      ]);

      final colors = data.barGroups.map((g) => g.barRods.single.color).toList();
      expect(colors.first, isNot(colors.last));
    });

    testWidgets('the zero line is drawn, so a chart of only decreases reads right', (
      tester,
    ) async {
      final data = await pumpSigned(tester, [entry(-1.5, DateTime(2026, 1, 5))]);

      expect(data.extraLinesData.horizontalLines.single.y, 0);
    });

    testWidgets('an amount chart has no zero line', (tester) async {
      await tester.pumpWidget(
        _wrap(MeasurementBarChartWidgetFl([entry(1500, DateTime(2026, 1, 5))], 'steps')),
      );
      await tester.pumpAndSettle();

      expect(chartData(tester).extraLinesData.horizontalLines, isEmpty);
    });

    testWidgets('the tooltip quotes a change with its sign', (tester) async {
      await pumpSigned(tester, [entry(0.5, DateTime(2026, 1, 12))]);

      final data = chartData(tester);
      final rod = data.barGroups.single.barRods.single;
      final item = data.barTouchData.touchTooltipData.getTooltipItem(
        data.barGroups.single,
        0,
        rod,
        0,
      );

      expect(item!.text, contains('+0.5'));
    });
  });

  group('a series that does not move', () {
    testWidgets('a bar chart of one repeated value renders', (tester) async {
      final flat = [
        for (var day = 1; day <= 5; day++) entry(8000, DateTime(2026, 1, day)),
      ];

      await tester.pumpWidget(_wrap(MeasurementBarChartWidgetFl(flat, 'steps')));
      await tester.pumpAndSettle();

      expect(find.byType(BarChart), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
