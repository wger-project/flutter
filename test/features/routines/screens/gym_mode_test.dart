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

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' as riverpod;
import 'package:flutter_riverpod/misc.dart' as riverpod;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/core/shared_preferences.dart';
import 'package:wger/core/widgets/error.dart';
import 'package:wger/features/account/providers/user_profile_repository.dart';
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/providers/exercise_repository.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/routines/models/day_data.dart';
import 'package:wger/features/routines/models/log.dart';
import 'package:wger/features/routines/models/repetition_unit.dart';
import 'package:wger/features/routines/models/routine.dart';
import 'package:wger/features/routines/models/session.dart';
import 'package:wger/features/routines/models/weight_unit.dart';
import 'package:wger/features/routines/notifications/workout_notification_controller.dart';
import 'package:wger/features/routines/notifications/workout_notification_service.dart';
import 'package:wger/features/routines/providers/gym_state.dart';
import 'package:wger/features/routines/providers/gym_state_notifier.dart';
import 'package:wger/features/routines/providers/routines_notifier.dart';
import 'package:wger/features/routines/providers/routines_repository.dart';
import 'package:wger/features/routines/providers/workout_logs_repository.dart';
import 'package:wger/features/routines/providers/workout_session_repository.dart';
import 'package:wger/features/routines/screens/gym_mode.dart';
import 'package:wger/features/routines/screens/routine_screen.dart';
import 'package:wger/features/routines/widgets/forms/rir.dart';
import 'package:wger/features/routines/widgets/gym_mode/exercise_overview.dart';
import 'package:wger/features/routines/widgets/gym_mode/log_page.dart';
import 'package:wger/features/routines/widgets/gym_mode/session_page.dart';
import 'package:wger/features/routines/widgets/gym_mode/start_page.dart';
import 'package:wger/features/routines/widgets/gym_mode/summary.dart';
import 'package:wger/features/routines/widgets/gym_mode/timer.dart';
import 'package:wger/features/trophies/models/trophy.dart';
import 'package:wger/features/trophies/models/user_trophy.dart';
import 'package:wger/features/trophies/models/user_trophy_context_data.dart';
import 'package:wger/features/trophies/providers/trophy_repository.dart';

import '../../../../test_data/exercises.dart';
import '../../../../test_data/routines.dart';
import '../../../helpers/fake_connectivity.dart';
import '../../../helpers/pump_app.dart';
import 'gym_mode_test.mocks.dart';

@GenerateMocks([
  WorkoutSessionRepository,
  ExerciseRepository,
  RoutinesRepository,
  TrophyRepository,
  WorkoutLogRepository,
  UserProfileRepository,
  WorkoutNotificationService,
])
/// The test routine with a third slot on the first gym day, repeating its
/// first slot under a slot entry of its own
Routine withThirdSlot(Routine routine) {
  final firstDay = routine.dayDataGym.first;
  final firstSlot = firstDay.slots.first;
  return routine.copyWith(
    dayDataGym: [
      DayData(
        iteration: firstDay.iteration,
        date: firstDay.date,
        day: firstDay.day,
        slots: [
          ...firstDay.slots,
          makeSlotData(
            comment: firstSlot.comment,
            setConfigs: [
              for (final config in firstSlot.setConfigs) config.copyWith(slotEntryId: 4),
            ],
          ),
        ],
      ),
      ...routine.dayDataGym.skip(1),
    ],
  );
}

