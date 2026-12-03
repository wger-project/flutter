/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c)  2026 wger Team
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

import 'package:flutter_test/flutter_test.dart';
import 'package:wger/features/measurements/models/measurement_category.dart';

void main() {
  group('isOfficialBodyWeight', () {
    test('is true only for the official body weight category', () {
      final official = MeasurementCategory(
        metricType: MetricType.bodyWeight,
        isOfficial: true,
      );
      expect(official.isOfficialBodyWeight, isTrue);

      // A user-created category with the same metric type is not official
      expect(MeasurementCategory(metricType: MetricType.bodyWeight).isOfficialBodyWeight, isFalse);
      // Other official metric types are not body weight
      expect(
        MeasurementCategory(metricType: MetricType.height, isOfficial: true).isOfficialBodyWeight,
        isFalse,
      );
    });
  });

  group('deterministicCategoryId', () {
    test('derives the same id as the server', () {
      // Computed the server's way, independently of this code:
      // uuid.uuid5(CATEGORY_NAMESPACE, f'{user_id}:{metric_type}') in
      // wger/measurements/models/category.py. A different namespace or input
      // format here would create a second category the server rejects
      expect(
        deterministicCategoryId('1', MetricType.steps),
        'b5b1d243-f6e2-5132-bca7-2e1ec38d5d8d',
      );
      expect(
        deterministicCategoryId('42', MetricType.heartRate),
        'ae52cb71-ec99-5508-abc8-0f3fca632fda',
      );
    });
  });

  group('ChartType', () {
    test('fromWire maps null, the server default, to no override', () {
      expect(ChartType.fromWire(null), ChartType.auto);
    });

    test('fromWire defaults to auto for a type this release does not know', () {
      expect(ChartType.fromWire('sunburst'), ChartType.auto);
    });

    test('wireValue round-trips through fromWire for every case', () {
      for (final type in ChartType.values) {
        expect(ChartType.fromWire(type.wireValue), type);
      }
    });

    test('the offered types follow the metric type', () {
      expect(MetricType.steps.availableChartTypes, [
        ChartType.bar,
        ChartType.heatmap,
        ChartType.delta,
        ChartType.distribution,
      ]);
      expect(MetricType.custom.availableChartTypes, [
        ChartType.line,
        ChartType.heatmap,
        ChartType.delta,
        ChartType.distribution,
      ]);

      // a group is drawn by what its components are to each other
      expect(MetricType.bloodPressure.availableChartTypes, isEmpty);
    });

    test('a type that does not fit falls back to the derived chart', () {
      expect(MetricType.custom.resolveChartType(ChartType.bar), ChartType.line);
      expect(MetricType.steps.resolveChartType(ChartType.line), ChartType.bar);
      expect(MetricType.custom.resolveChartType(ChartType.auto), ChartType.line);
    });

    test('a type that fits is kept', () {
      expect(MetricType.custom.resolveChartType(ChartType.heatmap), ChartType.heatmap);
      expect(MetricType.steps.resolveChartType(ChartType.bar), ChartType.bar);
      expect(MetricType.bodyWeight.resolveChartType(ChartType.delta), ChartType.delta);
      expect(
        MetricType.restingHeartRate.resolveChartType(ChartType.distribution),
        ChartType.distribution,
      );
    });
  });

  group('chartConfig', () {
    MeasurementCategory withConfig(Map<String, dynamic> config) =>
        MeasurementCategory(chartConfig: config);

    test('an unconfigured category gets the defaults', () {
      // A row synced before the column existed reads null, one the user never
      // configured an empty object; both mean the same thing
      expect(MeasurementCategory().chartSettings.trend, TrendCharacter.balanced);
      expect(MeasurementCategory().chartSettings.averageWindow, 7);
      expect(withConfig({}).chartSettings.trend, TrendCharacter.balanced);
      expect(withConfig({}).chartSettings.averageWindow, 7);
    });

    test('reads what was configured', () {
      expect(withConfig({'trend': 'sluggish'}).chartSettings.trend, TrendCharacter.sluggish);
      expect(withConfig({'average_window': 30}).chartSettings.averageWindow, 30);
    });

    test('a value this release does not know falls back to the default', () {
      expect(withConfig({'trend': 'glacial'}).chartSettings.trend, TrendCharacter.balanced);
      expect(withConfig({'average_window': 21}).chartSettings.averageWindow, 7);
      expect(withConfig({'average_window': 'a fortnight'}).chartSettings.averageWindow, 7);
    });

    test('a line the user turned off has no period and no window', () {
      expect(withConfig({'trend': 'none'}).chartSettings.trend.emaPeriod, isNull);
      expect(withConfig({'average_window': 'none'}).chartSettings.averageWindow, isNull);
    });

    test('turning one line off leaves the other alone', () {
      final settings = withConfig({'trend': 'none', 'average_window': 14}).chartSettings;

      expect(settings.trend, TrendCharacter.none);
      expect(settings.averageWindow, 14);
    });

    test('a setting is changed without dropping the keys of another client', () {
      final category = withConfig({'goal_line': 75}).withChartSetting('trend', 'reactive');

      expect(category.chartConfig, {'goal_line': 75, 'trend': 'reactive'});
    });

    test('the trend character maps to the EMA period the chart uses', () {
      expect(TrendCharacter.reactive.emaPeriod, lessThan(TrendCharacter.balanced.emaPeriod!));
      expect(TrendCharacter.sluggish.emaPeriod, greaterThan(TrendCharacter.balanced.emaPeriod!));
    });
  });

  group('binWidth', () {
    test('body weight follows the unit, like its limits do', () {
      expect(MetricType.bodyWeight.binWidth('kg'), 0.5);
      expect(MetricType.bodyWeight.binWidth('lb'), 1);
    });

    test('the typed metrics carry a fixed width', () {
      expect(MetricType.restingHeartRate.binWidth(), 1);
      expect(MetricType.steps.binWidth(), 1000);
      expect(MetricType.sleepTotal.binWidth(), 30);
    });

    test('free-form categories and groups have none, theirs follows the data', () {
      expect(MetricType.custom.binWidth(), isNull);
      expect(MetricType.bloodPressure.binWidth(), isNull);
    });
  });

  group('limits', () {
    test('body weight is bounded in the unit it was entered in', () {
      expect(MetricType.bodyWeight.limits('kg').max, 350);
      expect(MetricType.bodyWeight.limits('lb').max, 770);
    });

    test('a typed metric carries the bounds of its own scale', () {
      expect(MetricType.bloodOxygen.limits().min, 50);
      expect(MetricType.bloodOxygen.limits().max, 100);
    });

    test('a free-form category is bounded by what the column holds', () {
      expect(MetricType.custom.limits().max, measurementSchemaMaxValue);
    });
  });

  group('displayDecimals', () {
    test('follows the resolution the metric is measured at', () {
      expect(MetricType.restingHeartRate.displayDecimals, 0);
      expect(MetricType.bloodPressureSystolic.displayDecimals, 0);
      expect(MetricType.energy.displayDecimals, 0);
      expect(MetricType.bodyWeight.displayDecimals, 1);
      expect(MetricType.bodyFat.displayDecimals, 1);
      expect(MetricType.custom.displayDecimals, 1);
      expect(MetricType.distance.displayDecimals, 2);
    });
  });

  group('MetricType', () {
    test('fromWire maps a known wire value to its enum case', () {
      expect(MetricType.fromWire('body_fat'), MetricType.bodyFat);
      expect(MetricType.fromWire('blood_pressure'), MetricType.bloodPressure);
      expect(MetricType.fromWire('custom'), MetricType.custom);
    });

    test('fromWire defaults to custom for an unknown value', () {
      expect(MetricType.fromWire('something_new'), MetricType.custom);
      expect(MetricType.fromWire(''), MetricType.custom);
    });

    test('wireValue round-trips through fromWire for every case', () {
      for (final type in MetricType.values) {
        expect(MetricType.fromWire(type.wireValue), type);
      }
    });

    test('isSummedPerDay is true only for cumulative daily metrics', () {
      expect(MetricType.steps.isSummedPerDay, isTrue);
      expect(MetricType.distance.isSummedPerDay, isTrue);
      expect(MetricType.energy.isSummedPerDay, isTrue);
      expect(MetricType.sleep.isSummedPerDay, isTrue);

      expect(MetricType.custom.isSummedPerDay, isFalse);
      expect(MetricType.bodyWeight.isSummedPerDay, isFalse);
      expect(MetricType.heartRate.isSummedPerDay, isFalse);
    });

    test('limits are per unit for body weight only', () {
      expect(MetricType.bodyWeight.limits('kg').max, 350);
      expect(MetricType.bodyWeight.limits('lb').max, 770);

      // every other type has one unit, so the argument changes nothing
      expect(MetricType.heartRate.limits('bpm').max, MetricType.heartRate.limits().max);
    });

    test('limits of the components differ from each other', () {
      expect(MetricType.bloodPressureSystolic.limits().max, 250);
      expect(MetricType.bloodPressureDiastolic.limits().max, 150);
    });

    test('limits of an untyped category are the column itself', () {
      expect(MetricType.custom.limits().min, 0);
      expect(MetricType.custom.limits().max, measurementSchemaMaxValue);
    });

    test('contains is inclusive', () {
      final limits = MetricType.steps.limits();

      expect(limits.contains(0), isTrue);
      expect(limits.contains(100000), isTrue);
      expect(limits.contains(100001), isFalse);
    });

    test('correlatesWithNutrition is true for body composition and custom', () {
      expect(MetricType.bodyWeight.correlatesWithNutrition, isTrue);
      expect(MetricType.bodyFat.correlatesWithNutrition, isTrue);
      expect(MetricType.custom.correlatesWithNutrition, isTrue);

      // the typed health metrics don't get nutrition plan context
      expect(MetricType.heartRate.correlatesWithNutrition, isFalse);
      expect(MetricType.bloodPressure.correlatesWithNutrition, isFalse);
      expect(MetricType.steps.correlatesWithNutrition, isFalse);
      expect(MetricType.sleep.correlatesWithNutrition, isFalse);
    });
  });

  group('isPickable', () {
    test('body weight belongs to the server and is not picked', () {
      expect(MetricType.bodyWeight.isPickable, isFalse);
    });

    test('a component comes with its group, the group is picked', () {
      expect(MetricType.bloodPressureSystolic.isPickable, isFalse);
      expect(MetricType.bloodPressureDiastolic.isPickable, isFalse);
      expect(MetricType.sleepTotal.isPickable, isFalse);
      expect(MetricType.bloodPressure.isPickable, isTrue);
      expect(MetricType.sleep.isPickable, isTrue);
    });

    test('a custom category is described, not picked', () {
      expect(MetricType.custom.isPickable, isFalse);
    });

    test('a plain metric is picked', () {
      expect(MetricType.bodyFat.isPickable, isTrue);
      expect(MetricType.steps.isPickable, isTrue);
    });
  });
}
