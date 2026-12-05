/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c)  2026 wger Team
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
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/error_dialogs.dart';
import 'package:wger/core/exceptions/http_exception.dart';
import 'package:wger/core/language.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/features/account/models/account.dart';
import 'package:wger/features/account/providers/account_repository.dart';
import 'package:wger/features/exercises/models/category.dart';
import 'package:wger/features/exercises/models/equipment.dart';
import 'package:wger/features/exercises/models/exercise.dart';
import 'package:wger/features/exercises/models/exercise_submission.dart';
import 'package:wger/features/exercises/models/muscle.dart';
import 'package:wger/features/exercises/providers/add_exercise_notifier.dart';
import 'package:wger/features/exercises/providers/add_exercise_repository.dart';
import 'package:wger/features/exercises/providers/add_exercise_state.dart';
import 'package:wger/features/exercises/providers/exercise_repository.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/exercises/screens/add_exercise_screen.dart';
import 'package:wger/features/exercises/screens/exercise_screen.dart';
import 'package:wger/features/exercises/widgets/add_exercise/steps/step_1_basics.dart';
import 'package:wger/features/exercises/widgets/add_exercise/steps/step_3_description.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

import '../../../../test_data/exercises.dart';
import '../../../helpers/fake_connectivity.dart';
import '../../../helpers/pump_app.dart';
import 'add_exercise_screen_test.mocks.dart';

