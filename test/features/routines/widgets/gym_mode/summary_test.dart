/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 - 2026 wger Team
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
import 'package:wger/core/consts.dart';
import 'package:wger/features/routines/models/session.dart';
import 'package:wger/features/routines/widgets/gym_mode/summary.dart';

import '../../../../../test_data/exercises.dart';
import '../../../../../test_data/routines.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  Future<void> pumpStats(WidgetTester tester, WorkoutSession? session) => pumpApp(
    tester,
    Scaffold(body: WorkoutSessionStats(session, const [])),
    locale: const Locale('en'),
    size: const Size(800, 1600),
  );

  WorkoutSession session({required int weightUnitId, DateTime? end}) => WorkoutSession(
    id: '1',
    routineId: 1,
    datetimeStart: DateTime(2026, 3, 7, 10),
    datetimeEnd: end,
    logs: [
      makeLog(
        exercise: testBenchPress,
        sessionId: '1',
        weight: 100,
        weightUnitId: weightUnitId,
        repetitions: 5,
      ),
    ],
  );

  testWidgets('the volume is shown in pounds when the session was lifted in pounds', (
    tester,
  ) async {
    await pumpStats(tester, session(weightUnitId: WEIGHT_UNIT_LB, end: DateTime(2026, 3, 7, 11)));

    expect(find.text('500 lb'), findsOneWidget);
    expect(find.text('1h 0m'), findsOneWidget);
  });

  testWidgets('an open session has no duration yet', (tester) async {
    await pumpStats(tester, session(weightUnitId: WEIGHT_UNIT_KG));

    expect(find.text('500 kg'), findsOneWidget);
    expect(find.text('-/-'), findsOneWidget);
  });

  testWidgets('without a session there is nothing to sum up', (tester) async {
    await pumpStats(tester, null);

    expect(find.text('Nothing logged yet.'), findsOneWidget);
    expect(find.text('Duration'), findsNothing);
  });
}