void main() {
  installFakeConnectivity();

  final key = GlobalKey<NavigatorState>();

  // Fresh per test: gym mode mutates the routine it runs, and a shared mock
  // carries stubs and recorded calls into whichever test runs next
  late Routine testRoutine;
  late List<Exercise> testExercises;

  late MockWorkoutSessionRepository mockSessionRepo;
  late MockExerciseRepository mockExerciseRepo;
  late MockRoutinesRepository mockRoutinesRepo;
  late MockWorkoutLogRepository mockLogRepo;
  late MockUserProfileRepository mockUserProfileRepo;
  late MockWorkoutNotificationService mockNotificationService;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    testRoutine = getTestRoutine();
    testExercises = getTestExercises();
    mockSessionRepo = MockWorkoutSessionRepository();
    mockExerciseRepo = MockExerciseRepository();
    mockRoutinesRepo = MockRoutinesRepository();
    mockLogRepo = MockWorkoutLogRepository();
    mockUserProfileRepo = MockUserProfileRepository();
    mockNotificationService = MockWorkoutNotificationService();
    when(mockNotificationService.supportsControls).thenReturn(true);
    when(mockNotificationService.requestPermissions(any)).thenAnswer((_) async {});
    when(mockUserProfileRepo.watchDrift()).thenAnswer((_) => Stream.value(null));
    when(mockSessionRepo.watchAllDrift()).thenAnswer(
      (_) => Stream<List<WorkoutSession>>.multi((controller) {
        controller.add(testRoutine.sessions);
      }),
    );
    when(
      mockExerciseRepo.watchAllDrift(),
    ).thenAnswer((_) => Stream.value(ExerciseState(testExercises)));

    // Drift the test routine in via the routines repository, the real
    // [RoutinesRiverpod] picks it up and exposes it through state.
    when(
      mockRoutinesRepo.watchAllDrift(),
    ).thenAnswer((_) => Stream.value([testRoutine]));
    // [fetchAndSetRoutineFull] (called by [GymMode._loadGymState] before the
    // page tree is built) goes back to the server in production; here we
    // just hand back the same test routine.
    when(
      mockRoutinesRepo.fetchAndSetRoutineFullServer(any),
    ).thenAnswer((_) async => testRoutine);

    // Past logs on the log page come from this stream (per exercise). Reuse the
    // test routine's logs so the assertions on previous entries keep working.
    when(
      mockLogRepo.watchLogsByExerciseDrift(
        routineId: anyNamed('routineId'),
        exerciseId: anyNamed('exerciseId'),
      ),
    ).thenAnswer((invocation) {
      final exerciseId = invocation.namedArguments[#exerciseId] as int;
      return Stream.value(testRoutine.filterLogsByExercise(exerciseId));
    });
  });

  Widget renderGymMode({
    locale = 'en',
    bool isOnline = true,
    List<riverpod.Override> extraOverrides = const [],
  }) {
    return testApp(
      TextButton(
        onPressed: () => key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(arguments: GymModeArguments(1, 1, 1)),
            builder: (_) => const GymModeScreen(),
          ),
        ),
        child: const SizedBox(),
      ),
      overrides: [
        networkStatusProvider.overrideWithValue(isOnline),
        routinesRepositoryProvider.overrideWithValue(mockRoutinesRepo),
        exerciseRepositoryProvider.overrideWithValue(mockExerciseRepo),
        workoutSessionRepositoryProvider.overrideWithValue(mockSessionRepo),
        workoutLogRepositoryProvider.overrideWithValue(mockLogRepo),
        userProfileRepositoryProvider.overrideWithValue(mockUserProfileRepo),
        workoutNotificationServiceProvider.overrideWithValue(mockNotificationService),
        ...extraOverrides,
        // The repetition + weight unit catalogues are tiny direct-Drift
        // stream providers, overriding them inline is the established
        // pattern (see also [exerciseCategoriesProvider] etc.).
        routineRepetitionUnitProvider.overrideWith(
          (ref) => Stream<List<RepetitionUnit>>.value(testRepetitionUnits),
        ),
        routineWeightUnitProvider.overrideWith(
          (ref) => Stream<List<WeightUnit>>.value(testWeightUnits),
        ),
      ],
      locale: Locale(locale),
      navigatorKey: key,
      routes: {RoutineScreen.routeName: (ctx) => const RoutineScreen()},
    );
  }

  testWidgets(
    'Test the widgets on the gym mode screen',
    (WidgetTester tester) async {
      await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
        await tester.pumpWidget(renderGymMode());
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextButton));
        await tester.pumpAndSettle();

        //
        // Start page
        //
        expect(find.byType(StartPage), findsOneWidget);
        expect(find.text('Your workout today'), findsOneWidget);
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.text('Side raises'), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byIcon(Icons.menu), findsOneWidget);
        expect(find.byIcon(Icons.chevron_left), findsNothing);
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Bench press - exercise overview page
        //
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.byType(ExerciseOverview), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byIcon(Icons.menu), findsOneWidget);
        expect(find.byIcon(Icons.chevron_left), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);
        await tester.drag(find.byType(ExerciseOverview), const Offset(-500.0, 0.0));
        await tester.pumpAndSettle();

        //
        // Bench press - Log
        //
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.byType(LogPage), findsOneWidget);
        expect(find.byType(Form), findsOneWidget);
        expect(find.text('10 × 10 kg (1.5 RiR)'), findsOneWidget);
        expect(find.text('12 × 10 kg (2 RiR)'), findsOneWidget);

        // TODO: commented out for now
        // expect(find.text('Make sure to warm up'), findsOneWidget, reason: 'Set comment');
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byIcon(Icons.menu), findsOneWidget);
        expect(find.byIcon(Icons.chevron_left), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);

        // The form shows reps and weight, each with its own unit
        // picker (PopupMenuButton<int>), plus the RiR slider, all at
        // once. Scope the popup-menu lookup to the LogPage so other
        // popup menus elsewhere in the app shell don't interfere.
        expect(find.byType(TextFormField), findsNWidgets(2));
        expect(
          find.descendant(
            of: find.byType(LogPage),
            matching: find.byType(PopupMenuButton<int>),
          ),
          findsNWidgets(2),
        );
        expect(find.byType(RiRInputWidget), findsOneWidget);
        // Advance to the next page via the chevron, the RiR slider
        // would otherwise eat a horizontal-drag gesture started over
        // its track.
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Bench press - pause
        //
        expect(find.text('Pause'), findsOneWidget);
        expect(find.byType(TimerCountdownWidget), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byIcon(Icons.menu), findsOneWidget);
        expect(find.byIcon(Icons.chevron_left), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Bench press - log
        //
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.byType(LogPage), findsOneWidget);
        expect(find.byType(Form), findsOneWidget);
        await tester.drag(find.byType(LogPage), const Offset(-500.0, 0.0));
        await tester.pumpAndSettle();

        //
        // Pause
        //
        expect(find.text('Pause'), findsOneWidget);
        expect(find.byType(TimerCountdownWidget), findsOneWidget);
        expect(find.byIcon(Icons.chevron_left), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Bench press - log
        //
        expect(find.text('Bench press'), findsOneWidget);
        expect(find.byType(LogPage), findsOneWidget);
        expect(find.byType(Form), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Pause
        //
        expect(find.text('Pause'), findsOneWidget);
        expect(find.byType(TimerCountdownWidget), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Side raises - overview
        //
        expect(find.text('Side raises'), findsOneWidget);
        expect(find.byType(ExerciseOverview), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Side raises - log
        //
        expect(find.text('Side raises'), findsOneWidget);
        expect(find.byType(LogPage), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Side raises - timer
        //
        expect(find.byType(TimerWidget), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Side raises - log
        //
        expect(find.text('Side raises'), findsOneWidget);
        expect(find.byType(LogPage), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Side raises - timer
        //
        expect(find.byType(TimerWidget), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Side raises - log
        //
        expect(find.text('Side raises'), findsOneWidget);
        expect(find.byType(LogPage), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Side raises - timer
        //
        expect(find.byType(TimerWidget), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Session
        //
        expect(find.text('Workout session'), findsOneWidget);
        expect(find.byType(SessionPage), findsOneWidget);
        expect(find.byType(Form), findsOneWidget);
        expect(find.byIcon(Icons.sentiment_very_dissatisfied), findsOneWidget);
        expect(find.byIcon(Icons.sentiment_neutral), findsOneWidget);
        expect(find.byIcon(Icons.sentiment_very_satisfied), findsOneWidget);
        expect(
          find.text('2:33 PM'),
          findsNWidgets(2),
          reason: 'start and end time are the same',
        );
        final toggleButtons = tester.widget<ToggleButtons>(find.byType(ToggleButtons));
        expect(toggleButtons.isSelected[1], isTrue);
        expect(find.byIcon(Icons.chevron_left), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right), findsOneWidget);
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        //
        // Workout summary
        //
        expect(find.byType(WorkoutSummary), findsOneWidget);
        expect(find.byIcon(Icons.chevron_left), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right), findsNothing);
      });
    },
    semanticsEnabled: false,
  );

  testWidgets('loads offline from the cached routine', (WidgetTester tester) async {
    // Offline, gym mode uses the already-downloaded (hydrated) routine.
    when(mockRoutinesRepo.watchAllDrift()).thenAnswer(
      (_) => Stream.value([testRoutine]),
    );

    await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
      await tester.pumpWidget(renderGymMode(isOnline: false));
      await tester.pumpAndSettle();

      // Gym mode is always reached from a screen that has already populated
      // data, build and settle it here too. A keepAlive stream notifier needs
      // an explicit listener to emit its first value, a bare read leaves it
      // stuck in loading.
      final container = riverpod.ProviderScope.containerOf(
        tester.element(find.byType(TextButton)),
      );
      container.listen(routinesRiverpodProvider, (_, _) {});
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();

      expect(find.byType(StreamErrorIndicator), findsNothing);
      expect(find.byType(StartPage), findsOneWidget);
      verifyNever(mockRoutinesRepo.fetchAndSetRoutineFullServer(any));
    });
  });

  testWidgets('falls back to the cached routine when the server is unreachable', (
    WidgetTester tester,
  ) async {
    // The status says online but the request fails: the workout still has to
    // start from the already-downloaded routine instead of an error screen.
    when(mockRoutinesRepo.watchAllDrift()).thenAnswer(
      (_) => Stream.value([testRoutine]),
    );
    when(
      mockRoutinesRepo.fetchAndSetRoutineFullServer(any),
    ).thenThrow(const SocketException('no route to host'));

    await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
      await tester.pumpWidget(renderGymMode());
      await tester.pumpAndSettle();

      // Prime the keepAlive routines stream (see the offline test above).
      final container = riverpod.ProviderScope.containerOf(
        tester.element(find.byType(TextButton)),
      );
      container.listen(routinesRiverpodProvider, (_, _) {});
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();

      expect(find.byType(StreamErrorIndicator), findsNothing);
      expect(find.byType(StartPage), findsOneWidget);
    });
  });

  testWidgets('offline summary shows the local session stats', (WidgetTester tester) async {
    // The trophy fetch is REST-only; offline it is skipped so the locally
    // stored session stats (duration, volume) render right away instead of
    // waiting behind a doomed network request. The clock matches a session in
    // the test routine so there is data to show.
    await withClock(Clock.fixed(DateTime(2021, 5, 1, 14, 33)), () async {
      await tester.pumpWidget(renderGymMode(isOnline: false));
      await tester.pumpAndSettle();

      // Prime the keepAlive routines stream (see the offline test above).
      final container = riverpod.ProviderScope.containerOf(
        tester.element(find.byType(TextButton)),
      );
      container.listen(routinesRiverpodProvider, (_, _) {});
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();

      // Jump straight to the summary via the menu's "End workout" shortcut.
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End workout'));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutSummary), findsOneWidget);
      expect(find.byType(StreamErrorIndicator), findsNothing);
      expect(find.text('Duration'), findsOneWidget);
      expect(find.text('Volume'), findsOneWidget);
      // Today's session, not the one of the next day (1h 49m, 400 kg):
      // 10:00 to 12:34, 10 × 10 kg + 12 × 10 kg
      expect(find.text('2h 34m'), findsOneWidget);
      expect(find.text('220 kg'), findsOneWidget);
      // No trophies offline, so no record card
      expect(find.text('Personal records'), findsNothing);
    });
  });

  testWidgets('summary counts only the records of this session', (WidgetTester tester) async {
    UserTrophy record(int id, String sessionId) => UserTrophy(
      id: id,
      trophy: Trophy(
        id: id,
        uuid: 'pr-$id',
        name: 'PR',
        description: '',
        image: '',
        type: TrophyType.pr,
        isHidden: false,
        isProgressive: false,
      ),
      earnedAt: DateTime(2021, 5, 1),
      progress: 100,
      isNotified: true,
      contextData: ContextData(
        logId: '$id',
        date: DateTime(2021, 5, 1),
        sessionId: sessionId,
        exerciseId: 1,
        repetitionsUnitId: 1,
        repetitions: 10,
        weightUnitId: 1,
        weight: 10,
        oneRepMaxEstimate: 13,
      ),
    );
    final mockTrophyRepo = MockTrophyRepository();
    when(mockTrophyRepo.fetchTrophies(language: anyNamed('language'))).thenAnswer((_) async => []);
    when(
      mockTrophyRepo.fetchProgression(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).thenAnswer((_) async => []);
    when(
      mockTrophyRepo.fetchUserTrophies(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).thenAnswer((_) async => [record(1, '1'), record(2, '1'), record(3, '2')]);

    await withClock(Clock.fixed(DateTime(2021, 5, 1, 14, 33)), () async {
      await tester.pumpWidget(
        renderGymMode(
          extraOverrides: [trophyRepositoryProvider.overrideWithValue(mockTrophyRepo)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End workout'));
      await tester.pumpAndSettle();

      // Two of the three records were set in today's session
      final card = find.ancestor(of: find.text('Personal records'), matching: find.byType(Card));
      expect(find.descendant(of: card, matching: find.text('2')), findsOneWidget);
    });
  });

  testWidgets('summary shows the stats when the trophies fail to load', (
    WidgetTester tester,
  ) async {
    // The trophies only add the record count; the notifier keeps what it had
    // on a failure, so the summary still shows the session.
    final mockTrophyRepo = MockTrophyRepository();
    when(mockTrophyRepo.fetchTrophies(language: anyNamed('language'))).thenAnswer((_) async => []);
    when(
      mockTrophyRepo.fetchProgression(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).thenAnswer((_) async => []);
    when(
      mockTrophyRepo.fetchUserTrophies(
        filterQuery: anyNamed('filterQuery'),
        language: anyNamed('language'),
      ),
    ).thenThrow(Exception('unexpected'));

    await withClock(Clock.fixed(DateTime(2021, 5, 1, 14, 33)), () async {
      await tester.pumpWidget(
        renderGymMode(
          extraOverrides: [trophyRepositoryProvider.overrideWithValue(mockTrophyRepo)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();

      // Jump straight to the summary via the menu's "End workout" shortcut.
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End workout'));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutSummary), findsOneWidget);
      expect(find.byType(StreamErrorIndicator), findsNothing);
      expect(find.text('Duration'), findsOneWidget);
      expect(find.text('Personal records'), findsNothing);
    });
  });

  /// Opens gym mode and walks to the first log page (start, overview, log)
  Future<riverpod.ProviderContainer> openOnFirstLogPage(WidgetTester tester) async {
    await tester.pumpWidget(renderGymMode());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.byType(LogPage), findsOneWidget);

    return riverpod.ProviderScope.containerOf(tester.element(find.byType(PageView)));
  }

  group('Gym mode directional navigation', () {
    Future<riverpod.ProviderContainer> openWorkout(
      WidgetTester tester, {
      bool timers = true,
      bool overviews = true,
    }) async {
      setTestViewSize(tester, const Size(800, 1000));
      await PreferenceHelper.asyncPref.setBool(PREFS_SHOW_TIMER, timers);
      await PreferenceHelper.asyncPref.setBool(PREFS_SHOW_EXERCISES, overviews);
      final routine = withThirdSlot(getTestRoutine());
      when(mockRoutinesRepo.watchAllDrift()).thenAnswer((_) => Stream.value([routine]));
      when(mockRoutinesRepo.fetchAndSetRoutineFullServer(any)).thenAnswer((_) async => routine);
      await tester.pumpWidget(renderGymMode());
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      final container = riverpod.ProviderScope.containerOf(tester.element(find.byType(PageView)));
      expect(
        container.read(gymStateProvider).pages.where((p) => p.type == PageType.set),
        hasLength(3),
      );
      return container;
    }

    List<PageEntry> slots(GymStateNotifier notifier) =>
        notifier.state.pages.where((p) => p.type == PageType.set).toList();

    void markDone(GymStateNotifier notifier, PageEntry slot) {
      for (final log in slot.slotPages.where((p) => p.type == SlotPageType.log)) {
        notifier.markSlotPageAsDone(log.key, isDone: true);
      }
    }

    Future<void> swipe(WidgetTester tester, {required bool forward}) async {
      // Keep the gesture clear of the RiR slider and the exercise image carousel.
      await tester.dragFrom(
        Offset(forward ? 700 : 100, 180),
        Offset(forward ? -550 : 550, 0),
      );
      await tester.pumpAndSettle();
    }

    for (final timers in [false, true]) {
      for (final overviews in [false, true]) {
        testWidgets(
          'forward swipes skip completed slots (timers=$timers, overviews=$overviews)',
          (tester) async {
            final container = await openWorkout(tester, timers: timers, overviews: overviews);
            final notifier = container.read(gymStateProvider.notifier);
            final [a, b, c] = slots(notifier);
            markDone(notifier, a);
            markDone(notifier, b);
            final from = a.slotPages.last;
            notifier.setCurrentPage(from.pageIndex);
            await tester.pumpAndSettle();
            final nextLog = c.slotPages.firstWhere((p) => p.type == SlotPageType.log);
            expect(notifier.state.getNextLogPage(from.pageIndex)!.key, nextLog.key);

            await swipe(tester, forward: true);

            expect(notifier.state.currentPage, c.pageIndex);
            expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, c.pageIndex);
            expect(notifier.state.getSlotEntryPageByIndex()!.key, c.slotPages.first.key);
          },
          semanticsEnabled: false,
        );
      }
    }

    testWidgets('the forward button skips completed slots without timers', (tester) async {
      final container = await openWorkout(tester, timers: false, overviews: false);
      final notifier = container.read(gymStateProvider.notifier);
      final [a, b, c] = slots(notifier);
      markDone(notifier, b);
      notifier.setCurrentPage(a.slotPages.last.pageIndex);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(notifier.state.currentPage, c.pageIndex);
      expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, c.pageIndex);
    }, semanticsEnabled: false);

    testWidgets('the menu can open a completed slot ahead', (tester) async {
      final container = await openWorkout(tester);
      final notifier = container.read(gymStateProvider.notifier);
      final [a, b, _] = slots(notifier);
      markDone(notifier, b);
      notifier.setCurrentPage(a.slotPages.last.pageIndex);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Side raises'));
      await tester.pumpAndSettle();

      expect(notifier.state.currentPage, b.pageIndex);
      expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, b.pageIndex);
    }, semanticsEnabled: false);

    testWidgets('backward swipes reach completed slots in routine order', (tester) async {
      final container = await openWorkout(tester);
      final notifier = container.read(gymStateProvider.notifier);
      final [_, b, c] = slots(notifier);
      markDone(notifier, b);
      notifier.setCurrentPage(c.pageIndex);
      await tester.pumpAndSettle();

      await swipe(tester, forward: false);
      expect(notifier.state.currentPage, b.slotPages.last.pageIndex);
      await swipe(tester, forward: false);

      final lastLog = b.slotPages.lastWhere((p) => p.type == SlotPageType.log);
      expect(notifier.state.currentPage, lastLog.pageIndex);
      expect(find.byKey(ValueKey('log-form-${lastLog.key}')), findsOneWidget);
    }, semanticsEnabled: false);

    for (final addSet in [false, true]) {
      testWidgets('swipe back to a completed exercise to edit or add a set (addSet=$addSet)', (
        tester,
      ) async {
        final container = await openWorkout(tester);
        final notifier = container.read(gymStateProvider.notifier);
        final [a, b, c] = slots(notifier);
        var writes = 0;
        when(mockLogRepo.addLocalDrift(any, dayId: anyNamed('dayId'))).thenAnswer((
          invocation,
        ) async {
          (invocation.positionalArguments.first as Log).id = 'saved-${++writes}';
        });
        when(mockLogRepo.updateLocalDrift(any)).thenAnswer((_) async {});
        markDone(notifier, a);
        markDone(notifier, b);
        final lastLog = a.slotPages.lastWhere((p) => p.type == SlotPageType.log);
        notifier.setCurrentPage(lastLog.pageIndex);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('save-log-button')));
        await tester.pumpAndSettle();
        expect(notifier.state.currentPage, a.slotPages.last.pageIndex);

        await swipe(tester, forward: false);
        expect(notifier.state.currentPage, lastLog.pageIndex);
        expect(find.text('Edit'), findsOneWidget);
        if (addSet) {
          await tester.tap(find.byKey(const ValueKey('add-set-button')));
          await tester.pumpAndSettle();
        }
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey('logs-reps-widget')),
            matching: find.byType(TextFormField),
          ),
          '17',
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('save-log-button')));
        await tester.pumpAndSettle();

        expect(writes, addSet ? 2 : 1);
        if (addSet) {
          final added =
              verify(
                    mockLogRepo.addLocalDrift(captureAny, dayId: anyNamed('dayId')),
                  ).captured.last
                  as Log;
          expect(added.id, 'saved-2');
          expect(added.repetitions, 17);
          verifyNever(mockLogRepo.updateLocalDrift(any));
        } else {
          final updated = verify(mockLogRepo.updateLocalDrift(captureAny)).captured.single as Log;
          expect(updated.id, 'saved-1');
          expect(updated.repetitions, 17);
        }
        expect(notifier.state.currentPage, a.slotPages.last.pageIndex);
        await swipe(tester, forward: true);
        expect(notifier.state.currentPage, c.pageIndex);
      }, semanticsEnabled: false);
    }

    PageController pageController(WidgetTester tester) =>
        tester.widget<PageView>(find.byType(PageView)).controller!;

    testWidgets('two quick taps on the forward button move two pages', (tester) async {
      final container = await openWorkout(tester);
      final notifier = container.read(gymStateProvider.notifier);
      final [a, _, _] = slots(notifier);
      notifier.setCurrentPage(a.pageIndex);
      await tester.pumpAndSettle();

      // The second tap lands before the first one rebuilt the footer
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(notifier.state.currentPage, a.slotPages[2].pageIndex);
      expect(pageController(tester).page, notifier.state.currentPage);
    }, semanticsEnabled: false);

    testWidgets('a touch that catches the page animation keeps the new page', (tester) async {
      final container = await openWorkout(tester);
      final notifier = container.read(gymStateProvider.notifier);
      final [a, _, _] = slots(notifier);
      notifier.setCurrentPage(a.pageIndex);
      await tester.pumpAndSettle();
      // The PageView only animates to a neighbouring page in the foreground
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pump(const Duration(milliseconds: 20));
      // The footer sits inside the PageView: a second quick tap catches the
      // running animation as a drag that ends where it started
      final gesture = await tester.startGesture(const Offset(700, 180));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(notifier.state.currentPage, a.slotPages[1].pageIndex);
      expect(pageController(tester).page, notifier.state.currentPage);
    }, semanticsEnabled: false);

    testWidgets('a swipe pulled back before release stays on its page', (tester) async {
      final container = await openWorkout(tester);
      final notifier = container.read(gymStateProvider.notifier);
      final [a, b, _] = slots(notifier);
      markDone(notifier, b);
      final rest = a.slotPages.last.pageIndex;
      notifier.setCurrentPage(rest);
      await tester.pumpAndSettle();

      // Past the middle, where a page change used to be reported, and back
      final gesture = await tester.startGesture(const Offset(700, 180));
      for (var step = 0; step < 6; step++) {
        await gesture.moveBy(const Offset(-100, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var step = 0; step < 6; step++) {
        await gesture.moveBy(const Offset(100, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(notifier.state.currentPage, rest);
      expect(pageController(tester).page, rest);
    }, semanticsEnabled: false);

    testWidgets('a jump through the menu starts no rest on the way', (tester) async {
      final container = await openWorkout(tester);
      final notifier = container.read(gymStateProvider.notifier);
      final [a, b, _] = slots(notifier);
      notifier.setCurrentPage(a.pageIndex);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Side raises'));
      await tester.pumpAndSettle();

      expect(notifier.state.currentPage, b.pageIndex);
      final rests = a.slotPages.where((p) => p.type == SlotPageType.timer);
      expect(rests, isNotEmpty);
      for (final rest in rests) {
        expect(notifier.state.progressOf(rest.key).timerStartedAt, isNull, reason: rest.key);
      }
    }, semanticsEnabled: false);
  });

  testWidgets(
    'the PageView follows page changes made in the gym state',
    (WidgetTester tester) async {
      await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
        final container = await openOnFirstLogPage(tester);
        final notifier = container.read(gymStateProvider.notifier);
        PageController controller() => tester.widget<PageView>(find.byType(PageView)).controller!;

        // One page, e.g. skipping the rest from a notification
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();
        expect(find.byType(TimerCountdownWidget), findsOneWidget);
        notifier.skipRest();
        await tester.pumpAndSettle();
        expect(find.byType(LogPage), findsOneWidget);
        expect(controller().page, notifier.state.currentPage);

        // Several pages at once
        final sessionPage = notifier.state.pages.firstWhere((p) => p.type == PageType.session);
        notifier.setCurrentPage(sessionPage.pageIndex);
        await tester.pumpAndSettle();
        expect(find.byType(SessionPage), findsOneWidget);
        expect(controller().page, sessionPage.pageIndex);
      });
    },
    semanticsEnabled: false,
  );

  testWidgets(
    'saving a set moves on to the pause exactly once',
    (WidgetTester tester) async {
      // The gym state advances and the PageView follows it, the save button
      // must not add a page change of its own
      when(mockLogRepo.addLocalDrift(any, dayId: anyNamed('dayId'))).thenAnswer((_) async {});

      await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
        final container = await openOnFirstLogPage(tester);
        final logPage = container.read(gymStateProvider).currentPage;

        await tester.tap(find.byKey(const ValueKey('save-log-button')));
        await tester.pumpAndSettle();

        expect(find.byType(TimerCountdownWidget), findsOneWidget);
        expect(container.read(gymStateProvider).currentPage, logPage + 1);
        expect(
          tester.widget<PageView>(find.byType(PageView)).controller!.page,
          logPage + 1,
        );
      });
    },
    semanticsEnabled: false,
  );

  testWidgets(
    'opening gym mode asks for the notification permission and hides the notifications',
    (WidgetTester tester) async {
      await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
        await tester.pumpWidget(renderGymMode());
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextButton));
        await tester.pumpAndSettle();
        final container = riverpod.ProviderScope.containerOf(
          tester.element(find.byType(StartPage)),
        );

        verify(mockNotificationService.requestPermissions(any)).called(1);
        expect(container.read(gymModeVisibleProvider), isTrue);

        key.currentState!.pop();
        await tester.pumpAndSettle();
        expect(container.read(gymModeVisibleProvider), isFalse);
      });
    },
    semanticsEnabled: false,
  );

  testWidgets(
    'no permission request with both notification settings off',
    (WidgetTester tester) async {
      await PreferenceHelper.asyncPref.setBool(PREFS_ALERT_COUNTDOWN, false);
      await PreferenceHelper.asyncPref.setBool(PREFS_WORKOUT_NOTIFICATION, false);
      addTearDown(() async {
        await PreferenceHelper.asyncPref.remove(PREFS_ALERT_COUNTDOWN);
        await PreferenceHelper.asyncPref.remove(PREFS_WORKOUT_NOTIFICATION);
      });

      await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
        await tester.pumpWidget(renderGymMode());
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextButton));
        await tester.pumpAndSettle();

        verifyNever(mockNotificationService.requestPermissions(any));
      });
    },
    semanticsEnabled: false,
  );

  testWidgets(
    'resuming an interrupted session reopens the page it was left on',
    (WidgetTester tester) async {
      // Coming back into a running workout must not restart it at page 0:
      // open() returns the stored page and gym_mode jumps the PageView there.
      // The seeded state has no pages, so open() recalculates them instead of
      // continuing in memory; that branch is covered in gym_state_test.
      await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
        await tester.pumpWidget(
          renderGymMode(
            extraOverrides: [
              gymStateProvider.overrideWith(() => _ResumedGymState(dayId: 1, currentPage: 3)),
            ],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextButton));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          tester.widget<PageView>(find.byType(PageView)).controller!.page,
          3,
          reason: 'the PageView has to open on the stored page, not on page 0',
        );
      });
    },
    semanticsEnabled: false,
  );

  testWidgets(
    'fresh session with exercise pages off: first swipe to a log page does not crash',
    (WidgetTester tester) async {
      // Test having a null page, which can happen on the first swipe of a fresh session
      await PreferenceHelper.asyncPref.setBool(PREFS_SHOW_EXERCISES, false);

      await withClock(Clock.fixed(DateTime(2025, 3, 29, 14, 33)), () async {
        await tester.pumpWidget(renderGymMode());
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextButton));
        await tester.pumpAndSettle();

        expect(find.byType(StartPage), findsOneWidget);
        expect(find.byType(ExerciseOverview), findsNothing);

        // First swipe off the start page lands directly on a log page.
        await tester.drag(find.byType(StartPage), const Offset(-500.0, 0.0));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(LogPage), findsOneWidget);
        expect(find.text('Bench press'), findsOneWidget);
      });
    },
    semanticsEnabled: false,
  );
}

/// A still-valid gym state on a later page: initialised and not yet expired,
/// but without calculated pages, which open() then builds from the routine.
class _ResumedGymState extends GymStateNotifier {
  _ResumedGymState({required this.dayId, required this.currentPage});

  final int dayId;
  final int currentPage;

  @override
  GymModeState build() => GymModeState(
    isInitialized: true,
    dayId: dayId,
    currentPage: currentPage,
    validUntil: clock.now().add(const Duration(hours: 2)),
  );
}
