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

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/models/session.dart';
import 'package:wger/features/routines/providers/gym_state_notifier.dart';
import 'package:wger/features/routines/providers/workout_session_repository.dart';
import 'package:wger/features/routines/widgets/gym_mode/session_page.dart';
import 'package:wger/l10n/generated/app_localizations.dart';
import 'package:wger/l10n/localizations_delegates.dart';

import '../../../../../test_data/routines.dart';
import 'session_page_test.mocks.dart';

@GenerateMocks([WorkoutSessionRepository])
void main() {
  late MockWorkoutSessionRepository mockRepository;
  late Routine testRoutine;
  late GymStateNotifier notifier;
  late ProviderContainer container;

  setUp(() {
    testRoutine = getTestRoutine();
    mockRepository = MockWorkoutSessionRepository();
    when(mockRepository.watchAllDrift()).thenAnswer(
      (_) => Stream<List<WorkoutSession>>.multi((controller) {
        controller.add(testRoutine.sessions);
      }),
    );

    container = ProviderContainer.test(
      overrides: [
        workoutSessionRepositoryProvider.overrideWithValue(mockRepository),
      ],
    );
    notifier = container.read(gymStateProvider.notifier);
    notifier.state = notifier.state.copyWith(
      showExercisePages: true,
      showTimerPages: true,
      dayId: 1,
      iteration: 1,
      routine: testRoutine,
    );
    notifier.calculatePages();
    when(mockRepository.editLocalDrift(any)).thenAnswer(
      (_) => Future.value(testRoutine.sessions[0]),
    );
    // when(mockRoutinesProvider.fetchAndSetRoutineFull(any)).thenAnswer(
    //   (_) => Future.value(testRoutine),
    // );
  });

  Widget renderSessionPage({locale = 'en'}) {
    final pageController = PageController(initialPage: 0);

    return UncontrolledProviderScope(
      container: container,

      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PageView(
            controller: pageController,
            children: [
              SessionPage(pageController),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('Test that data from  session is loaded', (WidgetTester tester) async {
    await withClock(Clock.fixed(DateTime(2021, 5, 1)), () async {
      await tester.pumpWidget(renderSessionPage());
      await tester.pumpAndSettle();

      expect(find.text('10:00 AM'), findsOneWidget);
      expect(find.text('12:34 PM'), findsOneWidget);
      expect(find.text('This is a note'), findsOneWidget);
      final toggleButtons = tester.widget<ToggleButtons>(find.byType(ToggleButtons));
      expect(toggleButtons.isSelected[2], isTrue);
    });
  });

  testWidgets('An open session keeps its start and gets the current time as end', (
    WidgetTester tester,
  ) async {
    // A session created lazily while logging has a start but no end yet; the
    // page prefills the current time so the form opens on a full interval.
    testRoutine.sessions[0] = testRoutine.sessions[0].copyWith(datetimeEnd: null);

    notifier.state = notifier.state.copyWith(
      routine: testRoutine,
      workoutStart: DateTime(2021, 5, 1, 13, 35),
    );
    notifier.calculatePages();

    await withClock(Clock.fixed(DateTime(2021, 5, 1, 15, 23)), () async {
      await tester.pumpWidget(renderSessionPage());
      await tester.pumpAndSettle();

      expect(find.text('10:00 AM'), findsOneWidget);
      expect(find.text('3:23 PM'), findsOneWidget);
    });
  });

  testWidgets('Test correct default data (no existing session)', (WidgetTester tester) async {
    // Arrange
    testRoutine.sessions = [];
    notifier.state = notifier.state.copyWith(
      workoutStart: DateTime(2021, 5, 1, 13, 35),
    );

    // A fixed clock: the wall clock would collide with the start time at
    // 13:35 and could tick to the next minute between render and assert
    await withClock(Clock.fixed(DateTime(2021, 5, 1, 15, 23)), () async {
      // Act
      await tester.pumpWidget(renderSessionPage());
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('1:35 PM'), findsOneWidget);
      expect(find.text('3:23 PM'), findsOneWidget);
      final toggleButtons = tester.widget<ToggleButtons>(find.byType(ToggleButtons));
      expect(toggleButtons.isSelected[1], isTrue);
    });
  });

  testWidgets('Test that correct data is send to server', (WidgetTester tester) async {
    await withClock(Clock.fixed(DateTime(2021, 5, 1)), () async {
      await tester.pumpWidget(renderSessionPage());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-button')));
      final captured =
          verify(mockRepository.editLocalDrift(captureAny as dynamic)).captured.single
              as WorkoutSession;

      expect(captured.id, '1');
      expect(captured.impression, WorkoutImpression.good);
      expect(captured.notes, equals('This is a note'));
      expect(captured.datetimeStart, equals(DateTime(2021, 5, 1, 10, 0)));
      expect(captured.datetimeEnd, equals(DateTime(2021, 5, 1, 12, 34)));
    });
  });
}
