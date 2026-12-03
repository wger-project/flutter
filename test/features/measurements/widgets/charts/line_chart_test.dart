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
import 'package:wger/features/measurements/widgets/charts/line_chart.dart';

import '../../../../helpers/pump_app.dart';

Widget _wrap(Widget child) => testApp(
  Scaffold(
    body: SizedBox(width: 400, height: 300, child: child),
  ),
);
void main() {
  MeasurementChartEntry entry(num value, DateTime date) => MeasurementChartEntry(value, date);

  group('a series that does not move', () {
    testWidgets('gets a value axis with room in it', (tester) async {
      // Every reading the same weight. fl_chart derives its own bounds from
      // the spots, lands on a range of nothing, and then walks the axis in
      // steps smaller than the value's own precision: the walk never advances
      // and it builds labels until the heap gives out. Without the bounds set
      // here this test hangs rather than fails.
      final flat = [
        for (var day = 1; day <= 5; day++) entry(111.18, DateTime(2026, 1, day)),
      ];

      await tester.pumpWidget(
        _wrap(MeasurementChartWidgetFl.singleMeasurement(flat, 'kg')),
      );
      await tester.pumpAndSettle();

      final data = tester.widget<LineChart>(find.byType(LineChart)).data;
      expect(data.minY, lessThan(111.18));
      expect(data.maxY, greaterThan(111.18));
      expect(tester.takeException(), isNull);
    });
  });

  group('MeasurementChartWidgetFl series', () {
    /// The chart data fl_chart actually receives
    LineChartData chartData(WidgetTester tester) =>
        tester.widget<LineChart>(find.byType(LineChart)).data;

    final points = [
      entry(60, DateTime(2026, 1, 1)),
      entry(70, DateTime(2026, 1, 2)),
    ];

    testWidgets('singleMeasurement draws one line per given role', (tester) async {
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl.singleMeasurement(
            points,
            'kg',
            avgs: points,
            trend: points,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(chartData(tester).lineBarsData, hasLength(3));
      expect(chartData(tester).betweenBarsData, isEmpty);
    });

    testWidgets('omits the lines it was not given', (tester) async {
      await tester.pumpWidget(
        _wrap(MeasurementChartWidgetFl.singleMeasurement(points, 'kg')),
      );
      await tester.pumpAndSettle();

      expect(chartData(tester).lineBarsData, hasLength(1));
    });

    testWidgets('draws one line per component, in distinct colours', (tester) async {
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl([
            MeasurementChartSeries(points, MeasurementSeriesRole.component, label: 'Systolic'),
            MeasurementChartSeries(points, MeasurementSeriesRole.component, label: 'Diastolic'),
          ], 'mmHg'),
        ),
      );
      await tester.pumpAndSettle();

      final bars = chartData(tester).lineBarsData;
      expect(bars, hasLength(2));
      expect(bars.first.color, isNot(bars.last.color));
    });

    testWidgets('a range series adds a band between two invisible bounds', (tester) async {
      final ranged = [
        MeasurementChartEntry(60, DateTime(2026, 1, 1), min: 50, max: 80),
        MeasurementChartEntry(70, DateTime(2026, 1, 2), min: 55, max: 95),
      ];
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl([
            MeasurementChartSeries(ranged, MeasurementSeriesRole.raw),
          ], 'bpm'),
        ),
      );
      await tester.pumpAndSettle();

      final data = chartData(tester);
      // lower bound, upper bound, and the line itself
      expect(data.lineBarsData, hasLength(3));
      expect(data.betweenBarsData, hasLength(1));
      expect(data.betweenBarsData.single.fromIndex, 0);
      expect(data.betweenBarsData.single.toIndex, 1);
      // the bounds carry the range, not the value
      expect(data.lineBarsData[0].spots.map((s) => s.y), [50, 55]);
      expect(data.lineBarsData[1].spots.map((s) => s.y), [80, 95]);
      expect(data.lineBarsData[2].spots.map((s) => s.y), [60, 70]);
    });

    testWidgets('only the measured series gets a band, not its average', (tester) async {
      // Condensing attaches a range to every point, so a downsampled average
      // would otherwise be drawn with a band of its own. The band means "this
      // is the spread of the measurements", which a smoothed line has not.
      final ranged = [
        MeasurementChartEntry(60, DateTime(2026, 1, 1), min: 50, max: 80),
        MeasurementChartEntry(70, DateTime(2026, 1, 2), min: 55, max: 95),
      ];
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl([
            MeasurementChartSeries(ranged, MeasurementSeriesRole.raw),
            MeasurementChartSeries(ranged, MeasurementSeriesRole.average),
            MeasurementChartSeries(ranged, MeasurementSeriesRole.trend),
          ], 'bpm'),
        ),
      );
      await tester.pumpAndSettle();

      expect(chartData(tester).betweenBarsData, hasLength(1));
    });

    testWidgets('a point without a spread pinches the band to the line', (tester) async {
      // A day with a single measurement has no range of its own; the band
      // narrows to the line there instead of vanishing for the whole series
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl([
            MeasurementChartSeries([
              MeasurementChartEntry(60, DateTime(2026, 1, 1), min: 50, max: 80),
              entry(70, DateTime(2026, 1, 2)),
            ], MeasurementSeriesRole.raw),
          ], 'bpm'),
        ),
      );
      await tester.pumpAndSettle();

      final data = chartData(tester);
      expect(data.betweenBarsData, hasLength(1));
      expect(data.lineBarsData, hasLength(3));
      // The bounds fall back to the value where the point has no range
      expect(data.lineBarsData[0].spots.map((s) => s.y), [50, 70]);
      expect(data.lineBarsData[1].spots.map((s) => s.y), [80, 70]);
    });
  });

  group('MeasurementChartWidgetFl plan periods', () {
    LineChartData chartData(WidgetTester tester) =>
        tester.widget<LineChart>(find.byType(LineChart)).data;

    final points = [
      entry(60, DateTime(2026, 1, 1)),
      entry(70, DateTime(2026, 1, 10)),
    ];

    testWidgets('periods become vertical bands clamped to the data', (tester) async {
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl.singleMeasurement(
            points,
            'kg',
            planPeriods: [
              (
                range: DateTimeRange(start: DateTime(2025, 12, 20), end: DateTime(2026, 1, 5)),
                name: 'Cut',
              ),
              (
                range: DateTimeRange(start: DateTime(2026, 2, 1), end: DateTime(2026, 2, 10)),
                name: 'Bulk',
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final annotations = chartData(tester).rangeAnnotations.verticalRangeAnnotations;
      // the february plan does not overlap the data and draws nothing
      expect(annotations, hasLength(1));
      expect(annotations.single.x1, DateTime(2026, 1, 1).millisecondsSinceEpoch.toDouble());
      expect(annotations.single.x2, DateTime(2026, 1, 5).millisecondsSinceEpoch.toDouble());
    });

    testWidgets('no bands without periods', (tester) async {
      await tester.pumpWidget(_wrap(MeasurementChartWidgetFl.singleMeasurement(points, 'kg')));
      await tester.pumpAndSettle();

      expect(chartData(tester).rangeAnnotations.verticalRangeAnnotations, isEmpty);
    });

    testWidgets('tooltip names the plan once, below the last line', (tester) async {
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl.singleMeasurement(
            points,
            'kg',
            avgs: points,
            trend: points,
            planPeriods: [
              (
                range: DateTimeRange(start: DateTime(2025, 12, 20), end: DateTime(2026, 1, 5)),
                name: 'Prep Sommer 2026',
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final data = chartData(tester);
      // a touch on the first point, which every series has a spot for
      final touched = [
        for (final (i, bar) in data.lineBarsData.indexed) LineBarSpot(bar, i, bar.spots.first),
      ];
      final items = data.lineTouchData.touchTooltipData.getTooltipItems(touched).nonNulls.toList();

      expect(items, hasLength(3));
      final mentions = [
        for (final item in items) ...?item.children,
      ].whereType<TextSpan>().where((s) => s.text!.contains('Prep Sommer 2026'));
      expect(mentions, hasLength(1));
      expect(items.take(2).every((i) => i.children == null || i.children!.isEmpty), isTrue);
    });

    testWidgets('no plan name for a point outside every period', (tester) async {
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl.singleMeasurement(
            points,
            'kg',
            planPeriods: [
              (
                range: DateTimeRange(start: DateTime(2025, 12, 20), end: DateTime(2026, 1, 5)),
                name: 'Cut',
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final data = chartData(tester);
      // the second point (january 10th) lies after the period's end
      final touched = [
        LineBarSpot(data.lineBarsData.single, 0, data.lineBarsData.single.spots.last),
      ];
      final items = data.lineTouchData.touchTooltipData.getTooltipItems(touched).nonNulls.toList();

      expect(items.single.children, anyOf(isNull, isEmpty));
    });
  });

  group('MeasurementChartWidgetFl dot size', () {
    double dotRadius(WidgetTester tester) {
      final data = tester.widget<LineChart>(find.byType(LineChart)).data;
      final painter = data.lineBarsData.first.dotData.getDotPainter(
        FlSpot.zero,
        0,
        data.lineBarsData.first,
        0,
      );
      return (painter as FlDotCirclePainter).radius;
    }

    Future<double> radiusFor(WidgetTester tester, int count) async {
      await tester.pumpWidget(
        _wrap(
          MeasurementChartWidgetFl.singleMeasurement(
            List.generate(count, (i) => entry(60, DateTime(2026, 1, 1).add(Duration(days: i)))),
            'kg',
          ),
        ),
      );
      await tester.pumpAndSettle();
      return dotRadius(tester);
    }

    testWidgets('dots shrink as the points get denser', (tester) async {
      expect(await radiusFor(tester, 5), 4.0);
      expect(await radiusFor(tester, 300), lessThan(1.5));
      // but never vanish
      expect(await radiusFor(tester, 5000), greaterThanOrEqualTo(0.5));
    });
  });
}
