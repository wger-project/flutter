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
import 'package:wger/features/exercises/models/category.dart';
import 'package:wger/features/exercises/models/equipment.dart';
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/providers/exercise_filters_notifier.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/exercises/widgets/filter_modal.dart';

import '../../../../test_data/exercises.dart';
import '../../../helpers/pump_app.dart';

class _StubExercises extends Exercises {
  @override
  Stream<ExerciseState> build() => Stream.value(ExerciseState(getTestExercises()));
}

void main() {
  late ProviderContainer container;

  Future<void> pumpModal(WidgetTester tester) async {
    container = ProviderContainer.test(
      overrides: [
        exercisesProvider.overrideWith(_StubExercises.new),
        exerciseCategoriesProvider.overrideWith(
          (ref) => Stream<List<ExerciseCategory>>.value(testCategories),
        ),
        exerciseEquipmentProvider.overrideWith(
          (ref) => Stream<List<Equipment>>.value(testEquipment),
        ),
      ],
    );
    container.listen(exerciseListFiltersProvider, (_, _) {});
    // Flushes the streams of the stubbed data
    for (var i = 0; i < 10 && container.read(exerciseListFiltersProvider).isLoading; i++) {
      await tester.pump();
    }
    expect(container.read(exerciseListFiltersProvider).isLoading, isFalse);

    await pumpApp(
      tester,
      const Scaffold(body: ExerciseFilterModalBody()),
      container: container,
      locale: const Locale('en'),
      size: const Size(800, 1600),
    );
  }

  List<Exercise> shown() => container.read(exerciseListFiltersProvider).filteredExercises;

  /// Panels open through their expand button only, the header isn't tappable
  Future<void> expand(WidgetTester tester, String title) async {
    final panel = ['Category', 'Equipment'].indexOf(title);
    await tester.tap(find.byType(ExpandIcon).at(panel));
    await tester.pumpAndSettle();
  }

  Future<void> toggle(WidgetTester tester, String item) async {
    await tester.tap(find.widgetWithText(SwitchListTile, item));
    await tester.pumpAndSettle();
  }

  testWidgets('the panels start collapsed and open on tap', (tester) async {
    await pumpModal(tester);
    // The bodies of collapsed panels are built, just not shown
    expect(find.byType(SwitchListTile).hitTestable(), findsNothing);

    await expand(tester, 'Category');

    expect(find.byType(SwitchListTile).hitTestable(), findsNWidgets(testCategories.length));
  });

  testWidgets('a category narrows the list down to it', (tester) async {
    await pumpModal(tester);
    await expand(tester, 'Category');

    await toggle(tester, testCategoryAbs.name);

    expect(shown(), [testDeadLift, testCurls, testSquats]);
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, testCategoryAbs.name))
          .value,
      isTrue,
    );
  });

  testWidgets('switching the category off again shows everything', (tester) async {
    await pumpModal(tester);
    await expand(tester, 'Category');
    await toggle(tester, testCategoryAbs.name);

    await toggle(tester, testCategoryAbs.name);

    expect(shown(), getTestExercises());
  });

  testWidgets('equipment narrows the list down to exercises using it', (tester) async {
    await pumpModal(tester);
    await expand(tester, 'Equipment');

    await toggle(tester, testEquipmentBench.name);

    expect(shown(), [testBenchPress]);
  });
}
