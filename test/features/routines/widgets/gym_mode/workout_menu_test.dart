/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2020 - 2026 wger Team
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

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/features/routines/providers/gym_state_notifier.dart';
import 'package:wger/features/routines/widgets/gym_mode/workout_menu.dart';

import '../../../../../test_data/routines.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  late GymStateNotifier notifier;
  late ProviderContainer container;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();

    container = ProviderContainer.test();
    notifier = container.read(gymStateProvider.notifier);
    notifier.state = notifier.state.copyWith(
      showExercisePages: false,
      showTimerPages: false,
      dayId: 1,
      iteration: 1,
      routine: getTestRoutine(),
    );
    notifier.calculatePages();
  });

  Widget renderWidget({locale = 'en'}) {
    return testApp(
      Scaffold(
        body: ProgressionTab(),
      ),
      container: container,
      locale: Locale(locale),
    );
  }

  testWidgets(
    'Smoke and golden test',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(500, 1000);
      tester.view.devicePixelRatio = 1.0; // Ensure correct pixel ratio
      addTearDown(tester.view.reset);

      await tester.pumpWidget(renderWidget());

      // One block per set page: the exercise name, one row per logged set, and
      // a chevron to jump there. Nothing is done yet and the current page is
      // the start page, so every row has the empty circle.
      expect(find.text('Bench press'), findsOneWidget);
      expect(find.text('3x100kg'), findsNWidgets(3));
      expect(find.text('Side raises'), findsOneWidget);
      expect(find.text('12x10kg'), findsNWidgets(3));
      expect(find.byIcon(Icons.circle_outlined), findsNWidgets(6));
      expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));

      if (Platform.isLinux) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/gym_mode_progression_tab.png'),
        );
      }
    },
    tags: ['golden'],
  );

  testWidgets('Opens the exercise swap widget', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget());

    expect(find.byType(ExerciseSwapWidget), findsNothing);

    await tester.tap(find.byKey(Key('swap-icon-${notifier.state.pages[1].key}')));
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseSwapWidget), findsOne);
  });

  testWidgets('Opens the add exercise widget', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget());

    expect(find.byType(ExerciseAddWidget), findsNothing);

    await tester.tap(find.byKey(Key('add-icon-${notifier.state.pages[1].key}')));
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseAddWidget), findsOne);
  });
}
