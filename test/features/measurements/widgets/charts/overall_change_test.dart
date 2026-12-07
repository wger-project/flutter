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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/features/measurements/charts/series.dart';
import 'package:wger/features/measurements/widgets/charts/overall_change.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  Future<void> pumpChange(WidgetTester tester, num first, num last, {Locale? locale}) async {
    await pumpApp(
      tester,
      Scaffold(
        body: MeasurementOverallChangeWidget(
          MeasurementChartEntry(first, DateTime(2026, 3, 1)),
          MeasurementChartEntry(last, DateTime(2026, 3, 10)),
          'kg',
        ),
      ),
      locale: locale ?? const Locale('en'),
    );
  }

  testWidgets('a gain is shown with a plus', (tester) async {
    await pumpChange(tester, 80, 82.5);
    expect(find.text('Overall change +2.5 kg'), findsOneWidget);
  });

  testWidgets('a loss is shown with a minus', (tester) async {
    await pumpChange(tester, 82.5, 80);
    expect(find.text('Overall change -2.5 kg'), findsOneWidget);
  });

  testWidgets('no change has no sign', (tester) async {
    await pumpChange(tester, 80, 80);
    expect(find.text('Overall change 0 kg'), findsOneWidget);
  });

  testWidgets('the number follows the locale', (tester) async {
    await pumpChange(tester, 80, 82.5, locale: const Locale('de'));
    expect(find.textContaining('+2,5 kg'), findsOneWidget);
  });
}
