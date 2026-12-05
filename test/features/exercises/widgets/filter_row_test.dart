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
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/features/exercises/models/category.dart';
import 'package:wger/features/exercises/models/equipment.dart';
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/providers/exercise_filters_notifier.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/exercises/screens/add_exercise_screen.dart';
import 'package:wger/features/exercises/widgets/filter_modal.dart';
import 'package:wger/features/exercises/widgets/filter_row.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../test_data/exercises.dart';
import '../../../helpers/pump_app.dart';

class _StubExercises extends Exercises {
  @override
  Stream<ExerciseState> build() => Stream.value(ExerciseState(getTestExercises()));
}

void main() {
  final i18n = AppLocalizationsEn();

  late ProviderContainer container;

  Future<void> pumpRow(
    WidgetTester tester, {
    bool isOnline = true,
    String searchTerm = '',
  }) async {
    // The square test font makes the menu entry wider than any real one
    tester.platformDispatcher.textScaleFactorTestValue = 0.7;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    container = ProviderContainer.test(
      overrides: [
        networkStatusProvider.overrideWithValue(isOnline),
        exercisesProvider.overrideWith(_StubExercises.new),
        exerciseCategoriesProvider.overrideWith(
          (ref) => Stream<List<ExerciseCategory>>.value(testCategories),
        ),
        exerciseEquipmentProvider.overrideWith(
          (ref) => Stream<List<Equipment>>.value(testEquipment),
        ),
      ],
    );
    // Wait for the data, the filters are only set up once it is there
    container.listen(exerciseListFiltersProvider, (_, _) {});
    // Flushes the streams of the stubbed data
    for (var i = 0; i < 10 && container.read(exerciseListFiltersProvider).isLoading; i++) {
      await tester.pump();
    }
    expect(container.read(exerciseListFiltersProvider).isLoading, isFalse);
    if (searchTerm.isNotEmpty) {
      final notifier = container.read(exerciseListFiltersProvider.notifier);
      notifier.setFilters(
        container.read(exerciseListFiltersProvider).filters.copyWith(searchTerm: searchTerm),
      );
    }

    await pumpApp(
      tester,
      const Scaffold(body: FilterRow()),
      container: container,
      routes: {AddExerciseScreen.routeName: (_) => const Text('add exercise screen')},
      locale: const Locale('en'),
      size: const Size(800, 1200),
    );
  }

  List<Exercise> shown() => container.read(exerciseListFiltersProvider).filteredExercises;

  testWidgets('typing a name filters the exercises', (tester) async {
    await pumpRow(tester);

    await tester.enterText(find.byType(TextFormField), 'curl');
    await tester.pump();

    expect(shown(), [testCurls]);
    expect(container.read(exerciseListFiltersProvider).filters.searchTerm, 'curl');
  });

  testWidgets('the field starts with the current search term', (tester) async {
    await pumpRow(tester, searchTerm: 'squat');

    expect(find.widgetWithText(TextFormField, 'squat'), findsOneWidget);
    expect(shown(), [testSquats]);
  });

  testWidgets('the filter button opens the filters', (tester) async {
    await pumpRow(tester);

    await tester.tap(find.byIcon(Icons.filter_alt));
    await tester.pumpAndSettle();

    expect(find.byType(ExerciseFilterModalBody), findsOneWidget);
  });

  testWidgets('the menu leads to contributing an exercise', (tester) async {
    await pumpRow(tester);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text(i18n.contributeExercise));
    await tester.pumpAndSettle();

    expect(find.text('add exercise screen'), findsOneWidget);
  });

  testWidgets('offline, contributing is disabled', (tester) async {
    await pumpRow(tester, isOnline: false);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    await tester.tap(find.text(i18n.contributeExercise));
    await tester.pumpAndSettle();

    expect(find.text('add exercise screen'), findsNothing);
  });
}
