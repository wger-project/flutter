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
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/widgets/progress_indicator.dart';
import 'package:wger/features/exercises/models/category.dart';
import 'package:wger/features/exercises/models/equipment.dart';
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/exercises/screens/exercises_screen.dart';
import 'package:wger/features/exercises/widgets/list_tile.dart';

import '../../../../test_data/exercises.dart';
import '../../../helpers/pump_app.dart';

class _StubExercises extends Exercises {
  _StubExercises(this._exercises);

  final List<Exercise> _exercises;

  @override
  Stream<ExerciseState> build() => Stream.value(ExerciseState(_exercises));
}

class _LoadingExercises extends Exercises {
  @override
  Stream<ExerciseState> build() => const Stream.empty();
}

void main() {
  Future<void> pumpScreen(WidgetTester tester, Exercises Function() exercises) async {
    await pumpApp(
      tester,
      const ExercisesScreen(),
      overrides: [
        networkStatusProvider.overrideWithValue(true),
        exercisesProvider.overrideWith(exercises),
        exerciseCategoriesProvider.overrideWith(
          (ref) => Stream<List<ExerciseCategory>>.value(testCategories),
        ),
        exerciseEquipmentProvider.overrideWith(
          (ref) => Stream<List<Equipment>>.value(testEquipment),
        ),
      ],
      locale: const Locale('en'),
      size: const Size(800, 1600),
      settle: false,
    );
  }

  testWidgets('lists the exercises', (tester) async {
    await pumpScreen(tester, () => _StubExercises([testBenchPress, testCurls]));
    await tester.pumpAndSettle();

    final listed = tester
        .widgetList<ExerciseListTile>(find.byType(ExerciseListTile))
        .map((t) => t.exercise);
    expect(listed, [testBenchPress, testCurls]);
  });

  testWidgets('shows a spinner while the exercises load', (tester) async {
    await pumpScreen(tester, _LoadingExercises.new);
    await tester.pump();

    expect(find.byType(BoxedProgressIndicator), findsOneWidget);
    expect(find.byType(ExerciseListTile), findsNothing);
  });
}
