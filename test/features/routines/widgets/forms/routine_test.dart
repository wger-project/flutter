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

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/consts.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/widgets/datetime_input.dart';
import 'package:wger/core/widgets/form_submit_button.dart';
import 'package:wger/features/account/providers/user_profile_repository.dart';
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/providers/exercise_repository.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/routines/models/repetition_unit.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/models/session.dart';
import 'package:wger/features/routines/models/weight_unit.dart';
import 'package:wger/features/routines/providers/routines_notifier.dart';
import 'package:wger/features/routines/providers/routines_repository.dart';
import 'package:wger/features/routines/providers/workout_session_repository.dart';
import 'package:wger/features/routines/screens/routine_edit_screen.dart';
import 'package:wger/features/routines/screens/routine_screen.dart';
import 'package:wger/features/routines/widgets/forms/routine.dart';

import '../../../../../test_data/routines.dart';
import '../../../../helpers/dst.dart';
import '../../../../helpers/fake_connectivity.dart';
import '../../../../helpers/pump_app.dart';
import './routine_test.mocks.dart';

@GenerateMocks([
  RoutinesRepository,
  WorkoutSessionRepository,
  ExerciseRepository,
  UserProfileRepository,
])
void main() {
  installFakeConnectivity();

  late MockRoutinesRepository mockRoutinesRepository;
  late MockWorkoutSessionRepository mockSessionRepo;
  late MockExerciseRepository mockExerciseRepo;
  late MockUserProfileRepository mockUserProfileRepo;
  late StreamController<List<Routine>> routineStream;
  late Routine existingRoutine;
  late Routine newRoutine;

  setUp(() {
    newRoutine = Routine.empty();
    existingRoutine = Routine(
      id: 1,
      created: DateTime(2021, 1, 1),
      start: DateTime(2024, 11, 1),
      end: DateTime(2024, 12, 1),
      name: 'test 1',
      description: 'description 1',
      fitInWeek: false,
    );

    mockRoutinesRepository = MockRoutinesRepository();
    when(
      mockRoutinesRepository.fetchAndSetRoutineFullServer(any),
    ).thenAnswer((_) async => getTestRoutine());
    routineStream = StreamController<List<Routine>>.broadcast();
    when(mockRoutinesRepository.watchAllDrift()).thenAnswer((_) => routineStream.stream);

    // Edit + delete now go through Drift instead of REST.
    when(mockRoutinesRepository.editLocalDrift(any)).thenAnswer((_) async => Future.value());
    when(mockRoutinesRepository.deleteLocalDrift(any)).thenAnswer((_) async => Future.value());

    // RoutinesRiverpod.build() listens to workoutSessionProvider and
    // exercisesProvider for session/exercise hydration; stub the
    // repositories that back them so we don't fall through to the real
    // PowerSync DB.
    mockSessionRepo = MockWorkoutSessionRepository();
    when(
      mockSessionRepo.watchAllDrift(),
    ).thenAnswer((_) => Stream.value(const <WorkoutSession>[]));
    mockExerciseRepo = MockExerciseRepository();
    when(
      mockExerciseRepo.watchAllDrift(),
    ).thenAnswer((_) => Stream.value(ExerciseState(const <Exercise>[])));
    // RoutinesRiverpod.build() also listens to the user profile for the default
    // weight unit; stub it so the real PowerSync DB isn't pulled in.
    mockUserProfileRepo = MockUserProfileRepository();
    when(mockUserProfileRepo.watchDrift()).thenAnswer((_) => Stream.value(null));
  });

  tearDown(() {
    routineStream.close();
  });

  Widget renderWidget(Routine routine, {locale = 'en', bool isOnline = true}) {
    final key = GlobalKey<NavigatorState>();

    return testApp(
      Scaffold(body: RoutineForm(routine)),
      overrides: [
        routinesRepositoryProvider.overrideWithValue(mockRoutinesRepository),
        workoutSessionRepositoryProvider.overrideWithValue(mockSessionRepo),
        exerciseRepositoryProvider.overrideWithValue(mockExerciseRepo),
        userProfileRepositoryProvider.overrideWithValue(mockUserProfileRepo),
        networkStatusProvider.overrideWithValue(isOnline),
        routineRepetitionUnitProvider.overrideWith(
          (ref) => Stream<List<RepetitionUnit>>.value(testRepetitionUnits),
        ),
        routineWeightUnitProvider.overrideWith(
          (ref) => Stream<List<WeightUnit>>.value(testWeightUnits),
        ),
      ],
      locale: Locale(locale),
      navigatorKey: key,
      routes: {
        RoutineScreen.routeName: (ctx) => const RoutineScreen(),
        RoutineEditScreen.routeName: (ctx) => const RoutineEditScreen(),
      },
    );
  }

  testWidgets('Test the widgets on the routine form', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget(existingRoutine));
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(4));
    expect(find.byType(ElevatedButton), findsOneWidget);
  });

  testWidgets('Test editing an existing routine', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget(existingRoutine));
    await tester.pumpAndSettle();

    expect(
      find.text('test 1'),
      findsOneWidget,
      reason: 'Name of existing routine',
    );
    expect(
      find.text('description 1'),
      findsOneWidget,
      reason: 'Description of existing routine',
    );
    await tester.enterText(find.byKey(const Key('field-name')), 'Renamed routine');
    await tester.enterText(find.byKey(const Key('field-description')), 'New description');
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));

    // The typed values reach the stored routine, the dates stay as they were
    final saved =
        verify(mockRoutinesRepository.editLocalDrift(captureAny)).captured.single as Routine;
    expect(saved.id, 1);
    expect(saved.name, 'Renamed routine');
    expect(saved.description, 'New description');
    expect(saved.start, DateTime(2024, 11, 1));
    expect(saved.end, DateTime(2024, 12, 1));
    expect(saved.fitInWeek, isFalse);
    verifyNever(mockRoutinesRepository.addRoutineServer(any));

    // TODO(x): edit calls Navigator.pop(), since the form can only be reached from the
    //       detail page. The test needs to add the detail page to the stack so that
    //       this can be checked.
    // https://stackoverflow.com/questions/50704647/how-to-test-navigation-via-navigator-in-flutter
    // Detail page
    //await tester.pumpAndSettle();
    //expect(find.text(('New description')), findsOneWidget, reason: 'Workout plan detail page');
  });

  testWidgets('Leaving the form without saving leaves the passed-in routine untouched', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(renderWidget(existingRoutine));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('field-name')), 'Renamed routine');
    await tester.enterText(find.byKey(const Key('field-description')), 'New description');
    tester
        .widget<DateInputWidget>(find.byKey(const Key('field-start-date')))
        .onChanged(DateTime(2024, 11, 10));
    tester
        .widget<DateInputWidget>(find.byKey(const Key('field-end-date')))
        .onChanged(DateTime(2025, 2, 1));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    // Leave the form without saving
    await tester.pumpWidget(const SizedBox());

    verifyNever(mockRoutinesRepository.editLocalDrift(any));
    expect(existingRoutine.name, 'test 1');
    expect(existingRoutine.description, 'description 1');
    expect(existingRoutine.start, DateTime(2024, 11, 1));
    expect(existingRoutine.end, DateTime(2024, 12, 1));
    expect(existingRoutine.fitInWeek, isFalse);
  });

  testWidgets('Saving sends the edited dates and fit-in-week flag', (WidgetTester tester) async {
    await tester.pumpWidget(renderWidget(existingRoutine));
    await tester.pumpAndSettle();

    tester
        .widget<DateInputWidget>(find.byKey(const Key('field-start-date')))
        .onChanged(DateTime(2024, 11, 10));
    tester
        .widget<DateInputWidget>(find.byKey(const Key('field-end-date')))
        .onChanged(DateTime(2025, 2, 1));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));

    final saved =
        verify(mockRoutinesRepository.editLocalDrift(captureAny)).captured.single as Routine;
    expect(saved.id, 1);
    expect(saved.name, 'test 1');
    expect(saved.start, DateTime(2024, 11, 10));
    expect(saved.end, DateTime(2025, 2, 1));
    expect(saved.fitInWeek, isTrue);

    // The save works on a copy, the passed-in routine stays as it was
    expect(existingRoutine.start, DateTime(2024, 11, 1));
    expect(existingRoutine.fitInWeek, isFalse);
  });

  testWidgets('Test editing an existing routine - server error', (WidgetTester tester) async {
    // Arrange
    when(mockRoutinesRepository.editLocalDrift(any)).thenThrow(
      WgerHttpException.fromMap({
        'name': ['The name is not valid'],
      }),
    );

    // Act
    await tester.pumpWidget(renderWidget(existingRoutine));
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pump();

    // Assert
    expect(find.text('The name is not valid'), findsOneWidget, reason: 'Error message is shown');
  });

  testWidgets('Test creating a new routine - only name', (WidgetTester tester) async {
    final editRoutine = Routine(
      id: 2,
      created: newRoutine.created,
      start: DateTime(2024, 11, 1),
      end: DateTime(2024, 12, 1),
      name: 'New cool routine',
    );

    when(mockRoutinesRepository.addRoutineServer(any)).thenAnswer((_) => Future.value(editRoutine));

    await tester.pumpWidget(renderWidget(newRoutine));
    await tester.pumpAndSettle();

    expect(find.text(''), findsNWidgets(2), reason: 'New routine has no name or description');
    await tester.enterText(find.byKey(const Key('field-name')), editRoutine.name);
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));

    verifyNever(mockRoutinesRepository.editLocalDrift(any));
    final sent =
        verify(mockRoutinesRepository.addRoutineServer(captureAny)).captured.single as Routine;
    expect(sent.id, isNull);
    expect(sent.name, 'New cool routine');
    expect(sent.description, '');

    // The form's route is replaced by the edit screen of the created routine
    // (which embeds its own RoutineForm), so there is nothing to go back to
    await tester.pumpAndSettle();
    expect(find.byType(RoutineEditScreen), findsOneWidget);
    expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
    expect(find.text('New cool routine'), findsWidgets, reason: 'routine detail page');
  });

  testWidgets('Test creating a new routine - name and description', (WidgetTester tester) async {
    final editRoutine = Routine(
      id: 2,
      created: newRoutine.created,
      start: DateTime(2024, 11, 1),
      end: DateTime(2024, 12, 1),
      name: 'My routine',
      description: 'Get yuuuge',
    );
    when(mockRoutinesRepository.addRoutineServer(any)).thenAnswer((_) => Future.value(editRoutine));

    await tester.pumpWidget(renderWidget(newRoutine));
    await tester.pumpAndSettle();

    expect(find.text(''), findsNWidgets(2), reason: 'New routine has no name or description');
    await tester.enterText(find.byKey(const Key('field-name')), editRoutine.name);
    await tester.enterText(find.byKey(const Key('field-description')), editRoutine.description);
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));

    verifyNever(mockRoutinesRepository.editLocalDrift(any));
    final sent =
        verify(mockRoutinesRepository.addRoutineServer(captureAny)).captured.single as Routine;
    expect(sent.name, 'My routine');
    expect(sent.description, 'Get yuuuge');

    // Detail page
    await tester.pumpAndSettle();
    expect(find.text('My routine'), findsWidgets, reason: 'routine detail page');
  });

  testWidgets('Test creating a new routine - server error', (WidgetTester tester) async {
    // Arrange
    when(mockRoutinesRepository.addRoutineServer(any)).thenThrow(
      WgerHttpException.fromMap({
        'name': ['The name is not valid'],
      }),
    );

    // Act
    await tester.pumpWidget(renderWidget(newRoutine));
    await tester.enterText(find.byKey(const Key('field-name')), 'test 1234');
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pump();

    // Assert
    expect(find.text('The name is not valid'), findsOneWidget, reason: 'Error message is shown');
  });

  testWidgets('Submit stays enabled offline when editing a routine', (WidgetTester tester) async {
    // Editing a routine syncs through PowerSync and works offline.
    await tester.pumpWidget(renderWidget(existingRoutine, isOnline: false));
    await tester.pumpAndSettle();

    final button = tester.widget<FormSubmitButton>(
      find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)),
    );
    expect(button.enabled, isTrue);

    await tester.enterText(find.byKey(const Key('field-name')), 'New name');
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
    await tester.pump();
    verify(mockRoutinesRepository.editLocalDrift(any));
  });

  testWidgets('Submit is disabled offline when creating a routine', (WidgetTester tester) async {
    // Creating a routine needs the server to assign the integer PK.
    await tester.pumpWidget(renderWidget(newRoutine, isOnline: false));
    await tester.pumpAndSettle();

    final button = tester.widget<FormSubmitButton>(
      find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)),
    );
    expect(button.enabled, isFalse);

    // Fill the form first: an invalid form is rejected by the validator, which
    // would make the verifyNever below pass no matter what the gate does.
    await tester.enterText(find.byKey(const Key('field-name')), 'New cool routine');
    await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)), warnIfMissed: false);
    await tester.pumpAndSettle();

    verifyNever(mockRoutinesRepository.addRoutineServer(any));
  });

  group('duration', () {
    const tooShort = 'The routine needs to be at least 2 weeks long';
    const tooLong = 'The routine can be at most 17 weeks long';

    /// Saves [existingRoutine] with the given calendar days and returns
    /// whether it was stored.
    Future<bool> save(WidgetTester tester, DateTime start, DateTime end) async {
      var stored = false;
      when(mockRoutinesRepository.editLocalDrift(any)).thenAnswer((_) async => stored = true);
      await tester.pumpWidget(renderWidget(existingRoutine));
      await tester.pumpAndSettle();
      tester.widget<DateInputWidget>(find.byKey(const Key('field-start-date'))).onChanged(start);
      tester.widget<DateInputWidget>(find.byKey(const Key('field-end-date'))).onChanged(end);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key(SUBMIT_BUTTON_KEY_NAME)));
      await tester.pumpAndSettle();
      return stored;
    }

    // Callers pass local midnights from the date picker. Over the switch to
    // summer time such a range is an hour short of its calendar days, and
    // must still count all of them. Built around the local zone's switch, so
    // the tests hold in either hemisphere.
    DateTime day(DateTime d, int offset) => DateTime(d.year, d.month, d.day + offset);

    testWidgets('two weeks over the switch to summer time are long enough', (tester) async {
      final spring = requireSpringForwardDay(2026);
      expect(await save(tester, day(spring, -3), day(spring, 11)), isTrue);
      expect(find.text(tooShort), findsNothing);
    }, skip: dstSkip(2026) != false);

    testWidgets('a day short of two weeks is too short', (tester) async {
      expect(await save(tester, DateTime(2026, 5, 1), DateTime(2026, 5, 14)), isFalse);
      expect(find.text(tooShort), findsOne);
    });

    testWidgets('exactly 17 weeks are allowed, also over the switch', (tester) async {
      final start = day(requireSpringForwardDay(2026), -10);
      expect(await save(tester, start, day(start, 119)), isTrue);
    }, skip: dstSkip(2026) != false);

    testWidgets('a day over 17 weeks is too long, also over the switch', (tester) async {
      // 120 calendar days, but only 119 days and 23 hours of elapsed time
      final start = day(requireSpringForwardDay(2026), -10);
      expect(await save(tester, start, day(start, 120)), isFalse);
      expect(find.text(tooLong), findsOne);
    }, skip: dstSkip(2026) != false);
  });
}
