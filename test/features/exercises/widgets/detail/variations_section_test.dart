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
import 'package:wger/features/exercises/widgets/detail/variations_section.dart';
import 'package:wger/features/exercises/widgets/list_tile.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../../test_data/exercises.dart';
import '../../../../helpers/pump_app.dart';

class _StubExercises extends Exercises {
  _StubExercises(this._exercises);

  final List<Exercise> _exercises;

  @override
  Stream<ExerciseState> build() => Stream.value(ExerciseState(_exercises));
}

void main() {
  final i18n = AppLocalizationsEn();
  final benchPress = testBenchPress.copyWith(variationGroup: 'push');
  final crunches = testCrunches.copyWith(variationGroup: 'push');
  final deadLift = testDeadLift.copyWith(variationGroup: 'pull');

  Future<void> pumpSection(WidgetTester tester, Exercise exercise) async {
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(child: VariationsSection(exercise: exercise)),
      ),
      overrides: [
        exercisesProvider.overrideWith(
          () => _StubExercises([benchPress, crunches, deadLift, testCurls]),
        ),
      ],
      locale: const Locale('en'),
      size: const Size(800, 600),
    );
  }

  List<Exercise> listed(WidgetTester tester) => tester
      .widgetList<ExerciseListTile>(find.byType(ExerciseListTile))
      .map((t) => t.exercise)
      .toList();

  testWidgets('lists the other exercises of the group', (tester) async {
    await pumpSection(tester, benchPress);

    expect(find.text(i18n.variations), findsOneWidget);
    expect(listed(tester), [crunches]);
  });

  testWidgets('says so when the exercise is alone in its group', (tester) async {
    await pumpSection(tester, deadLift);

    expect(find.text('-/-'), findsOneWidget);
    expect(listed(tester), isEmpty);
  });

  testWidgets('shows nothing without a group', (tester) async {
    await pumpSection(tester, testCurls);

    expect(find.text(i18n.variations), findsNothing);
  });
}
