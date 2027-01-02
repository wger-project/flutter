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
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/models/muscle.dart';
import 'package:wger/features/routines/widgets/logs/muscle_groups.dart';

import '../../../../../test_data/exercises.dart';
import '../../../../../test_data/routines.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  testWidgets('long muscle labels fit a narrow phone at large text size', (tester) async {
    const muscle = Muscle(
      id: 1,
      name: 'Deltoideus anterior',
      nameEn: 'Anterior deltoid',
      isFront: true,
    );
    final fixture = getTestExercises().first;
    final exercise = Exercise(
      id: fixture.id,
      uuid: fixture.uuid,
      category: fixture.category,
      muscles: const [muscle],
    );

    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: SingleChildScrollView(
              child: MuscleGroupsCard([makeLog(exercise: exercise)]),
            ),
          ),
        ),
      ),
      locale: const Locale('en'),
      size: const Size(390, 844),
    );

    final label = find.textContaining(muscle.name);
    expect(label, findsOneWidget);
    expect(tester.takeException(), isNull);
    final labelRect = tester.getRect(label);
    final cardRect = tester.getRect(find.byType(Card));
    expect(labelRect.left, greaterThanOrEqualTo(cardRect.left));
    expect(labelRect.right, lessThanOrEqualTo(cardRect.right));
  });
}
