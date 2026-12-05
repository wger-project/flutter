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
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/exercises/screens/exercise_screen.dart';
import 'package:wger/features/exercises/widgets/exercises.dart';

import '../../../../test_data/exercises.dart';
import '../../../helpers/pump_app.dart';

class _StubExercises extends Exercises {
  _StubExercises(this._exercises);

  final List<Exercise> _exercises;

  @override
  Stream<ExerciseState> build() => Stream.value(ExerciseState(_exercises));
}

void main() {
  testWidgets('shows the exercise it was opened with', (tester) async {
    await pumpRoute(
      tester,
      (_) => const ExerciseDetailScreen(),
      arguments: testCrunches,
      overrides: [exercisesProvider.overrideWith(() => _StubExercises(getTestExercises()))],
      locale: const Locale('de'),
      size: const Size(800, 1600),
    );

    expect(find.widgetWithText(AppBar, crunchesDe.name), findsOneWidget);
    expect(find.byType(ExerciseDetail), findsOneWidget);
  });
}
