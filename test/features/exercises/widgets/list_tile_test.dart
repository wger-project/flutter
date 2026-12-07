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
import 'package:wger/features/exercises/screens/exercise_screen.dart';
import 'package:wger/features/exercises/widgets/list_tile.dart';

import '../../../../test_data/exercises.dart';
import '../../../helpers/pump_app.dart';

void main() {
  testWidgets('shows the name, the category and the equipment, and opens the exercise', (
    tester,
  ) async {
    Object? openedWith;
    await pumpApp(
      tester,
      Scaffold(body: ExerciseListTile(exercise: testBenchPress)),
      routes: {
        ExerciseDetailScreen.routeName: (context) {
          openedWith = ModalRoute.of(context)!.settings.arguments;
          return const Text('detail page');
        },
      },
      locale: const Locale('de'),
      size: const Size(800, 600),
    );

    // In the language of the app
    expect(find.text(benchPressDe.name), findsOneWidget);
    expect(find.text('Arme / Bank, Kurzhantel'), findsOneWidget);

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();

    expect(find.text('detail page'), findsOneWidget);
    expect(openedWith, testBenchPress);
  });
}
