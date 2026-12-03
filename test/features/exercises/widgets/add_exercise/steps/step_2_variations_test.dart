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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/providers/add_exercise_notifier.dart';
import 'package:wger/features/exercises/providers/add_exercise_repository.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/exercises/widgets/add_exercise/steps/step_2_variations.dart';

import '../../../../../../test_data/exercises.dart';
import '../../../../../helpers/pump_app.dart';

class _StubExercises extends Exercises {
  _StubExercises(this._exercises);

  final List<Exercise> _exercises;

  @override
  Stream<ExerciseState> build() => Stream.value(ExerciseState(_exercises));
}

void main() {
  late ProviderContainer container;

  /// Bench press and crunches share the group 'push', the others have none.
  Future<void> pumpStep(WidgetTester tester) async {
    container = ProviderContainer.test(
      overrides: [
        exercisesProvider.overrideWith(
          () => _StubExercises([
            testBenchPress.copyWith(variationGroup: 'push'),
            testCrunches.copyWith(variationGroup: 'push'),
            testDeadLift,
            testCurls,
          ]),
        ),
        addExerciseRepositoryProvider.overrideWithValue(
          AddExerciseRepository(WgerBaseProvider(serverUrl: 'https://wger.example')),
        ),
      ],
    );
    await pumpApp(
      tester,
      Scaffold(body: Step2Variations(formkey: GlobalKey<FormState>())),
      container: container,
      locale: const Locale('en'),
      size: const Size(800, 1200),
    );
  }

  /// The switch on the row of the exercise called [name].
  Finder switchOf(String name) => find.descendant(
    of: find.ancestor(of: find.text(name), matching: find.byType(Row)).first,
    matching: find.byType(Switch),
  );

  bool isOn(WidgetTester tester, String name) => tester.widget<Switch>(switchOf(name)).value;

  testWidgets('a variation group is one row with one switch', (tester) async {
    await pumpStep(tester);

    // Group row plus one row per exercise without a group
    expect(find.byType(Switch), findsNWidgets(3));
    expect(switchOf(benchPressEn.name), findsOneWidget);
    Element rowOf(String name) => tester.element(
      find.ancestor(of: find.text(name), matching: find.byType(Row)).last,
    );
    expect(rowOf(benchPressEn.name), same(rowOf(crunchesEn.name)));
    expect(rowOf(benchPressEn.name), isNot(same(rowOf(curlsEn.name))));
  });

  testWidgets('switching on a group joins it', (tester) async {
    await pumpStep(tester);

    await tester.tap(switchOf(benchPressEn.name));
    await tester.pumpAndSettle();

    final state = container.read(addExerciseProvider);
    expect(state.variationGroup, 'push');
    expect(state.variationConnectToExercise, isNull);
    expect(isOn(tester, benchPressEn.name), isTrue);
  });

  testWidgets('switching the group off again leaves it', (tester) async {
    await pumpStep(tester);

    await tester.tap(switchOf(benchPressEn.name));
    await tester.pumpAndSettle();
    await tester.tap(switchOf(benchPressEn.name));
    await tester.pumpAndSettle();

    expect(container.read(addExerciseProvider).variationGroup, isNull);
    expect(isOn(tester, benchPressEn.name), isFalse);
  });

  testWidgets('an exercise without a group is connected to by its id', (tester) async {
    await pumpStep(tester);

    await tester.tap(switchOf(curlsEn.name));
    await tester.pumpAndSettle();

    final state = container.read(addExerciseProvider);
    expect(state.variationConnectToExercise, testCurls.id);
    expect(state.variationGroup, isNull);
    expect(isOn(tester, curlsEn.name), isTrue);
    expect(isOn(tester, deadLiftEn.name), isFalse);
  });

  testWidgets('only one switch is on at a time', (tester) async {
    await pumpStep(tester);

    await tester.tap(switchOf(benchPressEn.name));
    await tester.pumpAndSettle();
    await tester.tap(switchOf(deadLiftEn.name));
    await tester.pumpAndSettle();

    var state = container.read(addExerciseProvider);
    expect((state.variationGroup, state.variationConnectToExercise), (null, testDeadLift.id));
    expect(isOn(tester, benchPressEn.name), isFalse);

    await tester.tap(switchOf(benchPressEn.name));
    await tester.pumpAndSettle();

    state = container.read(addExerciseProvider);
    expect((state.variationGroup, state.variationConnectToExercise), ('push', null));
    expect(isOn(tester, deadLiftEn.name), isFalse);
  });
}