/// Test suite for the exercise-contribution screen.
///
@GenerateMocks([AddExerciseRepository, AccountRepository, ExerciseRepository])
void main() {
  installFakeConnectivity();

  late MockAddExerciseRepository mockAddExerciseRepository;
  late MockAccountRepository mockAccountRepository;
  late MockExerciseRepository mockExerciseRepository;

  setUp(() {
    mockAddExerciseRepository = MockAddExerciseRepository();
    mockAccountRepository = MockAccountRepository();
    mockExerciseRepository = MockExerciseRepository();
    when(
      mockExerciseRepository.watchAllDrift(),
    ).thenAnswer((_) => Stream.value(ExerciseState(const <Exercise>[])));
  });

  /// Stubs the account fetch so the contribution gate sees a (non-)trustworthy
  /// user. The screen branches on [Account.isTrustworthy].
  void setTrustworthy(bool value) {
    when(mockAccountRepository.fetchAccount()).thenAnswer(
      (_) async => Account(
        username: 'test',
        email: 'test@example.com',
        emailVerified: value,
        isTrustworthy: value,
      ),
    );
  }

  Widget createExerciseScreen({
    locale = 'en',
    bool isOnline = true,
    Map<String, WidgetBuilder> routes = const {},
  }) {
    return testApp(
      const AddExerciseScreen(),
      routes: routes,
      overrides: [
        // Seeded, not empty: the mandatory category and language pickers have
        // to be selectable or the wizard cannot be walked to the last step
        languagesProvider.overrideWith((ref) => Stream<List<Language>>.value(testLanguages)),
        exerciseRepositoryProvider.overrideWithValue(mockExerciseRepository),
        exerciseMusclesProvider.overrideWith(
          (ref) => Stream<List<Muscle>>.value(const [tMuscle1, tMuscle2]),
        ),
        exerciseCategoriesProvider.overrideWith(
          (ref) => Stream<List<ExerciseCategory>>.value(const [testCategoryArms]),
        ),
        exerciseEquipmentProvider.overrideWith(
          (ref) => Stream<List<Equipment>>.value(<Equipment>[]),
        ),
        accountRepositoryProvider.overrideWithValue(mockAccountRepository),
        addExerciseRepositoryProvider.overrideWithValue(mockAddExerciseRepository),
        networkStatusProvider.overrideWithValue(isOnline),
      ],
      locale: Locale(locale),
    );
  }

  AddExerciseState wizardState(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Stepper))).read(addExerciseProvider);

  int currentStep(WidgetTester tester) => tester.widget<Stepper>(find.byType(Stepper)).currentStep;

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(Stepper)));

  Future<void> tapNext(WidgetTester tester) async {
    final next = find.widgetWithText(ElevatedButton, l10nOf(tester).next).first;
    await tester.ensureVisible(next);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();
  }

  Future<void> tapPrevious(WidgetTester tester) async {
    final previous = find.widgetWithText(OutlinedButton, l10nOf(tester).previous).first;
    await tester.ensureVisible(previous);
    await tester.pumpAndSettle();
    await tester.tap(previous);
    await tester.pumpAndSettle();
  }

  /// Picks the single entry of a seeded dropdown.
  Future<void> pickFromDropdown(WidgetTester tester, Key key, String entry) async {
    // The key sits on the wrapper as well as on the DropdownButtonFormField
    final dropdown = find.byKey(key).first;
    await tester.ensureVisible(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text(entry).last);
    await tester.pumpAndSettle();
  }

  /// All steps are built at once, so fields are addressed inside their step.
  Finder fieldOf(Type step, int index) =>
      find.descendant(of: find.byType(step), matching: find.byType(TextFormField)).at(index);

  /// Fills the mandatory fields of the first step (name, author, category).
  Future<void> fillBasics(WidgetTester tester, {String name = 'Bench Press'}) async {
    await tester.enterText(fieldOf(Step1Basics, 0), name);
    await tester.enterText(fieldOf(Step1Basics, 2), 'Alice');
    await tester.pumpAndSettle();
    await pickFromDropdown(tester, const Key('category-dropdown'), testCategoryArms.name);
  }

  // --------------------------------------------------------------------------
  // Form Field Validation Tests
  // --------------------------------------------------------------------------

  group('Form Field Validation Tests', () {
    testWidgets('Author field is prefilled with the username and explains it', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      final authorField = fieldOf(Step1Basics, 2);
      expect(find.descendant(of: authorField, matching: find.text('test')), findsOneWidget);
      expect(find.text(l10nOf(tester).authorHelpText), findsOneWidget);
    });

    testWidgets('Warns against adding personal exercises', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      expect(find.text(l10nOf(tester).personalExercisesWarningTitle), findsOneWidget);
      expect(find.text(l10nOf(tester).personalExercisesWarningBody), findsOneWidget);
    });

    testWidgets('Exercise name field is required and displays validation error', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      // Author is prefilled, so the category is the only other required field
      await pickFromDropdown(tester, const Key('category-dropdown'), testCategoryArms.name);
      await tapNext(tester);

      expect(currentStep(tester), 0);
      expect(
        find.descendant(
          of: fieldOf(Step1Basics, 0),
          matching: find.text(l10nOf(tester).enterValue),
        ),
        findsOneWidget,
      );
      expect(find.text(l10nOf(tester).selectEntry), findsNothing);
    });

    testWidgets('Typing the exercise name stores it in the wizard state', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      await tester.enterText(fieldOf(Step1Basics, 0), 'Bench Press');
      await tester.pump();

      expect(wizardState(tester).exerciseNameEn, 'Bench Press');
    });

    testWidgets('Alternative names field stores one name per line', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      await tester.enterText(fieldOf(Step1Basics, 1), 'Chest Press\nFlat Bench Press');
      await tester.pump();

      expect(wizardState(tester).alternateNamesEn, ['Chest Press', 'Flat Bench Press']);
    });

    testWidgets('Category dropdown is required for form submission', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      // Name typed and author prefilled, so only the category is missing
      await tester.enterText(fieldOf(Step1Basics, 0), 'Test Exercise');
      await tester.pump();
      await tapNext(tester);

      expect(currentStep(tester), 0);
      expect(find.text(l10nOf(tester).selectEntry), findsOneWidget);
      expect(find.text(l10nOf(tester).enterValue), findsNothing);
    });
  });

  // --------------------------------------------------------------------------
  // Form Navigation and Data Persistence Tests
  // --------------------------------------------------------------------------

  group('Form Navigation and Data Persistence Tests', () {
    testWidgets('Form data persists when navigating between steps', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      await fillBasics(tester, name: 'Test Exercise');
      await tapNext(tester);
      expect(currentStep(tester), 1, reason: 'the first step is complete and lets us pass');

      await tapPrevious(tester);

      expect(currentStep(tester), 0);
      expect(find.text('Test Exercise'), findsOneWidget);
    });

    testWidgets('Previous button navigates back to previous step', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      await fillBasics(tester);
      await tapNext(tester);
      expect(currentStep(tester), 1);

      await tapPrevious(tester);

      expect(currentStep(tester), 0);
    });
  });

  // --------------------------------------------------------------------------
  // Dropdown Selection Tests
  // --------------------------------------------------------------------------

  group('Dropdown Selection Tests', () {
    testWidgets('Picking a category stores it in the wizard state', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      await pickFromDropdown(tester, const Key('category-dropdown'), testCategoryArms.name);

      expect(wizardState(tester).category, testCategoryArms);
    });

    testWidgets('Picking a primary muscle stores it in the wizard state', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      // The dialog comes from multi_select_flutter, an SDK-Material package
      final button = find.descendant(
        of: find.byKey(const Key('primary-muscles-multiselect')),
        matching: find.text(l10nOf(tester).muscles),
      );
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Biceps brachii'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(wizardState(tester).primaryMuscles, [tMuscle2]);
      expect(wizardState(tester).secondaryMuscles, isEmpty);
    });
  });

  // --------------------------------------------------------------------------
  // Exercise Submission Tests
  // --------------------------------------------------------------------------

  group('Submitting', () {
    const description =
        'Lie down on the bench, lower the bar to the middle of the chest and press it '
        'back up until the arms are straight, keeping the feet flat on the floor.';

    setUp(() {
      setTrustworthy(true);
      when(mockAddExerciseRepository.validateLanguage(any, any)).thenAnswer((_) async => null);
    });

    Future<void> pumpScreen(
      WidgetTester tester, {
      Map<String, WidgetBuilder> routes = const {},
    }) async {
      // Tall enough that the buttons of every step can be scrolled to
      setTestViewSize(tester, const Size(800, 2000));
      await tester.pumpWidget(createExerciseScreen(routes: routes));
      await tester.pumpAndSettle();
    }

    Finder descriptionField() =>
        find.descendant(of: find.byType(Step3Description), matching: find.byType(TextField));

    /// The button labelled [label] of the open step. The stepper builds the
    /// controls of every step, the collapsed ones behind an IgnorePointer.
    Finder openStepButton(String label, {Type type = ElevatedButton}) {
      final buttons = find.widgetWithText(type, label);
      final collapsed = find
          .descendant(
            of: find.byWidgetPredicate((w) => w is IgnorePointer && w.ignoring),
            matching: buttons,
          )
          .evaluate()
          .toSet();
      final open = buttons.evaluate().where((e) => !collapsed.contains(e)).single;
      return find.byElementPredicate((e) => identical(e, open));
    }

    Future<void> tapOpenStepButton(WidgetTester tester, String label) async {
      await tester.ensureVisible(openStepButton(label));
      await tester.pumpAndSettle();
      await tester.tap(openStepButton(label));
      await tester.pumpAndSettle();
    }

    Future<void> next(WidgetTester tester) => tapOpenStepButton(tester, l10nOf(tester).next);

    Future<void> tapSave(WidgetTester tester) => tapOpenStepButton(tester, l10nOf(tester).save);

    /// Fills the mandatory fields up to the description step.
    Future<void> walkToDescription(WidgetTester tester) async {
      await fillBasics(tester);
      await next(tester);
      await next(tester);
      await tester.enterText(descriptionField(), description);
      await tester.pumpAndSettle();
    }

    /// Fills the mandatory fields and walks the wizard up to the overview.
    Future<void> walkToOverview(WidgetTester tester) async {
      await walkToDescription(tester);
      await next(tester);
      await next(tester);
      await next(tester);
      expect(currentStep(tester), AddExerciseStepper.STEPS_IN_FORM - 1);
    }

    testWidgets('a description in the wrong language keeps the user on the step', (tester) async {
      when(
        mockAddExerciseRepository.validateLanguage(any, any),
      ).thenAnswer((_) async => 'This is not English');
      await pumpScreen(tester);

      await walkToDescription(tester);
      await next(tester);

      verify(mockAddExerciseRepository.validateLanguage(description, 'en')).called(1);
      expect(currentStep(tester), AddExerciseStepper.DESCRIPTION_STEP_INDEX);
      expect(find.text('This is not English'), findsOneWidget);
    });

    testWidgets('the error goes away when going back', (tester) async {
      when(
        mockAddExerciseRepository.validateLanguage(any, any),
      ).thenAnswer((_) async => 'This is not English');
      await pumpScreen(tester);
      await walkToDescription(tester);
      await next(tester);

      await tester.tap(openStepButton(l10nOf(tester).previous, type: OutlinedButton));
      await tester.pumpAndSettle();

      expect(find.text('This is not English'), findsNothing);
    });

    testWidgets('saving submits the exercise and reports success', (tester) async {
      when(mockAddExerciseRepository.submit(any)).thenAnswer((_) async => 42);
      await pumpScreen(tester);
      await walkToOverview(tester);

      await tapSave(tester);

      final payload =
          verify(mockAddExerciseRepository.submit(captureAny)).captured.single
              as ExerciseSubmissionApi;
      expect(payload.author, 'Alice');
      expect(payload.category, testCategoryArms.id);
      expect(
        payload.translations.map((t) => (t.language, t.name, t.descriptionSource)),
        [(testEnglish.id, 'Bench Press', description)],
      );
      expect(find.text(l10nOf(tester).success), findsOneWidget);
      // The form starts over for the next exercise
      expect(wizardState(tester).exerciseNameEn, isNull);
    });

    testWidgets('an exercise that is not synced yet is named but not opened', (tester) async {
      when(mockAddExerciseRepository.submit(any)).thenAnswer((_) async => 42);
      await pumpScreen(
        tester,
        routes: {ExerciseDetailScreen.routeName: (_) => const Text('detail page')},
      );
      await walkToOverview(tester);
      await tapSave(tester);

      await tester.tap(find.widgetWithText(TextButton, 'Bench Press'));
      await tester.pumpAndSettle();

      expect(find.text(l10nOf(tester).success), findsNothing);
      expect(find.text('detail page'), findsNothing);
      expect(find.byType(Stepper), findsOneWidget);
    });

    testWidgets('an exercise that is already local can be opened', (tester) async {
      when(
        mockExerciseRepository.watchAllDrift(),
      ).thenAnswer((_) => Stream.value(ExerciseState([testBenchPress])));
      when(mockAddExerciseRepository.submit(any)).thenAnswer((_) async => testBenchPress.id);
      Object? openedWith;
      await pumpScreen(
        tester,
        routes: {
          ExerciseDetailScreen.routeName: (context) {
            openedWith = ModalRoute.of(context)!.settings.arguments;
            return const Text('detail page');
          },
        },
      );
      await walkToOverview(tester);
      await tapSave(tester);

      // Named as stored, not as typed
      await tester.tap(find.widgetWithText(TextButton, benchPressEn.name));
      await tester.pumpAndSettle();

      expect(find.text('detail page'), findsOneWidget);
      expect(openedWith, testBenchPress);
    });

    testWidgets('a rejected submission shows the errors and can be retried', (tester) async {
      when(
        mockAddExerciseRepository.submit(any),
      ).thenThrow(WgerHttpException.fromMap({'name': 'Already exists'}));
      await pumpScreen(tester);
      await walkToOverview(tester);

      await tapSave(tester);

      // Every step builds its controls, so the collapsed ones carry it too
      expect(find.byType(FormHttpErrorsWidget), findsWidgets);
      expect(find.textContaining('Already exists'), findsWidgets);
      expect(find.text(l10nOf(tester).success), findsNothing);
      // Nothing is lost and the button works again
      expect(wizardState(tester).exerciseNameEn, 'Bench Press');
      expect(
        tester.widget<ElevatedButton>(openStepButton(l10nOf(tester).save)).onPressed,
        isNotNull,
      );
    });
  });

  // --------------------------------------------------------------------------
  // Access Control Tests
  // --------------------------------------------------------------------------

  group('Access Control Tests', () {
    testWidgets('Unverified users cannot access exercise form', (tester) async {
      setTrustworthy(false);

      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      expect(find.byType(EmailNotVerified), findsOneWidget);
      expect(find.byType(AddExerciseStepper), findsNothing);
      expect(find.byType(Stepper), findsNothing);
    });

    testWidgets('Verified users get the form instead of the warning', (tester) async {
      setTrustworthy(true);

      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      expect(find.byType(EmailNotVerified), findsNothing);
      expect(find.byType(AddExerciseStepper), findsOneWidget);
    });

    testWidgets('Email verification warning displays correct message', (tester) async {
      setTrustworthy(false);

      await tester.pumpWidget(createExerciseScreen());
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.warning), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);

      final context = tester.element(find.byType(EmailNotVerified));
      final expectedText = AppLocalizations.of(context).userProfile;
      final profileButton = find.widgetWithText(TextButton, expectedText);
      expect(profileButton, findsOneWidget);
    });
  });

  group('Offline gating', () {
    testWidgets('Offline placeholder is shown instead of the wizard', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen(isOnline: false));
      await tester.pumpAndSettle();

      // The cloud-off icon is the give-away that the placeholder is shown
      // (the wizard would render a Stepper instead).
      expect(find.byIcon(Icons.cloud_off), findsOneWidget);
      expect(find.byType(Stepper), findsNothing);
    });

    testWidgets('Wizard is shown when online', (tester) async {
      setTrustworthy(true);
      await tester.pumpWidget(createExerciseScreen(isOnline: true));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.cloud_off), findsNothing);
      expect(find.byType(Stepper), findsOneWidget);
    });
  });
}
