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
import 'package:wger/features/routines/widgets/logs/muscle_groups.dart';

import '../../../../../test_data/exercises.dart';
import '../../../../../test_data/routines.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  testWidgets('a secondary muscle counts half as much as a main one', (tester) async {
    // Arrange: one set of crunches, with one main and one secondary muscle
    final logs = [makeLog(exercise: testCrunches)];

    // Act: draw the card
    await pumpApp(tester, MuscleGroupsCard(logs));

    // Assert: 1 / 1.5 and 0.5 / 1.5
    final chart = tester.widget<PieChart>(find.byType(PieChart));
    final percentages = chart.data.sections.map((s) => s.value.round()).toList();
    expect(percentages, [67, 33]);
  });
}
